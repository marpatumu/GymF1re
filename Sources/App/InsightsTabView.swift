import Charts
import SwiftUI

struct InsightsTabView: View {
    enum ChartMetric: String, CaseIterable { case oneRM = "估算 1RM", tonnage = "单次容量" }

    @Bindable var store: AppStore
    @State private var selectedExerciseID: String? = nil
    @State private var metric: ChartMetric = .oneRM
    @State private var selectedWorkout: CompletedWorkout? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let snap = store.analytics
        let sortedWorkouts = store.database.workouts.sorted { $0.day > $1.day }
        let prID = selectedExerciseID ?? snap.personalRecords.first?.exerciseID

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                kpiBentoGrid(snap)
                TrainingHeatmap(cells: snap.heatmap, recordedDays: snap.recordedDays, selectedWorkout: $selectedWorkout)
                if let prID, !snap.personalRecords.isEmpty {
                    trendChartCard(exerciseID: prID, records: snap.personalRecords)
                }
                weeklySetsCard(snap)
                if !snap.personalRecords.isEmpty {
                    prHallCard(snap.personalRecords)
                }
                historyTimeline(sortedWorkouts)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background { AtmosphericBackdrop() }
        .navigationTitle("训练数据")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $selectedWorkout) { workout in
            WorkoutDetailSheet(workout: workout, store: store)
        }
    }

    private func kpiBentoGrid(_ snap: AnalyticsSnapshot) -> some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            kpiTile(icon: "flame.fill", title: "累计训练", value: "\(snap.totalWorkouts) 次", tint: EmberTheme.ember)
            kpiTile(icon: "bolt.fill", title: "当前连续", value: "\(snap.currentStreak) 练", tint: Color.orange)
            kpiTile(icon: "scalemass.fill", title: "近 30 天容量", value: WeightFormatter.tonnageString(fromHalfKg: snap.thirtyDayTonnageHalfKg), tint: Color(red: 56/255, green: 189/255, blue: 248/255))
            kpiTile(icon: "capsule.lefthalf.filled", title: "训练日补剂率", value: snap.trainingDaySupplementPercent.map { "\($0)%" } ?? "—", tint: Color(red: 52/255, green: 211/255, blue: 153/255))
        }
        .accessibilityIdentifier("insights-kpi-grid")
    }

    private func kpiTile(icon: String, title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .black).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .surfaceCard(padding: 14, radius: 22)
    }

    private func trendChartCard(exerciseID: String, records: [PersonalRecord]) -> some View {
        let points = AnalyticsEngine.trendPoints(for: exerciseID, in: store.database.workouts)
        let currentName = records.first { $0.exerciseID == exerciseID }?.exerciseName ?? ""

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("动作进步曲线").font(.headline.weight(.heavy))
                Spacer()
                Menu {
                    ForEach(records) { pr in
                        Button("\(pr.exerciseName)（\(pr.muscle.title)）") { selectedExerciseID = pr.exerciseID }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(currentName).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(EmberTheme.accentInk(scheme))
                }
            }

            Picker("指标", selection: $metric) {
                ForEach(ChartMetric.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if points.count >= 2 {
                Chart(points) { pt in
                    let yVal = metric == .oneRM ? Double(pt.estimatedOneRMHalfKg) / 2.0 : Double(pt.tonnageHalfKg) / 2.0
                    AreaMark(x: .value("日期", pt.day.short), y: .value(metric.rawValue, yVal))
                        .foregroundStyle(LinearGradient(colors: [EmberTheme.ember.opacity(0.32), Color.clear],
                                                        startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("日期", pt.day.short), y: .value(metric.rawValue, yVal))
                        .foregroundStyle(EmberTheme.ember)
                        .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("日期", pt.day.short), y: .value(metric.rawValue, yVal))
                        .foregroundStyle(EmberTheme.emberGlow)
                }
                .chartYAxisLabel(metric == .oneRM ? "kg" : "kg·次")
                .frame(height: 165)
            } else {
                Text("该动作记录达 2 次及以上后自动绘制进步曲线。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 16)
            }
        }
        .surfaceCard()
    }

    private func weeklySetsCard(_ snap: AnalyticsSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("最近四周每周练了多少组").font(.headline.weight(.heavy))
            Text("按周一到周日统计已保存的训练。只算勾选完成的组，热身组不计入。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Chart(Array(snap.weeklyCompletedSets.enumerated()), id: \.offset) { _, item in
                BarMark(x: .value("周", item.label), y: .value("组数", item.sets))
                    .foregroundStyle(EmberTheme.emberGradient)
                    .cornerRadius(7)
                    .annotation(position: .top) {
                        Text("\(item.sets)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
            }
            .frame(height: 135)
        }
        .surfaceCard()
    }

    private func prHallCard(_ records: [PersonalRecord]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("个人最佳 PR 榜").font(.headline.weight(.heavy))
            ForEach(records.prefix(8)) { pr in
                HStack(spacing: 10) {
                    Circle()
                        .fill(EmberTheme.muscleColor(pr.muscle, scheme: scheme))
                        .frame(width: 8, height: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pr.exerciseName).font(.subheadline.weight(.bold))
                        Text("\(pr.achievedOn.short) · 共练 \(pr.sessionCount) 次")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(WeightFormatter.kgString(fromHalfKg: pr.bestWeightHalfKg))
                            .font(.subheadline.weight(.black).monospacedDigit())
                        Text("e1RM \(WeightFormatter.kgString(fromHalfKg: pr.bestOneRMHalfKg))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(EmberTheme.accentInk(scheme))
                    }
                }
                if pr.id != records.prefix(8).last?.id { Divider() }
            }
        }
        .surfaceCard()
    }

    private func historyTimeline(_ workouts: [CompletedWorkout]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("训练历史").font(.title3.weight(.heavy))
                Spacer()
                Text("共 \(workouts.count) 次").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            if workouts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("还没有训练记录", systemImage: "flame")
                        .font(.headline)
                    Text("完成一次训练后，你的每组重量、PR 纪录与进步曲线都会自动沉淀在这里。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .surfaceCard()
            } else {
                ForEach(workouts.prefix(12)) { w in
                    Button {
                        selectedWorkout = w
                    } label: {
                        HStack(spacing: 12) {
                            VStack(spacing: 1) {
                                Text("\(w.day.dayNumber)")
                                    .font(.system(.title3, design: .rounded, weight: .black).monospacedDigit())
                                Text(w.day.weekdayTitle)
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(width: 44, height: 44)
                            .background(EmberTheme.elevated(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(w.displayTitle).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
                                Text("\(w.day.id) · \(w.totalCompletedSets) 组 · \(WeightFormatter.tonnageString(fromHalfKg: w.totalTonnageHalfKg))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .surfaceCard(padding: 13, radius: 20)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct TrainingHeatmap: View {
    let cells: [HeatmapCell]
    let recordedDays: Int
    @Binding var selectedWorkout: CompletedWorkout?
    @State private var selectedDay: Day?
    @Environment(\.colorScheme) private var scheme

    private var accent: Color {
        scheme == .dark ? Color(red: 1, green: 144/255, blue: 86/255) : EmberTheme.accentInk(scheme)
    }

    private var neutral: Color {
        scheme == .dark ? Color(red: 35/255, green: 38/255, blue: 48/255) : EmberTheme.elevated(scheme)
    }

    var body: some View {
        if let first = cells.first, let today = cells.last {
            let selection = cells.first { $0.day == selectedDay } ?? today
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            heading
                            Spacer(minLength: 6)
                            dateRange(first.day, today.day)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            heading
                            dateRange(first.day, today.day)
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(recordedDays)")
                            .font(.system(.title, design: .rounded, weight: .heavy))
                            .foregroundStyle(accent)
                        Text("天有训练记录").font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 0), count: 7), spacing: 0) {
                    ForEach(cells.prefix(7), id: \.day.weekday) { cell in
                        Text(cell.day.weekdayShort)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 5)
                            .accessibilityHidden(true)
                    }
                    ForEach(cells) { cell in
                        dateButton(cell, selected: cell.day == selection.day)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 13) {
                        trainingKey
                        otherKey
                    }
                    VStack(spacing: 6) {
                        trainingKey
                        otherKey
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)

                if let workout = selection.workout {
                    Button { selectedWorkout = workout } label: {
                        summary(selection)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("打开训练明细")
                    .accessibilityIdentifier("heatmap-workout-detail")
                } else {
                    summary(selection)
                }
            }
            .surfaceCard(padding: 16, radius: 26)
            .onChange(of: today.day) { _, _ in selectedDay = nil }
        }
    }

    private var heading: some View {
        Text("近期训练热力图").font(.title3.weight(.heavy))
    }

    private func dateRange(_ first: Day, _ last: Day) -> some View {
        Text("\(first.short) – \(last.short)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
    }

    private func dateButton(_ cell: HeatmapCell, selected: Bool) -> some View {
        Button {
            selectedDay = cell.day
        } label: {
            Text("\(cell.day.dayNumber)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(numberColor(cell.state))
                .frame(maxWidth: .infinity, minHeight: 38)
                .background { tile(cell.state).clipShape(RoundedRectangle(cornerRadius: 10)) }
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: 12).stroke(Color.primary, lineWidth: 1.7).padding(-1.8)
                    }
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(cell.day.short) \(cell.day.weekdayTitle)，\(cell.title)，\(detail(cell))")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("heatmap-day-\(cell.day.id)")
    }

    private func numberColor(_ state: DaySlotState) -> Color {
        switch state {
        case .completed: Color(red: 35/255, green: 16/255, blue: 5/255)
        case .partial:
            scheme == .dark
                ? Color(red: 1, green: 190/255, blue: 128/255)
                : Color(red: 131/255, green: 54/255, blue: 9/255)
        case .rest: Color.secondary
        case .inactive: Color.secondary
        default: Color.primary
        }
    }

    @ViewBuilder
    private func tile(_ state: DaySlotState) -> some View {
        switch state {
        case .completed:
            Color(red: 1, green: 113/255, blue: 61/255)
        case .partial:
            if scheme == .dark {
                Color(red: 89/255, green: 51/255, blue: 28/255)
            } else {
                Color(red: 1, green: 224/255, blue: 190/255)
            }
        case .missed:
            neutral.overlay {
                Canvas { context, size in
                    var stripes = Path()
                    for offset in stride(from: -size.height, to: size.width, by: 8) {
                        stripes.move(to: CGPoint(x: offset, y: size.height))
                        stripes.addLine(to: CGPoint(x: offset + size.height, y: 0))
                    }
                    context.stroke(stripes, with: .color(Color.primary.opacity(0.1)), lineWidth: 2.5)
                }
            }
        case .inactive:
            neutral.opacity(0.4)
        case .ready, .upcoming, .rest:
            neutral
        }
    }

    private var trainingKey: some View {
        HStack(spacing: 13) {
            legend(.completed, "完成")
            legend(.partial, "部分")
        }
    }

    private var otherKey: some View {
        HStack(spacing: 13) {
            legend(.rest, "休息")
            legend(.missed, "漏练")
        }
    }

    private func legend(_ state: DaySlotState, _ label: String) -> some View {
        HStack(spacing: 5) {
            tile(state).frame(width: 10, height: 10).clipShape(RoundedRectangle(cornerRadius: 3))
            Text(label)
        }
    }

    private func detail(_ cell: HeatmapCell) -> String {
        if let sets = cell.activeSets { return "进行中 · \(sets) 组" }
        if let workout = cell.workout { return "\(cell.state.title) · \(workout.totalCompletedSets) 组" }
        switch cell.state {
        case .rest: return "不计入训练"
        case .missed: return "漏练"
        case .inactive: return "暂无记录"
        default: return "待训练"
        }
    }

    private func summary(_ cell: HeatmapCell) -> some View {
        let date = Text("\(cell.day.short) \(cell.day.weekdayTitle)").foregroundStyle(.secondary)
        let title = Text(cell.title).fontWeight(.bold)
        let status = Text(detail(cell)).fontWeight(.bold).foregroundStyle(accent)
        return HStack(spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    date
                    title
                    Spacer(minLength: 0)
                    status
                }
                VStack(alignment: .leading, spacing: 4) {
                    date
                    title
                    status
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if cell.workout != nil {
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(accent)
            }
        }
        .font(.footnote)
        .padding(12)
        .frame(minHeight: 46)
        .background(neutral, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct WorkoutDetailSheet: View {
    let workout: CompletedWorkout
    let store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("日期", value: "\(workout.day.id) · \(workout.day.weekdayTitle)")
                    LabeledContent("完成组数", value: "\(workout.totalCompletedSets) 组")
                    LabeledContent("总训练容量", value: WeightFormatter.tonnageString(fromHalfKg: workout.totalTonnageHalfKg))
                    LabeledContent("训练耗时", value: "\(max(1, workout.durationSeconds / 60)) 分钟")
                } header: {
                    Text(workout.displayTitle)
                }

                ForEach(workout.exercises) { ex in
                    let shownSets = ex.muscle == .warmup ? ex.sets.filter(\.isCompleted) : ex.completedWorkingSets
                    Section {
                        ForEach(shownSets) { s in
                            HStack {
                                Text(ex.muscle == .warmup ? "热身第 \(s.index) 组" : "第 \(s.index) 组")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(ex.muscle == .warmup ? "\(s.reps) 次" : "\(WeightFormatter.kgString(fromHalfKg: s.weightHalfKg)) × \(s.reps) 次")
                                    .font(.subheadline.monospacedDigit())
                            }
                        }
                    } header: {
                        Text("\(ex.exerciseName)（\(ex.muscle.title)）")
                    }
                }
            }
            .navigationTitle("训练明细")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
