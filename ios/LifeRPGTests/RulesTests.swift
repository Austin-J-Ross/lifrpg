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
        XCTAssertEqual(saved.chest.entries.count, 2)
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
            .characterQuest("Get food", deadline: 1, options: CharacterOptions(domain: .mental)),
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
        XCTAssertEqual(state.chest.entries.count, 4)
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
                XCTAssertEqual(state.chest.entries.count, 1)
                XCTAssertNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
                XCTAssertTrue(state.logPractice("p", hundredths: 25, expectedCount: 1))
                state.setTrainingItem(practiceID: "p", goalID: "g", itemID: "pick", quantity: 2)
                state = try Backup.decode(Backup.encode(state))
                XCTAssertNotNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
            }
            XCTAssertNil(state.claimTrainingFetch(practiceID: "p", goalID: "g"))
            XCTAssertNil(state.practices[0].goal)
            XCTAssertEqual(state.practices[0].total, itemsFirst ? 50 : 75)
            XCTAssertEqual(state.chest.entries.count, itemsFirst ? 2 : 3)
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
            XCTAssertEqual(state.chest.entries.count, expected == nil ? 1 : 2)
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
        XCTAssertEqual(state.chest.entries.count, 1)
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
        XCTAssertEqual(state.chest.entries.count, 2)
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
            XCTAssertEqual(state.chest.entries.count, 2)
            state = try Backup.decode(Backup.encode(state))
            let later = Calendar.current.date(byAdding: .day, value: 2, to: day)!
            let repeated = try XCTUnwrap(state.completeHabit(habit.id, now: later))
            XCTAssertNil(repeated.bonus)
            XCTAssertEqual(state.traits[0].points, points + 2)
            XCTAssertEqual(state.chest.entries.count, 3)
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
        XCTAssertEqual(state.chest.entries.count, 2)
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
        XCTAssertEqual(state.chest.entries.count, 3)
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
        XCTAssertEqual(state.chest.entries.count, 5)
        XCTAssertEqual(state.classes[0].skills[0].xp, 0)
        XCTAssertTrue(state.logPractice(id, hundredths: 60, expectedCount: 3))
        XCTAssertEqual(state.chest.entries.count, 6)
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

    func testRewardEligibilityAndRollover() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        func date(_ year: Int, _ month: Int) -> Date {
            cal.date(from: DateComponents(year: year, month: month, day: 1))!
        }
        let jan = date(2027, 1), march = date(2027, 3)
        var chest = AppState().chest
        let hobby = RewardCategory(name: "Hobbies", money: true, symbol: "guitars.fill")
        let treats = RewardCategory(name: "Treats", money: true, symbol: "cup.and.saucer.fill")
        chest.categories += [hobby, treats]
        let drop = RewardDrop(tier: .common, categoryID: hobby.id, amount: 250)
        chest.drops.append(drop)
        func allowed(_ date: Date, _ fp: Int) -> Bool {
            chest.eligible(.common, budget: chest.budget(fp: fp, now: date, calendar: cal)).contains(drop)
        }
        XCTAssertFalse(allowed(jan, 100))
        chest.monthlyCents = 1000
        XCTAssertFalse(allowed(jan, 73))
        XCTAssertTrue(allowed(jan, 74))
        chest.entries = [
            RewardEntry(categoryID: hobby.id, amount: 500, at: Rules.millis(jan), tier: .rare),
            RewardEntry(categoryID: hobby.id, amount: 250, at: Rules.millis(jan), tier: .common)
        ]
        XCTAssertTrue(allowed(jan, 74))
        chest.entries.append(RewardEntry(categoryID: treats.id, amount: 1, at: Rules.millis(jan), tier: .common))
        XCTAssertFalse(allowed(jan, 100))
        XCTAssertEqual(chest.balances[hobby.id], 750)
        XCTAssertFalse(chest.use(hobby.id, amount: 751, now: jan))
        XCTAssertFalse(chest.use(hobby.id, amount: 0, now: jan))
        XCTAssertTrue(chest.use(hobby.id, amount: 324, now: jan))
        XCTAssertFalse(allowed(jan, 100))
        XCTAssertEqual(chest.budget(fp: 74, now: march, calendar: cal).remaining, 2249)
        XCTAssertTrue(allowed(march, 74))
        let next = date(2028, 1)
        XCTAssertEqual(chest.budget(fp: 74, now: next.addingTimeInterval(-1), calendar: cal).remaining, 11249)
        XCTAssertEqual(chest.budget(fp: 74, now: next, calendar: cal).remaining, 1000)
        let restored = try Backup.decode(Backup.encode(AppState(rewardChest: chest))).chest
        XCTAssertEqual(restored.balances[hobby.id], 426)
        XCTAssertEqual(restored.balances[treats.id], 1)
        XCTAssertEqual(restored.category(hobby.id)?.symbol, hobby.symbol)
        chest.entries.append(RewardEntry(categoryID: hobby.id, amount: -427, at: Rules.millis(next), tier: nil))
        XCTAssertThrowsError(try Backup.encode(AppState(rewardChest: chest)))
    }

    func testChestMigrationAndCountedDrops() throws {
        var state = AppState()
        state.rewardTable = Dictionary(uniqueKeysWithValues: PresentTier.allCases.map { ($0.rawValue, ["Break"]) })
        var quest = Quest.characterQuest("Review", deadline: Rules.deadline(Date()), options: CharacterOptions())
        quest.completedAt = Rules.millis()
        quest.character?.reward = QuestReward(tier: .common, name: "Break")
        state.quests = [quest]
        state = try Backup.decode(Backup.encode(state))
        var chest = state.chest
        XCTAssertEqual(chest.categories.count, 1)
        let id = try XCTUnwrap(chest.categories.first?.id)
        XCTAssertEqual(chest.balances[id], 1)
        let money = RewardCategory(name: "Fun", money: true, symbol: "dollarsign.circle.fill")
        chest.categories.append(money)
        chest.monthlyCents = 1000
        for i in chest.drops.indices { chest.drops[i].amount = 3 }
        for tier in PresentTier.allCases {
            chest.drops.append(RewardDrop(tier: tier, categoryID: money.id, amount: 10))
        }
        state.rewardChest = chest
        var health = DomainHealth(at: Rules.millis())
        health.domains["Financial"] = DomainReading(hp: 73)
        state.domainHealth = health
        let next = Quest.characterQuest("Review again", deadline: Rules.deadline(Date()), options: CharacterOptions())
        state.quests = [next]
        Rules.complete(next.id, in: &state)
        Rules.complete(next.id, in: &state)
        XCTAssertEqual(state.chest.balances[id], 4)
        XCTAssertNil(state.chest.balances[money.id])
        XCTAssertTrue(state.rewardChest!.use(id, amount: 2))
        state.quests.removeAll()
        state = try Backup.decode(Backup.encode(state))
        XCTAssertEqual(state.chest.balances[id], 2)
        state.rewardChest?.drops.removeAll { $0.tier == .rare && $0.categoryID == id }
        XCTAssertThrowsError(try Backup.encode(state))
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
        let options = CharacterOptions(domain: .physical, dailyDamage: 3, repeats: true)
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
        XCTAssertEqual(q.damageDealt, 3)
        XCTAssertEqual(q.xp, 0)
        Rules.complete(q.id, in: &state, now: tomorrow)
        state = try Backup.decode(Backup.encode(state))
        Rules.complete(q.id, in: &state, now: tomorrow.addingTimeInterval(30))
        XCTAssertEqual(state.quests.count, 1)
        XCTAssertEqual(state.quests.first?.completedAt, Rules.millis(tomorrow))
        XCTAssertEqual(state.quests.first?.character?.reward?.name, "Break")
    }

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
        XCTAssertEqual(s.chest.entries.count, 1)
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
        s.quests[0].deadline = Rules.deadline(day(1, 12), calendar: cal)
        Rules.advanceHealth(&s, now: day(2, 1), calendar: cal)
        XCTAssertEqual(s.domainHealth?.domains["Physical"]?.hp, 96)
        XCTAssertEqual(s.quests[0].damageDealt, 4)
        Rules.advanceHealth(&s, now: day(2, 8), calendar: cal)
        XCTAssertEqual(s.domainHealth?.domains["Physical"]?.hp, 100)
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
        XCTAssertEqual(reopened.quests.first?.character?.options.targets, [.financial])
        XCTAssertEqual(reopened.traits.map(\.name), ["Daily habits", "Daily habits 2"])
        let habit = try XCTUnwrap(reopened.traits.last?.habits.first)
        XCTAssertEqual(habit.id, "later")
        XCTAssertFalse(habit.due(on: now))
        XCTAssertTrue(habit.due(on: tomorrow))
    }

    func testClassQuestMigrationPreservesHistoryAndDamage() throws {
        var state = fixture()
        state.quests[0].damageTargets = [.physical, .financial]
        state.quests[0].damageDealt = 8
        var past = state.quests[0]
        past.id = "past"
        past.completedAt = 100
        state.quests.append(past)
        state = try Backup.decode(Backup.encode(state))
        state = try Backup.decode(Backup.encode(state))
        let active = try XCTUnwrap(state.quests.first(where: \.active))
        XCTAssertEqual(active.id, "q")
        XCTAssertEqual(active.damageTargets, [.physical, .financial])
        XCTAssertEqual(active.damageDealt, 8)
        XCTAssertEqual(active.deadline, past.deadline)
        XCTAssertEqual(active.character?.options.dailyDamage, 4)
        var edited = try XCTUnwrap(active.character?.options)
        edited.domain = .financial
        XCTAssertEqual(edited.targets, [.financial])
        XCTAssertTrue(edited.valid)
        XCTAssertTrue(active.classId.isEmpty && active.skillId.isEmpty)
        XCTAssertTrue(state.chest.entries.isEmpty)
        XCTAssertEqual(state.quests.first(where: { $0.id == "past" })?.completedAt, 100)
        Rules.complete(active.id, in: &state)
        Rules.complete(active.id, in: &state)
        XCTAssertEqual(state.chest.entries.count, 1)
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

    func testDailyDamageDoesNotStackAndFloorHasNoDebt() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        func noon(_ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 2, day: day, hour: 12))! }
        var state = fixture()
        state.quests[0].damageTargets = [.physical]
        state.domainHealth = DomainHealth(at: Rules.millis(noon(1)))
        state.domainHealth?.domains["Physical"]?.healing = 0
        Rules.advanceHealth(&state, now: noon(4), calendar: cal)
        XCTAssertEqual(state.reading(.physical).hp, 88)
        state.quests[0].rate = 100
        Rules.advanceHealth(&state, now: noon(6), calendar: cal)
        XCTAssertEqual(state.reading(.physical).hp, 5)
        state.quests = []
        state.domainHealth?.domains["Physical"]?.healing = 5
        Rules.advanceHealth(&state, now: noon(7), calendar: cal)
        XCTAssertEqual(state.reading(.physical).hp, 10)
        state.domainHealth?.domains["Physical"]?.hp = 0
        let legacy = try JSONEncoder().encode(state)
        XCTAssertEqual(try Backup.decode(legacy).reading(.physical).hp, 5)
    }

    func testRecoveryPrioritizesOverdueDamageToSelectedDomain() {
        var state = fixture()
        state.quests[0].damageTargets = [.physical]
        let now = Date()
        let urgent = Quest(title: "Urgent", classId: "c", skillId: "s", deadline: Rules.millis(now)-1,
                           xp: 100, rate: 10, noDamage: false, damageTargets: [.physical])
        state.quests.append(urgent)
        state.quests.append(.healing(.physical, title: "Rest", size: .medium, due: .distantPast))
        XCTAssertEqual(Rules.recommendedQuest(for: .physical, in: state, now: now)?.id, urgent.id)
        XCTAssertNil(Rules.recommendedQuest(for: .mental, in: state, now: now))
        state.quests[1].deadline = Rules.millis(now)+1000
        XCTAssertEqual(Rules.recommendedQuest(for: .physical, in: state, now: now)?.id, "q")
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
        XCTAssertNil(state.quests[0].damageDealt)
        XCTAssertNil(Rules.recommendedQuest(for: .financial, in: state))
        let habit = TraitHabit(name: "Read", domains: [.financial, .physical], recovery: 10)
        state.traits = [PersonalTrait(name: "Reader", habits: [habit])]
        XCTAssertNotNil(state.completeHabit(habit.id))
        let quest = Quest.healing(.financial, title: "Review", size: .large, due: now)
        state.quests.append(quest)
        Rules.complete(quest.id, in: &state)
        XCTAssertEqual(state.reading(.financial).hp, 64)
    }
}
