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

        try store.saveWeighIn(pounds: 182, at: timestamp, editing: nil, note: "After training")

        let reopened = BodyStore(fileURL: file)
        let original = try XCTUnwrap(reopened.weight.readings.first)
        XCTAssertEqual(original.value, 182)
        XCTAssertEqual(reopened.savedWeighIn(id: original.id)?.isHealthCorrection, false)
        XCTAssertEqual(reopened.savedWeighIn(id: original.id)?.note, "After training")
        let yesterday = timestamp.addingTimeInterval(-86_400)
        try reopened.saveWeighIn(pounds: 181.5, at: yesterday, editing: original)

        let edited = BodyStore(fileURL: file)
        XCTAssertEqual(edited.weight.readings, [BodyRawSample(id: original.id, timestamp: yesterday, value: 181.5)])
        try edited.deleteWeighIn(original)
        XCTAssertTrue(BodyStore(fileURL: file).weight.isEmpty)
    }

    @MainActor
    func testAppleHealthNoteAndDeletionSurviveReopeningWithoutReplacingOtherReadings() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let timestamp = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-60)
        let earlier = BodyRawSample(timestamp: timestamp.addingTimeInterval(-60), value: 182)
        let later = BodyRawSample(timestamp: timestamp, value: 186)
        let store = BodyStore(fileURL: file)
        try store.saveWeighIn(pounds: later.value, at: later.timestamp, editing: later, note: " Evening ")

        let reopened = BodyStore(fileURL: file)
        let note = try XCTUnwrap(reopened.savedWeighIn(id: later.id))
        XCTAssertEqual(note.note, "Evening")
        XCTAssertEqual(note.healthAction, .noteOnly)
        let annotated = BodyStore.buildWeight([earlier, later], weighIns: [later.id: note])
        XCTAssertEqual(annotated.readings, [earlier, later])
        XCTAssertEqual(annotated.latest?.readingID, earlier.id)

        try reopened.deleteWeighIn(later)
        let deleted = try XCTUnwrap(BodyStore(fileURL: file).weighInsForBackup().first)
        XCTAssertEqual(deleted.healthAction, .deleted)
        let refreshed = BodyStore.buildWeight([earlier, later], weighIns: [later.id: deleted])
        XCTAssertEqual(refreshed.readings, [earlier])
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
