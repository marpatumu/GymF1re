#if canImport(AppIntents) && canImport(ActivityKit) && os(iOS)
import ActivityKit
import AppIntents
import Foundation
import UserNotifications

@MainActor
public enum RestTimerIntentBridge {
    /// Returns true if the live app controller handled or explicitly rejected the session-scoped request.
    public static var onAdjust: (@MainActor (Int, String) -> Bool)?
    public static var onStop: (@MainActor (String) -> Bool)?
}

public struct AdjustRestTimerIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "调整组间休息"
    public static var description = IntentDescription("在灵动岛或锁屏延长或缩短当前组间休息倒计时。")
    public static var isDiscoverable: Bool = false

    @Parameter(title: "调整秒数")
    public var deltaSeconds: Int

    @Parameter(title: "计时会话")
    public var sessionID: String

    public init() {
        self.deltaSeconds = 15
        self.sessionID = ""
    }

    public init(deltaSeconds: Int, sessionID: String) {
        self.deltaSeconds = deltaSeconds
        self.sessionID = sessionID
    }

    public func perform() async throws -> some IntentResult {
        let handled = await MainActor.run {
            RestTimerIntentBridge.onAdjust?(deltaSeconds, sessionID) ?? false
        }
        if handled { return .result() }

        let now = Date()
        let activities = Activity<GymF1reRestAttributes>.activities
        guard let activity = activities.first(where: { act in
            (act.activityState == .active || act.activityState == .stale)
                && (sessionID.isEmpty || act.content.state.sessionID == sessionID)
        }) else {
            return .result()
        }
        let cur = activity.content.state
        guard !cur.isFinished, cur.endDate > now else { return .result() }

        let currentRemaining = max(1, Int(ceil(cur.endDate.timeIntervalSince(now))))
        let newRemaining = max(5, currentRemaining + deltaSeconds)
        let newEnd = now.addingTimeInterval(TimeInterval(newRemaining))
        let effectiveStart = min(cur.startDate, now)
        let newTotal = max(5, Int(ceil(newEnd.timeIntervalSince(effectiveStart))))
        let nextState = GymF1reRestAttributes.ContentState(
            sessionID: cur.sessionID,
            sourceExerciseLogID: cur.sourceExerciseLogID,
            isExerciseTransition: cur.isExerciseTransition,
            exerciseName: cur.exerciseName,
            setProgress: cur.setProgress,
            startDate: effectiveStart,
            endDate: newEnd,
            totalSeconds: newTotal,
            isFinished: false
        )
        await activity.update(ActivityContent(state: nextState, staleDate: newEnd))
        await Self.rescheduleFallbackNotification(at: newEnd, exerciseName: cur.exerciseName)
        return .result()
    }

    private static func rescheduleFallbackNotification(at deadline: Date, exerciseName: String) async {
        let center = UNUserNotificationCenter.current()
        let id = "gymf1re.rest-timer"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let delay = deadline.timeIntervalSinceNow
        guard delay > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "休息结束，继续训练"
        content.body = exerciseName
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

public struct StopRestTimerIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "跳过组间休息"
    public static var description = IntentDescription("立即结束当前组间休息倒计时。")
    public static var isDiscoverable: Bool = false

    @Parameter(title: "计时会话")
    public var sessionID: String

    public init() {
        self.sessionID = ""
    }

    public init(sessionID: String) {
        self.sessionID = sessionID
    }

    public func perform() async throws -> some IntentResult {
        let handled = await MainActor.run {
            RestTimerIntentBridge.onStop?(sessionID) ?? false
        }
        if handled { return .result() }

        let matching = Activity<GymF1reRestAttributes>.activities.filter { act in
            sessionID.isEmpty || act.content.state.sessionID == sessionID
        }
        guard !matching.isEmpty else { return .result() }

        let center = UNUserNotificationCenter.current()
        let id = "gymf1re.rest-timer"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
        for activity in matching {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
#endif
