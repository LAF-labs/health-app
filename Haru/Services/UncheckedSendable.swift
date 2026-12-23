/// Carries a value Apple documents as thread-safe but has not marked Sendable.
struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
