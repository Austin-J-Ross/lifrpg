import SwiftUI

struct FetchDraft {
    var enabled: Bool
    var items: [FetchItem]
    init(_ list: FetchList? = nil) {
        enabled = list != nil
        items = list?.items ?? [FetchItem()]
    }
    var list: FetchList? {
        guard enabled else { return nil }
        return FetchList(items: items.map { item in
            var copy = item
            copy.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.acquired = min(copy.acquired, copy.needed)
            return copy
        })
    }
    var valid: Bool { list?.valid != false }
}

struct FetchFields: View {
    @Binding var draft: FetchDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $draft.enabled) {
                Label("Fetch quest", systemImage: "cart")
            }.tint(Domain.physical.meterColor).accessibilityIdentifier("fetchToggle")
            if draft.enabled {
                Text("Collect every item to finish. No due date or late damage.")
                    .font(.footnote).foregroundStyle(RPGTheme.muted)
                ForEach($draft.items) { $item in
                    HStack(spacing: 4) {
                        TextField("Item name", text: $item.name)
                            .frame(minHeight: 44)
                        Text("×\(item.needed)").monospacedDigit().font(.subheadline)
                        Stepper("Quantity for \(item.name)", value: $item.needed, in: 1...999)
                            .labelsHidden().fixedSize()
                        if draft.items.count > 1 {
                            Button { [id = item.id] in
                                draft.items.removeAll { $0.id == id }
                            } label: {
                                Image(systemName: "minus.circle").frame(width: 38, height: 44)
                            }.accessibilityLabel("Remove \(item.name)").foregroundStyle(RPGTheme.damage)
                        }
                    }
                    if item.name.count > 90 { Text("Use up to 90 characters.").font(.caption).foregroundStyle(RPGTheme.damage) }
                    Divider()
                }
                Button("Add item", systemImage: "plus") { draft.items.append(FetchItem()) }
                    .frame(minHeight: 44)
            }
        }.buttonStyle(.borderless)
    }
}

struct FetchIcon: View {
    let symbol: String
    let tint: Color
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title3.bold()).foregroundStyle(tint)
                .frame(width: 34, height: 34).background(tint.opacity(0.09), in: Circle())
            Image(systemName: "cart").font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Domain.physical.meterColor)
        }.frame(width: 44).accessibilityHidden(true)
    }
}

struct FetchChecklist: View {
    let list: FetchList
    let update: (String, Int) -> Void
    var body: some View {
        VStack(spacing: 0) {
            ForEach(list.items) { item in
                let obtained = item.acquired == item.needed
                Divider()
                HStack(spacing: 6) {
                    Button {
                        update(item.id, obtained ? 0 : item.needed)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: obtained ? "checkmark.square.fill" : "square")
                                .font(.title3).foregroundStyle(obtained ? Domain.physical.meterColor : RPGTheme.muted)
                            Text(item.name).strikethrough(obtained).multilineTextAlignment(.leading)
                                .foregroundStyle(obtained ? RPGTheme.muted : RPGTheme.ink)
                        }.frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).contentShape(Rectangle())
                    }.accessibilityLabel((obtained ? "Uncheck " : "Collect ") + item.name)
                    if item.needed > 1 {
                        Button { update(item.id, item.acquired - 1) } label: {
                            Image(systemName: "minus").frame(width: 40, height: 44)
                        }.disabled(item.acquired == 0).accessibilityLabel("Remove one \(item.name)")
                        Text("\(item.acquired)/\(item.needed)").font(.footnote.monospacedDigit())
                        Button { update(item.id, item.acquired + 1) } label: {
                            Image(systemName: "plus").frame(width: 40, height: 44)
                        }.disabled(obtained).accessibilityLabel("Add one \(item.name)")
                    }
                }.font(.subheadline)
            }
        }.buttonStyle(.borderless).tint(RPGTheme.gold)
    }
}

struct FetchQuestPanel<Detail: View>: View {
    @EnvironmentObject private var store: RPGStore
    let quest: Quest
    let list: FetchList
    let symbol: String
    let tint: Color
    let edit: () -> Void
    let complete: () -> Void
    @ViewBuilder let detail: () -> Detail
    @State private var expanded = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) { expanded.toggle() }
            } label: {
                HStack(alignment: .top, spacing: 6) {
                    FetchIcon(symbol: symbol, tint: tint)
                    VStack(alignment: .leading, spacing: 6) {
                        detail()
                        HStack {
                            Text(list.summary).foregroundStyle(Domain.physical.meterColor)
                            Spacer()
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        }
                    }.font(.caption).foregroundStyle(RPGTheme.muted)
                        .multilineTextAlignment(.leading).padding(.vertical, 4)
                }.padding(.leading, 5).padding(.trailing, 14).padding(.vertical, 9).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Fetch \(quest.title)")
                .accessibilityValue("\(quest.present.estimate.rawValue), \(quest.present.tier.rawValue) loot box, \(list.summary)" + (expanded ? ", expanded" : ", collapsed"))
            if expanded {
                VStack(spacing: 0) {
                    FetchChecklist(list: list) { id, count in
                        store.change { $0.setAcquired(questID: quest.id, itemID: id, quantity: count) }
                    }
                    Divider()
                    HStack {
                        Button("Edit quest", systemImage: "pencil", action: edit).frame(minHeight: 44)
                        Spacer()
                        if list.ready {
                            Button("Complete", systemImage: "checkmark", action: complete)
                                .frame(minHeight: 44).accessibilityLabel("Complete \(quest.title)")
                        }
                    }.font(.subheadline.bold()).buttonStyle(.borderless)
                }.padding(.horizontal, 14).padding(.bottom, 4)
            }
        }.metalPanel()
    }
}
