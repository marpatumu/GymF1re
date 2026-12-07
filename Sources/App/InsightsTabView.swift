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
                heatmapCard(snap)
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

    private func heatmapCard(_ snap: AnalyticsSnapshot) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("近 28 天熔火热力")
                    .font(.headline.weight(.heavy))
                Spacer()
                if snap.currentStreak > 0 {
                    EmberBadge(text: "连续 \(snap.currentStreak) 练", icon: "flame.fill", foreground: .white, background: EmberTheme.ember)
                }
            }
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(snap.heatmap) { cell in
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(cellColor(cell.state))
                        .frame(height: 20)
                        .overlay {
                            if cell.day == store.today {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(EmberTheme.emberGlow, lineWidth: 1.5)
                                    .allowsHitTesting(false)
                            }
                        }
                }
            }
            HStack(spacing: 12) {
                legendDot(EmberTheme.ember, "已完成")
                legendDot(Color.orange.opacity(0.65), "部分")
                legendDot(EmberTheme.elevated(scheme), "休息/待练")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .surfaceCard()
    }

    private func cellColor(_ state: DaySlotState) -> Color {
        switch state {
        case .completed: EmberTheme.ember
        case .partial: Color.orange.opacity(0.65)
        case .missed: Color.secondary.opacity(0.22)
        case .rest, .ready, .upcoming, .inactive: EmberTheme.elevated(scheme)
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(color).frame(width: 10, height: 10)
            Text(label)
        }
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
            Text("四周完成正式组数").font(.headline.weight(.heavy))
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
                                Text(w.title).font(.subheadline.weight(.bold)).foregroundStyle(Color.primary)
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
                    Text(workout.title)
                }

                ForEach(workout.exercises) { ex in
                    Section {
                        ForEach(ex.completedWorkingSets) { s in
                            HStack {
                                Text("第 \(s.index) 组").font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(WeightFormatter.kgString(fromHalfKg: s.weightHalfKg)) × \(s.reps) 次")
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
