import SwiftUI
import XCTest
@testable import TidyMacApp

/// Rules of the app layer: what is shown for a result, and what may be removed.
final class ModelTests: XCTestCase {

    func testLoadableKeepsTheLastValueWhenARefreshFails() {
        var state = Loadable<Int>()
        XCTAssertTrue(state.isIdle)
        state.begin()
        state.finish(.success(1))
        state.begin()
        state.finish(.failure(CoreError(message: "disk is gone")))
        XCTAssertEqual(state.value, 1)
        XCTAssertEqual(state.error, "disk is gone")
        XCTAssertFalse(state.isLoading)
    }

    func testCancellingIsNotAnError() {
        var state = Loadable<Int>()
        state.begin()
        state.finish(.failure(CoreError(message: "CANCELLED")))
        XCTAssertNil(state.error)
        XCTAssertTrue(state.isIdle)
    }

    func testOneDuplicateAlwaysStays() throws {
        let group = try XCTUnwrap(DupGroup(from: ["members": [["path": "/a"], ["path": "/b"]]]))
        XCTAssertEqual(DupSelection.removable([group], selected: ["/b"]), ["/b"])
        XCTAssertEqual(DupSelection.removable([group], selected: ["/a", "/b"]), [])
        XCTAssertEqual(DupSelection.fullySelected([group], selected: ["/a", "/b"]), 1)
    }

    func testStorageSegmentsAddUpToWhatIsUsed() {
        let categories = (1...9).compactMap { DiskCategory(from: ["name": "c\($0)", "path": "/c\($0)", "size": UInt64($0 * 100)]) }
        let segments = StorageSegment.breakdown(used: 10_000, categories: categories, limit: 6)
        XCTAssertEqual(segments.reduce(UInt64(0)) { $0 + $1.size }, 10_000)
        XCTAssertEqual(segments.first?.name, "c9")
        XCTAssertEqual(segments.count, 8)
    }

    func testStorageSegmentsSurviveOverlappingCategories() {
        let categories = [DiskCategory(from: ["name": "big", "path": "/b", "size": UInt64(500)])].compactMap { $0 }
        XCTAssertEqual(StorageSegment.breakdown(used: 100, categories: categories).count, 1)
    }

    func testOutcomeOffersUndoOnlyForStagedItems() throws {
        let soft = try XCTUnwrap(CleanResult(from: [
            "mode": "soft_delete", "files_removed": 2, "bytes_staged": UInt64(2048), "session_id": "s1",
        ]))
        XCTAssertEqual(Outcome(clean: soft).undoSessionId, "s1")
        let hard = try XCTUnwrap(CleanResult(from: [
            "mode": "hard_delete", "files_removed": 2, "bytes_freed": UInt64(2048), "session_id": "s2",
        ]))
        XCTAssertNil(Outcome(clean: hard).undoSessionId)
    }

    func testPartialUndoIsReportedAsSuch() throws {
        let result = try XCTUnwrap(UndoResult(from: ["restored_count": 1, "remaining": 2, "errors": ["exists"]]))
        let outcome = Outcome(undo: result)
        XCTAssertEqual(outcome.tone, .partial)
        XCTAssertNotNil(outcome.message)
    }

    func testDatesWithNanoseconds() {
        XCTAssertEqual(Dates.parse("2026-01-01T00:00:00.123456789+00:00"), Dates.parse("2026-01-01T00:00:00Z"))
        XCTAssertNotNil(Dates.parse("2026-01-01T00:00:00Z"))
        XCTAssertNil(Dates.parse("yesterday"))
    }

    func testStartupItemNames() {
        func name(_ program: String?) -> String? {
            StartupItemInfo(from: ["label": "com.x.y", "program": program as Any])?.displayName
        }
        XCTAssertEqual(name("/Applications/Docker.app/Contents/MacOS/x"), "Docker")
        XCTAssertEqual(name("/usr/local/bin/agent"), "agent")
        XCTAssertEqual(name("/usr/bin/defaults"), "com.x.y")
        XCTAssertEqual(name(nil), "com.x.y")
    }

    /// Runs against the linked Rust library; changes nothing.
    func testBridgeTalksToTheCore() throws {
        XCTAssertNotEqual(TidyMacBridge.shared.version(), "unknown")
        let volume = try TidyMacBridge.shared.volumeUsage().get()
        XCTAssertGreaterThan(volume.total, volume.available)
        XCTAssertGreaterThan(try TidyMacBridge.shared.config().get().retentionDays, 0)
        XCTAssertTrue(try TidyMacBridge.shared.profilesList().get().contains { $0.name == "quick" })
    }

    func testEveryPageHasItsOwnShortcut() {
        let listed = SidebarItem.sections.flatMap { $0.items }
        XCTAssertEqual(Set(listed), Set(SidebarItem.allCases))
        XCTAssertEqual(Set(listed.map { $0.shortcut.character }).count, listed.count)
    }
}
