// Run alongside the personal Swift analytics harness.
func checkPersonalSleep() {
    let json = #"[{"start":1000,"end":15400,"stage":"deep"},{"start":15400,"end":19000,"stage":"wake"}]"#
    let updated = SleepWindowReclip.resumed(json, at: 16000, until: 19000)!
    let minutes = SleepStageTotals.minutes(fromStagesJSON: updated)!
    precondition(minutes.deep == 240 && minutes.asleep == 290 && minutes.awake == 10)
    precondition(minutes.light == 0 && minutes.rem == 0)
    precondition(SleepWindowReclip.resumedStart(updated) == 16000)
    precondition(SleepWindowReclip.resumed(updated, at: 15000, until: 19000) == nil)
    let undone = SleepWindowReclip.removingReturn(updated)
    precondition(SleepStageTotals.minutes(fromStagesJSON: undone)?.awake == 60)
    let daily = SleepStageTotals.dailyAggregateHonoringEdits(detected: [(1000, json)],
        edited: [1000: updated], onsetByStart: [1000: 1000])
    precondition(daily?.sleep.totalSleepMin == 290)
    let night = CachedSleepSession(startTs: 1000, endTs: 19000, efficiency: nil, restingHr: nil,
                                    avgHrv: 40, stagesJSON: json)
    let kept = ChargeBaselines.retainedNights([night,night], excluding: [], offset: 0)
    precondition(kept.count == 1)
    precondition(ChargeBaselines.retainedNights([night], excluding: [kept[0].day], offset: 0).isEmpty)
}
