import Foundation
import XCTest
@testable import workout_app

final class BodyWeighInStoreTests: XCTestCase {
    @MainActor
    func testManualWeighInAndBackdatedEditSurviveReopeningTheLog() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("weigh-ins.json")
        let timestamp = Date()
        let store = BodyStore(fileURL: file)

        try store.saveWeighIn(pounds: 182, at: timestamp, editing: nil)

        let reopened = BodyStore(fileURL: file)
        let original = try XCTUnwrap(reopened.weight.readings.first)
        XCTAssertEqual(original.value, 182)
        XCTAssertEqual(reopened.savedWeighIn(id: original.id)?.isHealthCorrection, false)
        let yesterday = timestamp.addingTimeInterval(-86_400)
        try reopened.saveWeighIn(pounds: 181.5, at: yesterday, editing: original)

        let edited = BodyStore(fileURL: file)
        XCTAssertEqual(edited.weight.readings, [BodyRawSample(id: original.id, timestamp: yesterday, value: 181.5)])
        try edited.deleteWeighIn(original)
        XCTAssertTrue(BodyStore(fileURL: file).weight.isEmpty)
    }

    @MainActor
    func testRemovingLegacyNotesPreservesWeighInsAndAppleHealthDeletions() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let timestamp = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-60)
        let earlier = BodyRawSample(timestamp: timestamp.addingTimeInterval(-60), value: 182)
        let later = BodyRawSample(timestamp: timestamp, value: 186)
        let manual = BodyWeighIn(id: UUID(), timestamp: timestamp.addingTimeInterval(-86_400), pounds: 185, isHealthCorrection: false)
        let legacy = BodyWeighIn(id: later.id, timestamp: later.timestamp, pounds: later.value, isHealthCorrection: true,
                                healthAction: .legacyAnnotation)
        let hidden = BodyWeighIn(id: earlier.id, timestamp: earlier.timestamp, pounds: earlier.value, isHealthCorrection: true,
                                healthAction: .deleted)
        let encoded = try JSONEncoder().encode([manual, legacy, hidden])
        var records = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [[String: Any]])
        records[0]["note"] = "An old note on a manual reading"
        records[1]["note"] = "An old note on a synced reading"
        let oldLog = try JSONSerialization.data(withJSONObject: records)
        try oldLog.write(to: file)

        let store = BodyStore(fileURL: file)
        let entries = try store.weighInsForBackup()
        XCTAssertEqual(entries, [manual, hidden])
        let onDisk = try Data(contentsOf: file)
        XCTAssertNil(onDisk.range(of: Data(#""note""#.utf8)))
        XCTAssertNil(onDisk.range(of: Data(#""noteOnly""#.utf8)))
        XCTAssertEqual(try JSONDecoder().decode([BodyWeighIn].self, from: onDisk), entries)

        let restored = BodyStore(fileURL: nil)
        XCTAssertEqual(try restored.mergeWeighInsFromBackup(JSONDecoder().decode([BodyWeighIn].self, from: oldLog)), 2)
        XCTAssertEqual(try restored.weighInsForBackup(), entries)
        let refreshed = BodyStore.buildWeight([earlier, later], weighIns: [hidden.id: hidden, manual.id: manual])
        XCTAssertEqual(refreshed.readings, [manual.sample, later])

        try store.deleteWeighIn(later)
        let deleted = try XCTUnwrap(BodyStore(fileURL: file).savedWeighIn(id: later.id))
        XCTAssertEqual(deleted.healthAction, .deleted)
        XCTAssertEqual(BodyStore.buildWeight([earlier, later], weighIns: [later.id: deleted]).readings, [earlier])
    }

    @MainActor
    func testFailedLogReadDoesNotReplaceTheFileWhenSaving() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let unreadable = Data("unreadable log".utf8)
        try unreadable.write(to: file)
        let store = BodyStore(fileURL: file)

        XCTAssertThrowsError(try store.saveWeighIn(pounds: 180, at: Date(), editing: nil))
        XCTAssertEqual(try Data(contentsOf: file), unreadable)
    }
}
