import Foundation
import Observation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

@MainActor
@Observable
final class RestLiveActivityManager {
    private(set) var lastStatusNote: String = ""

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

    func startOrUpdate(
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
            exerciseName: exerciseName,
            setProgress: setProgress,
            startDate: startDate,
            endDate: endDate,
            totalSeconds: totalSeconds,
            isFinished: false
        )
        let content = ActivityContent(state: state, staleDate: endDate)

        let existing = Activity<GymF1reRestAttributes>.activities
        if let primary = existing.first(where: { $0.activityState == .active }) {
            let extras = existing.filter { $0.id != primary.id }
            Task {
                for extra in extras {
                    await extra.end(nil, dismissalPolicy: .immediate)
                }
                await primary.update(content)
            }
            lastStatusNote = "灵动岛倒计时同步中"
            return
        }

        Task {
            for stale in existing {
                await stale.end(nil, dismissalPolicy: .immediate)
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

    func finish(exerciseName: String, setProgress: String, totalSeconds: Int) {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return }
        let activities = Activity<GymF1reRestAttributes>.activities
        guard !activities.isEmpty else { return }
        let now = Date()
        let finalState = GymF1reRestAttributes.ContentState(
            exerciseName: exerciseName,
            setProgress: setProgress,
            startDate: now.addingTimeInterval(-TimeInterval(max(1, totalSeconds))),
            endDate: now,
            totalSeconds: totalSeconds,
            isFinished: true
        )
        let finalContent = ActivityContent(state: finalState, staleDate: now.addingTimeInterval(4))
        Task {
            for activity in activities {
                await activity.end(finalContent, dismissalPolicy: .after(now.addingTimeInterval(4)))
            }
        }
        lastStatusNote = "休息已结束"
        #endif
    }

    func stopImmediately() {
        #if canImport(ActivityKit) && os(iOS)
        guard !AppStore.isUITesting else { return }
        let activities = Activity<GymF1reRestAttributes>.activities
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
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
        Task {
            for activity in activities where activity.content.state.endDate <= now || activity.content.state.isFinished {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }
}
