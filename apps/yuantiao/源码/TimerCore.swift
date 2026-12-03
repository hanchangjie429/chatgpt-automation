import Foundation

struct BreakClock {
    enum Stage: Equatable { case work, rest, snooze }
    static let intervals = [1, 15, 20, 30, 45, 60]
    private(set) var stage: Stage = .work
    private(set) var remaining: Double
    private(set) var interval: Int
    static let allowedRestSeconds = 5...600
    private(set) var restSeconds: Int
    private(set) var paused = false

    init(minutes: Int = 20, restSeconds: Int = 20) {
        self.restSeconds = Self.allowedRestSeconds.contains(restSeconds) ? restSeconds : 20
        interval = Self.intervals.contains(minutes) ? minutes : 20
        remaining = Double(interval * 60)
    }
    mutating func tick(_ seconds: Double, awake: Bool) {
        guard awake, !paused, seconds > 0, seconds <= 5 else { return }
        remaining = max(0, remaining - seconds)
        guard remaining == 0 else { return }
        switch stage {
        case .work, .snooze: takeBreak()
        case .rest: reset()
        }
    }
    mutating func changeInterval(_ minutes: Int) {
        guard Self.intervals.contains(minutes), interval != minutes else { return }
        interval = minutes
        if stage != .rest { reset() }
    }
    mutating func changeRestSeconds(_ seconds: Int) {
        guard Self.allowedRestSeconds.contains(seconds) else { return }
        restSeconds = seconds
    }
    mutating func togglePause() {
        paused.toggle()
        if paused && stage != .work { reset() }
    }
    mutating func takeBreak() {
        guard stage != .rest else { return }
        paused = false; stage = .rest; remaining = Double(restSeconds)
    }
    mutating func postpone() {
        guard stage == .rest else { return }
        stage = .snooze; remaining = 300
    }
    mutating func reset() {
        stage = .work; remaining = Double(interval * 60)
    }
}

