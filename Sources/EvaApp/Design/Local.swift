import SwiftUI

/// View-local state, equivalent to `@State`.
///
/// In the macOS 27 SDK `@State` is a compiler macro whose plugin ships only with
/// full Xcode. This wrapper stores the same `State` value, so Eva also builds
/// with just the Command Line Tools.
@propertyWrapper
struct Local<Value>: DynamicProperty {
    private var storage: State<Value>

    init(wrappedValue: Value) {
        storage = State(initialValue: wrappedValue)
    }

    var wrappedValue: Value {
        get { storage.wrappedValue }
        nonmutating set { storage.wrappedValue = newValue }
    }

    var projectedValue: Binding<Value> { storage.projectedValue }
}
