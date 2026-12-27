import Foundation

/// Lịch sử hoàn tác / làm lại (thuần – có test).
struct EditHistory<State: Equatable> {
    private(set) var current: State
    private var undoStack: [State] = []
    private var redoStack: [State] = []
    let limit: Int

    init(_ initial: State, limit: Int = 50) {
        current = initial
        self.limit = limit
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Ghi trạng thái mới; bỏ qua nếu không đổi. Xoá nhánh làm lại.
    mutating func record(_ state: State) {
        guard state != current else { return }
        undoStack.append(current)
        if undoStack.count > limit { undoStack.removeFirst(undoStack.count - limit) }
        redoStack.removeAll()
        current = state
    }

    mutating func undo() -> State? {
        guard let prev = undoStack.popLast() else { return nil }
        redoStack.append(current)
        current = prev
        return prev
    }

    mutating func redo() -> State? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        current = next
        return next
    }
}

/// Trạng thái chỉnh sửa có thể hoàn tác.
struct EditorState: Equatable {
    var settings: BeautySettings
    var adjustments: ImageAdjustments
}
