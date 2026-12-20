import Foundation

/// Giá trị an toàn đa luồng (đọc từ hàng đợi video, ghi từ main).
final class LockedBox<Value> {
    private var _value: Value
    private let lock = NSLock()

    init(_ value: Value) { _value = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return _value }
        set { lock.lock(); _value = newValue; lock.unlock() }
    }
}
