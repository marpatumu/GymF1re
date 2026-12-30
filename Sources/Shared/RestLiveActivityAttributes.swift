#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

public struct GymF1reRestAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var sessionID: String
        public var sourceExerciseLogID: String
        public var isExerciseTransition: Bool
        public var exerciseName: String
        public var setProgress: String
        public var startDate: Date
        public var endDate: Date
        public var totalSeconds: Int
        public var isFinished: Bool

        public init(
            sessionID: String = "",
            sourceExerciseLogID: String = "",
            isExerciseTransition: Bool = false,
            exerciseName: String,
            setProgress: String,
            startDate: Date,
            endDate: Date,
            totalSeconds: Int,
            isFinished: Bool = false
        ) {
            self.sessionID = sessionID
            self.sourceExerciseLogID = sourceExerciseLogID
            self.isExerciseTransition = isExerciseTransition
            self.exerciseName = exerciseName
            self.setProgress = setProgress
            self.startDate = startDate
            self.endDate = endDate
            self.totalSeconds = max(1, totalSeconds)
            self.isFinished = isFinished
        }

        public var timerRange: ClosedRange<Date> {
            startDate...max(startDate.addingTimeInterval(1), endDate)
        }
    }

    public var workoutTitle: String

    public init(workoutTitle: String) {
        self.workoutTitle = workoutTitle
    }
}
#endif
