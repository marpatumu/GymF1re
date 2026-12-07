import SwiftUI

struct PlanTabView: View {
    @Bindable var store: AppStore
    @State private var selectedPhase = 0
    @State private var selectedMuscleFilter: MuscleGroup? = nil
    @State private var expandedDay: Day? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let audit = FractionalVolumeAudit(phaseIndex: selectedPhase, scheduleMode: store.database.preferences.scheduleMode)
        let phase = MesocyclePhase(index: selectedPhase)
        let upcoming = store.scheduleEngine.upcomingSchedule(from: store.today, days: 12)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                mesocycleBlueprintCard(phase: phase, audit: audit)
                volumeScienceCard(audit: audit, phase: phase)
                upcomingScheduleSection(plans: upcoming)
                offlineLibrarySection
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background { AtmosphericBackdrop() }
        .navigationTitle("科学计划")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            selectedPhase = store.todayPlan.phaseIndex
        }
    }

    private func mesocycleBlueprintCard(phase: MesocyclePhase, audit: FractionalVolumeAudit) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ScientificProgram.programTitle)
                        .font(.headline.weight(.black))
                    Text(store.database.preferences.scheduleMode.title + " · 32 天完整 4 阶段中周期")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                EmberBadge(text: phase.rirTarget, foreground: EmberTheme.accentInk(scheme), background: EmberTheme.ember.opacity(0.16))
            }

            HStack(spacing: 8) {
                ForEach(MesocyclePhase.all) { item in
                    let isSelected = item.index == selectedPhase
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            selectedPhase = item.index
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Text(item.code)
                                .font(.caption2.monospaced().weight(.black))
                            Text(item.title)
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? AnyShapeStyle(EmberTheme.emberGradient) : AnyShapeStyle(EmberTheme.elevated(scheme)))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("\(phase.subtitle)：\(phase.guidance)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .surfaceCard()
        .accessibilityIdentifier("plan-mesocycle-card")
    }

    private func volumeScienceCard(audit: FractionalVolumeAudit, phase: MesocyclePhase) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("科学容量分布 · \(phase.code)")
                        .font(.headline.weight(.heavy))
                    Text("本阶段 \(audit.totalBlockSets) 组/轮 · 含主练 1.0 + 协同 0.5 分数计组")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                EmberBadge(text: "RP MAV 基准", foreground: .secondary, background: EmberTheme.elevated(scheme))
            }

            VStack(spacing: 11) {
                ForEach(audit.metrics) { m in
                    let color = EmberTheme.muscleColor(id: m.id, scheme: scheme)
                    let ratio = min(1, m.effectiveWeeklySets / max(1, m.mrv))
                    let mavStart = m.mavLow / max(1, m.mrv)
                    let mavWidth = max(0.06, (m.mavHigh - m.mavLow) / max(1, m.mrv))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(m.title).font(.caption.weight(.bold))
                            Spacer()
                            Text("\(m.formattedSets)/周")
                                .font(.caption.weight(.bold).monospacedDigit())
                            Text(m.zone.label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(m.zone == .optimal ? EmberTheme.accentInk(scheme) : Color.secondary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(EmberTheme.elevated(scheme))
                                Capsule()
                                    .fill(EmberTheme.ember.opacity(scheme == .dark ? 0.18 : 0.16))
                                    .frame(width: geo.size.width * mavWidth)
                                    .offset(x: geo.size.width * mavStart)
                                Capsule()
                                    .fill(color)
                                    .frame(width: max(8, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }

            Text("亮色底带为 RP 最佳自适应区间（MAV）。复合主项 8–10 次长休，孤立 12–15 次，腹肌 15–20 次，彻底消除旧版机械重复与垃圾容量。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .surfaceCard()
        .accessibilityIdentifier("plan-volume-audit")
    }

    private func upcomingScheduleSection(plans: [DayPlan]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("未来 12 天排期")
                .font(.title3.weight(.heavy))

            ForEach(plans) { item in
                let isToday = item.day == store.today
                let isExpanded = expandedDay == item.day
                let leadColor = item.template?.focusMuscles.first.map { EmberTheme.muscleColor($0, scheme: scheme) } ?? Color.secondary.opacity(0.35)

                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            expandedDay = isExpanded ? nil : item.day
                        }
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.day.weekdayTitle)
                                    .font(.subheadline.weight(.heavy))
                                    .foregroundStyle(isToday ? EmberTheme.accentInk(scheme) : Color.primary)
                                Text(item.day.short)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 48, alignment: .leading)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(item.template?.title ?? (item.completedWorkout?.title ?? "休息恢复 · 补剂同休"))
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Color.primary)
                                    if isToday {
                                        EmberBadge(text: "今天", foreground: .white, background: EmberTheme.ember)
                                    }
                                }
                                HStack(spacing: 6) {
                                    Text(item.state.title)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    if let tmpl = item.template {
                                        Text("· \(MesocyclePhase(index: tmpl.phaseIndex).code) \(tmpl.track) · \(tmpl.totalSets) 组")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        Divider()
                        if let tmpl = item.template {
                            ForEach(tmpl.exercises) { planned in
                                if let def = ScientificProgram.exercise(planned.exerciseID) {
                                    HStack {
                                        Text(def.name).font(.footnote.weight(.semibold))
                                        Spacer()
                                        Text("\(planned.sets)×\(planned.reps) · 休\(WeightFormatter.restLabel(planned.restSeconds))")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } else {
                            Text("主动恢复日，补剂已同步暂停。").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 14)
                .padding(.vertical, 12)
                .background(EmberTheme.card(scheme).opacity(scheme == .dark ? 0.86 : 0.95),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(isToday ? EmberTheme.ember : leadColor.opacity(0.75))
                        .frame(width: 3.5)
                        .padding(.vertical, 12)
                        .padding(.leading, 4)
                        .allowsHitTesting(false)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(isToday ? AnyShapeStyle(EmberTheme.ember.opacity(0.55)) : AnyShapeStyle(EmberTheme.rimGradient(scheme)),
                                      lineWidth: isToday ? 1.2 : 0.75)
                        .allowsHitTesting(false)
                )
            }
        }
    }

    private var offlineLibrarySection: some View {
        let filtered = ScientificProgram.exercises.filter { selectedMuscleFilter == nil || $0.muscle == selectedMuscleFilter }
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("离线动作视频库")
                    .font(.title3.weight(.heavy))
                Spacer()
                Text("\(filtered.count) / 26 动作")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "全部", muscle: nil)
                    ForEach(MuscleGroup.allCases) { m in
                        filterChip(title: m.title, muscle: m)
                    }
                }
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(filtered) { def in
                    Button {
                        store.openVideo(exerciseID: def.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            OfflinePosterView(exerciseID: def.id, catalog: store.mediaCatalog, width: 150, height: 96, cornerRadius: 14)
                                .frame(maxWidth: .infinity)
                            Text(def.name)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            HStack(spacing: 4) {
                                Text(def.muscle.title)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(EmberTheme.muscleColor(def.muscle, scheme: scheme))
                                Text("· \(def.role)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .surfaceCard(padding: 10, radius: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func filterChip(title: String, muscle: MuscleGroup?) -> some View {
        let active = selectedMuscleFilter == muscle
        return Button(title) {
            withAnimation(.easeInOut(duration: 0.18)) { selectedMuscleFilter = muscle }
        }
        .font(.caption.weight(.bold))
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .foregroundStyle(active ? Color.white : Color.primary)
        .background(active ? AnyShapeStyle(EmberTheme.ember) : AnyShapeStyle(EmberTheme.card(scheme)), in: Capsule())
        .overlay(Capsule().strokeBorder(EmberTheme.hairline(scheme), lineWidth: 0.75).allowsHitTesting(false))
        .buttonStyle(.plain)
    }
}
