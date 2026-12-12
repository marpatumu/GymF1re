import SwiftUI

struct PlanTabView: View {
    @Bindable var store: AppStore
    @State private var showingLibrary = false
    @State private var selectedMuscleFilter: MuscleGroup? = nil
    @State private var expandedDay: Day? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 12) {
            Picker("计划内容", selection: $showingLibrary) {
                Text("动作排期").tag(false)
                Text("动作视频库").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 18)

            ScrollView {
                if showingLibrary {
                    offlineLibrarySection
                } else {
                    upcomingScheduleSection(plans: store.scheduleEngine.upcomingSchedule(from: store.today, days: 12))
                }
            }
            .contentMargins(.horizontal, 18, for: .scrollContent)
            .contentMargins(.bottom, 36, for: .scrollContent)
            .id(showingLibrary)
        }
        .background { AtmosphericBackdrop() }
        .navigationTitle("训练计划")
        .navigationBarTitleDisplayMode(.large)
    }

    private func upcomingScheduleSection(plans: [DayPlan]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("从今天起 12 天")
                .font(.title3.weight(.heavy))
                .accessibilityIdentifier("plan-schedule-heading")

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
                                    Text(item.displayTitle)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Color.primary)
                                    if isToday {
                                        EmberBadge(text: "今天", foreground: .white, background: EmberTheme.ember)
                                    }
                                }
                                HStack(spacing: 6) {
                                    if let workout = item.completedWorkout {
                                        Text("\(item.state.title) · 已练 \(workout.totalCompletedSets) 组")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    } else if let tmpl = item.template {
                                        Text("\(tmpl.exercises.count) 个动作 · \(tmpl.totalSets) 组")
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
                        if let workout = item.completedWorkout {
                            ForEach(workout.exercises) { exercise in
                                HStack {
                                    Text(exercise.exerciseName)
                                    Spacer()
                                    Text("已练 \(exercise.completedWorkingSets.count) 组").foregroundStyle(.secondary)
                                }
                                .font(.footnote)
                            }
                        } else if let tmpl = item.template {
                            ForEach(tmpl.exercises) { planned in
                                if let def = ScientificProgram.exercise(planned.exerciseID) {
                                    Button {
                                        store.openVideo(exerciseID: def.id)
                                    } label: {
                                        HStack {
                                            Text(def.name).font(.footnote.weight(.semibold))
                                            Spacer()
                                            Text("\(planned.sets) 组 × \(planned.reps) 次")
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                            Image(systemName: "play.circle").foregroundStyle(EmberTheme.accentInk(scheme))
                                        }
                                        .frame(minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityHint("播放动作视频")
                                }
                            }
                        } else {
                            Text("当天没有安排训练。").font(.footnote).foregroundStyle(.secondary)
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
                Text("离线视频")
                    .font(.title3.weight(.heavy))
                Spacer()
                Text("\(filtered.count) / \(ScientificProgram.exercises.count) 个动作")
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
                            GeometryReader { bounds in
                                OfflinePosterView(exerciseID: def.id, catalog: store.mediaCatalog,
                                                  width: bounds.size.width, height: 96, cornerRadius: 14)
                            }
                            .frame(height: 96)
                            Text(def.name)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.primary)
                                .lineLimit(2, reservesSpace: true)
                            Text(def.muscle.title)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(EmberTheme.muscleColor(def.muscle, scheme: scheme))
                        }
                        .surfaceCard(padding: 10, radius: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("library-video-\(def.id)")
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
