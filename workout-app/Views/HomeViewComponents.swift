import SwiftUI

// MARK: - Weekly goal

/// Fixed dark backdrop keeps the illuminated rim readable in both appearances.
struct WeeklyGoalFace: View {
    let count: Int
    let goal: Int
    let streakWeeks: Int
    var isBreak = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var status: String {
        if isBreak { return "Planned break" }
        if count > goal { return "\(count - goal) over goal" }
        if count == goal { return "Goal reached" }
        return "\(SharedFormatters.count(goal - count, "session")) left"
    }

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                HStack(spacing: 6) {
                    Text("Weekly goal")
                        .font(Theme.Typography.calloutStrong)
                    Image(systemName: "chevron.right")
                        .font(Theme.Iconography.small)
                        .opacity(0.75)
                }
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("\(count)")
                        .font(Theme.Typography.posterNumber)
                        .contentTransition(.numericText(value: Double(count)))
                        .animation(reduceMotion ? nil : Theme.Animation.spring, value: count)
                    Text("/ \(goal)")
                        .font(Theme.Typography.metric)
                        .foregroundStyle(Color.white.opacity(0.7))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.56)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)

                Text(status)
                    .font(Theme.Typography.bodyBold)
                    .fixedSize(horizontal: false, vertical: true)

                if streakWeeks > 0 {
                    Label("\(streakWeeks)-week streak", systemImage: "flame.fill")
                        .labelStyle(.titleAndIcon)
                        .font(Theme.Typography.captionStrong)
                        .foregroundStyle(Color(red: 0.73, green: 0.84, blue: 1))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            if !typeSize.isAccessibilitySize {
                PlateSculpture(progress: Double(count) / Double(max(1, goal)))
                    .frame(minWidth: 100, maxWidth: 206, minHeight: 144, idealHeight: 167, maxHeight: 184)
                    .shadow(color: Color.black.opacity(0.27), radius: 8, x: 3, y: 8)
            }
        }
        .padding(.leading, Theme.Spacing.lg)
        .padding(.trailing, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.md)
        .foregroundStyle(.white)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) of \(goal) sessions this week. \(status)."
            + (streakWeeks == 0 ? "" : " \(SharedFormatters.count(streakWeeks, "week")) in a row with a workout."))
    }
}

struct WeeklyGoalBackdrop: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        shape
            .fill(LinearGradient(
                colors: [Color(red: 0.08, green: 0.14, blue: 0.26), Color(red: 0.03, green: 0.06, blue: 0.13)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            .overlay {
                shape.fill(RadialGradient(
                    colors: [Color(red: 0.18, green: 0.38, blue: 0.85).opacity(0.57), .clear],
                    center: UnitPoint(x: 0.88, y: 0.12), startRadius: 3, endRadius: 240
                ))
            }
            .overlay { shape.strokeBorder(.white.opacity(0.12), lineWidth: 1) }
            .shadow(color: Color.black.opacity(0.09), radius: 8, y: 5)
            .accessibilityHidden(true)
    }
}

/// No provisional session count while the imported and native histories merge.
struct TodayLoadingHero: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                ProgressView().tint(.white)
                Text("Loading workouts…")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, minHeight: 242)
            .background(WeeklyGoalBackdrop())
            SkeletonRect(height: Theme.Layout.primaryControlHeight, cornerRadius: Theme.CornerRadius.large)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading workouts")
    }
}

// MARK: - Today

struct TodayHero: View {
    let weeklyGoal: Int
    let streakWeeks: Int
    let weekStart: Date
    let workouts: [Workout]
    let isBreak: Bool
    let activeSession: ActiveWorkoutSession?
    let lastWorkout: Workout?
    let onPrimaryAction: () -> Void
    let onRepeatLast: (Workout) -> Void
    let onOpenWorkout: (Workout) -> Void
    let onOpenWeek: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            VStack(spacing: 0) {
                Button(action: onOpenWeek) {
                    WeeklyGoalFace(count: workouts.count, goal: weeklyGoal, streakWeeks: streakWeeks, isBreak: isBreak)
                }
                .buttonStyle(PressableCardButtonStyle())
                .accessibilityHint("Opens consistency details")
                .accessibilityIdentifier("today-weekly-goal")

                Rectangle()
                    .fill(.white.opacity(0.15))
                    .frame(height: 1)
                    .padding(.horizontal, Theme.Spacing.lg)
                    .accessibilityHidden(true)
                TrainingWeekStrip(weekStart: weekStart, workouts: workouts, onOpen: onOpenWorkout)
            }
            .background(WeeklyGoalBackdrop())

            primaryButton

            if activeSession == nil, let lastWorkout {
                repeatButton(lastWorkout)
            }
        }
    }

    private var primaryButton: some View {
        Button(action: onPrimaryAction) {
            Group {
                if let activeSession {
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
                        : AnyLayout(HStackLayout(spacing: Theme.Spacing.sm))
                    layout {
                        Label("Resume \(activeSession.name)", systemImage: "play.fill")
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(activeSession.startedAt, style: .timer)
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                } else {
                    Label("Start workout", systemImage: "play.fill")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(Theme.Typography.title4Bold)
            .padding(.vertical, Theme.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Theme.Layout.primaryControlHeight)
        }
        .buttonStyle(BrandPrimaryButtonStyle())
        .accessibilityLabel(activeSession.map { "Resume \($0.name)" } ?? "Start workout")
        .accessibilityHint(activeSession == nil ? "Opens workout setup" : "Returns to the active workout")
        .accessibilityIdentifier("today-start-workout")
    }

    private func repeatButton(_ workout: Workout) -> some View {
        let parts = SharedFormatters.workoutTitleParts(workout.name)
        return Button {
            Haptics.selection()
            onRepeatLast(workout)
        } label: {
            HStack(spacing: Theme.Spacing.md) {
                IconTile(systemImage: "arrow.counterclockwise", tint: Theme.Colors.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Repeat last workout")
                        .font(Theme.Typography.captionStrong)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Text(parts.title)
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.right")
                    .font(Theme.Iconography.mediumStrong)
                    .foregroundStyle(Theme.Colors.accent)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, 10)
            .softCard(cornerRadius: Theme.CornerRadius.large)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityLabel("Repeat last workout: \(workout.name)")
        .accessibilityHint("Starts this workout again")
    }
}

// MARK: - Training days

/// One tap opens a single session. Two-a-days get a choice of sessions instead.
struct TrainingWeekStrip: View {
    let weekStart: Date
    let workouts: [Workout]
    let onOpen: (Workout) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: workouts) { calendar.startOfDay(for: $0.date) }
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        ViewThatFits(in: .horizontal) {
            days(dates, grouped: grouped)
            VStack(spacing: Theme.Spacing.sm) {
                days(Array(dates.prefix(4)), grouped: grouped)
                days(Array(dates.dropFirst(4)), grouped: grouped)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, Theme.Spacing.sm)
    }

    private func days(_ dates: [Date], grouped: [Date: [Workout]]) -> some View {
        HStack(spacing: 0) {
            ForEach(dates, id: \.self) { date in
                day(date, sessions: grouped[Calendar.current.startOfDay(for: date)] ?? [])
            }
        }
    }

    @ViewBuilder
    private func day(_ date: Date, sessions: [Workout]) -> some View {
        let title = date.formatted(.dateTime.weekday(.wide).month().day())
        let summary = SharedFormatters.count(sessions.count, "workout")
        if sessions.count > 1 {
            Menu {
                ForEach(sessions) { session in
                    Button {
                        onOpen(session)
                    } label: {
                        Text(session.name)
                        Text(session.date, style: .time)
                    }
                }
            } label: {
                mark(date, count: sessions.count)
            }
            .accessibilityLabel("\(title), \(summary)")
            .accessibilityHint("Choose a workout")
        } else if let session = sessions.first {
            Button { onOpen(session) } label: {
                mark(date, count: 1)
            }
            .buttonStyle(AppInteractionButtonStyle())
            .accessibilityLabel("\(title), \(session.name)")
            .accessibilityHint("Opens workout details")
            .accessibilityIdentifier("today-logged-day")
        } else {
            mark(date, count: 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(title), no workouts")
        }
    }

    private func mark(_ date: Date, count: Int) -> some View {
        let today = Calendar.current.isDateInToday(date)
        let logged = count > 0
        let diameter: CGFloat = typeSize.isAccessibilitySize ? 48 : 32
        return VStack(spacing: 4) {
            Text(date.formatted(.dateTime.weekday(.narrow)))
                .font(Theme.Typography.captionStrong)
                .foregroundStyle(.white.opacity(today ? 1 : 0.72))
            ZStack {
                Circle()
                    .fill(logged ? Color(red: 0.66, green: 0.86, blue: 1) : Color.clear)
                    .overlay {
                        if today { Circle().strokeBorder(.white, lineWidth: 1.5) }
                    }
                if logged {
                    Group {
                        if count > 1 {
                            Text("×\(count)").font(Theme.Typography.captionBold)
                                .minimumScaleFactor(0.65).lineLimit(1)
                        } else {
                            Image(systemName: "checkmark").font(Theme.Iconography.mediumStrong)
                        }
                    }
                    .foregroundStyle(Color(red: 0.05, green: 0.12, blue: 0.24))
                } else {
                    Text(date.formatted(.dateTime.day()))
                        .font(Theme.Typography.footnoteStrong)
                        .foregroundStyle(.white.opacity(today ? 1 : 0.83))
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                }
            }
            .frame(width: diameter, height: diameter)
        }
        .frame(minWidth: max(44, diameter + 4), maxWidth: .infinity, minHeight: 56)
        .contentShape(.rect)
    }
}

// MARK: - Week Rack

/// One week on the rack: its sessions as plates, oldest week first.
struct RackWeek: Identifiable, Hashable {
    let weekStart: Date
    let plates: [LoadedPlate]
    let isBreak: Bool

    var id: Date { weekStart }
}

/// Every recent week as a short stack of plates against the weekly goal line.
/// The selected week shows its sessions in plate colors; tap a week to select it.
struct WeekRackChart: View {
    let weeks: [RackWeek]
    let goal: Int
    let selectedWeekStart: Date?
    let onSelect: (Date) -> Void

    private let plateHeight: CGFloat = 7
    private let plateGap: CGFloat = 2
    private let columnWidth: CGFloat = 29
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var levels: Int {
        // Keep at least four levels so every column clears the minimum tap height.
        max(goal, weeks.map(\.plates.count).max() ?? 0, 4)
    }

    private var stackHeight: CGFloat {
        CGFloat(levels) * (plateHeight + plateGap)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(weeks) { week in
                        column(week)
                            .id(week.weekStart)
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.sm)
                .background(alignment: .top) {
                    goalLine
                        .padding(.top, Theme.Spacing.sm + stackHeight - CGFloat(goal) * (plateHeight + plateGap) + plateGap / 2 - 0.5)
                }
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.trailing)
            .onChange(of: selectedWeekStart) { _, next in
                guard let next else { return }
                withAnimation(reduceMotion ? nil : Theme.Animation.smooth) {
                    proxy.scrollTo(next, anchor: .center)
                }
            }
        }
    }

    private var goalLine: some View {
        HorizontalRule()
            .stroke(Theme.Colors.decorativeSubtle, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func column(_ week: RackWeek) -> some View {
        let isSelected = selectedWeekStart.map { Calendar.current.isDate($0, inSameDayAs: week.weekStart) } ?? false
        let metGoal = week.plates.count >= goal
        let neutral = metGoal ? Theme.Colors.textSecondary : Theme.Colors.decorativeSubtle

        return Button {
            Haptics.selection()
            onSelect(week.weekStart)
        } label: {
            VStack(spacing: Theme.Spacing.sm) {
                VStack(spacing: plateGap) {
                    Spacer(minLength: 0)
                    if week.plates.isEmpty {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .strokeBorder(
                                Theme.Colors.decorativeSubtle,
                                style: StrokeStyle(lineWidth: 1, dash: week.isBreak ? [2, 2] : [])
                            )
                            .frame(height: plateHeight)
                    } else {
                        ForEach(week.plates.reversed()) { plate in
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(isSelected ? plate.category.color : neutral)
                                .overlay {
                                    if isSelected && plate.category == .conditioning {
                                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                                            .strokeBorder(Theme.Colors.decorativeSubtle, lineWidth: 1)
                                    }
                                }
                                .frame(height: plateHeight)
                        }
                    }
                }
                .frame(width: columnWidth, height: stackHeight)

                Rectangle()
                    .fill(isSelected ? Theme.Colors.accent : Color.clear)
                    .frame(width: columnWidth, height: 3)

                Text(monthLabel(for: week) ?? " ")
                    .font(Theme.Typography.caption2)
                    .foregroundStyle(Theme.Colors.textTertiary)
                    .fixedSize()
                    .frame(width: columnWidth, alignment: .leading)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .frame(minWidth: Theme.Layout.minimumTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(PressableCardButtonStyle())
        .accessibilityIdentifier(week.weekStart == weeks.last?.weekStart ? "today-current-week" : "today-past-week")
        .accessibilityLabel(accessibilityLabel(for: week))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Labels the first week of each month so the rack reads like a calendar.
    private func monthLabel(for week: RackWeek) -> String? {
        let calendar = Calendar.current
        let isFirstColumn = weeks.first?.weekStart == week.weekStart
        guard let weekEnd = calendar.date(byAdding: .day, value: 6, to: week.weekStart) else { return nil }
        let startsMonth = calendar.component(.month, from: week.weekStart) != calendar.component(.month, from: weekEnd)
            || calendar.component(.day, from: week.weekStart) == 1
        guard isFirstColumn || startsMonth else { return nil }
        return weekEnd.formatted(.dateTime.month(.abbreviated))
    }

    private func accessibilityLabel(for week: RackWeek) -> String {
        let start = week.weekStart.formatted(.dateTime.month(.wide).day())
        if week.isBreak && week.plates.isEmpty { return "Week of \(start), planned break" }
        return "Week of \(start), \(SharedFormatters.count(week.plates.count, "session"))"
    }
}

/// A single horizontal line through the middle of its frame, for dashed rules.
struct HorizontalRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

// MARK: - Week Stats

/// Four numbers for the selected week, each opening its detail.
struct WeekStatsRow: View {
    let bucket: HomeWeekBucket?
    let onMetricTap: (WorkoutMetricDetailKind) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let hasWorkouts = !(bucket?.workouts.isEmpty ?? true)
        let sessionsLabel = bucket?.workouts.count == 1 ? "session" : "sessions"
        let setsLabel = bucket?.setsValue == "1" ? "set" : "sets"
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.md))
            : AnyLayout(StatColumns())

        layout {
            stat(bucket?.sessionsValue ?? "0", label: sessionsLabel, kind: .sessions, id: "home-summary-sessions", enabled: hasWorkouts)
            stat(bucket?.volumeValue ?? "--", label: "lbs lifted", kind: .totalVolume, id: "home-summary-totalVolume", enabled: hasWorkouts)
            stat(bucket?.setsValue ?? "--", label: setsLabel, kind: .totalSets, id: "home-summary-totalSets", enabled: hasWorkouts)
            stat(bucket?.averageDurationValue ?? "--", label: "avg length", kind: .averageDuration, id: "home-summary-averageDuration", enabled: hasWorkouts)
        }
        .padding(.vertical, Theme.Spacing.lg)
        .padding(.horizontal, Theme.Spacing.md)
        .softCard()
    }

    private func stat(_ value: String, label: String, kind: WorkoutMetricDetailKind, id: String, enabled: Bool) -> some View {
        Button {
            Haptics.selection()
            onMetricTap(kind)
        } label: {
            DisplayStat(value: value, label: label, valueFont: Theme.Typography.number, tint: enabled ? Theme.Colors.accent : Theme.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Spacing.xs)
                .contentShape(.rect)
        }
        .buttonStyle(PressableCardButtonStyle())
        .disabled(!enabled)
        .accessibilityIdentifier(id)
        .accessibilityHint(enabled ? "Opens details" : "")
    }
}

// MARK: - Health Status

/// One quiet line about Apple Health: a dot that is green when data is fresh.
struct SyncStatusPill: View {
    let text: String
    let isActive: Bool
    var isSyncing = false

    var body: some View {
        HStack(spacing: 6) {
            if isSyncing {
                LivePulseDot(color: Theme.Colors.success, size: 6)
                    .frame(width: 10, height: 10)
            } else {
                Circle()
                    .fill(isActive ? Theme.Colors.success : Theme.Colors.decorativeSubtle)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(Theme.Typography.captionStrong)
                .foregroundStyle(Theme.Colors.textSecondary)
                .lineLimit(1)
        }
        .frame(minHeight: Theme.Layout.minimumTapTarget)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Apple Health: \(text)")
    }
}

// MARK: - Workout Row

/// A training-log line: date in the margin, what and where, how long, and a repeat.
struct HomeWorkoutRow: View {
    let workout: Workout
    let exerciseCount: Int
    var category: PlateCategory?
    var showsRule = true
    let onRepeat: () -> Void
    let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let parts = SharedFormatters.workoutTitleParts(workout.name)
        HStack(alignment: .center, spacing: Theme.Spacing.md) {
            Button(action: onTap) {
                HStack(alignment: .center, spacing: Theme.Spacing.md) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        WorkoutDateBadge(date: workout.date, category: category)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        if dynamicTypeSize.isAccessibilitySize {
                            Text(workout.date.formatted(date: .abbreviated, time: .omitted))
                                .font(Theme.Typography.subheadlineStrong)
                                .foregroundStyle(Theme.Colors.accent)
                        }
                        Text(parts.title)
                            .font(Theme.Typography.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                        if let place = parts.place {
                            Text(place)
                                .font(Theme.Typography.subheadline)
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                        Text("\(workout.duration) · \(SharedFormatters.count(exerciseCount, "exercise"))")
                            .font(Theme.Typography.footnote)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressableCardButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "\(workout.name), \(workout.date.formatted(date: .abbreviated, time: .shortened)), "
                    + "\(workout.duration), \(SharedFormatters.count(exerciseCount, "exercise"))"
            )
            .accessibilityHint("Opens workout details")

            Button {
                Haptics.selection()
                onRepeat()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(Theme.Typography.subheadlineBold)
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(width: 36, height: 36)
                    .background(Theme.Colors.accentTint, in: Circle())
                    .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                    .contentShape(Circle())
            }
            .buttonStyle(AppInteractionButtonStyle())
            .accessibilityLabel("Repeat \(workout.name)")
        }
        .ledgerRow(showsRule: showsRule)
    }
}

// MARK: - Week Bucket

struct HomeWeekBucket: Identifiable {
    let weekStart: Date
    let referenceDate: Date
    let workouts: [Workout]
    let exerciseCounts: [UUID: Int]
    let stats: WorkoutStats
    let trackedDayCount: Int
    let excludedDayCount: Int

    var id: Date { weekStart }

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 1
        calendar.minimumDaysInFirstWeek = 1
        return calendar
    }

    private var currentWeekStart: Date {
        SharedFormatters.startOfWeekSunday(for: referenceDate)
    }

    private var weekOffset: Int {
        let days = calendar.dateComponents([.day], from: weekStart, to: currentWeekStart).day ?? 0
        return max(0, days / 7)
    }

    var isCurrentWeek: Bool {
        calendar.isDate(weekStart, inSameDayAs: currentWeekStart)
    }

    var displayEnd: Date {
        let naturalEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        return min(naturalEnd, referenceDate)
    }

    var title: String {
        switch weekOffset {
        case 0:
            return "This week"
        case 1:
            return "Last week"
        default:
            return "Week of \(weekStart.formatted(Date.FormatStyle().month(.abbreviated).day()))"
        }
    }

    var rangeLabel: String {
        let start = weekStart.formatted(Date.FormatStyle().month(.abbreviated).day())
        let end = displayEnd.formatted(Date.FormatStyle().month(.abbreviated).day())
        return "\(start) – \(end)"
    }

    var sessionsValue: String {
        "\(stats.totalWorkouts)"
    }

    var eligibleDayCount: Int {
        max(trackedDayCount - excludedDayCount, 0)
    }

    var isFullyExcused: Bool {
        eligibleDayCount == 0
    }

    var isSavedBreakWeek: Bool {
        workouts.isEmpty && isFullyExcused
    }

    var volumeValue: String {
        stats.totalWorkouts == 0 ? "--" : SharedFormatters.volumeCompact(stats.totalVolume)
    }

    var setsValue: String {
        stats.totalWorkouts == 0 ? "--" : "\(stats.totalSets)"
    }

    var averageDurationValue: String {
        guard !workouts.isEmpty else { return "--" }
        let totalMinutes = workouts.reduce(0) { $0 + $1.estimatedDurationMinutes() }
        return SharedFormatters.durationMinutes(
            Double(totalMinutes) / Double(workouts.count)
        )
    }

    var statusLabel: String {
        if isSavedBreakWeek {
            return "Planned break"
        }
        if stats.totalWorkouts == 0 {
            return isCurrentWeek ? "Nothing logged yet" : "No sessions"
        }
        return SharedFormatters.count(stats.totalWorkouts, "session")
    }
}

// MARK: - Destination Row

/// A place to go next, listed like an index entry.
struct ExploreRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var icon: String?
    let title: String
    let subtitle: String
    var showsRule = true

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            if !typeSize.isAccessibilitySize, let icon {
                IconTile(systemImage: icon, tint: Theme.Colors.accent, size: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Theme.Typography.title4)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(subtitle)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Spacing.sm)
            Image(systemName: "chevron.right")
                .font(Theme.Typography.captionBold)
                .foregroundStyle(Theme.Colors.textTertiary)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .ledgerRow(showsRule: showsRule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityAddTraits(.isButton)
    }
}
