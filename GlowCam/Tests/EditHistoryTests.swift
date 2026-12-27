import XCTest
@testable import GlowCam

final class EditHistoryTests: XCTestCase {
    func testUndoRedo() {
        var h = EditHistory(0)
        XCTAssertFalse(h.canUndo)
        h.record(1); h.record(2)
        XCTAssertEqual(h.undo(), 1)
        XCTAssertEqual(h.undo(), 0)
        XCTAssertNil(h.undo())
        XCTAssertEqual(h.redo(), 1)
        XCTAssertEqual(h.current, 1)
        h.record(5)                       // nhánh mới xoá làm lại
        XCTAssertFalse(h.canRedo)
        XCTAssertEqual(h.undo(), 1)
    }

    func testIgnoresDuplicatesAndLimit() {
        var h = EditHistory(0, limit: 3)
        h.record(0)
        XCTAssertFalse(h.canUndo)
        for i in 1...10 { h.record(i) }
        var steps = 0
        while h.undo() != nil { steps += 1 }
        XCTAssertEqual(steps, 3)
        XCTAssertEqual(h.current, 7)
    }

    func testEditorState() {
        var a = EditorState(settings: .off, adjustments: ImageAdjustments())
        let b = a
        a.adjustments.brightness = 0.3
        XCTAssertNotEqual(a, b)
    }
}
