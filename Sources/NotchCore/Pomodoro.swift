import Foundation

public enum PomodoroPhase: String, Equatable {
    case focus, shortBreak, longBreak

    public var label: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Break"
        case .longBreak: "Long break"
        }
    }
}

public struct PomodoroStep: Equatable {
    public var phase: PomodoroPhase
    /// 1...rounds; counts focus sessions in the current set.
    public var round: Int
    public var duration: TimeInterval
}

public enum PomodoroRules {
    public static let focus: TimeInterval = 25 * 60
    public static let shortBreak: TimeInterval = 5 * 60
    public static let longBreak: TimeInterval = 15 * 60
    public static let rounds = 4

    public static let first = PomodoroStep(phase: .focus, round: 1, duration: focus)

    /// Focus → break → focus …, with a long break after every fourth focus session.
    public static func next(after step: PomodoroStep) -> PomodoroStep {
        switch step.phase {
        case .focus:
            return step.round >= rounds
                ? PomodoroStep(phase: .longBreak, round: step.round, duration: longBreak)
                : PomodoroStep(phase: .shortBreak, round: step.round, duration: shortBreak)
        case .shortBreak:
            return PomodoroStep(phase: .focus, round: step.round + 1, duration: focus)
        case .longBreak:
            return first
        }
    }
}
