import Foundation
import Observation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

@MainActor
@Observable
final class RestLiveActivityManager {
    private(set) var lastStatusNote: String = ""
    @ObservationIgnored private var operation: Task<Void, Never>?

    var isSupportedAndEnabled: Bool {
        #if canImport(ActivityKit) && os(iOS)
        return ActivityAuthorizationInfo().areActivitiesEnabled
        #else
        return false
        #endif
    }

    var activeCount: Int {
        #if canImport(ActivityKit) && os(iOS)
        return Activity<GymF1reRestAttributes>.activities.count
        #else
        return 0
        #endif
    }

    func activeOngoingActivityState() -> (workoutTitle: String, state: GymF1reRestAttributes.ContentState)? {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return nil }
        let now = Date()
        guard let act = Activity<GymF1reRestAttributes>.activities.first(where: {
            ($0.activityState == .active || $0.activityState == .stale)
                && !$0.content.state.isFinished
                && $0.content.state.endDate > now
        }) else {
            return nil
        }
        return (act.attributes.workoutTitle, act.content.state)
        #else
        return nil
        #endif
    }

    func startOrUpdate(
        sessionID: String,
        sourceExerciseLogID: String = "",
        isExerciseTransition: Bool = false,
        workoutTitle: String,
        exerciseName: String,
        setProgress: String,
        startDate: Date,
        endDate: Date,
        totalSeconds: Int
    ) {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            lastStatusNote = "系统设置中未开启实时活动"
            return
        }

        let state = GymF1reRestAttributes.ContentState(
            sessionID: sessionID,
            sourceExerciseLogID: sourceExerciseLogID,
            isExerciseTransition: isExerciseTransition,
            exerciseName: exerciseName,
            setProgress: setProgress,
            startDate: startDate,
            endDate: endDate,
            totalSeconds: totalSeconds,
            isFinished: false
        )
        let content = ActivityContent(state: state, staleDate: endDate)

        operation?.cancel()
        operation = Task {
            guard !Task.isCancelled else { return }
            let existing = Activity<GymF1reRestAttributes>.activities
            let primary = existing.first {
                $0.attributes.workoutTitle == workoutTitle && ($0.activityState == .active || $0.activityState == .stale)
            }
            for extra in existing where extra.id != primary?.id {
                guard !Task.isCancelled else { return }
                await extra.end(nil, dismissalPolicy: .immediate)
            }
            guard !Task.isCancelled, endDate > Date() else { return }
            if let primary {
                await primary.update(content)
                if !Task.isCancelled { lastStatusNote = "灵动岛倒计时同步中" }
                return
            }
            do {
                _ = try Activity.request(
                    attributes: GymF1reRestAttributes(workoutTitle: workoutTitle),
                    content: content,
                    pushType: nil
                )
                lastStatusNote = "灵动岛已启动"
            } catch {
                lastStatusNote = "未启动（\(error.localizedDescription)）"
            }
        }
        #endif
    }

    func finish(
        sessionID: String,
        sourceExerciseLogID: String = "",
        isExerciseTransition: Bool = false,
        exerciseName: String,
        setProgress: String,
        totalSeconds: Int
    ) {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return }
        operation?.cancel()
        let activities = Activity<GymF1reRestAttributes>.activities
        guard !activities.isEmpty else { return }
        let now = Date()
        let finalState = GymF1reRestAttributes.ContentState(
            sessionID: sessionID,
            sourceExerciseLogID: sourceExerciseLogID,
            isExerciseTransition: isExerciseTransition,
            exerciseName: exerciseName,
            setProgress: setProgress,
            startDate: now.addingTimeInterval(-TimeInterval(max(1, totalSeconds))),
            endDate: now,
            totalSeconds: totalSeconds,
            isFinished: true
        )
        let finalContent = ActivityContent(state: finalState, staleDate: nil)
        operation = Task {
            for activity in activities {
                guard !Task.isCancelled else { return }
                await activity.update(finalContent)
            }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            for activity in activities {
                guard !Task.isCancelled else { return }
                await activity.end(finalContent, dismissalPolicy: .immediate)
            }
        }
        lastStatusNote = "休息已结束"
        #endif
    }

    func stopImmediately() {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return }
        operation?.cancel()
        let activities = Activity<GymF1reRestAttributes>.activities
        operation = Task {
            for activity in activities {
                guard !Task.isCancelled else { return }
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        lastStatusNote = ""
        #endif
    }

    func cleanupStaleOnLaunch() {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return }
        let now = Date()
        let activities = Activity<GymF1reRestAttributes>.activities
        operation = Task {
            for activity in activities where activity.content.state.endDate <= now || activity.content.state.isFinished {
                guard !Task.isCancelled else { return }
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }
}
