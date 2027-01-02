// Append to a Swift harness with CapturedBout and its analytics dependencies.
func checkCapturedWorkout() {
    let intervals: [Double] = (0..<1800).map { $0 % 60 < 30 ? 0.08 : 0.5 }
    func hint(_ samples: [Double], _ mean: Double = 130) -> Bool {
        CapturedBout.tennisHint(seconds: 1800, mean: mean, peak: 160, motion: samples)
    }
    precondition(hint(intervals))
    precondition(!hint(intervals, 90))
    precondition(!hint(Array(intervals.prefix(400))))
    precondition(!hint(Array(repeating: 0.5, count: 1800)))
    precondition(!hint(Array(repeating: 0.05, count: 1800)))
}
