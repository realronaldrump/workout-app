import SwiftUI

struct ActiveSessionBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var sessionManager: WorkoutSessionManager
    @State private var showingDiscardAlert = false

    var body: some View {
        if let session = sessionManager.activeSession {
            let exerciseCount = session.exercises.count
            let setCount = session.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count }

            Button {
                sessionManager.isPresentingSessionUI = true
                Haptics.selection()
            } label: {
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    if case .failed = sessionManager.draftSaveState {
                        Text("Save needs attention")
                            .font(Theme.Typography.captionBold)
                            .foregroundStyle(Theme.Colors.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if dynamicTypeSize.isAccessibilitySize {
                        HStack(spacing: Theme.Spacing.sm) {
                            Text("Resume workout")
                                .font(Theme.Typography.subheadlineBold)
                                .foregroundStyle(Theme.Colors.accent)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.up")
                                .font(Theme.Iconography.mediumStrong)
                                .foregroundStyle(Theme.Colors.accent)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            sessionLabel(session, exerciseCount: exerciseCount, setCount: setCount, compact: false)
                            sessionLabel(session, exerciseCount: exerciseCount, setCount: setCount, compact: true)
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.sm)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(.rect)
                .softCard(cornerRadius: Theme.CornerRadius.large, elevation: 2)
            }
            .buttonStyle(AppInteractionButtonStyle())
            .disabled(sessionManager.isFinishing)
            .contextMenu {
                Button("Discard workout", systemImage: "trash", role: .destructive) {
                    showingDiscardAlert = true
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Active session, \(session.name)")
            .accessibilityValue("\(setCount) sets logged\(saveWarning)")
            .accessibilityHint("Resumes the workout. Touch and hold to discard it.")
            .accessibilityIdentifier("active-session-resume")
            .alert("Discard session?", isPresented: $showingDiscardAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Discard", role: .destructive) {
                    Task { await sessionManager.discardDraft() }
                }
            } message: {
                Text("This permanently deletes the in-progress session.")
            }
        }
    }

    private var saveWarning: String {
        if case .failed = sessionManager.draftSaveState { return ", save needs attention" }
        return ""
    }

    private func sessionLabel(
        _ session: ActiveWorkoutSession,
        exerciseCount: Int,
        setCount: Int,
        compact: Bool
    ) -> some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "chevron.up")
                .font(Theme.Iconography.mediumStrong)
                .foregroundStyle(Theme.Colors.onAccent)
                .frame(width: 34, height: 34)
                .background(Theme.accentGradient, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(session.name)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)
                if !compact {
                    Text("\(SharedFormatters.count(exerciseCount, "exercise")) · \(SharedFormatters.count(setCount, "set")) logged")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
            SessionDockClock(timer: sessionManager.restTimer, startDate: session.startedAt)
                .fixedSize()
        }
    }
}

/// Keep second-by-second updates local to the clock while the workout is minimized.
private struct SessionDockClock: View {
    @ObservedObject var timer: RestTimerState
    let startDate: Date

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            if timer.isActive {
                RestCountdownRing(timer: timer, tint: Theme.Colors.accent)
                    .frame(width: 24, height: 24)
                Text(SharedFormatters.elapsed(TimeInterval(timer.secondsRemaining)))
                    .foregroundStyle(Theme.Colors.accent)
                    .accessibilityLabel("Rest remaining")
            } else {
                LivePulseDot(color: Theme.Colors.success, size: 7)
                    .frame(width: 16, height: 16)
                Text(startDate, style: .timer)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityLabel("Elapsed time")
            }
        }
        .font(Theme.Typography.headline)
        .monospacedDigit()
    }
}

struct RestCountdownRing: View {
    @ObservedObject var timer: RestTimerState
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fraction = CGFloat(timer.secondsRemaining) / CGFloat(max(timer.currentTotal, 1))
        let line = StrokeStyle(lineWidth: 3, lineCap: .round)
        ZStack {
            Circle().stroke(Theme.Colors.panelStrong, style: line)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(tint, style: line)
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.85), value: fraction)
            Image(systemName: "timer")
                .font(Theme.Iconography.small)
                .foregroundStyle(tint)
        }
        .accessibilityHidden(true)
    }
}
