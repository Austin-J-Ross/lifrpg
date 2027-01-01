import XCTest
import UIKit
@testable import LifeRPG

final class RulesTests: XCTestCase {
    func testHabitCardShowsOnlyAvailableTraitProgress() {
        let now = Date()
        let future = Rules.millis(Calendar.current.date(byAdding: .day, value: 1, to: now)!)
        var trait = PersonalTrait(name: "Active", habits: [TraitHabit(name: "Run"), TraitHabit(name: "Walk"),
                                                           TraitHabit(name: "Lift", startsAt: future)])
        XCTAssertEqual(trait.dailyProgress(on: now), "0/2")
        trait.habits[0].completedAt = Rules.millis(now)
        XCTAssertEqual(trait.dailyProgress(on: now), "+2 pts")
        trait.points = 91
        XCTAssertEqual(trait.dailyProgress(on: now), "+1 pt")
        trait.points = 92
        XCTAssertNil(trait.dailyProgress(on: now))
        trait.points = 1
        trait.lastAward = Rules.millis(now)
        XCTAssertNil(trait.dailyProgress(on: now))
    }

    func testMaintenanceAndHealingPresentPlans() throws {
        let now = Date()
        let asset = Asset(name: "Car", category: .vehicle, costCents: 100_000)
        let plan = PresentPlan(estimate: .five, overrideTier: .epic)
        let schedule = MaintenanceSchedule(assetID: asset.id, title: "Polish", stat: .appearance, mode: .improve,
                                           cents: 500, graceDays: 7, firstDue: Rules.deadline(now), interval: 1,
                                           unit: .month, presentPlan: plan)
        var state = AppState(assets: [asset], maintenanceSchedules: [schedule])
        Rules.generateMaintenance(&state, now: now)
        state.quests.append(.healing(.physical, title: "Rest", size: .small, due: now))
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.quests.first { $0.maintenance != nil }?.present, plan)
        XCTAssertEqual(state.quests.first { $0.healingDomain != nil }?.present.estimate, .thirty)
        for task in state.quests {
            Rules.complete(task.id, in: &state)
            Rules.complete(task.id, in: &state)
        }
        let saved = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(boxes(saved), 2)
        XCTAssertTrue(saved.quests.allSatisfy { $0.reward != nil && !$0.active })
        XCTAssertEqual(saved.schedules.first?.presentPlan, plan)
    }

    func testOnlyPracticeAdvancesExperience() throws {
        var state = fixture()
        state.classes[0].skills[0].xp = 90
        state.quests[0].xp = 400
        state = try Backup.decode(Backup.encode(state))
        Rules.complete("q", in: &state)
        XCTAssertFalse(state.quests[0].active)
        XCTAssertEqual(state.classes[0].xp, 0)
        XCTAssertEqual(state.classes[0].skills[0].xp, 90)
        state.practices = [Practice(id: "a", name: "Scales", classID: "c", skillID: "s"),
                           Practice(id: "b", name: "Chords", classID: "c", skillID: "s")]
        XCTAssertTrue(state.logPractice("a", hundredths: 1950, expectedCount: 0))
        XCTAssertEqual(state.classes[0].xp, 0)
        state.practices[1].goals = [TrainingQuest(name: "Warm up", start: 0, target: 1, estimate: .hour)]
        XCTAssertTrue(state.logPractice("b", hundredths: 50, expectedCount: 0))
        XCTAssertNil(state.practices[1].goal)
        XCTAssertFalse(state.logPractice("b", hundredths: 50, expectedCount: 0))
        XCTAssertEqual(state.practiceTotal(classID: "c", skillID: "s"), 2000)
        XCTAssertEqual(state.classes[0].xp, 125)
        XCTAssertEqual(state.classes[0].skills[0].xp, 90)
        for i in 1...3 {
            let id = "other-\(i)"
            state.classes[0].skills.append(Skill(id: id, name: id))
            state.practices.append(Practice(id: id, name: id, classID: "c", skillID: id))
            XCTAssertTrue(state.logPractice(id, hundredths: 2000, expectedCount: 0))
        }
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.classes[0].level, 2)
        XCTAssertEqual(state.classes[0].xp, 0)
    }

    func testFetchLocksCompletionAcrossTypesAndBackups() throws {
        var state = fixture()
        let car = Asset(name: "Car", category: .vehicle, costCents: 100_000)
        state.assets = [car]
        var health = DomainHealth(at: Rules.millis())
        health.domains["Mental"] = DomainReading(hp: 70)
        state.domainHealth = health
        let job = Maintenance(assetID: car.id, stat: .function, mode: .improve, cents: 200)
        state.quests += [
            .characterQuest("Get food", deadline: 1, options: CharacterOptions(damage: FinancialDamage())),
            .healing(.mental, title: "Refill", size: .small, due: Date()),
            Quest(title: "Buy parts", classId: "", skillId: "", deadline: 0, xp: 0, rate: 0, noDamage: true, maintenance: job)
        ]
        let items = FetchList(items: [FetchItem(id: "a", name: "One", acquired: 1), FetchItem(id: "b", name: "Two", needed: 2, acquired: 1)])
        for i in state.quests.indices { state.quests[i].setFetch(items) }
        state = try Backup.decode(Backup.encode(state))
        for q in state.quests {
            XCTAssertNil(q.deadline)
            Rules.complete(q.id, in: &state)
            state.setAcquired(questID: q.id, itemID: "b", quantity: 3)
            XCTAssertFalse(state.quests.first { $0.id == q.id }!.ready)
            state.setAcquired(questID: q.id, itemID: "b", quantity: 2)
            state.setAcquired(questID: q.id, itemID: "a", quantity: 0)
            Rules.complete(q.id, in: &state)
        }
        XCTAssertTrue(state.quests.allSatisfy(\.active))
        XCTAssertEqual(state.inventory[0].function, 10)
        XCTAssertEqual(state.reading(.mental).hp, 70)
        XCTAssertEqual(state.classes[0].xp, 0)
        XCTAssertTrue(state.chest.entries.isEmpty)
        for q in state.quests {
            state.setAcquired(questID: q.id, itemID: "a", quantity: 1)
            Rules.complete(q.id, in: &state)
            Rules.complete(q.id, in: &state)
        }
        state = try Backup.decode(Backup.encode(state))
        XCTAssertTrue(state.quests.allSatisfy { !$0.active })
        XCTAssertEqual(state.classes[0].xp, 0)
        XCTAssertEqual(boxes(state), 4)
        XCTAssertTrue(state.quests.allSatisfy { $0.reward != nil })
        XCTAssertEqual(state.reading(.mental).hp, 80)
        XCTAssertGreaterThan(state.inventory[0].function, 10)
        state.quests[0].fetch?.items[0].acquired = 0
        XCTAssertThrowsError(try Backup.validate(state))
    }

    func testFetchRepeatsNoRiskOrLateDamage() throws {
        let day = Calendar.current.startOfDay(for: Date())
        let next = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        let list = FetchList(items: [FetchItem(name: "Supplies")])
        let car = Asset(name: "Car", category: .vehicle, costCents: 100_000)
        var state = AppState()
        state.assets = [car]
        state.characterSchedules = [CharacterSchedule(title: "Errand", options: CharacterOptions(repeats: true, unit: .day),
                                                      firstDue: Rules.deadline(day), fetch: list)]
        state.maintenanceSchedules = [MaintenanceSchedule(assetID: car.id, title: "Parts", stat: .function, mode: .prevent,
                                                          cents: 0, graceDays: 1, firstDue: Rules.deadline(day), interval: 1,
                                                          unit: .day, fetch: list)]
        Rules.advanceHealth(&state, now: day)
        XCTAssertEqual(state.quests.count, 2)
        for i in state.quests.indices { state.quests[i].fetch?.items[0].acquired = 1 }
        Rules.advanceHealth(&state, now: next)
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.quests.count, 4)
        XCTAssertEqual(state.quests.filter(\.ready).count, 2)
        XCTAssertTrue(state.quests.allSatisfy { $0.noDamage && $0.deadline == nil && $0.maintenance?.damageAt == nil })
        XCTAssertEqual(state.riskPoints(.function, for: car, now: .distantFuture), 0)
        XCTAssertEqual(state.inventory[0].function, 10)
        state.quests[0].fetch?.items = []
        XCTAssertThrowsError(try Backup.validate(state))
    }

    func testTrainingFetchRequiresBothInEitherOrder() throws {
        for itemsFirst in [true, false] {
            var state = fixture()
            let list = FetchList(items: [FetchItem(id: "pick", name: "Picks", needed: 2)])
            let goal = TrainingQuest(id: "g", name: "Train", start: 0, target: 1, estimate: .hour, fetch: list)
            state.practices = [Practice(id: "p", name: "Practice", classID: "c", skillID: "s", goals: [goal])]
            state.setTrainingItem(practiceID: "p", goalID: "g", itemID: "pick", quantity: itemsFirst ? 2 : 1)
            XCTAssertNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
            XCTAssertTrue(state.logPractice("p", hundredths: 50, expectedCount: 0))
            state = try Backup.decode(Backup.encode(state))
            if !itemsFirst {
                XCTAssertEqual(boxes(state), 1)
                XCTAssertNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
                XCTAssertTrue(state.logPractice("p", hundredths: 25, expectedCount: 1))
                state.setTrainingItem(practiceID: "p", goalID: "g", itemID: "pick", quantity: 2)
                state = try Backup.decode(Backup.encode(state))
                XCTAssertNotNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
            }
            XCTAssertNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
            XCTAssertNil(state.practices[0].goal)
            XCTAssertEqual(state.practices[0].total, itemsFirst ? 50 : 75)
            XCTAssertEqual(boxes(state), itemsFirst ? 2 : 3)
            XCTAssertNoThrow(try Backup.encode(state))
        }
    }

    func testTraitBonusEveryFiveRanks() throws {
        let habit = TraitHabit(name: "Read")
        for rank in 1...10 {
            var state = fixture()
            state.traits = [PersonalTrait(name: "Curious", habits: [habit], points: PersonalTrait.levels[rank] - 2,
                                         earnedFive: rank > 5)]
            let result = try XCTUnwrap(state.completeHabit(habit.id))
            XCTAssertEqual(state.traits[0].rank, rank)
            let expected: PresentTier? = [5: PresentTier.epic, 10: .legendary][rank]
            XCTAssertEqual(result.bonusTier, expected)
            XCTAssertEqual(result.bonus != nil, rank.isMultiple(of: 5))
            XCTAssertEqual(boxes(state), expected == nil ? 1 : 2)
        }
    }

    func testHabitRestorationIsOptional() throws {
        var state = fixture()
        let habit = TraitHabit(name: "Read")
        let other = TraitHabit(name: "Walk", domains: [.physical, .mental], recovery: 4)
        state.traits = [PersonalTrait(name: "Curious", habits: [habit]), PersonalTrait(name: "Active", habits: [other])]
        var health = DomainHealth(at: Rules.millis())
        for domain in Domain.allCases { health.domains[domain.rawValue] = DomainReading(hp: 65) }
        state.domainHealth = health
        state = try Backup.decode(Backup.encode(state))
        XCTAssertTrue(state.traits[0].habits[0].domains.isEmpty)
        XCTAssertEqual(state.completeHabit(habit.id)?.points, 2)
        XCTAssertEqual(boxes(state), 1)
        for domain in Domain.allCases { XCTAssertEqual(state.reading(domain).hp, 65) }
        XCTAssertNotNil(state.completeHabit(other.id))
        XCTAssertEqual(state.reading(.physical).hp, 69)
        XCTAssertEqual(state.reading(.mental).hp, 69)
        XCTAssertEqual(state.reading(.financial).hp, 65)
    }

    func testClassProgressByTimestampAcrossSkills() throws {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        var state = fixture()
        state.classes[0].skills.append(Skill(id: "s2", name: "Endgames"))
        state.classes.append(CharacterClass(id: "other", name: "Reader", category: .personal, domain: .mental,
                                            skills: [Skill(id: "s", name: "General")]))
        state.practices = [Practice(id: "a", name: "Puzzles", classID: "c", skillID: "s"),
                           Practice(id: "b", name: "Endings", classID: "c", skillID: "s2"),
                           Practice(id: "x", name: "Skim", classID: "other", skillID: "s")]
        XCTAssertTrue(state.logPractice("a", hundredths: 25, expectedCount: 0, now: day.addingTimeInterval(60)))
        XCTAssertTrue(state.logPractice("a", hundredths: 125, expectedCount: 1, now: day.addingTimeInterval(90_000)))
        XCTAssertTrue(state.logPractice("b", hundredths: 50, expectedCount: 0, now: day))
        XCTAssertTrue(state.logPractice("x", hundredths: 900, expectedCount: 0, now: day))
        state.practices[1].archived = true
        let progress = ClassProgress(classID: "c", practices: state.practices, calendar: calendar)
        XCTAssertEqual(progress.total(at: Rules.millis(day) - 1), 0)
        XCTAssertEqual(progress.total(at: Rules.millis(day)), 50)
        XCTAssertEqual(progress.total(at: Rules.millis(day.addingTimeInterval(61))), 75)
        XCTAssertEqual(progress.days.map(\.total), [75, 200])
        XCTAssertEqual(progress.total, 200)
        XCTAssertEqual(ClassProgress(classID: "empty", practices: state.practices).total, 0)
    }

    func testClassMeasurementsBackupValidation() throws {
        var state = try Backup.decode(Backup.encode(fixture()))
        XCTAssertTrue(state.classes[0].metrics.isEmpty)
        state.classes[0].metrics = [
            ClassMetric(name: "Rapid", unit: "Elo", readings: [
                ClassReading(at: 5000, value: 1375), ClassReading(at: 2000, value: 1400)]),
            ClassMetric(name: "Speed", unit: "WPM", readings: [ClassReading(at: 3000, value: 225.5)])]
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.classes[0].latestMetric?.latest?.value, 1375)
        XCTAssertEqual(state.classes[0].metrics[1].latest?.value, 225.5)
        XCTAssertTrue(state.practices.isEmpty)
        XCTAssertEqual(state.classes[0].skills[0].xp, 0)
        var bad = state.classes[0]
        bad.metrics[0].readings[0].value = .nan
        XCTAssertThrowsError(try bad.validateMeasurements())
        state.classes[0].metrics[1].name = "rapid"
        XCTAssertThrowsError(try Backup.validate(state))
        state.classes[0].metrics[1].name = "Speed"
        state.classes[0].metrics[0].unit = " "
        XCTAssertThrowsError(try Backup.validate(state))
    }

    func testTraitDailyAwardAndDecay() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let day = cal.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 1))!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: day))!
        let a = TraitHabit(name: "Stretch", domains: [.physical, .mental], recovery: 3)
        let b = TraitHabit(name: "Walk")
        let c = TraitHabit(name: "Monday only", weekdays: [2])
        var state = fixture()
        state.quests = []
        state.domainHealth = DomainHealth(at: Rules.millis(day))
        state.domainHealth?.domains[Domain.mental.rawValue] = DomainReading(hp: 85)
        state.traits = [PersonalTrait(name: "Active", habits: [a, b, c], asOf: Rules.millis(day))]
        XCTAssertNil(state.completeHabit(c.id, now: day, calendar: cal))
        XCTAssertEqual(state.completeHabit(a.id, now: day, calendar: cal)?.points, 0)
        XCTAssertEqual(state.reading(.mental).hp, 88)
        XCTAssertEqual(state.completeHabit(b.id, now: day, calendar: cal)?.points, 2)
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.traits[0].rank, 1)
        XCTAssertNil(state.completeHabit(b.id, now: day, calendar: cal))
        XCTAssertEqual(boxes(state), 2)
        let extra = TraitHabit(name: "New habit")
        state.traits[0].habits.append(extra)
        XCTAssertEqual(state.completeHabit(extra.id, now: day, calendar: cal)?.points, 0)
        Rules.advanceHealth(&state, now: tomorrow, calendar: cal)
        XCTAssertEqual(state.traits[0].points, 1)
        for habit in [a, b, c, extra] {
            XCTAssertNotNil(state.completeHabit(habit.id, now: tomorrow, calendar: cal))
        }
        XCTAssertEqual(state.traits[0].points, 3)
        XCTAssertEqual(state.classes[0].skills[0].xp, 0)
        Rules.advanceHealth(&state, now: cal.date(byAdding: .day, value: 7, to: tomorrow)!, calendar: cal)
        XCTAssertEqual(state.traits[0].points, 0)
        XCTAssertGreaterThanOrEqual(state.reading(.mental).hp, 88)
    }

    func testTraitBonusesOnlyOnFirstVisitToMilestone() throws {
        let day = Date()
        let habit = TraitHabit(name: "Read")
        for (points, tier) in [(40, PresentTier.epic), (90, PresentTier.legendary)] {
            var state = fixture()
            state.traits = [PersonalTrait(name: "Curious", habits: [habit], points: points, earnedFive: points == 90)]
            XCTAssertEqual(state.completeHabit(habit.id, now: day)?.bonusTier, tier)
            XCTAssertEqual(boxes(state), 2)
            state = try Backup.decode(Backup.encode(state))
            let later = Calendar.current.date(byAdding: .day, value: 2, to: day)!
            let repeated = try XCTUnwrap(state.completeHabit(habit.id, now: later))
            XCTAssertNil(repeated.bonus)
            XCTAssertEqual(state.traits[0].points, points + 2)
            XCTAssertEqual(boxes(state), 3)
            state.traits[0].habits[0].weekdays = []
            XCTAssertThrowsError(try state.validateTraits())
        }
    }

    func testDailyPracticeReturnsAtLocalMidnight() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let morning = cal.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 1))!
        let midnight = cal.date(from: DateComponents(year: 2027, month: 3, day: 15))!
        var state = fixture()
        let goal = TrainingQuest(name: "Ten sessions", start: 0, target: 10, estimate: .five)
        let p = Practice(name: "Picking", classID: "c", skillID: "s", goals: [goal])
        state.practices = [p]
        XCTAssertTrue(p.scheduled(morning, calendar: cal))
        XCTAssertEqual(p.remaining(goal), 10)
        XCTAssertEqual(p.nextOccurrence(after: morning, calendar: cal), midnight)
        XCTAssertTrue(state.logPractice(p.id, hundredths: 50, expectedCount: 0, now: morning, calendar: cal))
        state = try Backup.decode(Backup.encode(state))
        let logged = state.practices[0]
        XCTAssertEqual(logged.remaining(goal), 9)
        XCTAssertFalse(logged.scheduled(midnight.addingTimeInterval(-1), calendar: cal))
        XCTAssertTrue(logged.scheduled(midnight, calendar: cal))
        XCTAssertTrue(state.logPractice(p.id, hundredths: 25, expectedCount: 1, now: midnight, calendar: cal))
        XCTAssertEqual(state.practices[0].remaining(goal), 8)
        XCTAssertEqual(state.practices.count, 1)
        XCTAssertEqual(boxes(state), 2)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(goal), as: UTF8.self).contains("deadline"))
    }

    func testTrainingSessionMilestones() throws {
        var state = fixture()
        var practice = Practice(name: "Picking", classID: "c", skillID: "s")
        state.practices = [practice, Practice(name: "Reading", classID: "c", skillID: "s")]
        let id = practice.id
        XCTAssertFalse(state.logPractice(id, hundredths: 0, expectedCount: 0))
        XCTAssertFalse(state.logPractice(id, hundredths: 2401, expectedCount: 0))
        XCTAssertTrue(state.logPractice(id, hundredths: 50, expectedCount: 0))
        let goal = TrainingQuest(name: "Picking precision", start: 1, target: 2, estimate: .five)
        state.practices[0].goals.append(goal)
        XCTAssertTrue(state.logPractice(state.practices[1].id, hundredths: 100, expectedCount: 0))
        XCTAssertEqual(state.practices[0].counted(goal).count, 0)
        XCTAssertTrue(state.logPractice(id, hundredths: 25, expectedCount: 1))
        XCTAssertEqual(state.practices[0].counted(goal).count, 1)
        XCTAssertEqual(boxes(state), 3)
        state = try Backup.decode(Backup.encode(state))
        XCTAssertTrue(state.logPractice(id, hundredths: 75, expectedCount: 2))
        XCTAssertFalse(state.logPractice(id, hundredths: 75, expectedCount: 2))
        state = try Backup.decode(Backup.encode(state))
        practice = state.practices[0]
        XCTAssertEqual(practice.counted(goal).count, 2)
        XCTAssertNil(practice.goal)
        XCTAssertNotNil(practice.goals.first?.reward)
        XCTAssertEqual(practice.total, 150)
        XCTAssertEqual(state.practiceTotal(classID: "c", skillID: "s"), 250)
        XCTAssertEqual(boxes(state), 5)
        XCTAssertEqual(state.classes[0].skills[0].xp, 0)
        XCTAssertTrue(state.logPractice(id, hundredths: 60, expectedCount: 3))
        XCTAssertEqual(boxes(state), 6)
        XCTAssertEqual(state.practices[0].counted(goal).count, 2)
        state.practices[0].archived = true
        XCTAssertFalse(state.logPractice(id, hundredths: 50, expectedCount: 4))
        state.practices[0].goals[0].reward = nil
        XCTAssertThrowsError(try Backup.encode(state))
    }

    func testPracticeScheduleAndProgress() throws {
        let cal = Calendar.current
        let monday = cal.date(from: DateComponents(year: 2027, month: 1, day: 4))!
        let tuesday = cal.date(byAdding: .day, value: 1, to: monday)!
        var state = fixture()
        let p = Practice(name: "Practice", classID: "c", skillID: "s", frequency: .three)
        XCTAssertTrue(p.scheduled(monday))
        XCTAssertFalse(p.scheduled(tuesday))
        state.practices = [p]
        XCTAssertTrue(state.logPractice(p.id, hundredths: 50, expectedCount: 0, now: monday))
        XCTAssertFalse(state.practices[0].scheduled(monday))
        XCTAssertTrue(state.practices[0].scheduled(cal.date(byAdding: .day, value: 2, to: monday)!))
        XCTAssertEqual(PracticeProgress(total: 1999).level, 0)
        XCTAssertEqual(PracticeProgress(total: 2000).level, 1)
        XCTAssertEqual(PracticeProgress(total: 8000).level, 2)
        XCTAssertEqual(PracticeProgress(total: 2_000_000).level, 20)
        XCTAssertNil(PracticeProgress(total: 2_000_000).next)
        state.practices[0].skillID = "unknown"
        XCTAssertThrowsError(try Backup.encode(state))
    }

    private struct Dice: RandomNumberGenerator {
        var seed: UInt64
        mutating func next() -> UInt64 {
            seed &+= 0x9E37_79B9_7F4A_7C15
            var value = seed
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    func testRewardRangeRolls() {
        let range = RewardRange(min: 200, max: 5000)
        XCTAssertEqual(PresentTier.allCases.map(range.average), [200, 1400, 2600, 3800, 5000])
        var dice = Dice(seed: 7)
        var averages: [Double] = []
        for tier in PresentTier.allCases {
            let rolls = (0..<20_000).map { _ in range.roll(tier, spread: 500, using: &dice) }
            XCTAssertTrue(rolls.allSatisfy { (200...5000).contains($0) })
            XCTAssertEqual(range.chance(tier, spread: 500, from: Int(range.average(tier)) - 500, to: Int(range.average(tier)) + 500), 0.97, accuracy: 0.001)
            // Rerolling must not stack results at either end.
            XCTAssertLessThan(rolls.filter { $0 == 200 || $0 == 5000 }.count, 100)
            averages.append(Double(rolls.reduce(0, +)) / 20_000)
            let share = Double(rolls.filter { (1000...2000).contains($0) }.count) / 20_000
            XCTAssertEqual(share, range.chance(tier, spread: 500, from: 1000, to: 2000), accuracy: 0.015)
            XCTAssertEqual(range.chance(tier, spread: 500, from: 0, to: 9999), 1, accuracy: 0.000001)
        }
        XCTAssertEqual(averages, averages.sorted())
        XCTAssertEqual(averages[2], 2600, accuracy: 10)
        let time = RewardRange.defaultTime
        for (spread, tier) in [5, 20].flatMap({ spread in PresentTier.allCases.map { (spread, $0) } }) {
            let rolls = (0..<20_000).map { _ in time.roll(tier, spread: spread, using: &dice) }
            XCTAssertTrue(rolls.allSatisfy { (time.min...time.max).contains($0) })
            let near = rolls.filter { abs(Double($0) - time.average(tier)) <= Double(spread) }.count
            // Whole minutes round some rolls inward, so a narrow spread can hold slightly more than 97%.
            XCTAssertEqual(Double(near) / 20_000, 0.977, accuracy: 0.012)
        }
        let fixed = RewardRange(min: 30, max: 30)
        XCTAssertEqual(fixed.roll(.epic, spread: 5, using: &dice), 30)
        XCTAssertEqual(fixed.chance(.epic, spread: 5, from: 20, to: 40), 1)
        XCTAssertEqual(fixed.chance(.epic, spread: 5, from: 31, to: 40), 0)
        XCTAssertTrue((1...2).contains(RewardRange(min: 1, max: 2).roll(.rare, spread: RewardChest.amountLimit, using: &dice)))
    }

    func testMoneyRollChoosesBucketsOrWishlist() throws {
        let now = Date()
        var chest = RewardChest()
        chest.monthlyCents = 100_000_000
        chest.moneyRange = RewardRange(min: 1000, max: 1000)
        chest.timeRange = RewardRange(min: 45, max: 45)
        let wanted = WishlistItem(name: "Candle", cents: 1000), cheap = WishlistItem(name: "Pen", cents: 499)
        let half = WishlistItem(name: "Tea", cents: 500), dear = WishlistItem(name: "Lamp", cents: 1001)
        chest.wishlist = [wanted, cheap, half, dear, WishlistItem(name: "Unpriced", cents: 0)]
        let budget = chest.budget(fp: 100, now: now)
        XCTAssertEqual(chest.matches(1000, budget: budget), [wanted, half])
        XCTAssertEqual(chest.chance(of: wanted, in: .common), 1)
        XCTAssertEqual(chest.chance(of: dear, in: .common), 0)

        var dice = Dice(seed: 3)
        var counts = [RewardKind: Int]()
        for _ in 0..<3000 {
            var copy = chest
            let reward = try XCTUnwrap(copy.award(.common, fp: 100, now: now, calendar: .current, using: &dice))
            let type = try XCTUnwrap(copy.category(XCTUnwrap(reward.categoryID)))
            counts[type.kind, default: 0] += 1
            switch type.kind {
            case .money: XCTAssertEqual(reward.amount, 1000)
            case .time:
                XCTAssertEqual(reward.amount, 45)
                XCTAssertEqual(reward.description, "Gaming time · 45 min")
                XCTAssertEqual(copy.budget(fp: 100, now: now).earned, 0)
            case .item:
                XCTAssertTrue(["Candle", "Tea"].contains(reward.name))
                XCTAssertEqual(reward.description, reward.name)
                XCTAssertEqual(copy.wishlist.count, 4)
                XCTAssertEqual(copy.balances[type.id], 1)
                XCTAssertEqual(copy.budget(fp: 100, now: now).earned, reward.name == "Tea" ? 500 : 1000)
                let restored = try Backup.decode(Backup.encode(AppState(rewardChest: copy))).chest
                XCTAssertEqual(restored.wishlist, copy.wishlist)
                XCTAssertEqual(restored.budget(fp: 100, now: now).earned, copy.budget(fp: 100, now: now).earned)
            case .treat: XCTFail("There are no treats")
            }
        }
        for kind in [RewardKind.time, .money, .item] { XCTAssertEqual(Double(counts[kind] ?? 0) / 3000, 1.0 / 3, accuracy: 0.04) }

        // Low FP or a spent budget leaves only time.
        for (fp, target) in [(73, 100_000_000), (100, 0)] {
            chest.monthlyCents = target
            for _ in 0..<100 {
                var copy = chest
                XCTAssertEqual(copy.award(.legendary, fp: fp, now: now, calendar: .current, using: &dice)?.time, true)
            }
        }
        // Every row can be removed. A loot box still gives time, into the removed bucket.
        chest.wishlist = []
        for type in chest.categories { chest.retire(type.id) }
        XCTAssertNoThrow(try chest.validate())
        XCTAssertEqual(chest.award(.rare, fp: 100, now: now, calendar: .current, using: &dice)?.categoryID, "time")
        XCTAssertTrue(chest.buckets(.time).isEmpty)
        XCTAssertEqual(chest.balances, ["time": 45])
        XCTAssertEqual(duration(60), "1 h")
        XCTAssertEqual(duration(85), "1 h 25 min")
    }

    func testTreats() throws {
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 4, hour: 12)))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: now))
        var chest = RewardChest()
        chest.categories.append(RewardCategory(id: "candy", name: "Piece of candy", money: false, symbol: "birthday.cake.fill", treat: true, daily: 2))
        var dice = Dice(seed: 11)
        func treats(_ chest: RewardChest, _ tier: PresentTier, _ day: Date) -> Int {
            (0..<2000).filter { _ in
                var copy = chest
                return copy.award(tier, fp: 0, now: day, calendar: calendar, using: &dice)?.categoryID == "candy"
            }.count
        }
        // With money paused, time and treats have equal odds. Better boxes never give treats.
        XCTAssertEqual(Double(treats(chest, .common, now)) / 2000, 0.5, accuracy: 0.05)
        XCTAssertEqual(Double(treats(chest, .uncommon, now)) / 2000, 0.5, accuracy: 0.05)
        for tier in [PresentTier.rare, .epic, .legendary] { XCTAssertEqual(treats(chest, tier, now), 0) }

        // Two in one day reach the limit, even after one is used.
        for _ in 0..<200 { _ = chest.award(.common, fp: 0, now: now, calendar: calendar, using: &dice) }
        XCTAssertEqual(chest.balances["candy"], 2)
        XCTAssertTrue(chest.use("candy", amount: 1, now: now))
        XCTAssertEqual(treats(chest, .common, now), 0)
        XCTAssertGreaterThan(treats(chest, .common, tomorrow), 0)
        XCTAssertEqual(chest.budget(fp: 100, now: now).earned, 0)

        let restored = try Backup.decode(Backup.encode(AppState(rewardChest: chest))).chest
        XCTAssertEqual(restored.categories, chest.categories)
        XCTAssertEqual(restored.balances, chest.balances)
        chest.retire("candy")
        XCTAssertEqual(treats(chest, .common, tomorrow), 0)
        XCTAssertEqual(chest.balances["candy"], 1)
        for edit in [{ $0.daily = 0 }, { $0.time = true }, { $0.treat = nil }] as [(inout RewardCategory) -> Void] {
            var copy = chest
            edit(&copy.categories[2])
            XCTAssertThrowsError(try copy.validate())
        }
    }

    func testReleaseNotesMatchVersion() throws {
        // Raise MARKETING_VERSION and add a note together.
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        XCTAssertEqual(ReleaseNote.all.first?.version, version)
        XCTAssertEqual(ReleaseNote.recent.count, 3)
        XCTAssertEqual(Set(ReleaseNote.all.map(\.version)).count, ReleaseNote.all.count)
        XCTAssertNotNil(BuildStamp.current)
    }

    func testLootBoxBonuses() throws {
        let now = Date()
        var dice = Dice(seed: 5)
        for box in PresentTier.allCases {
            var total = 0, lower = [PresentTier: Int]()
            for _ in 0..<4000 {
                var chest = RewardChest()
                let reward = try XCTUnwrap(chest.open(box, fp: 0, now: now, calendar: .current, using: &dice))
                let extras = reward.extras ?? []
                XCTAssertEqual(reward.all.count, 1 + extras.count)
                XCTAssertEqual(chest.entries.count, reward.all.count)
                XCTAssertEqual(chest.entries.filter { $0.bonus == true }.count, extras.count)
                XCTAssertTrue(reward.validExtras)
                total += extras.count
                for extra in extras { lower[extra.tier, default: 0] += 1 }
            }
            XCTAssertEqual(Double(total) / 4000, box.bonusChance * 2, accuracy: 0.05)
            XCTAssertEqual(box.bonusWeights.reduce(0, +), 100)
            for (tier, weight) in zip(PresentTier.allCases, box.bonusWeights) {
                XCTAssertEqual(Double(lower[tier] ?? 0) / Double(total), Double(weight) / 100, accuracy: 0.06)
            }
        }

        // What a bonus is depends on its tier. Unavailable treats and paused money become time.
        var stocked = RewardChest()
        stocked.monthlyCents = 100_000_000
        stocked.categories.append(RewardCategory(id: "candy", name: "Candy", money: false, symbol: "birthday.cake.fill", treat: true))
        func kinds(_ chest: RewardChest, _ tier: PresentTier, fp: Int = 100) -> [Double] {
            var counts = [RewardKind: Int]()
            for _ in 0..<4000 {
                var copy = chest
                let reward = copy.award(tier, fp: fp, now: now, calendar: .current, bonus: true, using: &dice)
                counts[copy.category(reward?.categoryID ?? "")!.kind, default: 0] += 1
            }
            return [RewardKind.treat, .time, .money].map { Double(counts[$0] ?? 0) / 4000 }
        }
        func check(_ found: [Double], _ expected: [Double], line: UInt = #line) {
            for (a, b) in zip(found, expected) { XCTAssertEqual(a, b, accuracy: 0.035, line: line) }
        }
        check(kinds(stocked, .common), [0.6, 0.25, 0.15])
        check(kinds(stocked, .uncommon), [0.35, 0.35, 0.3])
        check(kinds(stocked, .rare), [0, 0.5, 0.5])
        check(kinds(stocked, .common, fp: 0), [0.6, 0.4, 0])
        stocked.retire("candy")
        check(kinds(stocked, .common), [0, 0.85, 0.15])

        // Rewards from one box share the budget, the wishlist and the daily limits.
        var chest = RewardChest()
        chest.monthlyCents = 1000
        chest.moneyRange = RewardRange(min: 1000, max: 1000)
        chest.wishlist = [WishlistItem(id: "lamp", name: "Lamp", cents: 1000)]
        chest.categories.append(RewardCategory(id: "candy", name: "Candy", money: false, symbol: "birthday.cake.fill", treat: true, daily: 1))
        let january = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 9)))
        var most = 0
        for _ in 0..<3000 {
            var copy = chest
            let reward = try XCTUnwrap(copy.open(.legendary, fp: 100, now: january, calendar: .current, using: &dice))
            XCTAssertLessThanOrEqual(copy.budget(fp: 100, now: january).earned, 1000)
            for _ in 0..<3 { _ = copy.open(.common, fp: 100, now: january, calendar: .current, using: &dice) }
            XCTAssertLessThanOrEqual(copy.balances["candy", default: 0], 1)
            XCTAssertNoThrow(try copy.validate())
            most = max(most, reward.all.count)
        }
        XCTAssertEqual(most, 3)

        // Bonuses are saved with the quest, and a nested bonus is refused.
        var state = AppState()
        var quest = Quest.characterQuest("Review", deadline: Rules.deadline(now), options: CharacterOptions())
        quest.completedAt = Rules.millis(now)
        let extra = QuestReward(tier: .common, name: "Candy", amount: 1)
        quest.character?.reward = QuestReward(tier: .rare, name: "Lamp", amount: 1, extras: [extra])
        state.quests = [quest]
        XCTAssertEqual(try Backup.decode(Backup.encode(state)).quests[0].reward?.all.map(\.name), ["Lamp", "Candy"])
        var nested = extra
        nested.extras = [extra]
        state.quests[0].character?.reward?.extras = [nested]
        XCTAssertThrowsError(try Backup.encode(state))
    }

    func testRewardBudgetAndRollover() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        func date(_ year: Int, _ month: Int) -> Date {
            cal.date(from: DateComponents(year: year, month: month, day: 1))!
        }
        let jan = date(2027, 1), march = date(2027, 3), next = date(2028, 1)
        var chest = RewardChest()
        let hobby = RewardCategory(name: "Hobbies", money: true, symbol: "guitars.fill")
        chest.categories.append(hobby)
        chest.monthlyCents = 1000
        XCTAssertEqual(chest.budget(fp: 73, now: jan, calendar: cal).available, 0)
        XCTAssertEqual(chest.budget(fp: 74, now: jan, calendar: cal).available, 1000)
        chest.entries = [
            RewardEntry(categoryID: hobby.id, amount: 750, at: Rules.millis(jan), tier: .rare),
            RewardEntry(categoryID: "money", amount: 1, at: Rules.millis(jan), tier: .common),
            RewardEntry(categoryID: "time", amount: 90, at: Rules.millis(jan), tier: .common)
        ]
        XCTAssertFalse(chest.use(hobby.id, amount: 751, now: jan))
        XCTAssertFalse(chest.use(hobby.id, amount: 0, now: jan))
        XCTAssertTrue(chest.use(hobby.id, amount: 324, now: jan))
        XCTAssertTrue(chest.use("time", amount: 30, now: jan))
        XCTAssertEqual(chest.budget(fp: 74, now: jan, calendar: cal).remaining, 249)
        XCTAssertEqual(chest.budget(fp: 74, now: march, calendar: cal).remaining, 2249)
        XCTAssertEqual(chest.budget(fp: 74, now: next.addingTimeInterval(-1), calendar: cal).remaining, 11249)
        XCTAssertEqual(chest.budget(fp: 74, now: next, calendar: cal).remaining, 1000)
        let restored = try Backup.decode(Backup.encode(AppState(rewardChest: chest))).chest
        XCTAssertEqual(restored.balances, [hobby.id: 426, "money": 1, "time": 60])
        XCTAssertEqual(restored.categories, chest.categories)

        func rejects(_ edit: (inout RewardChest) -> Void) {
            var copy = chest
            edit(&copy)
            XCTAssertThrowsError(try Backup.encode(AppState(rewardChest: copy)))
        }
        rejects { $0.entries.append(RewardEntry(categoryID: hobby.id, amount: -427, at: Rules.millis(next), tier: nil)) }
        rejects { $0.categories.removeAll { $0.id == "time" } }
        rejects { $0.moneyRange = RewardRange(min: 10, max: 9) }
        rejects { $0.timeRange = RewardRange(min: 0, max: 9) }
        rejects { $0.moneySpread = 0 }
        rejects { $0.timeSpread = RewardChest.timeLimit + 1 }
        rejects { $0.wishlist = [WishlistItem(name: " ", cents: 5)] }
        rejects { $0.wishlist = [WishlistItem(id: "time", name: "Clash", cents: 5)] }
    }

    func testRewardTableMigration() throws {
        // The oldest saves list reward names and store prizes on quests.
        var state = AppState()
        state.rewardTable = Dictionary(uniqueKeysWithValues: PresentTier.allCases.map { ($0.rawValue, ["Break", "Dinner out"]) })
        var quest = Quest.characterQuest("Review", deadline: Rules.deadline(Date()), options: CharacterOptions())
        quest.completedAt = Rules.millis()
        quest.character?.reward = QuestReward(tier: .common, name: "Break")
        state.quests = [quest]
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.chest.wishlist.map(\.name), ["Break"])
        XCTAssertEqual(state.chest.wishlist.map(\.cents), [0])
        XCTAssertEqual(state.chest.balances, ["legacy-0": 1])

        // Later saves hold fixed drops for allowances and counted items.
        let old = """
        {"monthlyCents": 1000,
         "categories": [{"id": "fun", "name": "Fun", "money": true, "symbol": "star.fill"},
                        {"id": "a", "name": "Picnic", "money": false, "symbol": "star.fill"},
                        {"id": "b", "name": "Coffee break", "money": false, "symbol": "star.fill"}],
         "drops": [{"id": "1", "tier": "Common", "categoryID": "a", "amount": 1},
                   {"id": "2", "tier": "Rare", "categoryID": "a", "amount": 3},
                   {"id": "3", "tier": "Common", "categoryID": "b", "amount": 1},
                   {"id": "4", "tier": "Epic", "categoryID": "fun", "amount": 500}],
         "entries": [{"id": "e", "categoryID": "a", "amount": 4, "at": 1000, "tier": "Common"}]}
        """
        var chest = try JSONDecoder().decode(RewardChest.self, from: Data(old.utf8))
        XCTAssertNoThrow(try chest.validate())
        XCTAssertEqual(chest.wishlist.map(\.name), ["Picnic"])
        XCTAssertEqual([chest.moneySpread, chest.timeSpread], [500, 5])
        chest.moneySpread = 800
        XCTAssertEqual(chest.buckets(.money).map(\.id), ["fun"])
        XCTAssertEqual(chest.buckets(.time).map(\.id), ["time"])
        XCTAssertTrue(chest.use("a", amount: 1))
        let saved = try JSONEncoder().encode(chest)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("drops"))
        let again = try JSONDecoder().decode(RewardChest.self, from: saved)
        XCTAssertEqual(again.moneySpread, 800)
        XCTAssertEqual(again.wishlist, chest.wishlist)
        XCTAssertEqual(again.categories, chest.categories)
        XCTAssertEqual(again.balances["a"], 3)

        // Saved gaming treats become minutes, once.
        let gaming = old.replacingOccurrences(of: "Coffee break", with: "15 minutes of gaming")
            .replacingOccurrences(of: "\"categoryID\": \"a\", \"amount\": 4", with: "\"categoryID\": \"b\", \"amount\": 4")
        chest = try JSONDecoder().decode(RewardChest.self, from: Data(gaming.utf8))
        XCTAssertNoThrow(try chest.validate())
        XCTAssertEqual(chest.buckets(.time).map(\.name), ["Gaming time"])
        XCTAssertEqual(chest.balances, ["b": 60])
        chest = try JSONDecoder().decode(RewardChest.self, from: JSONEncoder().encode(chest))
        XCTAssertEqual(chest.balances, ["b": 60])
        quest.character?.reward = QuestReward(tier: .common, name: "15 minutes of gaming")
        chest = AppState(quests: [quest]).chest
        XCTAssertEqual(chest.balances, ["legacy-0": 15])
        XCTAssertEqual(chest.buckets(.time).map(\.id), ["legacy-0"])
    }

    func testCharacterQuests() throws {
        for tier in PresentTier.allCases {
            XCTAssertEqual(tier.weights.reduce(0,+), 10000)
            let rolls = Dictionary(grouping: 0..<10000, by: tier.rarity)
            XCTAssertEqual(PresentTier.allCases.map { rolls[$0]?.count ?? 0 }, tier.weights)
        }
        let cal = Calendar.current
        let due = cal.startOfDay(for: Date())
        let release = cal.date(byAdding: .day, value: -14, to: due)!
        let options = CharacterOptions(repeats: true)
        var state = AppState()
        state.characterSchedules = [CharacterSchedule(title: "Budget", options: options, firstDue: Rules.deadline(due))]
        state.rewardTable = Dictionary(uniqueKeysWithValues: PresentTier.allCases.map { ($0.rawValue, ["Break"]) })
        Rules.advanceHealth(&state, now: release.addingTimeInterval(-1))
        XCTAssertEqual(state.outstanding, 0)
        Rules.advanceHealth(&state, now: release)
        XCTAssertEqual(state.outstanding, 1)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: due)!
        Rules.advanceHealth(&state, now: tomorrow)
        let q = try XCTUnwrap(state.quests.first)
        XCTAssertNil(q.character?.charged)
        XCTAssertEqual(state.reading(.physical).hp, 100)
        XCTAssertEqual(q.xp, 0)
        Rules.complete(q.id, in: &state, now: tomorrow)
        state = try Backup.decode(Backup.encode(state))
        Rules.complete(q.id, in: &state, now: tomorrow.addingTimeInterval(30))
        XCTAssertEqual(state.quests.count, 1)
        XCTAssertEqual(state.quests.first?.completedAt, Rules.millis(tomorrow))
        XCTAssertEqual(state.quests.first?.character?.reward?.name, "Gaming time")
    }

    // Bonus rewards are random, so count opened loot boxes instead of rewards.
    func boxes(_ state: AppState) -> Int { state.chest.entries.filter { $0.bonus != true }.count }

    func fixture() -> AppState {
        var s = AppState()
        let c = CharacterClass(id: "c", name: "Engineer", category: .professional, domain: .financial, skills: [Skill(id: "s", name: "General")])
        s.classes = [c]
        s.quests = [Quest(id: "q", title: "Read", classId: "c", skillId: "s", deadline: 1_700_000_000_000, xp: 100, rate: 4, noDamage: false, damageTargets: [.financial])]
        return s
    }
    func testAssetPhotoBackup() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let original = UIGraphicsImageRenderer(size: CGSize(width: 1440, height: 960), format: format)
            .pngData { renderer in
                UIColor.systemTeal.setFill()
                renderer.fill(CGRect(x: 0, y: 0, width: 1440, height: 960))
            }
        let jpeg = try XCTUnwrap(AssetPhoto.thumbnail(original))
        let asset = Asset(name: "Bike", category: .item, costCents: 40_000, photo: jpeg)
        let saved = try Backup.decode(Backup.encode(AppState(assets: [asset])))
        let photo = try XCTUnwrap(saved.inventory.first?.photo)
        XCTAssertEqual(UIImage(data: photo)?.size, CGSize(width: 720, height: 480))
        XCTAssertNil(AssetPhoto.thumbnail(Data()))
    }

    func testRecurringMaintenanceWindowAndBackup() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        func day(_ m: Int, _ d: Int) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: m, day: d))!
        }
        let house = Asset(name: "House", category: .house, costCents: 10_000_000)
        let schedule = MaintenanceSchedule(assetID: house.id, title: "Filter", stat: .function, mode: .prevent,
                                            cents: 20_000, graceDays: 7, firstDue: Rules.deadline(day(1,31), calendar: calendar),
                                            interval: 1, unit: .month)
        var state = AppState(assets: [house], maintenanceSchedules: [schedule])
        Rules.advanceHealth(&state, now: day(1,17).addingTimeInterval(-1), calendar: calendar)
        XCTAssertEqual(state.outstanding, 0)
        Rules.advanceHealth(&state, now: day(1,17), calendar: calendar)
        XCTAssertEqual(state.outstanding, 1)
        XCTAssertEqual(state.quests[0].deadline, schedule.firstDue)
        XCTAssertEqual(state.quests[0].maintenance?.damageAt, Rules.deadline(day(2,7), calendar: calendar))
        Rules.complete(state.quests[0].id, in: &state, now: day(1,20), calendar: calendar)
        state = try Backup.decode(Backup.encode(state))
        Rules.advanceHealth(&state, now: day(2,13), calendar: calendar)
        XCTAssertEqual(state.outstanding, 0)
        Rules.advanceHealth(&state, now: day(2,14), calendar: calendar)
        XCTAssertEqual(state.quests.last?.deadline, Rules.deadline(day(2,28), calendar: calendar))
        state.quests.removeLast()
        Rules.advanceHealth(&state, now: day(2,15), calendar: calendar)
        XCTAssertEqual(state.outstanding, 0)
        Rules.advanceHealth(&state, now: day(3,17), calendar: calendar)
        XCTAssertEqual(state.quests.last?.deadline, Rules.deadline(day(3,31), calendar: calendar))
        XCTAssertEqual(state.schedules.first?.generated, 3)
        Rules.advanceHealth(&state, now: day(6,16), calendar: calendar)
        XCTAssertEqual(state.outstanding, 4)
        XCTAssertEqual(state.quests.filter { $0.maintenance?.applied == true }.count, 3)
        XCTAssertEqual(state.quests.last?.deadline, Rules.deadline(day(6,30), calendar: calendar))
        XCTAssertEqual(state.inventory[0].valueCents, 9_940_000)
    }

    func testMaintenanceOverlapAndDeletion() throws {
        let car = Asset(name: "Car", category: .vehicle, costCents: 2_000_000)
        let wheel = Asset(name: "Wheel", category: .item, costCents: 55_000, parentID: car.id)
        let today = Date()
        let weekly = MaintenanceSchedule(assetID: car.id, title: "Wash", stat: .appearance, mode: .improve,
                                         cents: 2000, graceDays: 7, firstDue: Rules.deadline(today), interval: 1, unit: .week)
        var state = AppState(assets: [car, wheel], maintenanceSchedules: [weekly])
        Rules.advanceHealth(&state, now: today)
        Rules.advanceHealth(&state, now: today)
        XCTAssertEqual(state.outstanding, 3)
        XCTAssertTrue(state.quests.allSatisfy { $0.maintenance?.scheduleID == weekly.id && $0.maintenance?.damageAt == nil })
        state.maintenanceSchedules?[0].interval = 0
        XCTAssertThrowsError(try Backup.encode(state))
        state.removeAsset(car.id)
        XCTAssertTrue(state.schedules.isEmpty)
        XCTAssertTrue(state.quests.isEmpty)
        XCTAssertEqual(state.inventory.first?.id, wheel.id)
        XCTAssertNil(state.inventory.first?.parentID)
        XCTAssertNoThrow(try Backup.encode(state))
    }

    func testAssetValuation() {
        for (category, span) in [(AssetCategory.house, 0.2), (.vehicle, 0.5), (.item, 1.0)] {
            var asset = Asset(name: "Test", category: category, costCents: 100_000)
            XCTAssertEqual(asset.valueCents, 100_000)
            asset.apply(-Int(80_000 * span), to: .function)
            XCTAssertEqual(asset.function, 1, accuracy: 0.0001)
            asset.apply(-Int(20_000 * span), to: .appearance)
            XCTAssertEqual(asset.appearance, 1, accuracy: 0.0001)
            XCTAssertEqual(asset.valueCents, Int(100_000 * (1 - span)))
            asset.apply(Int(160_000 * span), to: .function)
            asset.apply(Int(40_000 * span), to: .appearance)
            XCTAssertEqual(asset.valueCents, Int(100_000 * (1 + span)))
            XCTAssertEqual(asset.function, 20, accuracy: 0.0001)
            XCTAssertEqual(asset.appearance, 20, accuracy: 0.0001)
        }
        let car = Asset(name: "Car", category: .vehicle, costCents: 2_000_000, function: 15)
        XCTAssertEqual(car.adjusted(.function, by: -600_000), 7.75, accuracy: 0.0001)
        XCTAssertEqual(car.adjusted(.appearance, by: -50_000), 7.75, accuracy: 0.0001)
    }

    func testMaintenanceDeadlinesAndBackup() throws {
        let car = Asset(name: "Car", category: .vehicle, costCents: 2_000_000)
        let wheel = Asset(name: "Wheel", category: .item, costCents: 20_000, parentID: car.id, photo: Data([1,2,3]))
        let due = 1_800_000_000_000.0
        let end = due + 7 * 86_400_000
        var task = Quest(title: "Oil change", classId: "", skillId: "", deadline: due, xp: 0, rate: 0, noDamage: true)
        task.maintenance = Maintenance(assetID: car.id, stat: .function, mode: .prevent, cents: 300_000, damageAt: end)
        var state = AppState(assets: [car, wheel], quests: [task])
        XCTAssertEqual(state.riskPoints(.function, for: car, now: Rules.date(due)), 0)
        XCTAssertEqual(state.riskPoints(.function, for: car, now: Rules.date((due + end)/2)), 1.6875, accuracy: 0.0001)
        var early = state
        Rules.complete(task.id, in: &early, now: Rules.date(end-1))
        Rules.advanceHealth(&early, now: Rules.date(end+1))
        XCTAssertEqual(early.inventory[0].function, 10)
        XCTAssertEqual(early.riskPoints(.function, for: car, now: Rules.date(end)), 0)
        Rules.advanceHealth(&state, now: Rules.date(end))
        let data = try Backup.encode(state)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual((raw["quests"] as? [Any])?.count, 0)
        state = try Backup.decode(data)
        XCTAssertEqual(state.inventory[1].photo, wheel.photo)
        XCTAssertFalse(state.canParent(wheel.id, child: car.id))
        XCTAssertEqual(state.quests[0].maintenance?.applied, true)
        Rules.advanceHealth(&state, now: Rules.date(end + 1))
        Rules.complete(task.id, in: &state, now: Rules.date(end + 2))
        XCTAssertEqual(state.inventory[0].function, 6.625, accuracy: 0.0001)
        XCTAssertEqual(state.inventory[0].appearance, 10)
        XCTAssertEqual(state.outstanding, 0)
        var repair = task
        repair.id = "repair"
        repair.maintenance = Maintenance(assetID: car.id, stat: .function, mode: .improve, cents: 300_000)
        state.quests.append(repair)
        Rules.complete("repair", in: &state, now: Rules.date(end+3))
        Rules.complete("repair", in: &state, now: Rules.date(end+4))
        XCTAssertEqual(state.inventory[0].function, 10, accuracy: 0.0001)
        state.assets?[0].parentID = wheel.id
        XCTAssertThrowsError(try Backup.encode(state))
        state.assets = []
        XCTAssertThrowsError(try Backup.encode(state))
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
        let award = SkillAward(total: 2050, gained: 100)
        XCTAssertEqual(award.frame(at: 0).xp, 1950)
        XCTAssertEqual(SkillAward.arrival + award.duration, 1, accuracy: 0.001)
        let single = SkillAward(total: 95, gained: 5)
        XCTAssertEqual(SkillAward.arrival + single.duration, 1, accuracy: 0.001)
        XCTAssertTrue(award.frame(at: award.stageTime * 0.3).charging)
        let impact = award.frame(at: award.stageTime * 0.7)
        XCTAssertEqual(impact.fraction, 1)
        XCTAssertTrue(impact.levelUp)
        XCTAssertLessThan(impact.burst, 1)
        XCTAssertEqual(award.frame(at: award.stageTime).xp, 2000)
        let final = award.frame(at: award.duration)
        XCTAssertEqual(final.level, 1)
        XCTAssertEqual(final.xp, 2050)
        XCTAssertEqual(final.target, 8000)
        XCTAssertEqual(final.fraction, PracticeProgress(total: 2050).fraction)
        let maxed = SkillAward(total: 2_000_050, gained: 100)
        XCTAssertEqual(maxed.frame(at: maxed.duration).fraction, 1)
        XCTAssertEqual(final.burst, 1)
    }

    func testProgressionAndCompletion() throws {
        XCTAssertEqual(Rules.skillProgress(99).level, 1)
        XCTAssertEqual(Rules.skillProgress(100).level, 2)
        XCTAssertEqual(Rules.skillProgress(250).level, 3)
        var s = fixture()
        s.quests[0].kind = .habit
        s = try Backup.decode(Backup.encode(s))
        XCTAssertEqual(s.outstanding, 1)
        XCTAssertTrue(s.quests.isEmpty)
        XCTAssertEqual(s.traits.first?.habits.first?.name, "Read")
        XCTAssertNotNil(s.completeHabit("q"))
        XCTAssertNil(s.completeHabit("q"))
        XCTAssertEqual(boxes(s), 1)
        XCTAssertEqual(s.classes[0].skills[0].xp, 0)
        XCTAssertEqual(s.classes[0].xp, 0)
        var c = s.classes[0]
        Rules.classProgress(&c, award: 1200)
        XCTAssertEqual(c.level, 3)
        XCTAssertEqual(c.xp, 0)
        XCTAssertEqual(c.max, 900)
    }
    func testHealthAtBoundaries() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func day(_ d: Int, _ h: Int) -> Date { cal.date(from: DateComponents(year: 2025, month: 1, day: d, hour: h))! }
        var s = fixture()
        s.quests[0].damageTargets = [.physical]
        s.domainHealth = DomainHealth(at: Rules.millis(day(1, 12)))
        s.domainHealth?.domains["Physical"]?.hp = 90
        s.quests[0].deadline = Rules.deadline(day(1, 12), calendar: cal)
        Rules.advanceHealth(&s, now: day(2, 1), calendar: cal)
        XCTAssertEqual(s.domainHealth?.at, Rules.millis(day(2, 0)))
        XCTAssertEqual(s.domainHealth?.domains["Physical"]?.hp, 90)
        Rules.advanceHealth(&s, now: day(2, 8), calendar: cal)
        XCTAssertEqual(s.domainHealth?.domains["Physical"]?.hp, 95)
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
        _ = try ShortcutTask(title: " Run ", kind: .quest, due: nil, size: .medium).save(in: store)
        let first = try XCTUnwrap(store.state.quests.first)
        XCTAssertEqual(first.title, "Run")
        XCTAssertEqual(first.character?.options.estimate, .hour)
        XCTAssertTrue(first.classId.isEmpty)
        XCTAssertTrue(Calendar.current.isDateInToday(try XCTUnwrap(first.due)))
        _ = try ShortcutTask(title: "Read", kind: .habit, due: nil, size: .tiny).save(in: store)
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: Date()))
        _ = try ShortcutTask(title: "Stretch", kind: .habit, due: tomorrow, size: nil, traitName: "Flexible").save(in: store)
        XCTAssertEqual(badges.last, 2)
        let reopened = RPGStore(directory: dir, badgeUpdate: { _ in })
        XCTAssertEqual(reopened.state.quests.count, 1)
        XCTAssertEqual(reopened.state.traits.map(\.name), ["Daily habits", "Flexible"])
        XCTAssertEqual(reopened.state.pendingHabits, ["Read"])
        XCTAssertEqual(OutstandingQuestsIntent.summary(reopened.state), "You have 2 open tasks. Run, Read.")
    }

    @MainActor func testShortcutInvalidInputDoesNotSave() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RPGStore(directory: dir, badgeUpdate: { _ in })
        for title in [" ", String(repeating: "A", count: 91)] {
            XCTAssertThrowsError(try ShortcutTask(title: title, kind: .quest, due: nil, size: nil).save(in: store))
        }
        XCTAssertTrue(store.state.quests.isEmpty)
    }

    func testClassTaskMigrationKeepsDueDateAndExistingTraitSeparate() throws {
        var state = fixture()
        let now = Date()
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: now))
        state.traits = [PersonalTrait(name: "Daily habits", habits: [TraitHabit(name: "Walk")])]
        state.quests[0].damageTargets = nil
        state.quests.append(Quest(id: "later", title: "Stretch", classId: "c", skillId: "s",
                                  deadline: Rules.deadline(tomorrow), xp: 0, rate: 0, noDamage: true, kind: .habit))
        let migrated = try Backup.decode(Backup.encode(state))
        let reopened = try Backup.decode(Backup.encode(migrated))
        XCTAssertEqual(reopened.quests.count, 1)
        XCTAssertNil(reopened.quests.first?.character?.options.damage)
        XCTAssertEqual(reopened.quests.first?.noDamage, true)
        XCTAssertEqual(reopened.traits.map(\.name), ["Daily habits", "Daily habits 2"])
        let habit = try XCTUnwrap(reopened.traits.last?.habits.first)
        XCTAssertEqual(habit.id, "later")
        XCTAssertFalse(habit.due(on: now))
        XCTAssertTrue(habit.due(on: tomorrow))
    }

    func testClassQuestMigrationPreservesHistory() throws {
        var state = fixture()
        state.quests[0].damageTargets = [.physical, .financial]
        var past = state.quests[0]
        past.id = "past"
        past.completedAt = 100
        state.quests.append(past)
        state = try Backup.decode(Backup.encode(state))
        state = try Backup.decode(Backup.encode(state))
        let active = try XCTUnwrap(state.quests.first(where: \.active))
        XCTAssertEqual(active.id, "q")
        XCTAssertEqual(active.damageTargets, [])
        XCTAssertEqual(active.rate, 0)
        XCTAssertEqual(active.deadline, past.deadline)
        XCTAssertNil(active.character?.options.damage)
        XCTAssertTrue(active.classId.isEmpty && active.skillId.isEmpty)
        XCTAssertTrue(state.chest.entries.isEmpty)
        XCTAssertEqual(state.quests.first(where: { $0.id == "past" })?.completedAt, 100)
        Rules.complete(active.id, in: &state)
        Rules.complete(active.id, in: &state)
        XCTAssertEqual(boxes(state), 1)
        XCTAssertNoThrow(try Backup.encode(state))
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
        state.quests[0].damageTargets = [.physical]
        state.domainHealth = DomainHealth(at: Rules.millis())
        state.domainHealth?.domains["Physical"]?.hp = 97
        let quest = Quest.healing(.physical, title: "Plan budget", size: .large, due: Date())
        state.quests.append(quest)
        Rules.complete(quest.id, in: &state)
        XCTAssertEqual(state.reading(.physical).hp, 100)
        XCTAssertEqual(state.classes[0].xp, 0)
        state.quests[1].xp = 50
        XCTAssertThrowsError(try Backup.encode(state))
    }

    func testLateQuestsLeaveHealthAlone() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func noon(_ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 2, day: day, hour: 12))! }
        var state = fixture()
        state.quests[0].damageTargets = [.physical]
        state.domainHealth = DomainHealth(at: Rules.millis(noon(1)))
        state.domainHealth?.domains["Physical"]?.healing = 0
        Rules.advanceHealth(&state, now: noon(4), calendar: cal)
        XCTAssertEqual(state.reading(.physical).hp, 100)
        state.domainHealth?.domains["Physical"]?.hp = 0
        let legacy = try JSONEncoder().encode(state)
        XCTAssertEqual(try Backup.decode(legacy).reading(.physical).hp, 5)
    }

    func testCharacterQuestSavedWithHealthDamage() throws {
        let quest = Quest.characterQuest("Plan", deadline: 1_700_000_000_000, options: CharacterOptions())
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Backup.encode(AppState(quests: [quest]))) as? [String: Any])
        var old = try XCTUnwrap((raw["characterQuests"] as? [[String: Any]])?.first)
        var task = try XCTUnwrap(old["character"] as? [String: Any])
        task["options"] = ["estimate": "1 hour", "domain": "Mental", "additionalDomains": ["Physical"], "dailyDamage": 4,
                           "repeats": false, "interval": 1, "unit": "month", "leadDays": 14]
        old.merge(["character": task, "rate": 4, "noDamage": false, "damageTargets": ["Mental", "Physical"],
                   "damageDealt": 8, "damageByDomain": ["Mental": 8]]) { _, new in new }
        raw["characterQuests"] = [old]
        let state = try Backup.decode(JSONSerialization.data(withJSONObject: raw))
        let saved = try XCTUnwrap(state.quests.first)
        XCTAssertEqual(saved.character?.options.estimate, .hour)
        XCTAssertNil(saved.character?.options.damage)
        XCTAssertEqual(saved.rate, 0)
        XCTAssertNoThrow(try Backup.encode(state))
    }

    func testLateQuestsTakeFinancialDamage() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -18_000)!
        func noon(_ month: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: month, day: day, hour: 12))! }
        func quest(_ id: String, due: Date, _ damage: FinancialDamage?) -> Quest {
            var quest = Quest.characterQuest(id, deadline: Rules.deadline(due, calendar: cal), options: CharacterOptions(damage: damage))
            quest.id = id
            return quest
        }
        var state = AppState(quests: [
            quest("once", due: noon(1, 28), FinancialDamage(cents: 2_500)),
            quest("daily", due: noon(1, 29), FinancialDamage(cents: 100, daily: true)),
            quest("free", due: noon(1, 28), nil),
            quest("later", due: noon(2, 20), FinancialDamage(cents: 9_900))
        ])
        func charged(_ id: String) -> Int? { state.quests.first { $0.id == id }?.character?.charged }

        // With no allowance nothing is taken, and the one-off damage waits.
        state.domainHealth = DomainHealth(at: Rules.millis(noon(1, 28)))
        Rules.advanceHealth(&state, now: noon(1, 29), calendar: cal)
        XCTAssertNil(charged("once"))
        state.finances = MonthlyFinances(settings: .init(allowance: 60_000, buffer: 10_000, luxury: 0),
                                         fp: 100, now: noon(1, 29), calendar: cal)
        Rules.advanceHealth(&state, now: noon(1, 30), calendar: cal)
        Rules.advanceHealth(&state, now: noon(1, 30), calendar: cal)
        XCTAssertEqual(charged("once"), 2_500)
        XCTAssertEqual(charged("daily"), 100)
        XCTAssertEqual(state.finances?.spent, 2_600)
        XCTAssertEqual(state.finances?.lateQuests, 2_600)
        XCTAssertEqual(state.reading(.financial).hp, 100)

        // January 31 counts in January, even when the app next opens in February.
        var january = state
        Rules.advanceHealth(&january, now: noon(1, 31), calendar: cal)
        XCTAssertEqual(january.finances?.spent, 2_700)
        Rules.advanceHealth(&state, now: noon(2, 3), calendar: cal)
        XCTAssertEqual(charged("once"), 2_500)
        XCTAssertEqual(charged("daily"), 500)
        // Each charge is logged at its own midnight, and the finished month is kept.
        XCTAssertEqual(state.finances?.lateThisMonth(calendar: cal), [LateQuest(title: "daily", times: 3, cents: 300)])
        XCTAssertEqual(state.finances?.expenses(on: noon(1, 30), calendar: cal).map(\.cents).sorted(), [100, 2_500])
        XCTAssertEqual(state.finances?.months, [MonthResult(month: 2027 * 12, spent: 2_700, available: 60_000, fp: 100)])
        XCTAssertNil(charged("free"))
        XCTAssertNil(charged("later"))
        XCTAssertEqual(state.finances?.spent, 300)
        XCTAssertEqual(state.finances?.lateQuests, 300)

        // Finishing stops it and gives nothing back.
        state = try Backup.decode(Backup.encode(state))
        Rules.complete("daily", in: &state, now: noon(2, 3), calendar: cal)
        Rules.advanceHealth(&state, now: noon(2, 5), calendar: cal)
        XCTAssertEqual(state.finances?.lateQuests, 300)
        try state.finances?.correctTotal(200)
        XCTAssertEqual(state.finances?.lateQuests, 200)
        XCTAssertNoThrow(try Backup.encode(state))
        state.quests[3].character?.options.damage?.cents = 0
        XCTAssertThrowsError(try Backup.encode(state))
    }

    func testEstimatedTimeSteps() {
        XCTAssertEqual(QuestEstimate.allCases.map(\.step), Array(0...10))
        XCTAssertEqual(QuestEstimate.allCases.map(\.suggested), Array(repeating: .common, count: 5)
                       + Array(repeating: .uncommon, count: 3) + Array(repeating: .rare, count: 3))
        XCTAssertEqual(QuestEstimate.allCases.map { QuestSize(fitting: $0) },
                       [.tiny, .tiny, .tiny, .small, .small, .medium, .medium, .large, .large, .veryLarge, .veryLarge])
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

extension RulesTests {
    func testMonthlySpendingSettlement() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -18_000)!
        func month(_ year: Int, _ month: Int) -> Date {
            cal.date(from: DateComponents(year: year, month: month, day: 1))!
        }
        let settings = MonthlyFinances.Settings(allowance: 200_000, buffer: 50_000, luxury: 15_000)
        var plan = MonthlyFinances(settings: settings, fp: 100, now: month(2026, 12), calendar: cal)
        XCTAssertEqual(plan.remaining, 185_000)
        try plan.record(185_000)
        XCTAssertEqual(plan.fp, 100)
        try plan.record(30_000)
        XCTAssertEqual(plan.fp, 70)
        plan.advance(to: month(2027, 1).addingTimeInterval(-1), calendar: cal)
        XCTAssertEqual(plan.spent, 215_000)
        plan.advance(to: month(2027, 1), calendar: cal)
        XCTAssertEqual(plan.fp, 70)
        XCTAssertEqual(plan.spent, 0)
        try plan.record(165_000)
        plan.advance(to: month(2027, 1), calendar: cal)
        XCTAssertEqual(plan.fp, 70)
        plan.advance(to: month(2027, 2), calendar: cal)
        XCTAssertEqual(plan.fp, 90)
        try plan.record(235_000)
        XCTAssertEqual(plan.fp, 40)
        try plan.correctTotal(285_000)
        XCTAssertEqual(plan.fp, 0)
        plan.advance(to: month(2027, 4), calendar: cal)
        XCTAssertEqual(plan.fp, 100)
        XCTAssertEqual(plan.spent, 0)
    }

    func testSpendingHistory() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -18_000)!
        func noon(_ month: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))! }
        var plan = MonthlyFinances(settings: .init(allowance: 70_000, buffer: 10_000, luxury: 10_000), fp: 84, now: noon(3, 1), calendar: cal)
        try plan.record(2_450, at: noon(3, 2))
        try plan.record(1_000, at: noon(3, 2))
        try plan.record(60_000, at: noon(3, 9))
        XCTAssertEqual(plan.fp, 67) // $34.50 over costs 17.25.
        XCTAssertEqual(plan.healing, 0)
        XCTAssertEqual(plan.expenses(on: noon(3, 2), calendar: cal).count, 2)

        // Removing a purchase gives its money back.
        plan.remove(try XCTUnwrap(plan.expenses?.last?.id), calendar: cal)
        XCTAssertEqual(plan.spent, 3_450)
        XCTAssertEqual(plan.fp, 84)
        XCTAssertEqual(plan.healing, 16)

        // A corrected total is logged as the difference, and can't be removed.
        try plan.correctTotal(3_000, at: noon(3, 10))
        try plan.correctTotal(3_000, at: noon(3, 10))
        XCTAssertEqual(plan.expenses(on: noon(3, 10), calendar: cal).map(\.cents), [-450])
        plan.remove(try XCTUnwrap(plan.expenses?.last?.id), calendar: cal)
        XCTAssertEqual(plan.spent, 3_000)

        // Previews leave the plan alone.
        XCTAssertEqual(plan.spending(62_000).fp, 59)
        XCTAssertEqual(plan.with(.init(allowance: 2_000, buffer: 1_000, luxury: 0)).fp, 34)
        XCTAssertEqual(plan.spent, 3_000)

        // Finished months keep their result, also ones the app was never opened in.
        plan.advance(to: noon(6, 1), calendar: cal)
        XCTAssertEqual(plan.months?.map(\.month), [2026 * 12 + 2, 2026 * 12 + 3, 2026 * 12 + 4])
        XCTAssertEqual(plan.months?.map(\.spent), [3_000, 0, 0])
        XCTAssertEqual(plan.months?.map(\.fp), [84, 100, 100])
        XCTAssertEqual(plan.fp, 100)
        plan.remove(try XCTUnwrap(plan.expenses?.first?.id), calendar: cal)
        XCTAssertEqual(plan.expenses?.count, 3)
        XCTAssertTrue(plan.valid)

        // Saves from before 1.8 have only the total.
        let old = Data(#"{"settings":{"allowance":70000,"buffer":10000,"luxury":0},"month":24312,"openingFP":84,"spent":4200}"#.utf8)
        var opened = try JSONDecoder().decode(MonthlyFinances.self, from: old)
        XCTAssertTrue(opened.valid)
        XCTAssertNil(opened.expenses)
        try opened.record(100, at: noon(3, 4))
        XCTAssertEqual(opened.spent, 4_300)
        XCTAssertEqual(opened.expenses?.count, 1)

        // A clock set far ahead can't fill the save.
        plan.advance(to: cal.date(byAdding: .year, value: 900, to: noon(6, 1))!, calendar: cal)
        XCTAssertEqual(plan.months?.count, MonthlyFinances.history)
        XCTAssertTrue(plan.valid)
    }

    @MainActor func testRecordExpenseShortcutAndPersistence() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RPGStore(directory: dir, badgeUpdate: { _ in })
        XCTAssertThrowsError(try RecordExpenseIntent.record(1, in: store))
        XCTAssertTrue(store.change {
            $0.finances = MonthlyFinances(settings: .init(allowance: 5_000, buffer: 1_000, luxury: 500), fp: 100)
        })
        for invalid in [0, -10.0, Double.nan, Double.infinity, 1.234, 10_000_000_000] {
            XCTAssertThrowsError(try RecordExpenseIntent.record(invalid, in: store))
        }
        try RecordExpenseIntent.record(45.01, in: store)
        try RecordExpenseIntent.record(5.19, in: store)
        let reopened = RPGStore(directory: dir, badgeUpdate: { _ in })
        XCTAssertEqual(reopened.state.finances?.spent, 5_020)
        XCTAssertEqual(reopened.state.reading(.financial).hp, 74)
        try reopened.recordExpense(cents: 20)
        XCTAssertEqual(reopened.state.reading(.financial).hp, 73)
        try reopened.recordExpense(cents: 2_000)
        let saved = try Backup.decode(reopened.originalData())
        XCTAssertEqual(saved.reading(.financial).hp, 0)
        XCTAssertEqual(saved.finances?.spent, 7_040)
        let redacted = try Backup.decode(Backup.export(saved, includeAllowance: false))
        XCTAssertNil(redacted.finances)
        XCTAssertEqual(redacted.reading(.financial).hp, 0)
        let full = try Backup.decode(Backup.export(saved, includeAllowance: true))
        XCTAssertEqual(full.finances, saved.finances)
        var bad = saved
        bad.finances?.settings.buffer = 0
        XCTAssertThrowsError(try Backup.encode(bad))
        bad.finances?.settings = .init(allowance: 99, buffer: 10, luxury: 100)
        XCTAssertThrowsError(try Backup.encode(bad))
    }

    func testLegacyTasksCannotChangeFP() throws {
        var state = fixture()
        let now = Date()
        state.domainHealth = DomainHealth(at: Rules.millis(now.addingTimeInterval(-172800)))
        state.domainHealth?.domains["Financial"] = DomainReading(hp: 64)
        state.quests[0].deadline = Rules.millis(now.addingTimeInterval(-259200))
        Rules.advanceHealth(&state, now: now)
        XCTAssertEqual(state.reading(.financial).hp, 64)
        let habit = TraitHabit(name: "Read", domains: [.financial, .physical], recovery: 10)
        state.traits = [PersonalTrait(name: "Reader", habits: [habit])]
        XCTAssertNotNil(state.completeHabit(habit.id))
        let quest = Quest.healing(.financial, title: "Review", size: .large, due: now)
        state.quests.append(quest)
        Rules.complete(quest.id, in: &state)
        XCTAssertEqual(state.reading(.financial).hp, 64)
    }

    func testMoodPoints() {
        let weights = MoodWeights()
        XCTAssertEqual([9, 7, 5, 4, 3, 2, 1].map { CheckIn.moodPoints($0, weights) }, [2, 1, 0, -3, -5, -8, -10])
        let mine = MoodWeights(happy: 6, upset: -10, veryUpset: -30)
        XCTAssertEqual([9, 5, 3, 1].map { CheckIn.moodPoints($0, mine) }, [6, 0, -10, -30])
        XCTAssertTrue(mine.valid)
        XCTAssertFalse(MoodWeights(happy: 2, upset: -10, veryUpset: -5).valid)
        // How alert you say you feel is a small correction either way.
        XCTAssertEqual([9, 7, 5, 3, 1].map { CheckIn.alertPoints($0, weights) }, [2, 1, 0, -1, -2])
        XCTAssertEqual([9, 5, 1].map { CheckIn.alertPoints($0, MoodWeights(alert: 6)) }, [6, 0, -6])
        XCTAssertEqual([1, 5, 9].map(CheckIn.alertnessAsPoints), [60, 80, 100])
        XCTAssertEqual([60, 80, 100].map(CheckIn.pointsAsAlertness), [1, 5, 9])
        XCTAssertEqual([80, 79, 70, 69].map { MentalState(points: $0) }, [.clear, .strained, .strained, .depleted])

        // A time-only picker keeps its day, so a bedtime after waking is the
        // night before, not a night of no sleep.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let waking = utc.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 7, minute: 55))!
        let sameDayBedtime = utc.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 34))!
        let moved = CheckIn.before(waking, sameDayBedtime, calendar: utc)
        XCTAssertEqual(Int(waking.timeIntervalSince(moved) / 60), 8 * 60 + 21)
        // A bedtime already before waking is left where it is.
        let night = utc.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 0, minute: 40))!
        XCTAssertEqual(CheckIn.before(waking, night, calendar: utc), night)
        // And a time the picker put on an earlier day moves forward, so going
        // from 11 pm back to 1 am gives the 1 am before waking, not two days of
        // sleep.
        let dayBefore = utc.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 1, minute: 0))!
        XCTAssertEqual(Int(waking.timeIntervalSince(CheckIn.before(waking, dayBefore, calendar: utc)) / 60), 6 * 60 + 55)
    }

    /// Sleep sets MP, a long day wears it down, and the thresholds sit where
    /// the alcohol equivalence put them.
    func testReservoirSetsMentalPoints() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        }
        func nights(_ hours: Int) throws -> AppState {
            var state = AppState()
            for day in 10...20 {
                try state.recordSleep(SleepSession(start: Rules.millis(at(day, 7 - hours)), end: Rules.millis(at(day, 7))))
            }
            return state
        }
        let short = try nights(5), long = try nights(8)
        let morning = at(20, 9), evening = at(20, 22)
        XCTAssertGreaterThan(long.mentalReading(at: morning, calendar: calendar).points,
                             short.mentalReading(at: morning, calendar: calendar).points)
        XCTAssertGreaterThan(long.mentalReading(at: morning, calendar: calendar).debtMinutes, 0)
        XCTAssertGreaterThan(short.mentalReading(at: morning, calendar: calendar).debtMinutes,
                             long.mentalReading(at: morning, calendar: calendar).debtMinutes)
        // MP falls across a day awake.
        XCTAssertLessThan(long.mentalReading(at: evening, calendar: calendar).points,
                          long.mentalReading(at: morning, calendar: calendar).points)
        XCTAssertEqual(long.mentalReading(at: morning, calendar: calendar).minutesAwake, 120)
        XCTAssertTrue(long.mentalReading(at: at(20, 3), calendar: calendar).asleep)
        XCTAssertTrue(long.tracksMental)
        XCTAssertEqual(long.questDomains, [.physical])

        // Staying up through the night crosses both thresholds.
        var up = long
        up.checkInLog.sleep.removeAll { $0.end > Rules.millis(at(20, 8)) }
        up.recordNoSleep(on: at(21, 6), calendar: calendar)
        let seventeen = up.mentalReading(at: at(21, 0), calendar: calendar).points // 17 hours awake
        let twentyone = up.mentalReading(at: at(21, 4), calendar: calendar).points // 21 hours awake
        XCTAssertLessThan(seventeen, up.mentalReading(at: at(20, 9), calendar: calendar).points)
        XCTAssertLessThan(twentyone, seventeen)
        XCTAssertEqual(MentalState(points: twentyone), .depleted)
        // A night reported as sleepless is not filled in with an average one.
        XCTAssertTrue(up.sleepRecorded(on: at(21, 9), calendar: calendar))
    }

    func testNapsCaffeineAndMoodMoveMentalPoints() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        }
        var state = AppState()
        for day in 10...20 {
            try state.recordSleep(SleepSession(start: Rules.millis(at(day, 1)), end: Rules.millis(at(day, 7))))
        }
        let evening = at(20, 21)
        let plain = state.mentalReading(at: evening, calendar: calendar).points

        var napped = state
        try napped.recordSleep(SleepSession(start: Rules.millis(at(20, 14)), end: Rules.millis(at(20, 15))))
        XCTAssertGreaterThan(napped.mentalReading(at: evening, calendar: calendar).points, plain)
        // Grogginess costs points right after a long nap, but not after a short one.
        XCTAssertLessThan(napped.mentalReading(at: at(20, 15, 10), calendar: calendar).rested,
                          napped.mentalReading(at: at(20, 16, 30), calendar: calendar).rested)
        var dozed = state
        try dozed.recordSleep(SleepSession(start: Rules.millis(at(20, 14, 45)), end: Rules.millis(at(20, 15))))
        XCTAssertGreaterThanOrEqual(dozed.mentalReading(at: at(20, 15, 10), calendar: calendar).points,
                                    state.mentalReading(at: at(20, 15, 10), calendar: calendar).points)

        var drank = state
        try drank.recordCaffeine(CaffeineDose(at: Rules.millis(at(20, 20)), milligrams: 200, drink: "Large coffee"))
        let lifted = drank.mentalReading(at: evening, calendar: calendar)
        XCTAssertGreaterThan(lifted.points, plain)
        XCTAssertGreaterThan(lifted.caffeineGain, 0)
        // It wears off, and a bigger cup does more than a small one.
        XCTAssertEqual(drank.mentalReading(at: at(21, 21), calendar: calendar).points,
                       state.mentalReading(at: at(21, 21), calendar: calendar).points)
        XCTAssertLessThan(Fatigue.caffeineFactor(hoursSince: 1, milligrams: 200),
                          Fatigue.caffeineFactor(hoursSince: 1, milligrams: 100))

        // Mood moves MP by the weights, and only while it is recent.
        var upset = state
        try upset.recordCheckIn(CheckIn(at: Rules.millis(at(20, 20, 30)), slot: .night, feeling: 1, alertness: 5))
        XCTAssertEqual(upset.mentalReading(at: evening, calendar: calendar).points, plain - 10)
        XCTAssertEqual(upset.mentalReading(at: evening, calendar: calendar).mood, -10)
        XCTAssertEqual(upset.mentalReading(at: at(21, 12), calendar: calendar).mood, 0)
        upset.checkInLog.mood.veryUpset = -20
        XCTAssertEqual(upset.mentalReading(at: evening, calendar: calendar).points, plain - 20)

        // Saying you feel wide awake is worth a couple of points, and the gap
        // between what you say and what the model says is kept for the graph.
        var awake = state
        for hour in [12, 16, 20] {
            try awake.recordCheckIn(CheckIn(at: Rules.millis(at(20, hour)), slot: .midday, feeling: 5, alertness: 9))
        }
        XCTAssertEqual(awake.mentalReading(at: evening, calendar: calendar).points, plain + 2)
        XCTAssertEqual(awake.mentalReading(at: evening, calendar: calendar).mood, 2)
        let marks = awake.reportedAgainstModel(for: at(20, 12), calendar: calendar)
        XCTAssertEqual(marks.count, 3)
        XCTAssertEqual(marks.map(\.reported), [100, 100, 100])
        // The model's own figure leaves out what the check-in adds, so the two
        // are independent.
        XCTAssertTrue(marks.allSatisfy { $0.modelled < 100 })
        XCTAssertEqual(awake.modelGap(at: evening, calendar: calendar)?.count, 3)
        XCTAssertGreaterThan(awake.modelGap(at: evening, calendar: calendar)?.gap ?? 0, 0)
        XCTAssertNil(state.modelGap(at: evening, calendar: calendar))

        // Quests and daily healing leave MP alone once the model is running.
        var withQuest = state
        withQuest.domainHealth = DomainHealth(at: Rules.millis(at(19, 12)))
        withQuest.domainHealth?.domains["Mental"] = DomainReading(hp: 40)
        XCTAssertEqual(withQuest.reading(.mental).hp, withQuest.mentalReading().points)
        let walk = Quest.healing(.mental, title: "Walk", size: .large, due: at(20, 12))
        withQuest.quests.append(walk)
        Rules.complete(walk.id, in: &withQuest, now: at(20, 12))
        XCTAssertEqual(withQuest.reading(.mental).hp, withQuest.mentalReading().points)
    }

    func testSleepGraphSlotsAndBackup() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }
        var state = AppState()
        XCTAssertEqual([2, 7, 14, 22].map { state.checkInSlot(at: at(30, $0), calendar: calendar) }, [.night, .morning, .midday, .night])
        XCTAssertEqual([CheckInSlot.morning, .midday, .night].map(\.kind), [.morning, .anytime, .anytime])

        for (day, hours) in [(27, 5), (28, 6)] {
            try state.recordSleep(SleepSession(start: Rules.millis(at(day, 7 - hours)), end: Rules.millis(at(day, 7))))
        }
        XCTAssertNil(state.averageSleep(at: at(30, 12)))
        try state.recordSleep(SleepSession(start: Rules.millis(at(29, 0)), end: Rules.millis(at(29, 7))))
        XCTAssertEqual(state.averageSleep(at: at(30, 12)), 360)
        XCTAssertTrue(state.sleepRecorded(on: at(29, 20), calendar: calendar))
        XCTAssertFalse(state.sleepRecorded(on: at(30, 9), calendar: calendar))
        XCTAssertThrowsError(try state.recordSleep(SleepSession(start: Rules.millis(at(29, 6)), end: Rules.millis(at(29, 9)))))

        // A nap counts as sleep but not as a night.
        try state.recordSleep(SleepSession(start: Rules.millis(at(29, 14)), end: Rules.millis(at(29, 15))))
        XCTAssertEqual(state.averageSleep(at: at(30, 12)), 360)
        XCTAssertEqual(state.napsToday(at: at(29, 20), calendar: calendar).count, 1)

        let nights = state.sleepByNight(days: 4, to: at(30, 12), calendar: calendar)
        XCTAssertEqual(nights.map(\.logged), [true, true, true, false])
        XCTAssertEqual(nights.map(\.minutes), [300, 360, 420, 360])
        XCTAssertEqual(nights.last?.day, calendar.startOfDay(for: at(30, 12)))
        XCTAssertFalse(state.mentalCurve(for: at(29, 12), calendar: calendar).isEmpty)

        // Logging a night again corrects it rather than clashing with it, and
        // the nap of that day is left alone.
        try state.replaceNight(SleepSession(start: Rules.millis(at(28, 23)), end: Rules.millis(at(29, 8))),
                               calendar: calendar)
        let corrected = state.sleepByNight(days: 4, to: at(30, 12), calendar: calendar)
        // The assumed night for today follows the new average, 400 minutes.
        XCTAssertEqual(corrected.map(\.minutes), [300, 360, 540, 400])
        XCTAssertEqual(state.napsToday(at: at(29, 20), calendar: calendar).count, 1)
        // A day said to be sleepless can be corrected too.
        state.recordNoSleep(on: at(30, 9), calendar: calendar)
        XCTAssertTrue(state.sleepRecorded(on: at(30, 9), calendar: calendar))
        state.forgetNight(at(30, 9), calendar: calendar)
        XCTAssertFalse(state.sleepRecorded(on: at(30, 9), calendar: calendar))

        // What caffeine adds through a day, and the drinks behind it.
        try state.recordCaffeine(CaffeineDose(at: Rules.millis(at(29, 9)), milligrams: 200, drink: "Large coffee"))
        XCTAssertEqual(state.caffeine(on: at(29, 12), calendar: calendar).count, 1)
        XCTAssertTrue(state.caffeine(on: at(28, 12), calendar: calendar).isEmpty)
        let lift = state.caffeineCurve(for: at(29, 12), calendar: calendar)
        XCTAssertEqual(lift.count, state.mentalCurve(for: at(29, 12), calendar: calendar).count)
        XCTAssertEqual(lift.prefix(16).map(\.gain).max(), 0)
        XCTAssertGreaterThan(lift.map(\.gain).max() ?? 0, 0)

        state.checkInLog.reminders[.midday] = 12 * 60 + 15
        state.checkInLog.mood.happy = 4
        try state.recordCheckIn(CheckIn(at: Rules.millis(at(29, 8)), slot: .morning, feeling: 5, alertness: 5, sleepMinutes: 420))
        try state.recordCaffeine(CaffeineDose(at: Rules.millis(at(29, 9)), milligrams: 95, drink: "Coffee"))
        let saved = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(saved.checkIns, state.checkIns)
        state.checkInLog.caffeine[0].milligrams = 0
        XCTAssertThrowsError(try Backup.encode(state))
        state.checkInLog.caffeine[0].milligrams = 95
        state.checkInLog.mood.veryUpset = 5
        XCTAssertThrowsError(try Backup.encode(state))
        XCTAssertThrowsError(try state.recordCheckIn(CheckIn(at: 0, slot: .morning, feeling: 0, alertness: 5)))
    }

    private func body(age: String = "30", sex: String = "Male", height: String = "178 cm", weight: String = "81 kg") -> AppState {
        var state = AppState()
        state.physical = PhysicalProfile(stats: ["age": age, "sex": sex, "height": height, "weight": weight])
        return state
    }

    func testFoodAndExerciseSetHealthPoints() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func at(_ day: Int, _ hour: Int = 12) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }

        // Daily targets for the two people worked through in the model notes.
        var state = body()
        XCTAssertTrue(state.measures.complete)
        XCTAssertEqual(state.foodTargets, [.meat: 150, .green: 365, .fruit: 215, .bread: 110, .sweet: 105])
        let other = body(sex: "Female", height: "5 ft 5 in", weight: "143.3 lb")
        XCTAssertEqual(other.foodTargets, [.meat: 115, .green: 280, .fruit: 165, .bread: 85, .sweet: 80])
        XCTAssertFalse(AppState().measures.complete)

        // The published steps, and straight lines between them.
        for (minutes, points) in [(0.0, 0.0), (15, 20), (30, 40), (110, 86.67), (150, 100), (400, 100)] {
            XCTAssertEqual(Fitness.exerciseScore(weekly: minutes), points, accuracy: 0.01)
        }

        // Nothing changes until something is logged.
        XCTAssertFalse(state.tracksPhysical)
        XCTAssertEqual(state.questDomains, Domain.taskDomains)
        try state.recordMeal(Meal(at: Rules.millis(at(27)), meat: 120, green: 250, fruit: 150, bread: 200, sweet: 100))
        XCTAssertTrue(state.tracksPhysical)
        XCTAssertEqual(state.questDomains, [.mental])
        var reading = state.physicalReading(at: at(30), calendar: calendar)
        XCTAssertEqual(try XCTUnwrap(reading.food), 77.12, accuracy: 0.1)
        XCTAssertNil(reading.exercise)
        XCTAssertEqual(reading.points, 77)

        // 110 moderate minutes a week, counting 55 hard minutes twice.
        for day in [3, 10, 17, 24] {
            try state.recordWorkout(Workout(at: Rules.millis(at(day)), kind: .run, minutes: 55, effort: 8))
            try state.recordWorkout(Workout(at: Rules.millis(at(day, 14)), kind: .walk, minutes: 90, effort: 4))
        }
        reading = state.physicalReading(at: at(30), calendar: calendar)
        XCTAssertEqual(reading.weeklyMinutes, 110, accuracy: 0.01)
        XCTAssertEqual(reading.base, (77.32 + 86.67) / 2, accuracy: 0.1)
        // Exercise adds to the calories: MET over the everyday 1.2, times kilos and hours.
        XCTAssertEqual(state.exerciseCalories(at: at(30), calendar: calendar), 4 * (393.525 + 157.95) / 28, accuracy: 0.01)

        // Injuries and illnesses are a record. They never move HP.
        let before = reading.points
        try state.recordAilment(Ailment(name: "Sore knee", part: .rightLeg, level: .limits, from: Rules.millis(at(20, 8)), note: "Worse on stairs"))
        try state.recordAilment(Ailment(name: "Flu", level: .stops, from: Rules.millis(at(30, 9))))
        XCTAssertEqual(state.physicalReading(at: at(30), calendar: calendar).points, before)
        state.endAilment(state.body.ailments[0].id, at: at(30, 11))
        XCTAssertEqual(state.physicalReading(at: at(30), calendar: calendar).points, before)
        XCTAssertEqual(state.ailments(at: at(30)).map(\.name), ["Flu"])
        XCTAssertEqual(state.pastAilments(at: at(30)).map(\.note), ["Worse on stairs"])
        var hurt = body()
        try hurt.recordAilment(state.body.ailments[0])
        XCTAssertFalse(hurt.tracksPhysical)

        // Every target met with 150 minutes a week is a full bar.
        var full = body()
        for day in 1...28 {
            try full.recordMeal(Meal(at: Rules.millis(at(day)), meat: 160, green: 385, fruit: 225, bread: 110, sweet: 105))
        }
        for day in [2, 9, 16, 23] { try full.recordWorkout(Workout(at: Rules.millis(at(day)), kind: .swim, minutes: 75, effort: 7)) }
        XCTAssertEqual(full.physicalReading(at: at(28, 23), calendar: calendar).points, 100)
        XCTAssertEqual(full.exerciseByWeek(at: at(28, 23), calendar: calendar).map(\.minutes), [150, 150, 150, 150])
        XCTAssertEqual(full.physicalCurve(at: at(28, 23), calendar: calendar).count, 28)
        XCTAssertEqual(full.physicalCurve(at: at(28, 23), calendar: calendar).last?.points, 100)
    }

    func testRestDaysAndFirstWeekOfExercise() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func at(_ day: Int, _ hour: Int = 12) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }
        // One session on the first day counts as that week's total.
        var state = body()
        try state.recordWorkout(Workout(at: Rules.millis(at(1)), kind: .lift, minutes: 45, effort: 6))
        XCTAssertEqual(state.physicalReading(at: at(1, 20), calendar: calendar).weeklyMinutes, 45, accuracy: 0.01)
        XCTAssertEqual(state.physicalReading(at: at(7, 20), calendar: calendar).weeklyMinutes, 45, accuracy: 0.01)
        XCTAssertEqual(state.physicalReading(at: at(14, 20), calendar: calendar).weeklyMinutes, 22.5, accuracy: 0.01)
        // A week in bed is only recorded. It counts like any other week.
        var ill = state
        try ill.recordAilment(Ailment(name: "Flu", level: .stops, from: Rules.millis(at(8, 0)), until: Rules.millis(at(14, 23))))
        XCTAssertEqual(ill.physicalReading(at: at(14, 20), calendar: calendar).weeklyMinutes, 22.5, accuracy: 0.01)

        // Today is judged on what has been eaten so far, a finished day on the whole need.
        try state.recordMeal(Meal(at: Rules.millis(at(14, 8)), green: 60, fruit: 60, bread: 25))
        let morning = try XCTUnwrap(state.physicalReading(at: at(14, 9), calendar: calendar).foods[.green])
        let nextDay = try XCTUnwrap(state.physicalReading(at: at(15, 9), calendar: calendar).foods[.green])
        XCTAssertEqual(morning, 1, accuracy: 0.001)
        XCTAssertLessThan(nextDay, 0.6)

        // Quests and daily healing leave a modelled HP alone.
        let before = state.physicalReading().points
        state.domainHealth = DomainHealth(at: Rules.millis(Date().addingTimeInterval(-3 * 86_400)))
        state.domainHealth?.domains["Physical"]?.hp = 40
        Rules.advanceHealth(&state)
        XCTAssertEqual(state.domainHealth?.domains["Physical"]?.hp, 40)
        XCTAssertEqual(state.reading(.physical).hp, before)
    }

    func testWeightGoalSetsCalories() throws {
        let man = ["age": "34", "sex": "Male", "height": "5 ft 10 in", "weight": "178 lb"]
        func plan(_ extra: [String: String]) -> CaloriePlan { CaloriePlan(stats: man.merging(extra) { $1 }) }
        // Rest, times 1.2 for everyday moving, plus the exercise logged.
        XCTAssertEqual(plan([:]).rest, 1753.6, accuracy: 0.1)
        XCTAssertEqual(plan([:]).target, 2100)
        XCTAssertEqual(CaloriePlan(stats: man, exercise: 200).target, 2300)
        // No target, a pace of 0 or no weight: only what keeps you as you are.
        XCTAssertEqual(plan(["targetWeight": "172 lb", "weightPace": "0 lb"]).target, 2100)
        XCTAssertNil(plan(["targetWeight": "172 lb", "weightPace": "0 lb"]).weeks)
        // A target without a pace aims for a pound a week.
        XCTAssertEqual(plan(["targetWeight": "172 lb"]).target, 1600)
        XCTAssertEqual(CaloriePlan(stats: ["targetWeight": "60 kg", "weightPace": "1 lb"]).gap, 0)
        // Each pound a week is 500 calories a day, in whichever direction the target is.
        let loss = plan(["targetWeight": "172 lb", "weightPace": "1 lb"])
        XCTAssertEqual(loss.target, 1600)
        XCTAssertEqual(loss.weeks, 6)
        XCTAssertEqual(loss.gap, -6, accuracy: 0.001)
        XCTAssertEqual(plan(["targetWeight": "184 lb", "weightPace": "0.5 lb"]).target, 2350)
        // The pace stops at 2 lb a week, and the calories at 1,500.
        XCTAssertEqual(CaloriePlan(stats: man.merging(["targetWeight": "150 lb", "weightPace": "5 lb"]) { $1 }, exercise: 600).target, 1700)
        XCTAssertEqual(plan(["targetWeight": "150 lb", "weightPace": "5 lb"]).target, 1500)
        let small = CaloriePlan(stats: ["age": "60", "sex": "Male", "height": "165 cm", "weight": "60 kg",
                                        "targetWeight": "55 kg", "weightPace": "2 lb"])
        XCTAssertTrue(small.held)
        XCTAssertEqual(small.target, 1500)
        XCTAssertEqual(small.weeks, Int((5 / 0.45359237 / ((small.keep - 1500) / 500)).rounded(.up)))

        // The food targets and the score follow the goal.
        var state = AppState()
        state.physical = PhysicalProfile(stats: man)
        let before = state.foodTargets
        state.physical?.stats["targetWeight"] = "172 lb"
        state.physical?.stats["weightPace"] = "1 lb"
        XCTAssertEqual(state.foodTargets, Fitness.targets(calories: loss.calories))
        XCTAssertLessThan(try XCTUnwrap(state.foodTargets[.green]), try XCTUnwrap(before[.green]))

        XCTAssertEqual(StatUnits.stored(" 70 ", for: "height", metric: false), "70 in")
        XCTAssertEqual(StatUnits.stored("5'10\"", for: "height", metric: true), "5'10\"")
        XCTAssertNil(StatUnits.stored("tall", for: "height", metric: false))
        XCTAssertNil(StatUnits.stored("5.10", for: "height", metric: false))
        XCTAssertNil(StatUnits.stored("200", for: "age", metric: false))
        XCTAssertEqual(StatUnits.stored("", for: "age", metric: false), "")
    }

    func testOldAchesMoveOnce() throws {
        let raw = #"""
        {"stats":{"targetWeight":"172 lb"},"halfPoint":1,
         "days":{"2026-12-30":{"foods":[{"id":"f","name":"Apple","calories":95,"healthy":true}],"exerciseMinutes":30}},
         "statuses":[{"id":"1","at":1000,"section":"Head","detail":"Eyes","message":"Sore","severity":"Moderate"},
                     {"id":"2","at":2000,"section":"Right leg","message":"Knee clicks","severity":"Severe","resolvedAt":3000},
                     {"id":"3","at":4000,"section":"Torso","message":"An ache long enough that it can't be the name of anything"},
                     {"id":"4","at":5000,"section":"Head","detail":"Scalp","message":"Itchy"}]}
        """#
        var state = AppState()
        state.physical = try JSONDecoder().decode(PhysicalProfile.self, from: Data(raw.utf8))
        state = try Backup.decode(Backup.encode(state))
        let aches = state.body.ailments
        XCTAssertEqual(aches.map(\.name), ["Sore", "Knee clicks", "Torso", "Itchy"])
        XCTAssertEqual(aches.map(\.level), [.limits, .stops, .nags, .nags])
        XCTAssertEqual(aches[0].part, .eyes)
        XCTAssertNil(aches[0].note)
        XCTAssertFalse(aches[0].sick)
        XCTAssertEqual(aches[1].part, .rightLeg)
        XCTAssertEqual(aches[1].until, 3000)
        XCTAssertEqual(aches[2].note, state.physical?.statuses[2].message)
        // A place the body doesn't have keeps its name in the note.
        XCTAssertEqual(aches[3].part, .torso)
        XCTAssertEqual(aches[3].note, "Scalp")
        // The old entries stay, and a deleted ache doesn't come back.
        XCTAssertEqual(state.physical?.statuses.count, 4)
        XCTAssertEqual(state.physical?.statuses[0].detail, "Eyes")
        XCTAssertEqual(state.physical?.days?["2026-12-30"]?.foods.first?.name, "Apple")
        XCTAssertEqual(state.physical?.halfPoint, 1)
        state.body.ailments.removeAll()
        XCTAssertTrue(try Backup.decode(Backup.encode(state)).body.ailments.isEmpty)
    }

    func testMealPlate() throws {
        XCTAssertTrue(Plate.layout(Meal(at: 0)).isEmpty)
        var meal = Meal(at: Rules.millis(), meat: 120, green: 120, fruit: 85, bread: 30, sweet: 25, halfCups: 3)
        XCTAssertEqual(meal.calories, 487)
        XCTAssertEqual([0, 1, 2, 3, 4].map(Meal.cups), ["0 cups", "½ cup", "1 cup", "1½ cups", "2 cups"])
        let pieces = Plate.layout(meal)
        XCTAssertEqual(Food.allCases.map { food in pieces.filter { $0.food == food }.count }, [1, 10, 5, 2, 2])
        // The same meal is always drawn the same way.
        XCTAssertEqual(Plate.layout(meal).map(\.x), pieces.map(\.x))

        // Food can go past the end of its slider, and stays on the plate and in the drawing.
        for food in Food.allCases { meal[food] = food.sliderEnd + 5 }
        XCTAssertEqual(meal[.meat], 305)
        for grams in [5, 155, 305, 600, 2000] {
            for food in Food.allCases { meal[food] = grams }
            for piece in Plate.layout(meal) {
                XCTAssertLessThanOrEqual((piece.x * piece.x + piece.y * piece.y).squareRoot(), 74.001)
                XCTAssertGreaterThan(Plate.top(piece), 0, "\(piece.food) at \(grams) g")
            }
        }
        meal[.meat] = 5000
        XCTAssertEqual(meal[.meat], Meal.most)
        meal[.meat] = -5
        XCTAssertEqual(meal[.meat], 0)
    }

    func testBodyPartsAndMesh() throws {
        let mesh = try XCTUnwrap(BodyMesh.bundled)
        XCTAssertEqual(BodyPart.precise.count, 42)
        XCTAssertEqual(Set(mesh.parts.keys), Set(BodyPart.precise))
        for (part, indices) in mesh.parts {
            XCTAssertGreaterThanOrEqual(indices.count, 3, part.rawValue)
            XCTAssertLessThan(Int(indices.max() ?? 0), mesh.points.count, part.rawValue)
        }
        XCTAssertLessThan(mesh.parts.values.reduce(0) { $0 + $1.count } / 3, 4_000)
        // Right is the body's own right side: it faces +z, so that is -x.
        func side(_ part: BodyPart) -> Float { mesh.parts[part, default: []].reduce(0) { $0 + mesh.points[Int($1)].x } }
        XCTAssertLessThan(side(.rightHand), 0)
        XCTAssertGreaterThan(side(.leftHand), 0)
        // The heart leans to the body's own left, the liver to its right and the stomach to its left.
        XCTAssertGreaterThan(side(.heart), 0)
        XCTAssertLessThan(side(.liver), 0)
        XCTAssertGreaterThan(side(.stomach), 0)
        // Other names a save can hold still open, and cover parts of the body.
        let covers: [String: [String]] = [
            "Head": ["Head"], "Eyes": ["Head"], "Nose": ["Head"], "Mouth": ["Head"],
            "Heart": ["Heart"], "Lungs": ["Lungs"], "Stomach": ["Stomach"],
            "Groin": ["Right hip", "Left hip"], "Buttocks": ["Right glute", "Left glute"],
            "Torso": ["Chest", "Belly", "Upper back", "Lower back"]
        ]
        for name in Array(covers.keys) + ["Right arm", "Left arm", "Right leg", "Left leg"] {
            let part = try JSONDecoder().decode([BodyPart].self, from: Data("[\"\(name)\"]".utf8))[0]
            XCTAssertFalse(part.pieces.isEmpty, name)
            XCTAssertTrue(part.pieces.allSatisfy(BodyPart.precise.contains), name)
            if let expected = covers[name] { XCTAssertEqual(part.pieces.map(\.rawValue), expected) }
            XCTAssertEqual(BodyPart.precise.contains(part), covers[name] == [name], name)
        }
        XCTAssertEqual(BodyPart.rightLeg.pieces.count, 9)
        XCTAssertEqual(Set(BodyPart.regions.flatMap(\.pieces) + BodyPart.organs + [.head, .neck]), Set(BodyPart.precise))
    }

    func testBodyBackup() throws {
        var state = body()
        try state.recordMeal(Meal(at: Rules.millis(), meat: 350, halfCups: 9))
        try state.recordMeal(Meal(at: Rules.millis(), halfCups: 2))
        try state.recordWorkout(Workout(at: Rules.millis(), kind: .ride, minutes: 25, effort: 5))
        try state.recordAilment(Ailment(name: "Sore left arm", part: .leftArm, level: .nags, from: Rules.millis()))
        XCTAssertThrowsError(try state.recordMeal(Meal(at: Rules.millis())))
        XCTAssertThrowsError(try state.recordWorkout(Workout(at: Rules.millis(), kind: .walk, minutes: 0, effort: 5)))
        XCTAssertThrowsError(try state.recordAilment(Ailment(name: "", level: .nags, from: Rules.millis())))
        XCTAssertEqual(try Backup.decode(Backup.encode(state)).bodyLog, state.bodyLog)
        state.body.workouts[0].effort = 11
        XCTAssertThrowsError(try Backup.encode(state))
        // Saves made before the food and exercise logs open as they were.
        XCTAssertNil(try Backup.decode(Backup.encode(AppState())).bodyLog)

        var practising = AppState(classes: [CharacterClass(id: "body", name: "Athlete", category: .general, domain: .physical)])
        practising.practices = [Practice(name: "Strength training", classID: "body", skillID: practising.classes[0].skills[0].id)]
        XCTAssertEqual(practising.practice(for: .lift)?.name, "Strength training")
        XCTAssertNil(practising.practice(for: .run))
    }
}
