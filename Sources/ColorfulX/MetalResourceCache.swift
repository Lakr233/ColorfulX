import Foundation
import Metal

/// Shares Metal resources per device. Every resource is built once under its own lock,
/// so asking for one never waits for another to compile.
final class MetalResourceCache: @unchecked Sendable {
    static let shared = MetalResourceCache()

    /// A failed build is not remembered; the next caller tries again.
    private final class Slot<Value> {
        private let lock = NSLock()
        private var value: Value?

        func value(orMake make: () throws -> Value) rethrows -> Value {
            try lock.withLock {
                if let value { return value }
                let made = try make()
                value = made
                return made
            }
        }
    }

    private final class DeviceResources {
        let commandQueue = Slot<any MTLCommandQueue>()
        let library = Slot<any MTLLibrary>()
        var pipelines: [String: Slot<any MTLComputePipelineState>] = [:]
    }

    // Guards `table` and the `DeviceResources` in it, only long enough to find a slot.
    private let lock = NSLock()
    private let table = NSMapTable<AnyObject, DeviceResources>(
        keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory)
    private let makeLibrary: @Sendable (any MTLDevice) throws -> any MTLLibrary

    init(makeLibrary: @escaping @Sendable (any MTLDevice) throws -> any MTLLibrary = loadLibrary) {
        self.makeLibrary = makeLibrary
    }

    func commandQueue(for device: any MTLDevice) -> (any MTLCommandQueue)? {
        try? withResources(for: device) { $0.commandQueue }.value {
            guard let queue = device.makeCommandQueue() else { throw MetalLink.MetalError.missingQualifiedHardware }
            return queue
        }
    }

    func library(for device: any MTLDevice) throws -> any MTLLibrary {
        try withResources(for: device) { $0.library }.value { try makeLibrary(device) }
    }

    func computePipelineState(for device: any MTLDevice, functionName: String) throws
        -> (any MTLComputePipelineState)?
    {
        guard let function = try library(for: device).makeFunction(name: functionName) else { return nil }
        let slot = withResources(for: device) { resources in
            if let existing = resources.pipelines[functionName] { return existing }
            let slot = Slot<any MTLComputePipelineState>()
            resources.pipelines[functionName] = slot
            return slot
        }
        return try slot.value { try device.makeComputePipelineState(function: function) }
    }

    /// Xcode compiles `MetalProgram.metal` into the bundle's default library,
    /// while `swift build` may copy the source as is, leaving it to be compiled here.
    @Sendable static func loadLibrary(for device: any MTLDevice) throws -> any MTLLibrary {
        do {
            return try device.makeDefaultLibrary(bundle: .module)
        } catch {
            guard let source = Bundle.module.url(forResource: "MetalProgram", withExtension: "metal") else {
                throw error
            }
            return try device.makeLibrary(source: String(contentsOf: source, encoding: .utf8), options: nil)
        }
    }

    private func withResources<T>(for device: any MTLDevice, _ body: (DeviceResources) -> T) -> T {
        lock.withLock {
            if let existing = table.object(forKey: device) { return body(existing) }
            let resources = DeviceResources()
            table.setObject(resources, forKey: device)
            return body(resources)
        }
    }
}

public extension MTLDevice {
    func createColorfulLibrary() throws -> MTLLibrary { try MetalResourceCache.shared.library(for: self) }
}
