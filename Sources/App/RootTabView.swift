import SwiftUI

struct RootTabView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase

    private var showsBottomAccessory: Bool {
        store.restTimer.isRunning || store.database.activeWorkout != nil
    }

    var body: some View {
        ZStack {
            rootTabs
        }
        .tint(EmberTheme.ember)
        .preferredColorScheme(store.preferredColorScheme)
        .sheet(item: $store.celebrationRequest) { result in
            WorkoutSummarySheet(celebration: result, store: store)
        }
        .fullScreenCover(item: $store.videoRequest) { request in
            CinemaVideoSheet(
                exercise: request.exercise,
                mediaStore: store.mediaStore,
                defaultMuted: store.database.preferences.videoMutedByDefault,
                onClose: { store.videoRequest = nil }
            )
        }
        .alert(
            "历史数据保护提示",
            isPresented: Binding(
                get: { store.databaseRecoveryWarning != nil },
                set: { if !$0 { store.databaseRecoveryWarning = nil } }
            )
        ) {
            Button("我知道了", role: .cancel) { store.databaseRecoveryWarning = nil }
        } message: {
            Text(store.databaseRecoveryWarning ?? "")
        }
        .overlay(alignment: .top) {
            if let toast = store.toastMessage {
                toastPill(toast)
                    .padding(.top, 8)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.toastMessage)
        .onChange(of: store.restTimer.completedTick) { _, _ in
            store.showToast("休息结束，继续训练")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refreshDay() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            store.refreshDay()
        }
        .onOpenURL { url in
            if url.scheme == "gymf1re" {
                store.selectedTab = .train
            }
        }
    }

    @ViewBuilder
    private var rootTabs: some View {
        let base = TabView(selection: $store.selectedTab) {
            Tab(value: AppTab.train) {
                NavigationStack {
                    TrainTabView(store: store)
                }
            } label: {
                Label {
                    Text("训练")
                } icon: {
                    Image("LaunchMark").renderingMode(.template)
                }
            }
            Tab("计划", systemImage: "calendar.badge.clock", value: AppTab.plan) {
                NavigationStack {
                    PlanTabView(store: store)
                }
            }
            Tab("补剂", systemImage: "capsule.lefthalf.filled", value: AppTab.fuel) {
                NavigationStack {
                    FuelTabView(store: store)
                }
            }
            Tab("数据", systemImage: "chart.xyaxis.line", value: AppTab.insights) {
                NavigationStack {
                    InsightsTabView(store: store)
                }
            }
        }

        if #available(iOS 26.0, *) {
            if showsBottomAccessory {
                base
                    .tabBarMinimizeBehavior(.onScrollDown)
                    .tabViewBottomAccessory {
                        LiquidBottomAccessory(store: store)
                    }
            } else {
                base
                    .tabBarMinimizeBehavior(.onScrollDown)
            }
        } else {
            base.safeAreaInset(edge: .bottom, spacing: 0) {
                if showsBottomAccessory {
                    LiquidBottomAccessory(store: store)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 56)
                }
            }
        }
    }

    private func toastPill(_ message: String) -> some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlassCapsule(tint: EmberTheme.ember, interactive: false)
            .accessibilityIdentifier("gym-toast")
    }
}

private struct LiquidBottomAccessory: View {
    let store: AppStore
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if store.restTimer.isRunning {
            restAccessory
        } else if let active = store.database.activeWorkout {
            activeSessionAccessory(active)
        }
    }

    private var restAccessory: some View {
        let timer = store.restTimer
        let urgent = timer.remainingSeconds <= 10
        let ringColor = urgent ? Color.yellow : EmberTheme.ember

        return HStack(spacing: 10) {
            ZStack {
                EmberProgressRing(
                    progress: timer.remainingFraction,
                    size: 28,
                    lineWidth: 3.2,
                    trackColor: Color.primary.opacity(0.14),
                    accent: ringColor
                )
                Image(systemName: "timer")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(ringColor)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(timer.exerciseName ?? "组间休息")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(timer.formattedRemaining)
                    .font(.system(.subheadline, design: .rounded, weight: .black).monospacedDigit())
                    .foregroundStyle(urgent ? Color.orange : EmberTheme.accentInk(scheme))
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button("-15s") { timer.adjust(by: -15) }
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                    .buttonStyle(.plain)

                Button("+15s") { timer.adjust(by: 15) }
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                    .buttonStyle(.plain)

                Button { timer.stop() } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("跳过组间休息")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .accessibilityIdentifier("liquid-rest-accessory")
    }

    private func activeSessionAccessory(_ active: ActiveWorkout) -> some View {
        HStack(spacing: 10) {
            EmberProgressRing(
                progress: active.progress,
                size: 26,
                lineWidth: 3,
                trackColor: Color.primary.opacity(0.14),
                accent: EmberTheme.ember
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(active.displayTitle)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                Text("\(active.completedSetsCount)/\(active.totalTargetSets) 组 · \(WeightFormatter.tonnageString(fromHalfKg: active.totalTonnageHalfKg))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button(active.completedSetsCount >= active.totalTargetSets ? "完成" : "保存") {
                store.finishActiveWorkout()
            }
            .font(.caption.weight(.bold))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .foregroundStyle(Color.white)
            .background(EmberTheme.ember, in: Capsule())
            .buttonStyle(.plain)
            .disabled(active.completedSetsCount == 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .accessibilityIdentifier("liquid-active-accessory")
    }
}
