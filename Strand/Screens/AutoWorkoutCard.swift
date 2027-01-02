import SwiftUI
import StrandDesign
import StrandAnalytics

// MARK: - Auto-detected workout prompt (Today screen)
//
// A single, dismissible Today card that appears ONLY when the opt-in "Auto-detect workouts"
// toggle is on and `Repository.autoDetectCandidate()` finds a recent sustained-elevated HR
// window that isn't already saved and wasn't previously dismissed.
//
// It only ever SUGGESTS: tapping Save creates a manual-style "Workout" for the window (via the
// same manual-save path the edit sheet uses); the X dismisses it durably so it never re-prompts.
// Nothing is created automatically. Design-Reset compliant — a flat NoopCard using NoopMetrics /
// StrandPalette / StrandFont, no gold, matching the other Today cards.

struct AutoWorkoutCard: View {

    @EnvironmentObject var repo: Repository

    /// Whether the toggle is on. Read here too so the card disappears the instant it's switched off.
    @AppStorage(PuffinExperiment.autoDetectWorkoutsKey) private var autoDetectEnabled = false

    /// The current suggestion, loaded in `.task`. nil → nothing to show.
    @State private var candidate: DetectedWorkout?
    /// Hide immediately on Save/X without waiting for the next reload (avoids a flash of the old card).
    @State private var handledThisSession = false
    /// Guards the Save button while the write is in flight.
    @State private var saving = false

    var body: some View {
        Group {
            if autoDetectEnabled, !handledThisSession, let w = candidate {
                card(for: w)
            }
        }
        // Re-scan whenever the data refreshes (a sync bumps refreshSeq) or the toggle flips on.
        .task(id: AutoWorkoutLoadKey(seq: repo.refreshSeq, enabled: autoDetectEnabled)) {
            await reload()
        }
    }

    @ViewBuilder
    private func card(for w: DetectedWorkout) -> some View {
        NoopCard(tint: StrandPalette.accent) {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack(spacing: NoopMetrics.space2) {
                    Image(systemName: "figure.run")
                        .font(.system(size: 18))
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityHidden(true)
                    Text("Looks like a workout")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    Button {
                        dismiss(w)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                            .padding(NoopMetrics.space1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss this workout suggestion")
                }

                Text(promptText(w))
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: NoopMetrics.space3) {
                    Button {
                        save(w)
                    } label: {
                        Label("Save it", systemImage: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(StrandPalette.accent)
                    .disabled(saving)

                    Button("Not a workout") { dismiss(w) }
                        .buttonStyle(.bordered)
                        .disabled(saving)
                    Spacer()
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// "Looks like a workout [yesterday ]around 14:05–14:32 (avg HR 148, 27 min). Save it?"
    /// Three whole-phrase variants (today / yesterday / dated, #719) so translators see complete
    /// sentences rather than a stitched day-label fragment.
    private func promptText(_ w: DetectedWorkout) -> String {
        let startDate = Date(timeIntervalSince1970: TimeInterval(w.startSec))
        let start = Self.timeFmt.string(from: startDate)
        let end = Self.timeFmt.string(from: Date(timeIntervalSince1970: TimeInterval(w.endSec)))
        let cal = Calendar.current
        if cal.isDateInToday(startDate) {
            return String(localized: "Looks like a workout around \(start)-\(end) (avg HR \(w.avgBpm), \(w.durationMin) min). Save it?")
        }
        if cal.isDateInYesterday(startDate) {
            return String(localized: "Looks like a workout yesterday around \(start)-\(end) (avg HR \(w.avgBpm), \(w.durationMin) min). Save it?")
        }
        return String(localized: "Looks like a workout on \(Self.dateFmt.string(from: startDate)) around \(start)-\(end) (avg HR \(w.avgBpm), \(w.durationMin) min). Save it?")
    }

    private func reload() async {
        guard autoDetectEnabled else { candidate = nil; return }
        let next = await repo.autoDetectCandidate()
        // A fresh scan resets the session guard so a NEW window can surface after one is handled.
        if next != candidate { handledThisSession = false }
        candidate = next
    }

    private func save(_ w: DetectedWorkout) {
        saving = true
        handledThisSession = true
        Task {
            _ = await repo.saveDetectedWorkout(w)
            await repo.refresh()   // surfaces the new workout + drops it from re-suggestion
            saving = false
        }
    }

    private func dismiss(_ w: DetectedWorkout) {
        repo.dismissDetectedSuggestion(w)
        handledThisSession = true
        candidate = nil
    }

    /// HH:mm in the user's locale/timezone.
    /// #1821: routed through AppClock so the Clock format setting reaches this label. Was a `static
    /// let`, which would have frozen the reader's choice at first use until the app relaunched.
    private static var timeFmt: DateFormatter { AppClock.hourMinuteFormatter() }

    /// Localized medium date ("Jun 23, 2026") for a bout older than yesterday.
    private static let dateFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = AppLanguage.activeLocale
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()
}

/// Reload key: a new sync (seq) or a toggle flip re-runs detection.
private struct AutoWorkoutLoadKey: Equatable {
    let seq: Int
    let enabled: Bool
}

import WhoopStore
import WhoopProtocol

// Personal exercise summary. Reconstruct on demand, including days recorded before installation.
// Nothing is inserted into history until the wearer confirms a label.
private struct CapturedBout: Identifiable {
    let session: ExerciseSession
    let possibleTennis: Bool
    var id: Int { session.start }
    var window: DetectedWorkout {
        DetectedWorkout(startSec: id, endSec: session.end, avgBpm: Int(session.avgHR.rounded()),
                        peakBpm: session.peakHR, durationMin: (session.end - id) / 60)
    }

    func overlaps(_ rows: [WorkoutRow]) -> Bool {
        rows.contains { $0.startTs < session.end && id < $0.endTs }
    }

    func row(_ sport: String) -> WorkoutRow {
        WorkoutRow(startTs: id, endTs: session.end, sport: sport, source: "manual",
                   durationS: session.durationS, energyKcal: session.caloriesKcal,
                   avgHr: window.avgBpm, maxHr: session.peakHR, strain: session.strain,
                   distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
    }

    // A stop/start pattern can also be intervals or another court sport. Only ask a question.
    static func tennisHint(seconds: Int, mean: Double, peak: Int, motion: [Double]) -> Bool {
        guard seconds >= 1200, mean >= 115, peak >= 145, motion.count >= seconds * 3 / 4 else { return false }
        var quiet = false
        var rallies = 0
        for i in stride(from: 0, through: motion.count - 10, by: 10) {
            let intensity = motion[i..<(i + 10)].reduce(0, +) / 10
            if intensity < 0.17 { quiet = true }
            if intensity > 0.34 && quiet {
                rallies += 1
                quiet = false
            }
        }
        return rallies >= max(6, seconds / 240)
    }
}

struct CapturedWorkouts: View {
    let metric: DailyMetric
    @EnvironmentObject private var repo: Repository
    @StateObject private var profile = ProfileStore()
    @State private var bouts: [CapturedBout] = []
    @State private var preview: CapturedBout?
    @State private var saving = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: NoopMetrics.space2) {
            ForEach(bouts) { bout in
                Button { preview = bout } label: {
                    NoopCard(tint: StrandPalette.accent) {
                        HStack(spacing: NoopMetrics.space3) {
                            Image(systemName: bout.possibleTennis ? "figure.tennis" : "waveform.path.ecg")
                                .foregroundStyle(StrandPalette.accent)
                            VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                                Text(bout.possibleTennis ? "Possible tennis" : "Workout detected")
                                    .font(StrandFont.headline)
                                Text(summary(bout)).font(StrandFont.footnote)
                                Text("Avg \(bout.window.avgBpm) · Peak \(bout.session.peakHR) bpm")
                                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }.foregroundStyle(StrandPalette.textPrimary)
                    }
                }.buttonStyle(.plain)
            }
        }
        .task(id: "\(metric.day)-\(repo.refreshSeq)-\(metric.exerciseCount ?? 0)") { await load() }
        .sheet(item: $preview) { bout in
            NavigationStack {
                WorkoutDetailView(row: bout.row("Workout"))
                    .environmentObject(repo)
                    .safeAreaInset(edge: .bottom) {
                        VStack(spacing: NoopMetrics.space2) {
                            if bout.possibleTennis {
                                Text("Repeated bursts and pauses. Was this tennis?").font(StrandFont.footnote)
                            }
                            HStack {
                                Button(bout.possibleTennis ? "Save as Tennis" : "Save workout") { save(bout, sport: bout.possibleTennis ? "Tennis" : "Workout") }
                                    .buttonStyle(.borderedProminent)
                                Menu("More") {
                                    ForEach([bout.possibleTennis ? "Workout" : "Tennis", "Running", "Walking", "Cycling", "Strength Training"], id: \.self) { sport in
                                        Button("Save as \(sport)") { save(bout, sport: sport) }
                                    }
                                    Button("Not a workout") {
                                        repo.dismissDetectedSuggestion(bout.window)
                                        hide(bout)
                                    }
                                }.buttonStyle(.bordered)
                            }.disabled(saving)
                        }.padding(NoopMetrics.space3).frame(maxWidth: .infinity).background(.regularMaterial)
                    }
            }
            .interactiveDismissDisabled(saving)
            .alert("Couldn’t verify the saved workout", isPresented: $failed) {
                Button("OK") {}
            }
        }
    }

    private func summary(_ bout: CapturedBout) -> String {
        let fmt = AppClock.hourMinuteFormatter()
        let start = fmt.string(from: Date(timeIntervalSince1970: Double(bout.id)))
        let end = fmt.string(from: Date(timeIntervalSince1970: Double(bout.session.end)))
        return "\(start)–\(end) · \(bout.window.durationMin) min"
    }

    private func hide(_ bout: CapturedBout) {
        preview = nil
        bouts.removeAll { $0.id == bout.id }
    }

    private func save(_ bout: CapturedBout, sport: String) {
        guard !saving else { return }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            if !bout.overlaps(await repo.workoutRows()) {
                await repo.saveManualWorkout(bout.row(sport))
            }
            guard bout.overlaps(await repo.workoutRows()) else { failed = true; return }
            hide(bout)
            await repo.refresh()
        }
    }

    @MainActor private func load() async {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        guard let day = fmt.date(from: metric.day),
              let next = Calendar.current.date(byAdding: .day, value: 1, to: day) else { return }
        let start = Int(day.timeIntervalSince1970), end = Int(next.timeIntervalSince1970) - 1
        let hr = await repo.hrSamples(from: start, to: end, limit: 200_000)
        guard !Task.isCancelled else { return }
        let gravity = await repo.gravitySamplesUnion(from: start, to: end)
        guard !Task.isCancelled else { return }
        let user = UserProfile(weightKg: profile.weightKg, heightCm: profile.heightCm,
                               age: Double(profile.age), sex: profile.sex)
        let resting = metric.restingHr.map { Double($0) }
        let maximum = profile.effortHRmax
        let method = PuffinExperiment.effortMethod
        let results = await Task.detached(priority: .utility) { () -> [CapturedBout] in
            WorkoutDetector.detect(hr: hr, gravity: gravity, restingHR: resting, maxHR: maximum,
                                   age: user.age, profile: user, effortMethod: method).reversed().map { s in
                let samples = gravity.filter { $0.ts >= s.start && $0.ts <= s.end }
                let hint = CapturedBout.tennisHint(seconds: s.end - s.start, mean: s.avgHR, peak: s.peakHR,
                    motion: WorkoutDetector.activitySeries(samples).map(\.intensity))
                return CapturedBout(session: s, possibleTennis: hint)
            }
        }.value
        let rows = await repo.workoutRows()
        guard !Task.isCancelled else { return }
        bouts = results.filter { !$0.overlaps(rows) && repo.showCapturedWorkout($0.window) }
    }
}
