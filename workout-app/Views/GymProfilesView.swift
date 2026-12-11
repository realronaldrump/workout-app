import SwiftUI
import MapKit

private nonisolated struct DetectedGymCandidate: Identifiable, Sendable {
    let coordinate: CLLocationCoordinate2D
    let visitCount: Int
    let latestWorkoutDate: Date
    let suggestedName: String
    let suggestedAddress: String?

    var id: String {
        "\(coordinate.latitude)|\(coordinate.longitude)|\(visitCount)"
    }
}

private nonisolated struct CoordinateCluster: Sendable {
    var center: CLLocationCoordinate2D
    var count: Int
    var latestWorkoutDate: Date

    mutating func add(point: CLLocationCoordinate2D, workoutDate: Date) {
        let currentCount = Double(count)
        center = CLLocationCoordinate2D(
            latitude: ((center.latitude * currentCount) + point.latitude) / (currentCount + 1),
            longitude: ((center.longitude * currentCount) + point.longitude) / (currentCount + 1)
        )
        count += 1
        if workoutDate > latestWorkoutDate {
            latestWorkoutDate = workoutDate
        }
    }
}

struct GymProfilesView: View {
    @EnvironmentObject var dataManager: WorkoutDataManager
    @EnvironmentObject var gymProfilesManager: GymProfilesManager
    @EnvironmentObject private var annotationsManager: WorkoutAnnotationsManager
    @EnvironmentObject var healthManager: HealthKitManager

    @State private var showingAddSheet = false
    @State private var editingGym: GymProfile?
    @State private var showingDeleteAlert = false
    @State private var gymToDelete: GymProfile?
    @State private var isDetectingCandidateGyms = false
    @State private var hasRunGymDiscovery = false
    @State private var candidateGyms: [DetectedGymCandidate] = []
    @State private var candidateGymError: String?
    @State private var discoveryTask: Task<Void, Never>?

    private struct VisitSummary {
        var count = 0
        var latest: Date = .distantPast
    }

    private var gymVisits: [UUID: VisitSummary] {
        dataManager.workouts.reduce(into: [:]) { visits, workout in
            guard let id = annotationsManager.annotation(for: workout.id)?.gymProfileId else { return }
            var entry = visits[id] ?? VisitSummary()
            entry.count += 1
            entry.latest = max(entry.latest, workout.date)
            visits[id] = entry
        }
    }

    var body: some View {
        let visits = gymVisits
        let assigned = gymProfilesManager.gyms.reduce(0) { $0 + (visits[$1.id]?.count ?? 0) }
        let unassigned = max(0, dataManager.workouts.count - assigned)
        ZStack {
            AdaptiveBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    StatsPageHeader(
                        eyebrow: "Training",
                        title: "Gyms",
                        subtitle: "Compare workouts on the same equipment.",
                        help: "Assign workouts to a gym to filter your history and compare workouts on the same equipment."
                    )
                    NavigationLink(destination: GymBulkAssignView()) {
                        ExploreRow(
                            title: "Assign past workouts",
                            subtitle: unassigned > 0 ? "\(SharedFormatters.count(unassigned, "workout")) without a gym" : "Tag several sessions at once",
                            showsRule: false
                        )
                    }
                    .buttonStyle(PressableCardButtonStyle())

                    if gymProfilesManager.gyms.isEmpty {
                        EmptyStateCard(
                            icon: "mappin.and.ellipse",
                            tint: Theme.Colors.accent,
                            title: "No gyms yet",
                            message: "Keep a record of where you train."
                        )
                        AppPrimaryButton(title: "Add your first gym", systemImage: "plus") { showingAddSheet = true }
                    } else {
                        VStack(spacing: Theme.Spacing.md) {
                            ForEach(gymProfilesManager.sortedGyms) { gym in
                                gymRow(for: gym, visits: visits[gym.id])
                            }
                        }
                    }
                    discoverySection
                }
                .padding(Theme.Layout.screenGutter)
                .contentColumn()
            }
        }
        .collapsingTitle("Gyms")
        .onDisappear {
            discoveryTask?.cancel()
            discoveryTask = nil
            isDetectingCandidateGyms = false
        }
        .toolbar {
            AppToolbarItem(placement: .navigationBarTrailing) {
                AppToolbarIconButton(systemImage: "plus", accessibilityLabel: "Add gym", variant: .accent) {
                    showingAddSheet = true
                }
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            GymProfileEditorView(mode: .create) { name, address, latitude, longitude in
                _ = gymProfilesManager.addGym(
                    name: name,
                    address: address,
                    latitude: latitude,
                    longitude: longitude
                )
            }
        }
        .sheet(item: $editingGym) { gym in
            GymProfileEditorView(mode: .edit(gym)) { name, address, latitude, longitude in
                gymProfilesManager.updateGym(
                    id: gym.id,
                    name: name,
                    address: address,
                    latitude: latitude,
                    longitude: longitude
                )
            }
        }
        .alert("Delete gym?", isPresented: $showingDeleteAlert) {
            Button("Delete", role: .destructive) {
                if let gym = gymToDelete {
                    gymProfilesManager.deleteGym(gym)
                }
                gymToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                gymToDelete = nil
            }
        } message: {
            Text("Workouts tagged with this gym will become unassigned.")
        }
    }

    private var discoverySection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Find gyms")
                    .font(Theme.Typography.title3)
                    .foregroundStyle(Theme.Colors.textPrimary)
                AppHelpButton(
                    title: "Find gyms",
                    message: "Scan Apple Health workout locations for gym suggestions. Nothing is added until you choose a result."
                )

                Spacer()

                if isDetectingCandidateGyms {
                    ProgressView()
                        .tint(Theme.Colors.accent)
                        .scaleEffect(0.9)
                } else {
                    Button(hasRunGymDiscovery ? "Refresh" : "Scan") {
                        runGymDiscovery()
                    }
                    .font(Theme.Typography.captionBold)
                    .foregroundStyle(Theme.Colors.accent)
                    .buttonStyle(.plain)
                    .frame(minHeight: Theme.Layout.minimumTapTarget)
                }
            }

            if !hasRunGymDiscovery {
                Text("Scan Apple Health workout locations for gyms you may want to add.")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            if let candidateGymError, !candidateGymError.isEmpty {
                Text(candidateGymError)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.warning)
            }

            if candidateGyms.isEmpty && candidateGymError == nil && (isDetectingCandidateGyms || hasRunGymDiscovery) {
                Text(discoveryStatusText)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textTertiary)
            } else if !candidateGyms.isEmpty {
                VStack(spacing: Theme.Spacing.sm) {
                    ForEach(candidateGyms.prefix(5)) { candidate in
                        candidateGymRow(for: candidate)
                    }
                }

                if candidateGyms.count > 5 {
                    Text("Showing 5 of \(candidateGyms.count) detected locations.")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textTertiary)
                }

                AppPrimaryButton(title: "Add all detected gyms", systemImage: "plus") {
                    addAllDetectedGyms()
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 1)
    }

    private func candidateGymRow(for candidate: DetectedGymCandidate) -> some View {
        HStack(spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(candidate.suggestedName)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                if let address = candidate.suggestedAddress, !address.isEmpty {
                    Text(address)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Text("\(candidate.visitCount) workouts detected")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textTertiary)
            }

            Spacer()

            Button("Add") {
                addDetectedGym(candidate)
            }
            .font(Theme.Typography.captionBold)
            .foregroundStyle(Theme.Colors.accent)
            .buttonStyle(.plain)
            .frame(minWidth: Theme.Layout.minimumTapTarget, minHeight: Theme.Layout.minimumTapTarget)
        }
        .padding(Theme.Spacing.md)
        .glassBackground(cornerRadius: Theme.CornerRadius.large, elevation: 1)
    }

    private func runGymDiscovery() {
        guard !isDetectingCandidateGyms else { return }
        isDetectingCandidateGyms = true
        hasRunGymDiscovery = true
        candidateGymError = nil

        discoveryTask?.cancel()
        discoveryTask = Task {
            var healthSnapshot = await MainActor.run { Array(healthManager.healthDataStore.values) }
            guard !Task.isCancelled else { return }
            let cachedLocationCount = healthSnapshot.reduce(into: 0) { partialResult, entry in
                if entry.resolvedWorkoutLocationCoordinate != nil {
                    partialResult += 1
                }
            }

            if cachedLocationCount == 0 {
                let workoutsSnapshot = await MainActor.run { dataManager.workouts }
                do {
                    _ = try await healthManager.hydrateRouteStartLocationsForRecentWorkouts(workoutsSnapshot, maxWorkouts: 180)
                    guard !Task.isCancelled else { return }
                    healthSnapshot = await MainActor.run { Array(healthManager.healthDataStore.values) }
                } catch {
                    await MainActor.run {
                        candidateGymError = error.localizedDescription
                    }
                }
            }

            let gymsSnapshot = await MainActor.run { gymProfilesManager.gyms }
            let candidates = await discoverGymCandidates(from: healthSnapshot, existingGyms: gymsSnapshot)
            guard !Task.isCancelled else { return }
            let finalLocationCount = healthSnapshot.reduce(into: 0) { partialResult, entry in
                if entry.resolvedWorkoutLocationCoordinate != nil {
                    partialResult += 1
                }
            }

            await MainActor.run {
                candidateGyms = candidates
                if candidateGyms.isEmpty && candidateGymError == nil && healthSnapshot.isEmpty {
                    candidateGymError = "No synced Health workouts yet. Sync Apple Health in Settings first."
                } else if candidateGyms.isEmpty && candidateGymError == nil && finalLocationCount == 0 {
                    candidateGymError = "Apple Health has no locations for these workouts."
                }
                isDetectingCandidateGyms = false
                discoveryTask = nil
            }
        }
    }

    private var discoveryStatusText: String {
        if isDetectingCandidateGyms {
            return "Scanning recent Apple Health workout locations…"
        }
        if hasRunGymDiscovery {
            return "No new gyms found in synced workouts."
        }
        return ""
    }

    private func discoverGymCandidates(
        from healthData: [WorkoutHealthData],
        existingGyms: [GymProfile]
    ) async -> [DetectedGymCandidate] {
        let routePoints: [(coordinate: CLLocationCoordinate2D, workoutDate: Date)] = healthData.compactMap { entry in
            guard let coordinate = entry.resolvedWorkoutLocationCoordinate else {
                return nil
            }
            return (coordinate, entry.workoutDate)
        }

        guard !routePoints.isEmpty else { return [] }

        let existingCoordinates: [CLLocationCoordinate2D] = existingGyms.compactMap { gym in
            guard let latitude = gym.latitude, let longitude = gym.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }

        let clusters = clusterRoutePoints(routePoints, maxDistanceMeters: 120)
            .filter { $0.count >= 2 }
            .filter { cluster in
                !existingCoordinates.contains(where: { distanceMeters(from: $0, to: cluster.center) <= 120 })
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.latestWorkoutDate > rhs.latestWorkoutDate
            }

        return await withTaskGroup(of: (Int, DetectedGymCandidate).self) { group in
            var iterator = Array(clusters.enumerated()).makeIterator()
            let maximumConcurrentSearches = min(4, clusters.count)

            for _ in 0..<maximumConcurrentSearches {
                guard let (index, cluster) = iterator.next() else { break }
                group.addTask {
                    await Self.detectedCandidate(for: cluster, index: index)
                }
            }

            var indexedCandidates: [(Int, DetectedGymCandidate)] = []
            indexedCandidates.reserveCapacity(clusters.count)

            for await candidate in group {
                indexedCandidates.append(candidate)
                if let (index, cluster) = iterator.next() {
                    group.addTask {
                        await Self.detectedCandidate(for: cluster, index: index)
                    }
                }
            }

            return indexedCandidates
                .sorted { $0.0 < $1.0 }
                .map(\.1)
        }
    }

    private func clusterRoutePoints(
        _ points: [(coordinate: CLLocationCoordinate2D, workoutDate: Date)],
        maxDistanceMeters: Double
    ) -> [CoordinateCluster] {
        var clusters: [CoordinateCluster] = []

        for point in points {
            if let existingIndex = clusters.firstIndex(where: {
                distanceMeters(from: $0.center, to: point.coordinate) <= maxDistanceMeters
            }) {
                clusters[existingIndex].add(point: point.coordinate, workoutDate: point.workoutDate)
            } else {
                clusters.append(
                    CoordinateCluster(
                        center: point.coordinate,
                        count: 1,
                        latestWorkoutDate: point.workoutDate
                    )
                )
            }
        }

        return clusters
    }

    private nonisolated static func detectedCandidate(
        for cluster: CoordinateCluster,
        index: Int
    ) async -> (Int, DetectedGymCandidate) {
        let suggestion = await nearestFitnessCenter(around: cluster.center)
        let candidate = DetectedGymCandidate(
            coordinate: cluster.center,
            visitCount: cluster.count,
            latestWorkoutDate: cluster.latestWorkoutDate,
            suggestedName: suggestion?.name ?? "Detected gym \(index + 1)",
            suggestedAddress: suggestion?.address
        )
        return (index, candidate)
    }

    private nonisolated static func nearestFitnessCenter(
        around coordinate: CLLocationCoordinate2D
    ) async -> (name: String, address: String?)? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "gym"
        request.region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        )
        request.resultTypes = [.pointOfInterest, .address]
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.fitnessCenter])

        do {
            let response = try await MKLocalSearch(request: request).start()
            let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            let sorted = response.mapItems.sorted { lhs, rhs in
                let lhsDistance = origin.distance(from: lhs.location)
                let rhsDistance = origin.distance(from: rhs.location)
                return lhsDistance < rhsDistance
            }

            guard let closest = sorted.first else { return nil }
            let name = (closest.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                ? "Gym"
                : (closest.name ?? "Gym")
            return (name, formatAddress(for: closest))
        } catch {
            return nil
        }
    }

    private func distanceMeters(from lhs: CLLocationCoordinate2D, to rhs: CLLocationCoordinate2D) -> Double {
        let lhsLocation = CLLocation(latitude: lhs.latitude, longitude: lhs.longitude)
        let rhsLocation = CLLocation(latitude: rhs.latitude, longitude: rhs.longitude)
        return lhsLocation.distance(from: rhsLocation)
    }

    private func addDetectedGym(_ candidate: DetectedGymCandidate) {
        _ = gymProfilesManager.upsertGymFromMapSelection(
            name: candidate.suggestedName,
            address: candidate.suggestedAddress,
            coordinate: candidate.coordinate
        )
        candidateGyms.removeAll { $0.id == candidate.id }
    }

    private func addAllDetectedGyms() {
        let snapshot = candidateGyms
        guard !snapshot.isEmpty else { return }

        for candidate in snapshot {
            _ = gymProfilesManager.upsertGymFromMapSelection(
                name: candidate.suggestedName,
                address: candidate.suggestedAddress,
                coordinate: candidate.coordinate
            )
        }
        candidateGyms.removeAll()
    }

    private func gymRow(for gym: GymProfile, visits: VisitSummary?) -> some View {
        HStack(alignment: .top, spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                Text(gym.name)
                    .font(Theme.Typography.cardHeader)
                    .foregroundStyle(Theme.Colors.textPrimary)

                if let visits {
                    Text("\(SharedFormatters.count(visits.count, "workout")) · Last trained \(visits.latest.formatted(date: .abbreviated, time: .omitted))")
                        .font(Theme.Typography.subheadlineStrong)
                        .foregroundStyle(Theme.Colors.accent)
                } else {
                    Text("No workouts assigned")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                if let address = gym.address, !address.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin")
                            .font(Theme.Typography.captionStrong)
                            .foregroundColor(Theme.Colors.textTertiary)
                        Text(address)
                            .font(Theme.Typography.caption)
                            .foregroundColor(Theme.Colors.textSecondary)
                    }
                }
            }

            Spacer()

            Menu {
                Button("Edit") {
                    editingGym = gym
                }
                Button("Delete", role: .destructive) {
                    gymToDelete = gym
                    showingDeleteAlert = true
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(Theme.Iconography.title3)
                    .foregroundColor(Theme.Colors.textSecondary)
                    .frame(width: Theme.Layout.minimumTapTarget, height: Theme.Layout.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(gym.name) actions")
        }
        .padding(Theme.Spacing.lg)
        .softCard(elevation: 2)
    }
}

private struct GymProfileEditorView: View {
    enum Mode: Identifiable {
        case create
        case edit(GymProfile)

        var id: String {
            switch self {
            case .create: return "create"
            case .edit(let gym): return gym.id.uuidString
            }
        }

        var title: String {
            switch self {
            case .create: return "New gym"
            case .edit: return "Edit gym"
            }
        }
    }

    @Environment(\.dismiss) var dismiss
    let mode: Mode
    let onSave: (String, String?, Double?, Double?) -> Void

    @State private var name: String = ""
    @State private var address: String = ""
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var showingMapPicker = false

    init(mode: Mode, onSave: @escaping (String, String?, Double?, Double?) -> Void) {
        self.mode = mode
        self.onSave = onSave
        if case .edit(let gym) = mode {
            _name = State(initialValue: gym.name)
            _address = State(initialValue: gym.address ?? "")
            if let latitude = gym.latitude, let longitude = gym.longitude {
                _coordinate = State(initialValue: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AdaptiveBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            Text("Gym name")
                                .font(Theme.Typography.headline)
                                .foregroundStyle(Theme.Colors.textPrimary)
                            TextField("Gym name", text: $name)
                                .textInputAutocapitalization(.words)
                                .padding(Theme.Spacing.md)
                                .softCard(cornerRadius: Theme.CornerRadius.medium)
                        }
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            Text("Location")
                                .font(Theme.Typography.headline)
                                .foregroundStyle(Theme.Colors.textPrimary)
                            TextField("Address (optional)", text: $address)
                                .textContentType(.fullStreetAddress)
                                .padding(Theme.Spacing.md)
                                .softCard(cornerRadius: Theme.CornerRadius.medium)
                            Button {
                                showingMapPicker = true
                            } label: {
                                Label("Search gym on map", systemImage: "map")
                                    .font(Theme.Typography.headline)
                                    .frame(maxWidth: .infinity, minHeight: Theme.Layout.minimumTapTarget)
                            }
                            .buttonStyle(BrandSecondaryButtonStyle())

                            if let coordinate {
                                Label {
                                    Text("\(coordinate.latitude, specifier: "%.5f"), \(coordinate.longitude, specifier: "%.5f")")
                                } icon: {
                                    Image(systemName: "mappin.circle.fill")
                                }
                                .font(Theme.Typography.subheadline)
                                .foregroundStyle(Theme.Colors.success)
                            } else {
                                Text("Pick a map location to match workouts automatically.")
                                    .font(Theme.Typography.subheadline)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                        }

                        AppPrimaryButton(title: "Save", isEnabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmedName.isEmpty else { return }
                            onSave(trimmedName, sanitized(address), coordinate?.latitude, coordinate?.longitude)
                            dismiss()
                        }
                    }
                    .padding(Theme.Layout.screenGutter)
                    .contentColumn(maxWidth: 640)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AppToolbarItem(placement: .cancellationAction) {
                    AppToolbarButton(title: "Cancel", systemImage: "xmark", variant: .subtle) {
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $showingMapPicker) {
            GymMapSearchSheet(
                title: "Find gym",
                initialQuery: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Gym"
                    : "\(name) gym",
                initialCenter: coordinate
            ) { place in
                if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    name = place.name
                }
                if let placeAddress = place.address {
                    address = placeAddress
                }
                coordinate = place.coordinate
            }
        }
    }

    private func sanitized(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
