import XCTest
@testable import LifeRPG

final class RulesTests: XCTestCase {
    func fixture() -> AppState {
        var s = AppState()
        let c = CharacterClass(id: "c", name: "Engineer", category: .professional, domain: .financial, skills: [Skill(id: "s", name: "General")])
        s.classes = [c]
        s.quests = [Quest(id: "q", title: "Read", classId: "c", skillId: "s", deadline: 1_700_000_000_000, xp: 100, rate: 4, noDamage: false, damageTargets: [.financial])]
        return s
    }
    func testAwardAnimation() {
        let start = Skill(name: "Writing", xp: 90)
        let award = SkillAward(before: start, after: Skill(name: "Writing", xp: 490))
        XCTAssertEqual(award.frame(at: 0).xp, 90)
        XCTAssertTrue(award.frame(at: 0.3).charging)
        let impact = award.frame(at: award.stageTime * 0.7)
        XCTAssertEqual(impact.fraction, 1)
        XCTAssertTrue(impact.levelUp)
        XCTAssertLessThan(impact.burst, 1)
        XCTAssertEqual(award.frame(at: award.stageTime).xp, 0)
        let final = award.frame(at: award.duration)
        XCTAssertEqual(final.level, 4)
        XCTAssertEqual(final.xp, 15)
        XCTAssertEqual(final.target, 338)
        XCTAssertEqual(final.burst, 1)
    }

    func testProgressionAndCompletion() {
        XCTAssertEqual(Rules.skillProgress(99).level, 1)
        XCTAssertEqual(Rules.skillProgress(100).level, 2)
        XCTAssertEqual(Rules.skillProgress(250).level, 3)
        var s = fixture()
        s.quests[0].kind = .habit
        Rules.complete("q", in: &s, now: Date(timeIntervalSince1970: 1_700_100_000))
        XCTAssertEqual(s.outstanding, 1)
        XCTAssertEqual(s.quests.count, 2)
        XCTAssertEqual(s.classes[0].skills[0].xp, 100)
        XCTAssertEqual(s.classes[0].xp, 100)
        Rules.complete("q", in: &s)
        XCTAssertEqual(s.classes[0].xp, 100)
        var c = s.classes[0]
        Rules.classProgress(&c, award: 1100)
        XCTAssertEqual(c.level, 3)
        XCTAssertEqual(c.xp, 0)
        XCTAssertEqual(c.max, 900)
    }
    func testHealthAtBoundaries() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func day(_ d: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2025, month: 1, day: d, hour: h))! }
        var s = fixture()
        s.domainHealth = DomainHealth(at: Rules.millis(day(1, 12)))
        s.quests[0].deadline = Rules.deadline(day(1, 12), calendar: cal)
        Rules.advanceHealth(&s, now: day(2, 1), calendar: cal)
        XCTAssertEqual(s.domainHealth?.domains["Financial"]?.hp, 96)
        XCTAssertEqual(s.quests[0].damageDealt, 4)
        Rules.advanceHealth(&s, now: day(2, 8), calendar: cal)
        XCTAssertEqual(s.domainHealth?.domains["Financial"]?.hp, 100)
    }
    func testBackupRoundTripAndInvalidReference() throws {
        let s = fixture()
        let data = try Backup.encode(s)
        let decoded = try Backup.decode(data)
        XCTAssertEqual(decoded.outstanding, 1)
        XCTAssertEqual(decoded.classes[0].name, "Engineer")
        var invalid = s
        invalid.quests[0].skillId = "missing"
        XCTAssertThrowsError(try Backup.encode(invalid))
        XCTAssertThrowsError(try Backup.decode(Data("{}".utf8)))
    }
    func testLegacyWebBackup() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "legacy-v1", withExtension: "json"))
        let s = try Backup.decode(Data(contentsOf: url))
        XCTAssertEqual(s.classes.count, 7)
        XCTAssertEqual(s.classes[1].domain, .financial)
        XCTAssertFalse(s.quests.isEmpty)
    }
    @MainActor func testBadgeTracksQuestChanges() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var counts: [Int] = []
        let store = RPGStore(directory: dir, badgeUpdate: { counts.append($0) })
        XCTAssertEqual(counts.last, 0)
        XCTAssertTrue(store.change { $0 = fixture() })
        XCTAssertEqual(counts.last, 1)
        XCTAssertTrue(store.change { Rules.complete("q", in: &$0) })
        XCTAssertEqual(counts.last, 0)
        XCTAssertTrue(store.change { $0.quests.append(Quest(id: "q2", title: "Test", classId: "c", skillId: "s", deadline: Rules.millis(), xp: 25, rate: 1, noDamage: false)) })
        XCTAssertEqual(counts.last, 1)
        XCTAssertTrue(store.change { $0.quests.removeAll { $0.id == "q2" } })
        XCTAssertEqual(counts.last, 0)
    }
    @MainActor func testLocalPersistenceAndImport() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RPGStore(directory: dir)
        XCTAssertTrue(store.change { $0 = fixture() })
        let reopened = RPGStore(directory: dir)
        XCTAssertEqual(reopened.state.outstanding, 1)
        XCTAssertTrue(reopened.change { $0.quests.removeAll() })
        XCTAssertEqual(RPGStore(directory: dir).state.outstanding, 0)
        reopened.importBackup(try Backup.encode(fixture()))
        XCTAssertEqual(reopened.state.outstanding, 1)
    }
}

extension RulesTests {
    @MainActor func testShortcutCreationAndPersistence() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var badges: [Int] = []
        let store = RPGStore(directory: dir, badgeUpdate: { badges.append($0) })
        XCTAssertTrue(store.change { state in
            state.classes = [CharacterClass(name: "Fitness", category: .personal, domain: .physical)]
        })
        let quest = ShortcutTask(title: " Run ", kind: .quest, skill: nil, due: nil, size: .medium)
        _ = try await quest.save(in: store, selected: nil) { _ in
            XCTFail("Only one class")
            throw SaveError.invalid("Unexpected prompt")
        }
        let first = try XCTUnwrap(store.state.quests.first)
        XCTAssertEqual(first.title, "Run")
        XCTAssertEqual(first.size, .medium)
        XCTAssertEqual(first.xp, 100)
        XCTAssertEqual(first.rate, 4)
        XCTAssertEqual(first.damageTargets, [.physical])
        XCTAssertTrue(Calendar.current.isDateInToday(first.due))
        let entry = CharacterClass(name: "Music", category: .artistic, domain: .mental,
                                   skills: [Skill(name: "General"), Skill(name: "Piano")])
        XCTAssertTrue(store.change { $0.classes.append(entry) })
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: Date()))
        let habit = ShortcutTask(title: "Practice", kind: .habit, skill: "piano", due: tomorrow, size: .tiny)
        _ = try await habit.save(in: store, selected: nil) { options in
            XCTAssertEqual(options.count, 2)
            return options[1]
        }
        XCTAssertEqual(badges.last, 2)
        let reopened = RPGStore(directory: dir, badgeUpdate: { _ in })
        let last = try XCTUnwrap(reopened.state.quests.last)
        XCTAssertEqual(last.kind, .habit)
        XCTAssertEqual(last.skillId, entry.skills[1].id)
        XCTAssertEqual(last.damageTargets, [.mental])
        XCTAssertEqual(last.deadline, Rules.deadline(tomorrow))
        XCTAssertEqual(OutstandingQuestsIntent.summary(reopened.state), "You have 2 open tasks. Run, Practice.")
    }

    @MainActor func testShortcutInvalidInputDoesNotSave() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RPGStore(directory: dir, badgeUpdate: { _ in })
        let entry = CharacterClass(name: "Art", category: .artistic, domain: .mental)
        for (title, skill) in [("Draw", ""), (" ", ""), ("Paint", "missing"), (String(repeating: "A", count: 91), "")] {
            let task = ShortcutTask(title: title, kind: .quest, skill: skill, due: nil, size: .small)
            do {
                _ = try await task.save(in: store, selected: QuestClass(entry)) { _ in QuestClass(entry) }
                XCTFail("Invalid input was accepted")
            } catch is SaveError {}
            XCTAssertTrue(store.state.quests.isEmpty)
            if store.state.classes.isEmpty { XCTAssertTrue(store.change { $0.classes.append(entry) }) }
        }
    }
}

extension RulesTests {
    func testShortcutTitlePrompt() async throws {
        for missing in [nil, "", "  "] as [String?] {
            var requests = 0
            let title = try await ShortcutTask.resolveTitle(missing) {
                requests += 1
                return "Practice"
            }
            XCTAssertEqual(requests, 1)
            XCTAssertEqual(title, "Practice")
        }
        let provided = try await ShortcutTask.resolveTitle(" Read ") {
            XCTFail("Already supplied a title")
            return ""
        }
        XCTAssertEqual(provided, "Read")
        do {
            _ = try await ShortcutTask.resolveTitle(nil) { throw CancellationError() }
            XCTFail("Cancellation should stop creation")
        } catch is CancellationError {}
    }
}
