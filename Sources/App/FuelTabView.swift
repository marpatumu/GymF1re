import SwiftUI

struct FuelTabView: View {
    @Bindable var store: AppStore
    @State private var selectedDay: Day = Day()
    @State private var overrideRestDay = false
    @State private var managingItems = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let enabledItems = store.database.supplements.filter(\.isEnabled).sorted { $0.sortOrder < $1.sortOrder }
        let isRest = store.scheduleEngine.isRestDay(selectedDay)
        let takenCount = enabledItems.filter { store.isSupplementTaken(itemID: $0.id, on: selectedDay) }.count
        let hasAnyLogsOnDay = takenCount > 0

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                weekRibbonCard
                summaryHeader(isRest: isRest, takenCount: takenCount, totalCount: enabledItems.count, hasLogs: hasAnyLogsOnDay)

                if isRest && !overrideRestDay && !hasAnyLogsOnDay {
                    restDayCard
                } else {
                    checklistSection(items: enabledItems)
                }

                if selectedDay != store.today {
                    Button("回到今天") {
                        selectedDay = store.today
                        overrideRestDay = false
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(EmberTheme.accentInk(scheme))
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background { AtmosphericBackdrop() }
        .navigationTitle("每日补剂")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    managingItems = true
                } label: {
                    Label("管理", systemImage: "slider.horizontal.3")
                }
                .accessibilityIdentifier("fuel-manage-button")
            }
        }
        .onAppear { selectedDay = store.today }
        .onChange(of: selectedDay) { _, _ in overrideRestDay = false }
        .sheet(isPresented: $managingItems) {
            SupplementManageSheet(store: store)
        }
    }

    private var weekRibbonCard: some View {
        let monday = selectedDay.monday
        let days = (0..<7).map { monday.adding($0) }

        return VStack(spacing: 12) {
            HStack {
                Button {
                    selectedDay = selectedDay.adding(-7)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)

                Spacer()
                VStack(spacing: 2) {
                    Text("\(days[0].short)–\(days[6].short)")
                        .font(.subheadline.weight(.heavy).monospacedDigit())
                    Text(monday == store.today.monday ? "本周 · 补剂与训练日同步" : "历史周")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()

                Button {
                    selectedDay = min(store.today, selectedDay.adding(7))
                } label: {
                    Image(systemName: "chevron.right").frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .disabled(monday.adding(7) > store.today)
            }

            HStack(spacing: 4) {
                ForEach(days) { d in
                    let isSelected = d == selectedDay
                    let isRest = store.scheduleEngine.isRestDay(d)
                    let hasDot = store.database.supplementLogs.contains { $0.day == d }
                    let isFuture = d > store.today
                    Button {
                        selectedDay = d
                    } label: {
                        VStack(spacing: 5) {
                            Text(d.weekdayShort)
                                .font(.caption2.weight(.semibold))
                            Text("\(d.dayNumber)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                            Circle()
                                .fill(isSelected ? Color.white : EmberTheme.ember)
                                .frame(width: 4.5, height: 4.5)
                                .opacity(hasDot ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 62)
                        .foregroundStyle(
                            isSelected ? Color.white : (isRest || isFuture ? Color.secondary.opacity(0.55) : Color.primary)
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? AnyShapeStyle(EmberTheme.emberGradient) : AnyShapeStyle(Color.clear))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                }
            }
        }
        .surfaceCard(padding: 14, radius: 24)
    }

    private func summaryHeader(isRest: Bool, takenCount: Int, totalCount: Int, hasLogs: Bool) -> some View {
        HStack(spacing: 10) {
            Text(selectedDay == store.today ? "今天 · \(selectedDay.weekdayTitle)" : "\(selectedDay.short) · \(selectedDay.weekdayTitle)")
                .font(.subheadline.weight(.bold))
            Spacer()
            if !isRest || overrideRestDay || hasLogs {
                EmberProgressRing(
                    progress: totalCount > 0 ? Double(takenCount) / Double(totalCount) : 0,
                    size: 20,
                    lineWidth: 3,
                    trackColor: Color.primary.opacity(0.12),
                    accent: EmberTheme.ember
                )
                Text("\(takenCount) / \(totalCount) 已服用")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                EmberBadge(text: "休息日同休", foreground: .secondary, background: EmberTheme.elevated(scheme))
            }
        }
    }

    private var restDayCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "moon.stars.fill")
                    .font(.title2)
                    .foregroundStyle(EmberTheme.accentInk(scheme))
                    .frame(width: 44, height: 44)
                    .background(EmberTheme.ember.opacity(0.15), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("休息日 · 无需服用补剂")
                        .font(.headline.weight(.bold))
                    Text(store.database.isTemporaryRest(selectedDay)
                         ? "今日已标记临时休息，补剂同步停喝，不计入执行率分母。"
                         : "已自动同步三练一休排期，休息日不计入执行率分母。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Button("今日仍要记录补剂") {
                overrideRestDay = true
            }
            .font(.caption.weight(.bold))
            .gymGlassButton(prominent: false)
        }
        .surfaceCard()
    }

    private func checklistSection(items: [SupplementItem]) -> some View {
        VStack(spacing: 12) {
            ForEach(items) { item in
                let taken = store.isSupplementTaken(itemID: item.id, on: selectedDay)
                Button {
                    store.toggleSupplement(item, on: selectedDay)
                } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(item.name)
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(Color.primary)
                                if taken {
                                    EmberBadge(text: "已服用", foreground: EmberTheme.accentInk(scheme), background: EmberTheme.ember.opacity(0.16))
                                }
                            }
                            if !item.dosageHint.isEmpty {
                                Text(item.dosageHint)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Image(systemName: taken ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(taken ? EmberTheme.ember : Color.secondary.opacity(0.45))
                    }
                    .surfaceCard(padding: 16, radius: 22)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(flexibility: .soft), trigger: taken)
                .accessibilityIdentifier("fuel-item-\(item.id)")
            }
            if items.isEmpty {
                Text("暂无启用的补剂项目，可点右上角管理新增。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .surfaceCard()
            }
        }
    }
}

private struct SupplementManageSheet: View {
    let store: AppStore
    @State private var newName = ""
    @State private var newHint = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(store.database.supplements.sorted { $0.sortOrder < $1.sortOrder }) { item in
                        Toggle(isOn: Binding(
                            get: { item.isEnabled },
                            set: { enabled in
                                var copy = item
                                copy.isEnabled = enabled
                                store.saveSupplementItem(copy)
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.headline)
                                if !item.dosageHint.isEmpty {
                                    Text(item.dosageHint).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .tint(EmberTheme.ember)
                    }
                } header: {
                    Text("已配置补剂")
                }

                Section {
                    TextField("补剂名称（如：鱼油 / 电解质）", text: $newName)
                    TextField("服用提示（选填，如：随餐 2 粒）", text: $newHint)
                    Button("添加补剂") {
                        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        let item = SupplementItem(
                            id: "custom-" + UUID().uuidString.prefix(8),
                            name: clean,
                            dosageHint: newHint.trimmingCharacters(in: .whitespacesAndNewlines),
                            isEnabled: true,
                            sortOrder: store.database.supplements.count
                        )
                        store.saveSupplementItem(item)
                        newName = ""
                        newHint = ""
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("新增项目")
                }
            }
            .navigationTitle("管理补剂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
