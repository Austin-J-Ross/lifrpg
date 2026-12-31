import AppIntents
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    @AppStorage("minimalHUD") private var minimalHUD = false

    var body: some View {
        List {
            Section {
                Toggle(isOn: $minimalHUD) {
                    Text("Minimal HUD")
                    Text("Show health rings in place of the portrait and bars.").font(.caption)
                }
                NavigationLink("Profile") { ProfileView() }
                NavigationLink("Completion sound") { SoundView() }
                NavigationLink("Check-in reminders") { CheckInReminderSettings() }
                NavigationLink("Badge settings") { BadgeSettingsView() }
            }.listRowBackground(RPGTheme.panel)
            Section("Data") {
                NavigationLink("Backups") { BackupView() }
                NavigationLink("Error log") { ErrorLogView() }
            }.listRowBackground(RPGTheme.panel)
        }.rpgPage().navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
    }
}

// The "Stamp build" phase in the Xcode project writes this file on every build.
struct BuildStamp {
    let number: String // Year, month and day, then the time.
    let date: Date

    static let current: BuildStamp? = {
        guard let url = Bundle.main.url(forResource: "BuildStamp", withExtension: "txt"),
              let lines = try? String(contentsOf: url, encoding: .utf8).split(separator: "\n"), lines.count == 2,
              let seconds = Double(lines[1]) else { return nil }
        return BuildStamp(number: String(lines[0]), date: Date(timeIntervalSince1970: seconds))
    }()
}

/// Newest first. About shows the first three.
struct ReleaseNote: Identifiable {
    let version, date: String
    let changes: [String]
    var id: String { version }

    static let recent = Array(all.prefix(3))
    static let all = [
        ReleaseNote(version: "1.5", date: "Dec 31, 2026", changes: [
            "Late quests no longer cost HP or MP.",
            "Give a quest financial damage instead: an amount that comes out of your monthly allowance if it’s late, once or every day. The Financial page shows what late quests took this month.",
            "Estimated time is now a slider from 10 minutes to 1 day, for quests, habits, training, healing and maintenance.",
            "Recurring sits above the due date when you create a quest."
        ]),
        ReleaseNote(version: "1.4", date: "Dec 31, 2026", changes: [
            "HP now comes from what you eat and how much you move over the last 28 days, once you log something. Quests and daily healing stop changing it.",
            "Build each meal on a 6 inch plate drawn to scale, with a slider and plus and minus buttons for each food. The i shows estimates.",
            "Log exercise by minutes and effort, and see what it does to HP before you save.",
            "Mark what hurts or that you’re sick. It locks part of the bar until you mark it better, and rest days don’t count against you.",
            "See HP, exercise and food for the last 28 days, and what 100 HP takes, on the Physical page."
        ]),
        ReleaseNote(version: "1.3", date: "Dec 31, 2026", changes: [
            "MP is now modelled from your sleep. The morning check-in records the night, and naps and caffeine count too.",
            "Check in three times a day on two scales: upset to happy, and fighting sleep to fully awake. Both move MP by a few points, and what you report is drawn against the model.",
            "The Mental page shows one MP bar and one line; the question mark opens the working behind it.",
            "Log caffeine from a shelf of drinks, and log any past night's sleep.",
            "See sleep by night and modelled MP through any day under Mental → Sleep and MP.",
            "Below 80 MP, Home suggests healing. About explains the model and what it can't do."
        ]),
        ReleaseNote(version: "1.2", date: "Dec 30, 2026", changes: [
            "Presents are now loot boxes. Each one gives a reward and has two chances at a bonus.",
            "Add small treats, like a piece of candy, with an optional daily limit. Any loot box can include one as a bonus.",
            "See the build number, build time and release notes in About."
        ]),
        ReleaseNote(version: "1.1", date: "Dec 30, 2026", changes: [
            "Rewards are now money, time or an item from your own wishlist. The ready-made treats are gone.",
            "Better tiers give more. Set the minimum and maximum under Reward table → Change ranges.",
            "Add, edit or remove anything in the reward table.",
            "Number keypads have a Done button, and Save moved to the top of the screen."
        ]),
        ReleaseNote(version: "1.0", date: "Dec 29, 2026", changes: [
            "Track assets and their maintenance.",
            "Add fetch quests, training quests and practices.",
            "Build traits from daily habits, and follow each class on its own dashboard.",
            "Collect rewards in the treasure chest.",
            "Track your monthly allowance, and record expenses with Siri and Shortcuts."
        ])
    ]
}

struct AboutView: View {
    var body: some View {
        List {
            Section {
                Text("LifeRPG").font(.custom("Georgia", size: 24, relativeTo: .title2)).foregroundStyle(RPGTheme.gold)
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    LabeledContent("Version", value: version)
                }
                if let build = BuildStamp.current {
                    LabeledContent("Build", value: build.number).textSelection(.enabled)
                    LabeledContent("Built", value: build.date.formatted(date: .abbreviated, time: .shortened))
                }
            }.listRowBackground(RPGTheme.panel)
            ForEach(ReleaseNote.recent) { note in
                Section {
                    ForEach(note.changes, id: \.self) { Text($0) }
                } header: { Text("New in \(note.version) · \(note.date)") }
            }.listRowBackground(RPGTheme.panel)
            Section("How MP is worked out") {
                Text("MP is a rough, qualitative reading, not a measurement of you. It comes from a published fatigue model rather than from how LifeRPG feels about your day, but the number is a rule of thumb and nothing here is a safety check.")
                Text("SAFTE (Hursh and others, 2004) carries a sleep reservoir. Being awake drains it, sleep refills it faster when your body clock favours sleep and when you are further behind, and the body clock adds a swing that peaks in the early evening. The score is its effectiveness, on 0 to 100.")
                Text("Caffeine uses the dose-response model of Ramakrishnan and others (2014), which hides part of the shortfall rather than filling it. How you feel is the part you report: mood, and how tired or alert you are, each moving MP by the amounts you set under Check-ins.")
                Text("80 and 70 MP are where Williamson and Feyer (2000) found 17 and 19 hours awake perform like a blood alcohol of 0.05% and 0.1%.")
            }.listRowBackground(RPGTheme.panel)
            Section("What the model can't do") {
                Text("A night you don't log is assumed to be your recent average, so missing days flatten the picture.")
                Text("Caffeine lands the moment you log it. A real drink takes 30 to 45 minutes to arrive, and the model was fitted to reaction-time lapses in people kept awake, not to everyday days.")
                Text("Grogginess after waking is switched off for naps under 25 minutes, following Brooks and Lack (2006), rather than applied to every waking as the model does.")
                Text("The reservoir moves slowly, so a run of short nights shows up as a few points, not a collapse. Sleep quality, alcohol, illness, caffeine tolerance, shift work and time zones are not modelled at all.")
                Text("It was not fitted to you, which is why the Sleep and MP graph marks what you reported against the modelled line. A gap that persists means the model has you wrong, or that you have stopped noticing your own state, which is what happens under a run of short nights.")
                Text("Nothing here is medical advice, and no number here should decide whether you drive, work or anything else that matters.")
            }.listRowBackground(RPGTheme.panel)
            Section("How HP is worked out") {
                Text("HP is a rough, qualitative reading, not a measurement of you. It averages a food score and an exercise score over your last 28 days. No published model covers both, so LifeRPG joins published parts, and the joins are its own.")
                Text("Exercise uses the activity points of Life’s Essential 8 from the American Heart Association, where 150 moderate minutes a week is full marks. Effort of 5 or 6 out of 10 counts once, 7 or more counts double, and less than 5 doesn’t count.")
                Text("Food uses the parts of the Healthy Eating Index 2020 that the five foods can show, scaled to 100. The 2023 energy equations of the US National Academies turn your age, sex, height and weight into daily amounts, for an inactive adult.")
                Text("An injury or illness locks a share of the bar, using Global Burden of Disease weights. The leg weights stand for every body part. Rest days while hurt or sick are left out of the exercise average.")
            }.listRowBackground(RPGTheme.panel)
            Section("What HP can’t do") {
                Text("It is a long-term score, not a daily readiness score, so it can’t tell you whether to train hard today.")
                Text("Each food stands for one typical item, so all bread counts as white bread and calories are estimates. Whole grains, dairy, fish, nuts, salt and types of fat are left out. Put a meat-free protein under meat.")
                Text("It scores the mix of food, not the amount. Calories and water are shown but don’t move HP, and neither does your weight.")
                Text("Days without a meal logged are skipped. Nothing here is medical advice.")
            }.listRowBackground(RPGTheme.panel)
            Section("Your progress") {
                Text("LifeRPG saves your progress on this device. The save is excluded from iPhone backups.")
                Text("Use Settings → Backups to export a separate copy or restore your progress.")
            }.listRowBackground(RPGTheme.panel)
        }.rpgPage().navigationTitle("About").navigationBarTitleDisplayMode(.inline)
    }
}

struct ProfileView: View {
    @EnvironmentObject var store: RPGStore
    @State private var profile = Profile()
    @State private var age = ""
    @State private var photo: PhotosPickerItem?
    @State private var editingAvatar = false
    @State private var photoError: String?
    @State private var saved = false
    var body: some View {
        Form {
            Section("Portrait") {
                HStack {
                    Spacer()
                    PortraitView(profile: profile, size: 120)
                    Spacer()
                }
                Button("Create portrait") { editingAvatar = true }
                    .sheet(isPresented: $editingAvatar) {
                        NavigationStack {
                            PortraitStudio(avatar: profile.avatar ?? Avatar(), action: "Apply") { avatar in
                                profile.avatar = avatar
                                profile.useIllustration = true
                                return true
                            }
                        }
                    }
                if profile.portrait != nil {
                    Toggle("Use illustration", isOn: Binding(get: { profile.useIllustration == true },
                                                           set: { profile.useIllustration = $0 }))
                }
                PhotosPicker("Choose photo", selection: $photo, matching: .images)
                if profile.portrait != nil { Button("Remove photo", role: .destructive) { profile.portrait = nil } }
                if let photoError { Text(photoError).foregroundStyle(.red) }
            }
            Section("Identity") {
                TextField("First name", text: $profile.firstName)
                TextField("Last name", text: $profile.lastName)
                LabeledContent("Age") {
                    TextField("Optional", text: $age).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
                TextField("Pronouns", text: $profile.pronouns)
                TextField("Location", text: $profile.location)
                TextField("Bio", text: $profile.bio, axis: .vertical)
            }
            Button("Save profile") {
                guard profile.firstName.count <= 40, profile.lastName.count <= 40,
                      profile.pronouns.count <= 40, profile.location.count <= 80, profile.bio.count <= 300 else {
                    store.error = "One or more profile fields exceed their length limit."; return
                }
                let value = age.trimmingCharacters(in: .whitespacesAndNewlines)
                guard value.isEmpty || (0...150).contains(Int(value) ?? -1) else {
                    store.error = "Enter an age between 0 and 150."; return
                }
                saved = store.change { state in
                    state.profile = profile
                    var physical = state.physical ?? PhysicalProfile()
                    physical.stats["age"] = value.isEmpty ? nil : value
                    state.physical = physical
                }
            }
        }
        .rpgPage()
        .navigationTitle("Profile")
        .onAppear { profile = store.state.profile; age = store.state.physical?.stats["age"] ?? "" }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                do {
                    guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { throw SaveError.invalid("Could not read photo.") }
                    let ratio = min(1, 900 / max(image.size.width, image.size.height))
                    let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
                    let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
                    guard let jpeg = resized.jpegData(compressionQuality: 0.7) else { throw SaveError.invalid("Could not resize photo.") }
                    profile.useIllustration = false
                    profile.portrait = "data:image/jpeg;base64," + jpeg.base64EncodedString()
                    photoError = nil
                } catch { photoError = error.localizedDescription }
            }
        }
        .alert("Profile saved", isPresented: $saved) { Button("OK", role: .cancel) {} }
    }
}
private struct DomainHealthSection: View {
    @EnvironmentObject private var store: RPGStore
    let domain: Domain
    @State private var editing = false
    @State private var amount = ""

    private var healing: Int? {
        guard let value = Int(amount), (0...100).contains(value) else { return nil }
        return value
    }

    var body: some View {
        let reading = store.state.reading(domain)
        Section {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    PointsBar(domain: domain, points: reading.hp)
                    Text("Healing applies at 7 a.m.")
                        .font(.subheadline).foregroundStyle(RPGTheme.muted)
                }.padding(16).metalPanel()
                VStack(alignment: .leading, spacing: 8) {
                    PanelHeading("Healing")
                    VStack(spacing: 0) {
                        Button {
                            amount = String(reading.healing)
                            editing = true
                        } label: {
                            StatRow(name: "Daily healing", value: "+\(reading.healing) \(domain.points)",
                                    icon: "cross.case", tint: domain.meterColor)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("dailyHealing")
                        .accessibilityLabel("Daily healing")
                        .accessibilityValue("\(reading.healing) \(domain.points)")
                        .alert("\(domain.rawValue) healing", isPresented: $editing) {
                            TextField("Points per day", text: $amount).keyboardType(.numberPad)
                            Button("Cancel", role: .cancel) {}
                            Button("Save") {
                                guard let healing else { return }
                                store.change { state in
                                    var health = state.domainHealth ?? DomainHealth(at: Rules.millis())
                                    health.domains[domain.rawValue, default: DomainReading()].healing = healing
                                    state.domainHealth = health
                                }
                            }.disabled(healing == nil)
                        } message: {
                            Text("Restore 0–100 \(domain.points) each day at 7 a.m. local time.")
                        }
                    }.padding(.horizontal, 14).metalPanel()
                }
            }
            .padding(.vertical, 4)
            .foregroundStyle(RPGTheme.ink)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
        .listRowSeparator(.hidden)
    }
}

enum StatsKind: String, CaseIterable {
    case physical, mental, life
    var domain: Domain { self == .life ? .financial : self == .physical ? .physical : .mental }
    var groups: [(String, [(String, String)])] {
        switch self {
        case .physical:
            return [("General", [("age","Age"),("sex","Sex"),("height","Height"),("weight","Weight")]),
                    ("Physical stats", [("sight","Sight"),("hearing","Hearing"),("speed","Speed"),("legStrength","Strength (legs)"),("armStrength","Strength (arms)"),("coreStrength","Strength (core)"),("endurance","Endurance"),("flexibility","Flexibility")])]
        case .mental:
            return [("Weekly activity average", [("sleep","Sleep"),("readingHours","Reading hours")]),
                    ("Mental stats", [("acuity","Acuity"),("focus","Focus"),("delayedRecall","Delayed recall"),("readingSpeed","Reading speed")]),
                    ("Personality · Big Five", [("extroversion","Extroversion"),("emotionalStability","Emotional stability"),("agreeableness","Agreeableness"),("conscientiousness","Conscientiousness"),("intellect","Intellect / Imagination")])]
        case .life:
            return [("Monthly cost targets", [("subscriptions","Subscriptions"),("food","Food"),("housing","Housing"),("utilities","Utilities"),("stuffFun","Stuff / Fun")]),
                    ("Home", [("clutter","Clutter"),("cleanliness","Cleanliness"),("maintenance","Maintenance"),("stock","Stock")])]
        }
    }
    var title: String { self == .life ? "Financial" : self == .physical ? "Physical stats" : "Mental stats" }
}
struct StatsView: View {
    @EnvironmentObject var store: RPGStore
    let kind: StatsKind
    @State private var editing = false
    @State private var draft: [String: String] = [:]
    @State private var logging = false
    @State private var logTitle = ""
    @State private var logMessage = ""
    @State private var sentiment = "neutral"
    @State private var section = "Head"
    @State private var units = "imperial"
    private let bodyParts = ["Head", "Torso", "Right arm", "Left arm", "Right leg", "Left leg"]
    var body: some View {
        List {
            if kind == .life {
                FinanceSections()
            } else {
                if kind == .mental && store.state.tracksMental { MentalPointsSection() }
                else if kind == .mental || !store.state.tracksPhysical { DomainHealthSection(domain: kind.domain) }
                if kind == .physical { PhysicalPointsSection() }
                if kind == .mental && !store.state.tracksMental { CheckInLinks() }
            }
            if kind == .physical {
                Section {
                    VStack(spacing: 12) {
                        PortraitView(profile: store.state.profile, size: 110).frame(maxWidth: .infinity)
                        Picker("Units", selection: $units) { Text("Imperial").tag("imperial"); Text("Metric").tag("metric") }
                            .pickerStyle(.segmented)
                            .onChange(of: units) { _, value in store.change { state in
                                var p = state.physical ?? PhysicalProfile(); p.units = value; state.physical = p
                            } }
                    }
                    .padding(16).metalPanel()
                    .padding(.vertical, 4)
                    .foregroundStyle(RPGTheme.ink)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
                .listRowSeparator(.hidden)
            }
            if kind == .life {
                Section {
                    DisclosureGroup("More stats") {
                        ForEach(kind.groups, id: \.0) { group in
                            DisclosureGroup(group.0) { statRows(group) }
                        }
                    }
                }.listRowBackground(RPGTheme.panel)
            } else {
                ForEach(kind.groups, id: \.0) { group in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            PanelHeading(group.0)
                            VStack(spacing: 0) { statRows(group) }.padding(.horizontal, 14).metalPanel()
                            if kind == .physical && group.0 == "General" {
                                Text("These set your food targets.").font(.footnote).foregroundStyle(RPGTheme.muted)
                            }
                        }
                        .padding(.vertical, 4)
                        .foregroundStyle(RPGTheme.ink)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
                    .listRowSeparator(.hidden)
                }
            }
            if kind != .life {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        PanelHeading("Status log")
                        VStack(spacing: 0) {
                            Button { logTitle = ""; logMessage = ""; logging = true } label: {
                                Label("Add log", systemImage: "plus").font(.subheadline.bold())
                                    .foregroundStyle(RPGTheme.gold)
                                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if kind == .physical {
                                ForEach(store.state.physical?.statuses ?? []) { log in
                                    Divider()
                                    logEntry(title: log.section, body: log.message,
                                             note: Rules.date(log.at).formatted(date: .abbreviated, time: .omitted))
                                }
                            } else {
                                ForEach(store.state.mental?.logs ?? []) { log in
                                    Divider()
                                    logEntry(title: log.title, body: log.description, note: log.sentiment)
                                }
                            }
                        }.padding(.horizontal, 14).metalPanel()
                    }
                    .padding(.vertical, 4)
                    .foregroundStyle(RPGTheme.ink)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
                .listRowSeparator(.hidden)
            }
        }
        .rpgPage()
        .id(kind.domain)
        .navigationTitle(kind.title)
        .onAppear { units = store.state.physical?.units ?? "imperial" }
        .sheet(isPresented: $editing) {
            NavigationStack {
                Form {
                    ForEach(draft.keys.sorted(), id: \.self) { key in
                        TextField(label(key), text: Binding(get: { draft[key] ?? "" }, set: { draft[key] = $0 }))
                            .keyboardType(kind == .life ? .decimalPad : .default)
                    }
                }
                .rpgPage()
                .navigationTitle("Edit stats")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { saveStats() } }
                }
            }
        }
        .sheet(isPresented: $logging) {
            NavigationStack {
                Form {
                    if kind == .physical {
                        Picker("Body section", selection: $section) { ForEach(bodyParts, id: \.self) { Text($0) } }
                    } else {
                        TextField("Title", text: $logTitle)
                        Picker("Sentiment", selection: $sentiment) { ForEach(["positive","negative","neutral"], id: \.self) { Text($0.capitalized) } }
                    }
                    TextField("Description", text: $logMessage, axis: .vertical)
                }
                .rpgPage()
                .navigationTitle("Add log")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { logging = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            guard logMessage.count <= 500, logTitle.count <= 90,
                                  kind == .physical ? !logMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : !logTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                                store.error = "Enter a valid log entry."; return
                            }
                            if store.change({ state in
                                if kind == .physical {
                                    var p = state.physical ?? PhysicalProfile()
                                    p.statuses.insert(BodyStatus(at: Rules.millis(), section: section, message: logMessage), at: 0); state.physical = p
                                } else {
                                    var p = state.mental ?? MentalProfile()
                                    p.logs.insert(MentalLog(at: Rules.millis(), title: logTitle, description: logMessage, sentiment: sentiment), at: 0); state.mental = p
                                }
                            }) { logging = false }
                        }
                    }
                }
            }
        }
    }
    @ViewBuilder private func statRows(_ group: (String, [(String, String)])) -> some View {
        if kind == .life {
            ForEach(group.1, id: \.0) { field in
                LabeledContent(field.1, value: display(field.0, currency: group.0 == "Monthly cost targets"))
            }
            Button("Edit \(group.0)") { beginEdit(group.1); editing = true }
        } else {
            ForEach(group.1, id: \.0) { field in
                StatRow(name: field.1, value: display(field.0, currency: false),
                        tint: kind.domain.meterColor, showsChevron: false)
                    .accessibilityIdentifier("stat." + field.0)
                Divider()
            }
            Button { beginEdit(group.1); editing = true } label: {
                Label("Edit \(group.0)", systemImage: "pencil").font(.subheadline.bold())
                    .foregroundStyle(RPGTheme.gold)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }

    private func logEntry(title: String, body: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.body.weight(.medium))
            Text(body).font(.subheadline).foregroundStyle(RPGTheme.muted)
            Text(note).font(.caption).foregroundStyle(RPGTheme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
    }

    private func label(_ key: String) -> String { kind.groups.flatMap { $0.1 }.first { $0.0 == key }?.1 ?? key }
    private func display(_ key: String, currency: Bool) -> String {
        if kind == .life {
            guard let value = store.state.life?[key] else { return "—" }
            return currency ? (Double(value) / 100).formatted(.currency(code: "USD")) : "\(value) HP total"
        }
        let value = kind == .physical ? store.state.physical?.stats[key] : store.state.mental?.stats[key]
        guard let value, !value.isEmpty else { return "—" }
        if kind == .physical && (key == "height" || key == "weight") { return StatUnits.display(value, height: key == "height", metric: units == "metric") }
        return value
    }
    private func beginEdit(_ fields: [(String, String)]) {
        draft = [:]
        for (key, _) in fields {
            if kind == .life {
                if let value = store.state.life?[key] {
                    let currency = kind.groups[0].1.contains { $0.0 == key }
                    draft[key] = currency ? String(format: "%.2f", Double(value) / 100) : String(value)
                } else { draft[key] = "" }
            } else { draft[key] = (kind == .physical ? store.state.physical?.stats[key] : store.state.mental?.stats[key]) ?? "" }
        }
    }
    private func saveStats() {
        if kind == .life {
            var values: [String: Int] = [:]
            for (key, raw) in draft where !raw.isEmpty {
                let currency = kind.groups[0].1.contains { $0.0 == key }
                guard raw.range(of: currency ? #"^\d+(\.\d{1,2})?$"# : #"^\d+$"#, options: .regularExpression) != nil,
                      let value = Double(raw), value.isFinite, value <= (currency ? 999_999_999.99 : 99_999_999_999) else {
                    store.error = "Enter a nonnegative value with the appropriate precision."; return
                }
                values[key] = Int((value * (currency ? 100 : 1)).rounded())
            }
            if store.change({ state in
                var life = state.life ?? [:]
                for key in draft.keys { life[key] = values[key] }
                state.life = life
            }) { editing = false }
        } else {
            guard draft.values.allSatisfy({ $0.count <= 80 }) else { store.error = "Stats can contain up to 80 characters."; return }
            if store.change({ state in
                let values = draft.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                if kind == .physical {
                    var p = state.physical ?? PhysicalProfile()
                    for (key, value) in values {
                        var stored = value
                        if (key == "height" || key == "weight"), Double(value.replacingOccurrences(of: ",", with: ".")) != nil {
                            let unit = key == "height" ? (units == "metric" ? "cm" : "in") : (units == "metric" ? "kg" : "lb")
                            stored += " " + unit
                        }
                        p.stats[key] = stored.isEmpty ? nil : stored
                    }
                    state.physical = p
                } else {
                    var p = state.mental ?? MentalProfile()
                    for (key, value) in values { p.stats[key] = value.isEmpty ? nil : value }
                    state.mental = p
                }
            }) { editing = false }
        }
    }
}
struct BadgeSettingsView: View {
    @EnvironmentObject var store: RPGStore
    @Environment(\.openURL) private var openURL
    var body: some View {
        Form {
            Text("The app icon badge shows your outstanding quest count.")
            Button("Request notification permission") { Task { await store.requestBadge() } }
            Button("Open iPhone settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }.rpgPage().navigationTitle("Badge settings")
    }
}
struct ErrorLogView: View {
    @EnvironmentObject var store: RPGStore
    var body: some View {
        List {
            if store.logs.isEmpty { Text("No errors recorded.").foregroundStyle(.secondary) }
            ForEach(store.logs) { entry in
                VStack(alignment: .leading) {
                    Text(entry.message)
                    Text(entry.at, format: .dateTime.month().day().hour().minute()).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .rpgPage()
        .navigationTitle("Error log")
        .toolbar { Button("Clear") { store.clearLogs() }.disabled(store.logs.isEmpty) }
    }
}

private struct ShortcutExporter: UIViewControllerRepresentable {
    let file: URL
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

struct SiriHelpView: View {
    @State private var exporting = false
    var body: some View {
        List {
            if let file = Bundle.main.url(forResource: "New Quest", withExtension: "shortcut"),
               Bundle.main.bundleIdentifier == "com.lifrpg.quest" {
                Section("“Siri, new quest”") {
                    Button("Save New Quest to Files", systemImage: "square.and.arrow.down") {
                        exporting = true
                    }
                    .sheet(isPresented: $exporting) { ShortcutExporter(file: file) }
                    Text("Save to On My iPhone. Open New Quest in Files and tap Add Shortcut. Keep the name New Quest. You only need to do this once.")
                    Text("Say “Siri, new quest” and give the title when asked.")
                }.listRowBackground(RPGTheme.panel)
            }
            Section("Try saying") {
                Label("“Siri, create a quest in LifeRPG”", systemImage: "scroll")
                Label("“Siri, LifeRPG quest time”", systemImage: "waveform")
                Label("“Siri, add a habit in LifeRPG”", systemImage: "arrow.clockwise")
                Label("“Siri, show my quests in LifeRPG”", systemImage: "list.bullet")
            }.listRowBackground(RPGTheme.panel)
            Section("Creating tasks") {
                Text("Siri creates a character quest due today. Shortcuts can specify a different date or size.")
                Text("Habits go into Daily habits unless you name a trait in Shortcuts. Only logged practice earns XP.")
                ShortcutsLink()
            }
            Section("Record Expense") {
                WalletInstructions()
            }
        }.rpgPage().navigationTitle("Siri & Shortcuts")
    }
}
