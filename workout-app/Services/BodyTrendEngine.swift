import Foundation

// MARK: - Model

/// One calendar day on the trend grid. Days with a weigh-in carry one representative reading.
/// Days between weigh-ins (up to two weeks apart) are filled by a straight line between the
/// readings on either side, so the trend keeps moving through a missed day instead of stalling.
nonisolated struct BodyTrendDay: Sendable, Identifiable, Equatable {
    let dayIndex: Int
    let day: Date
    /// The representative reading of the day. `nil` on a filled day.
    let reading: Double?
    let readingID: UUID?
    let trend: Double
    /// A new segment starts after a gap of more than two weeks without a reading.
    let segment: Int

    var id: Int { dayIndex }
    var hasReading: Bool { reading != nil }
}

nonisolated enum BodyDayFlag: Sendable, Equatable {
    case high
    case low
}

/// Endpoints of a visual connector across a missing stretch of weight history.
nonisolated struct BodyTrendGap: Identifiable, Equatable {
    let start: BodyTrendDay
    let end: BodyTrendDay

    var id: Int { end.dayIndex }
}

/// Pace over a period of recorded readings, with a noise allowance for deciding direction.
nonisolated struct BodyRate: Sendable, Equatable {
    let perWeek: Double
    let halfWidth: Double
    let readingCount: Int
    let windowDays: Int
    var fittedWeightAtEnd: Double?

    var change: Double { perWeek * Double(windowDays - 1) / 7 }
    var isSteady: Bool { abs(perWeek) <= halfWidth || abs(change) < 0.5 }
}

nonisolated struct BodyLogbookEntry: Identifiable, Sendable {
    nonisolated enum Milestone: Sendable, Hashable {
        case high
        case low
    }

    let day: BodyTrendDay
    let weeklyChange: Double?
    let sevenDayAverage: Double?
    let previousLower: BodyTrendDay?
    let previousHigher: BodyTrendDay?
    let milestone: Milestone?
    let comparisonMilestone: Milestone?

    var id: Int { day.dayIndex }
}

nonisolated struct BodyChange: Sendable, Identifiable, Equatable {
    let id: String
    let label: String
    let baselineDate: Date
    let baseline: Double
    let current: Double

    var delta: Double { current - baseline }
    var percent: Double { baseline != 0 ? delta / baseline * 100 : 0 }
}

/// A calendar day stays the same when the device time zone changes.
nonisolated enum BodyComparisonStartDate {
    static let key = "bodyComparisonStartDate"

    static func encode(_ date: Date, calendar: Calendar) -> String {
        date.formatted(format(in: calendar))
    }

    static func decode(_ value: String, calendar: Calendar) -> Date? {
        let style = format(in: calendar)
        guard let date = try? style.parse(value), date.formatted(style) == value else { return nil }
        return date
    }

    private static func format(in calendar: Calendar) -> Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(dateSeparator: .dash, timeZone: calendar.timeZone).year().month().day()
    }
}

nonisolated struct BodyRangeStats: Sendable, Equatable {
    let heaviest: BodyTrendDay
    let lightest: BodyTrendDay
    let average: Double
    let readingDayCount: Int
}

// MARK: - Series

/// A body measurement's history, analyzed once: daily readings on a calendar-day grid, an
/// exponentially smoothed trend, and the residual noise used for the usual-range band.
/// Every query is a cheap slice of these arrays, so changing the chart range never refetches.
nonisolated struct BodySeries: Sendable {
    let kind: BodyCompositionMetricKind
    let grid: [BodyTrendDay]
    /// Every valid reading, oldest first, including repeat weigh-ins on the same day.
    let readings: [BodyRawSample]
    /// Readings that failed validation, so the method sheet can say so instead of hiding them.
    let ignoredReadingCount: Int
    /// Robust spread of readings around the trend over the last 90 days. `nil` until there are
    /// 14 residuals to estimate it from.
    let residualSigma: Double?
    /// Reading minus the previous day's trend, per reading day.
    let residuals: [Int: Double]
    let flags: [Int: BodyDayFlag]
    let calendar: Calendar

    static let empty = BodySeries.empty(.weight)

    static func empty(_ kind: BodyCompositionMetricKind) -> BodySeries {
        BodySeries(
            kind: kind,
            grid: [],
            readings: [],
            ignoredReadingCount: 0,
            residualSigma: nil,
            residuals: [:],
            flags: [:],
            calendar: .current
        )
    }

    var isEmpty: Bool { grid.isEmpty }
    var latest: BodyTrendDay? { grid.last }
    var readingDayCount: Int { grid.reduce(0) { $0 + ($1.hasReading ? 1 : 0) } }

    /// Days on the grid that have a weigh-in, oldest first.
    var readingDays: [BodyTrendDay] { grid.filter(\.hasReading) }

    /// The first grid day of the segment the latest reading belongs to.
    var currentSegmentStart: BodyTrendDay? {
        guard let latest else { return nil }
        return grid.first { $0.segment == latest.segment }
    }

    func dayIndex(for date: Date) -> Int {
        BodyTrendEngine.dayIndex(of: date, calendar: calendar)
    }

    func gridDay(at dayIndex: Int) -> BodyTrendDay? {
        guard let position = position(of: dayIndex) else { return nil }
        return grid[position]
    }

    /// The grid day nearest `dayIndex` within `tolerance` days, preferring the earlier day on a tie.
    func nearestGridDay(to dayIndex: Int, tolerance: Int) -> BodyTrendDay? {
        let lower = lowerBound(dayIndex - tolerance)
        var best: BodyTrendDay?
        var position = lower
        while position < grid.count, grid[position].dayIndex <= dayIndex + tolerance {
            let candidate = grid[position]
            if let current = best {
                if abs(candidate.dayIndex - dayIndex) < abs(current.dayIndex - dayIndex) { best = candidate }
            } else {
                best = candidate
            }
            position += 1
        }
        return best
    }

    /// Calendar days in a half-open report interval, oldest first.
    func gridDays(in interval: DateInterval) -> ArraySlice<BodyTrendDay> {
        grid[dayBoundary(interval.start)..<dayBoundary(interval.end)]
    }

    /// Charts include both dates at the edges of their visible domain.
    func gridDays(in domain: ClosedRange<Date>) -> ArraySlice<BodyTrendDay> {
        grid[lowerBound(dayIndex(for: domain.lowerBound))..<upperBound(dayIndex(for: domain.upperBound))]
    }

    private func dayBoundary(_ date: Date) -> Int {
        let offset = date == calendar.startOfDay(for: date) ? 0 : 1
        return lowerBound(dayIndex(for: date) + offset)
    }

    func readings(on day: BodyTrendDay) -> [BodyRawSample] {
        let start = calendar.startOfDay(for: day.day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return readings.filter { $0.timestamp >= start && $0.timestamp < end }
    }

    /// The trend plus or minus 1.28 residual deviations: about eight normal readings in ten land inside.
    func band(for day: BodyTrendDay) -> ClosedRange<Double>? {
        guard let residualSigma else { return nil }
        let half = 1.28 * residualSigma
        return (day.trend - half)...(day.trend + half)
    }

    // MARK: Rate

    /// Estimate pace directly from observed days in the current segment. For less frequent
    /// weigh-ins, use up to eight weeks so a weekly logger can still get a useful direction.
    func rate(asOf now: Date, windowDays: Int = 28) -> BodyRate? {
        guard windowDays >= 14, let latest, let segmentStart = currentSegmentStart else { return nil }
        let today = dayIndex(for: now)
        guard (0...7).contains(today - latest.dayIndex) else { return nil }

        let start = max(latest.dayIndex - windowDays + 1, segmentStart.dayIndex)
        if let rate = fittedRate(recordedDays(since: start), minimumDays: 8, minimumSpan: 13) {
            return rate
        }
        guard windowDays == 28 else { return nil }
        let extendedStart = max(latest.dayIndex - 55, segmentStart.dayIndex)
        return fittedRate(recordedDays(since: extendedStart), minimumDays: 5, minimumSpan: 28)
    }

    /// The Body screen can describe recorded history even after a break. Chart segments govern
    /// which days are interpolated, while this fit only uses actual weigh-ins at their dates.
    /// Goal estimates continue to use the recent pace from rate(asOf:).
    func displayTrend(asOf now: Date) -> BodyRate? {
        if let recent = rate(asOf: now) { return recent }
        guard let latest, latest.dayIndex <= dayIndex(for: now) else { return nil }

        for window in [56, 90, 180, 365] {
            let observations = recordedDays(since: latest.dayIndex - window + 1)
            if let trend = fittedRate(observations, minimumDays: 5, minimumSpan: 28) {
                return trend
            }
        }
        return fittedRate(readingDays, minimumDays: 4, minimumSpan: 21)
    }

    private func recordedDays(since dayIndex: Int, through end: Int? = nil) -> [BodyTrendDay] {
        let upper = end.map(upperBound) ?? grid.endIndex
        return grid[lowerBound(dayIndex)..<upper].filter(\.hasReading)
    }

    private func fittedRate(_ observations: [BodyTrendDay], minimumDays: Int, minimumSpan: Int) -> BodyRate? {
        guard observations.count >= minimumDays, let first = observations.first, let latest = observations.last else {
            return nil
        }
        let span = latest.dayIndex - first.dayIndex
        guard span >= minimumSpan else { return nil }
        let points = observations.compactMap { day in
            day.reading.map { (Double(day.dayIndex - latest.dayIndex), $0) }
        }
        guard let fit = BodyTrendEngine.leastSquares(points) else { return nil }
        return BodyRate(
            perWeek: fit.slope * 7,
            halfWidth: 1.25 * (fit.slopeStandardError ?? 0) * 7,
            readingCount: observations.count,
            windowDays: span + 1,
            fittedWeightAtEnd: fit.intercept
        )
    }

    /// Oldest first. Weekly averages, rates and comparisons use readings through each entry.
    var logbookEntries: [BodyLogbookEntry] {
        let days = readingDays
        var milestones: [Int: BodyLogbookEntry.Milestone] = [:]
        if let stats = stats(for: days), stats.heaviest.reading != stats.lightest.reading {
            milestones[stats.heaviest.dayIndex] = .high
            milestones[stats.lightest.dayIndex] = .low
        }

        var lows: [(day: BodyTrendDay, weight: Int)] = []
        var highs: [(day: BodyTrendDay, weight: Int)] = []
        var priorWeight: Int?
        var lastHighlight: [BodyLogbookEntry.Milestone: Int] = [:]
        return days.compactMap { day in
            guard let reading = day.reading else { return nil }
            let weight = Int((reading * 10).rounded())
            // Use the closest earlier reading strictly below or above the displayed weight.
            while let last = lows.last, last.weight >= weight { lows.removeLast() }
            while let last = highs.last, last.weight <= weight { highs.removeLast() }
            defer {
                lows.append((day, weight))
                highs.append((day, weight))
                priorWeight = weight
            }

            let previousLower = lows.last?.day
            let previousHigher = highs.last?.day
            let record = milestones[day.dayIndex]
            var highlight: BodyLogbookEntry.Milestone?
            if record == nil, let priorWeight, weight != priorWeight {
                let direction: BodyLogbookEntry.Milestone = weight < priorWeight ? .low : .high
                let comparison = direction == .low ? previousLower : previousHigher
                if let comparison, day.dayIndex - comparison.dayIndex >= 30,
                   lastHighlight[direction].map({ day.dayIndex - $0 >= 14 }) ?? true {
                    highlight = direction
                    lastHighlight[direction] = day.dayIndex
                }
            }

            let recent = recordedDays(since: day.dayIndex - 6, through: day.dayIndex).compactMap(\.reading)
            return BodyLogbookEntry(
                day: day,
                weeklyChange: logbookRate(through: day.dayIndex),
                sevenDayAverage: recent.count >= 2 ? recent.reduce(0, +) / Double(recent.count) : nil,
                previousLower: previousLower,
                previousHigher: previousHigher,
                milestone: record,
                comparisonMilestone: highlight
            )
        }
    }

    private func logbookRate(through dayIndex: Int) -> Double? {
        for window in [28, 56, 90] {
            let readings = recordedDays(since: dayIndex - window + 1, through: dayIndex)
            if let rate = fittedRate(readings, minimumDays: 4, minimumSpan: window == 28 ? 14 : 21) {
                return rate.perWeek
            }
        }
        return nil
    }

    // MARK: Change

    /// Trend now against the trend `days` ago. Each window needs a minimum number of weigh-ins
    /// inside it, so a row never compares against a stretch with almost no readings.
    func change(days: Int) -> BodyChange? {
        guard let latest else { return nil }
        let required: Int
        switch days {
        case ...7: required = 4
        case ...30: required = 8
        case ...90: required = 13
        default: required = 26
        }
        let windowStart = latest.dayIndex - days
        let readingsInWindow = grid[lowerBound(windowStart + 1)...]
            .prefix { $0.dayIndex <= latest.dayIndex }
            .reduce(0) { $0 + ($1.hasReading ? 1 : 0) }
        guard readingsInWindow >= required,
              let baseline = nearestGridDay(to: windowStart, tolerance: max(1, min(3, days / 7))) else {
            return nil
        }
        let label: String
        switch days {
        case 365: label = "1 year"
        default: label = "\(days) days"
        }
        return BodyChange(
            id: "\(days)",
            label: label,
            baselineDate: baseline.day,
            baseline: baseline.trend,
            current: latest.trend
        )
    }

    /// Compare trend weights using the first recorded day on or after the chosen start.
    func change(since startDate: Date) -> BodyChange? {
        let start = lowerBound(dayIndex(for: startDate))
        guard let first = grid[start...].first(where: \.hasReading),
              let latest, first.dayIndex < latest.dayIndex else { return nil }
        let sameYear = calendar.isDate(startDate, equalTo: latest.day, toGranularity: .year)
        let dateText = sameYear
            ? startDate.formatted(.dateTime.month(.abbreviated).day())
            : startDate.formatted(.dateTime.month(.abbreviated).day().year())
        return BodyChange(
            id: "start",
            label: "Since \(dateText)",
            baselineDate: first.day,
            baseline: first.trend,
            current: latest.trend
        )
    }

    // MARK: Range statistics

    func stats(in interval: DateInterval) -> BodyRangeStats? {
        stats(for: gridDays(in: interval).filter(\.hasReading))
    }

    private func stats(for days: [BodyTrendDay]) -> BodyRangeStats? {
        guard let heaviest = days.max(by: { ($0.reading ?? 0) < ($1.reading ?? 0) }),
              let lightest = days.min(by: { ($0.reading ?? 0) < ($1.reading ?? 0) }) else { return nil }
        let total = days.reduce(0) { $0 + ($1.reading ?? 0) }
        return BodyRangeStats(
            heaviest: heaviest,
            lightest: lightest,
            average: total / Double(days.count),
            readingDayCount: days.count
        )
    }

    /// The average daily reading in `interval` minus the average in the equal stretch before it.
    func changeFromPreviousPeriod(_ interval: DateInterval) -> Double? {
        let days = dayIndex(for: interval.end) - dayIndex(for: interval.start)
        guard days > 0,
              let previousStart = calendar.date(byAdding: .day, value: -days, to: interval.start) else { return nil }
        let previous = DateInterval(start: previousStart, end: interval.start)
        let current = gridDays(in: interval).compactMap(\.reading)
        let prior = gridDays(in: previous).compactMap(\.reading)
        guard current.count >= 4, prior.count >= 4 else { return nil }
        return current.reduce(0, +) / Double(current.count) - prior.reduce(0, +) / Double(prior.count)
    }

    // MARK: Binary search

    private func position(of dayIndex: Int) -> Int? {
        let position = lowerBound(dayIndex)
        guard position < grid.count, grid[position].dayIndex == dayIndex else { return nil }
        return position
    }

    /// First position whose day index is at least `dayIndex`.
    private func lowerBound(_ dayIndex: Int) -> Int {
        var low = 0
        var high = grid.count
        while low < high {
            let mid = (low + high) / 2
            if grid[mid].dayIndex < dayIndex { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// First position whose day index is greater than `dayIndex`.
    private func upperBound(_ dayIndex: Int) -> Int {
        var low = 0
        var high = grid.count
        while low < high {
            let mid = (low + high) / 2
            if grid[mid].dayIndex <= dayIndex { low = mid + 1 } else { high = mid }
        }
        return low
    }
}

// MARK: - Engine

nonisolated enum BodyTrendEngine {
    /// Each day the trend moves a tenth of the way toward that day's weight (The Hacker's Diet).
    /// It lags a real change by about nine days and settles 90% of a step in about three weeks.
    static let smoothing = 0.1
    /// Longer gaps restart the trend instead of filling in daily estimates.
    static let maxInterpolatedGapDays = 14

    static func build(
        samples: [BodyRawSample],
        kind: BodyCompositionMetricKind,
        preferredSampleIDs: Set<UUID> = [],
        calendar: Calendar = .current
    ) -> BodySeries {
        let plausible = samples.filter { isPlausible($0.value, kind: kind) }
        let representatives = BodyCompositionAnalytics.dailyRepresentatives(
            from: plausible,
            metricKind: kind,
            preferredSampleIDs: preferredSampleIDs,
            calendar: calendar
        )
        let readings = representatives.flatMap(\.samples)
        let ignored = samples.count - plausible.count

        guard !representatives.isEmpty else {
            return BodySeries(
                kind: kind, grid: [], readings: [], ignoredReadingCount: ignored,
                residualSigma: nil, residuals: [:], flags: [:], calendar: calendar
            )
        }

        var grid: [BodyTrendDay] = []
        grid.reserveCapacity(representatives.count * 2)
        var residuals: [Int: Double] = [:]
        var segment = 0
        var trend = 0.0
        var previous: (index: Int, value: Double)?

        for representative in representatives {
            let index = dayIndex(of: representative.dayStart, calendar: calendar)
            let value = representative.value

            if let last = previous, index - last.index <= maxInterpolatedGapDays {
                // Fill the missed days on a straight line, then fold in today's reading.
                let gap = index - last.index
                if gap > 1 {
                    for step in 1..<gap {
                        let filled = last.value + (value - last.value) * Double(step) / Double(gap)
                        trend += smoothing * (filled - trend)
                        let filledIndex = last.index + step
                        grid.append(BodyTrendDay(
                            dayIndex: filledIndex,
                            day: date(forDayIndex: filledIndex, calendar: calendar),
                            reading: nil,
                            readingID: nil,
                            trend: trend,
                            segment: segment
                        ))
                    }
                }
                residuals[index] = value - trend
                trend += smoothing * (value - trend)
            } else {
                if previous != nil { segment += 1 }
                trend = value
            }

            grid.append(BodyTrendDay(
                dayIndex: index,
                day: representative.dayStart,
                reading: value,
                readingID: representative.sample.id,
                trend: trend,
                segment: segment
            ))
            previous = (index, value)
        }

        let latestIndex = grid.last?.dayIndex ?? 0
        let recentResiduals = residuals.filter { latestIndex - $0.key < 90 }.map(\.value)
        let sigma = robustSigma(recentResiduals)

        var flags: [Int: BodyDayFlag] = [:]
        if let sigma {
            var readingByIndex: [Int: Double] = [:]
            for day in grid { if let reading = day.reading { readingByIndex[day.dayIndex] = reading } }
            for (index, residual) in residuals {
                guard let reading = readingByIndex[index] else { continue }
                let priorTrend = reading - residual
                let threshold = max(2.5 * sigma, 0.01 * priorTrend)
                if residual >= threshold {
                    flags[index] = .high
                } else if residual <= -threshold {
                    flags[index] = .low
                }
            }
        }

        return BodySeries(
            kind: kind,
            grid: grid,
            readings: readings,
            ignoredReadingCount: ignored,
            residualSigma: sigma,
            residuals: residuals,
            flags: flags,
            calendar: calendar
        )
    }

    /// Rejects values no scale reports for a person, which usually mean a unit mix-up.
    static func isPlausible(_ value: Double, kind: BodyCompositionMetricKind) -> Bool {
        guard value.isFinite else { return false }
        switch kind {
        case .weight: return (20...1_000).contains(value)
        case .bodyFat: return value > 2 && value <= 70
        }
    }

    /// 1.4826 times the median absolute deviation: a standard deviation that one wild reading
    /// can't inflate. Needs 14 residuals.
    static func robustSigma(_ values: [Double]) -> Double? {
        guard values.count >= 14 else { return nil }
        let center = median(values)
        let deviation = median(values.map { abs($0 - center) })
        let sigma = 1.4826 * deviation
        return sigma > 0 ? sigma : nil
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    // MARK: Days

    /// Whole calendar days since the reference date, counted on the calendar so a daylight
    /// saving change never shifts a reading onto the wrong day.
    static func dayIndex(of date: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: referenceDay(calendar), to: start).day ?? 0
    }

    static func date(forDayIndex index: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: index, to: referenceDay(calendar)) ?? referenceDay(calendar)
    }

    private static func referenceDay(_ calendar: Calendar) -> Date {
        calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
    }

    // MARK: Regression

    struct LineFit {
        let slope: Double
        let intercept: Double
        let slopeStandardError: Double?
    }

    static func leastSquares(_ points: [(Double, Double)]) -> LineFit? {
        let points = points.filter { $0.0.isFinite && $0.1.isFinite }
        guard points.count >= 2 else { return nil }
        let count = Double(points.count)
        let meanX = points.reduce(0) { $0 + $1.0 } / count
        let meanY = points.reduce(0) { $0 + $1.1 } / count
        let sxx = points.reduce(0) { $0 + ($1.0 - meanX) * ($1.0 - meanX) }
        guard sxx > 1e-9 else { return nil }
        let sxy = points.reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
        let slope = sxy / sxx
        let intercept = meanY - slope * meanX
        var standardError: Double?
        if points.count > 2 {
            let residualSquares = points.reduce(0) { total, point in
                let error = point.1 - (intercept + slope * point.0)
                return total + error * error
            }
            standardError = sqrt(residualSquares / (count - 2)) / sqrt(sxx)
        }
        return LineFit(slope: slope, intercept: intercept, slopeStandardError: standardError)
    }

    /// Chart-only connections between visible sections of the trend. Thinning preserves both endpoints.
    static func chartGaps(in days: [BodyTrendDay]) -> [BodyTrendGap] {
        zip(days, days.dropFirst()).compactMap { start, end in
            guard start.segment != end.segment else { return nil }
            return BodyTrendGap(start: start, end: end)
        }
    }

    /// Keeps at most about `limit` days for drawing, always keeping each segment's first and last day.
    static func thinned(_ days: ArraySlice<BodyTrendDay>, limit: Int) -> [BodyTrendDay] {
        let days = Array(days)
        guard days.count > limit, limit > 1 else { return days }
        let stride = Int((Double(days.count) / Double(limit)).rounded(.up))
        var result: [BodyTrendDay] = []
        result.reserveCapacity(limit + 8)
        for (offset, day) in days.enumerated() {
            let startsSegment = offset == 0 || days[offset - 1].segment != day.segment
            let endsSegment = offset == days.count - 1 || days[offset + 1].segment != day.segment
            if startsSegment || endsSegment || offset.isMultiple(of: stride) {
                result.append(day)
            }
        }
        return result
    }
}

// MARK: - Goal

/// Progress toward an optional goal weight, and when the current pace would reach it.
nonisolated struct BodyGoalStatus: Sendable, Equatable {
    enum Arrival: Sendable, Equatable {
        /// Between two dates, from the rate plus and minus its uncertainty.
        case between(Date, Date)
        /// The slow end can't be bounded, only the earliest date.
        case from(Date)
        case beyondAYear
        /// The trend isn't clearly moving toward the goal.
        case noEstimate
    }

    let goal: Double
    let start: Double
    let current: Double
    let arrival: Arrival

    /// Share of the way from the starting trend to the goal, 0...1.
    var progress: Double {
        let span = start - goal
        guard abs(span) > 1e-6 else { return 1 }
        return min(1, max(0, (start - current) / span))
    }

    var isReached: Bool { progress >= 1 }
    var remaining: Double { goal - current }

    static func make(goal: Double, start: Double, current: Double, rate: BodyRate?, now: Date, calendar: Calendar = .current) -> BodyGoalStatus {
        let distance = goal - current
        var arrival = Arrival.noEstimate
        if let rate, !rate.isSteady, abs(distance) > 1e-6 {
            let towardGoal = (distance < 0 && rate.perWeek < 0) || (distance > 0 && rate.perWeek > 0)
            let pace = abs(rate.perWeek)
            let margin = rate.halfWidth
            if towardGoal, pace > margin {
                let fastWeeks = abs(distance) / (pace + margin)
                if fastWeeks > 52 {
                    arrival = .beyondAYear
                } else if pace - margin <= 0.1 * pace {
                    arrival = .from(weeks(fastWeeks, from: now, calendar: calendar))
                } else {
                    let slowWeeks = abs(distance) / (pace - margin)
                    arrival = slowWeeks > 104
                        ? .from(weeks(fastWeeks, from: now, calendar: calendar))
                        : .between(weeks(fastWeeks, from: now, calendar: calendar), weeks(slowWeeks, from: now, calendar: calendar))
                }
            }
        }
        return BodyGoalStatus(goal: goal, start: start, current: current, arrival: arrival)
    }

    private static func weeks(_ count: Double, from now: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: Int(count.rounded()) * 7, to: calendar.startOfDay(for: now)) ?? now
    }
}

// MARK: - Composition

/// Fat and lean mass from trend weight split by trend body fat, on the latest day both exist.
nonisolated struct BodyComposition: Sendable, Equatable {
    let date: Date
    let weight: Double
    let bodyFatPercent: Double

    var fatMass: Double { weight * bodyFatPercent / 100 }
    var leanMass: Double { weight - fatMass }

    static func latest(weight: BodySeries, bodyFat: BodySeries) -> BodyComposition? {
        guard let fat = bodyFat.latest else { return nil }
        return at(dayIndex: fat.dayIndex, weight: weight, bodyFat: bodyFat)
    }

    /// The composition on (or within three days of) a day, using each series' trend.
    static func at(dayIndex: Int, weight: BodySeries, bodyFat: BodySeries) -> BodyComposition? {
        guard let fatDay = bodyFat.nearestGridDay(to: dayIndex, tolerance: 3),
              let weightDay = weight.nearestGridDay(to: fatDay.dayIndex, tolerance: 3) else { return nil }
        return BodyComposition(date: fatDay.day, weight: weightDay.trend, bodyFatPercent: fatDay.trend)
    }

    /// Composition now against `days` ago. Body fat needs four readings in 30 days or eight in 90,
    /// because scale estimates swing with hydration.
    static func change(days: Int, weight: BodySeries, bodyFat: BodySeries) -> (from: BodyComposition, to: BodyComposition)? {
        guard let latestFat = bodyFat.latest,
              let now = at(dayIndex: latestFat.dayIndex, weight: weight, bodyFat: bodyFat) else { return nil }
        let required = days <= 30 ? 4 : 8
        let count = bodyFat.grid
            .filter { $0.hasReading && $0.dayIndex > latestFat.dayIndex - days && $0.dayIndex <= latestFat.dayIndex }
            .count
        guard count >= required,
              let then = at(dayIndex: latestFat.dayIndex - days, weight: weight, bodyFat: bodyFat) else { return nil }
        return (then, now)
    }
}
