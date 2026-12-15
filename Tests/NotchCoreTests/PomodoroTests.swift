import XCTest
@testable import NotchCore

final class PomodoroTests: XCTestCase {
    func testFullSet() {
        var step = PomodoroRules.first
        var phases: [String] = []
        for _ in 0..<9 {
            phases.append("\(step.phase.rawValue)\(step.round)")
            step = PomodoroRules.next(after: step)
        }
        XCTAssertEqual(phases, ["focus1", "shortBreak1", "focus2", "shortBreak2", "focus3", "shortBreak3", "focus4", "longBreak4", "focus1"])
    }

    func testDurations() {
        XCTAssertEqual(PomodoroRules.first.duration, 25 * 60)
        XCTAssertEqual(PomodoroRules.next(after: PomodoroRules.first).duration, 5 * 60)
        XCTAssertEqual(PomodoroRules.next(after: PomodoroStep(phase: .focus, round: 4, duration: 0)).duration, 15 * 60)
    }
}
