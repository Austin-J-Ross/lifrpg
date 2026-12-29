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
    func testPortraitBackup() throws {
        var state = try Backup.decode(Backup.encode(fixture()))
        XCTAssertNil(state.profile.avatar)
        var custom = Avatar(jaw: .soft, expression: .bright, cut: .long, beard: .none, detail: .glasses,
                            skin: 4, hair: 2, sky: 1, nose: .wide, ear: .large, brow: .arched, chin: .square, eyes: 3)
        for (i, outfit) in Avatar.Outfit.allCases.enumerated() {
            custom.outfit = outfit
            custom.dyes = Avatar.Dyes(main: i, secondary: i + 1, trim: i + 2)
        }
        XCTAssertEqual(custom.details, [.glasses])
        XCTAssertEqual(custom.size(.eye), 100)
        custom.details.insert(.earring)
        custom.details.insert(.scar)
        custom.recolor(.earring, to: 9)
        custom.recolor(.glasses, to: 4)
        custom.resize(.nose, to: 120)
        custom.resize(.ear, to: 80)
        custom.resize(.eye, to: 110)
        custom.scene = .castle
        custom.outfit = .hoodie
        XCTAssertEqual(custom.dyes, Avatar.Dyes(main: 1, secondary: 2, trim: 3))
        state.profile.avatar = custom
        state.profile.useIllustration = true
        let restored = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(restored.profile.avatar, custom)
        XCTAssertEqual(restored.profile.useIllustration, true)
    }

    func testAwardAnimation() {
        let start = Skill(name: "Writing", xp: 90)
        let award = SkillAward(before: start, after: Skill(name: "Writing", xp: 490))
        XCTAssertEqual(award.frame(at: 0).xp, 90)
        XCTAssertEqual(SkillAward.arrival + award.duration, 1, accuracy: 0.001)
        let single = SkillAward(before: start, after: Skill(name: "Writing", xp: 95))
        XCTAssertEqual(SkillAward.arrival + single.duration, 1, accuracy: 0.001)
        XCTAssertTrue(award.frame(at: award.stageTime * 0.3).charging)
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

extension RulesTests {
    func testHealingWithoutClassAndNoDuplicateCredit() throws {
        for (size, points) in zip(QuestSize.allCases, [5, 10, 15, 25, 40]) {
            var state = AppState()
            state.domainHealth = DomainHealth(at: Rules.millis())
            state.domainHealth?.domains["Mental"] = DomainReading(hp: 5, recoveryDismissed: true)
            let quest = Quest.healing(.mental, title: "Take a break", size: size, due: Date())
            state.quests = [quest]
            state = try Backup.decode(Backup.encode(state))
            Rules.complete(quest.id, in: &state)
            Rules.complete(quest.id, in: &state)
            XCTAssertEqual(state.reading(.mental).hp, 5 + points)
            XCTAssertNil(state.reading(.mental).recoveryDismissed)
            XCTAssertEqual(state.reading(.physical).hp, 100)
            XCTAssertEqual(state.outstanding, 0)
            XCTAssertTrue(state.classes.isEmpty)
        }
    }

    func testHealingCapAndValidation() throws {
        var state = fixture()
        state.domainHealth = DomainHealth(at: Rules.millis())
        state.domainHealth?.domains["Financial"]?.hp = 97
        let quest = Quest.healing(.financial, title: "Plan budget", size: .large, due: Date())
        state.quests.append(quest)
        Rules.complete(quest.id, in: &state)
        XCTAssertEqual(state.reading(.financial).hp, 100)
        XCTAssertEqual(state.classes[0].xp, 0)
        state.quests[1].xp = 50
        XCTAssertThrowsError(try Backup.encode(state))
    }

    func testDailyDamageDoesNotStackAndFloorHasNoDebt() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func noon(_ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 2, day: day, hour: 12))! }
        var state = fixture()
        state.domainHealth = DomainHealth(at: Rules.millis(noon(1)))
        state.domainHealth?.domains["Financial"]?.healing = 0
        Rules.advanceHealth(&state, now: noon(4), calendar: cal)
        XCTAssertEqual(state.reading(.financial).hp, 88)
        state.quests[0].rate = 100
        Rules.advanceHealth(&state, now: noon(6), calendar: cal)
        XCTAssertEqual(state.reading(.financial).hp, 5)
        state.quests = []
        state.domainHealth?.domains["Financial"]?.healing = 5
        Rules.advanceHealth(&state, now: noon(7), calendar: cal)
        XCTAssertEqual(state.reading(.financial).hp, 10)
        state.domainHealth?.domains["Financial"]?.hp = 0
        let legacy = try JSONEncoder().encode(state)
        XCTAssertEqual(try Backup.decode(legacy).reading(.financial).hp, 5)
    }

    func testRecoveryPrioritizesOverdueDamageToSelectedDomain() {
        var state = fixture()
        let now = Date()
        let urgent = Quest(title: "Urgent", classId: "c", skillId: "s", deadline: Rules.millis(now)-1,
                           xp: 100, rate: 10, noDamage: false, damageTargets: [.financial])
        state.quests.append(urgent)
        state.quests.append(.healing(.financial, title: "Rest", size: .medium, due: .distantPast))
        XCTAssertEqual(Rules.recommendedQuest(for: .financial, in: state, now: now)?.id, urgent.id)
        XCTAssertNil(Rules.recommendedQuest(for: .mental, in: state, now: now))
        state.quests[1].deadline = Rules.millis(now)+1000
        XCTAssertEqual(Rules.recommendedQuest(for: .financial, in: state, now: now)?.id, "q")
    }
}

extension RulesTests {
    func testCharacterSheetEffectsExpireAndSurviveBackup() throws {
        var state = fixture()
        state.statusEffects = [
            StatusEffect(name: "Rested", domain: .mental, expiresAt: 3000),
            StatusEffect(name: "Expired", domain: .financial, expiresAt: 1000),
            StatusEffect(name: "Health Conscious", domain: .physical, expiresAt: 2000)
        ]
        let saved = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(saved.activeEffects(at: Rules.date(1000)).map(\.name), ["Health Conscious", "Rested"])
        XCTAssertTrue(saved.activeEffects(at: Rules.date(3000)).isEmpty)
    }
}
