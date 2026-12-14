import Foundation
import Metal

enum MetalProgram: String, Hashable {
    case colorful = """
        #include <metal_stdlib>
        using namespace metal;
        #define COLOR_SOLT 8
        typedef struct {
            int32_t point_count;
            float bias, power, noise;
            float2 points[COLOR_SOLT];
            float4 colors[COLOR_SOLT];
        } Uniforms;
        float2 hash23(float3 p3) {
            p3 = fract(p3 * float3(443.897, 441.423, .0973));
            p3 += dot(p3, p3.yzx + 19.19);
            return fract((p3.xx + p3.yz) * p3.zy);
        }
        float3 LABToXYZ(float3 lab) {
            float y = (lab.x + 16.0f) / 116.0f;
            float3 f = float3(lab.y / 500.0f + y, y, y - lab.z / 200.0f);
            float3 f3 = f * f * f;
            return select((f - 0.137931034f) / 7.787f, f3, f3 > 0.008856f) * float3(95.047f, 100.0f, 108.883f);
        }
        float3 xyz_to_rgb(float3 xyz) {
            float3 p = xyz / 100.0f;
            float3 rgb = float3(
                dot(p, float3(3.2406f, -1.5372f, -0.4986f)),
                dot(p, float3(-0.9689f, 1.8758f, 0.0415f)),
                dot(p, float3(0.0557f, -0.2040f, 1.0570f))
            );
            return select(12.92f * rgb, 1.055f * pow(max(rgb, 0.0f), 0.41666667f) - 0.055f, rgb > 0.0031308f);
        }
        kernel void blend_colors(texture2d<float, access::write> output [[texture(4)]],
                                 constant Uniforms &uniforms [[buffer(0)]],
                                 uint2 gid [[thread_position_in_grid]]) {
            float2 size = float2(output.get_width(), output.get_height());
            float2 noise = hash23(float3(float2(gid) / size.x, 0.0f));
            float2 uv = (float2(gid) + sin(noise * 2.0f * M_PI_F) * uniforms.noise) / size.x;
            float4 col = float4(0.0f);
            float total = 0.0f;
            for (int i = 0; i < uniforms.point_count; i++) {
                float w = 1.0f / (uniforms.bias + pow(length(uv - uniforms.points[i] * float2(1.0f, size.y / size.x)), uniforms.power));
                col += uniforms.colors[i] * w;
                total += w;
            }
            if (total != 0.0f) { col /= total; }
            float alpha = clamp(col.w, 0.0f, 1.0f);
            output.write(clamp(float4(xyz_to_rgb(LABToXYZ(col.xyz)) * alpha, alpha), 0.0f, 1.0f), gid);
        }
        """
}

final class MetalResourceCache: @unchecked Sendable {
    static let shared = MetalResourceCache()

    private final class DeviceResources {
        var commandQueue: (any MTLCommandQueue)?
        var libraries: [MetalProgram: any MTLLibrary] = [:]
        var pipelines: [MetalProgram: [String: any MTLComputePipelineState]] = [:]
    }

    private let lock = NSLock()
    private let table = NSMapTable<AnyObject, DeviceResources>(
        keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory)

    func commandQueue(for device: any MTLDevice) -> (any MTLCommandQueue)? {
        withResources(for: device) { entry in
            if let queue = entry.commandQueue { return queue }
            entry.commandQueue = device.makeCommandQueue()
            return entry.commandQueue
        }
    }

    func library(for device: any MTLDevice, program: MetalProgram = .colorful) throws -> any MTLLibrary {
        try withResources(for: device) { try libraryLocked(in: $0, device: device, program: program) }
    }

    func computePipelineState(for device: any MTLDevice, program: MetalProgram = .colorful, functionName: String) throws
        -> (any MTLComputePipelineState)?
    {
        try withResources(for: device) { entry in
            if let existing = entry.pipelines[program]?[functionName] { return existing }
            let library = try libraryLocked(in: entry, device: device, program: program)
            guard let function = library.makeFunction(name: functionName) else { return nil }
            let pipeline = try device.makeComputePipelineState(function: function)
            entry.pipelines[program, default: [:]][functionName] = pipeline
            return pipeline
        }
    }

    private func libraryLocked(in entry: DeviceResources, device: any MTLDevice, program: MetalProgram) throws
        -> any MTLLibrary
    {
        if let existing = entry.libraries[program] { return existing }
        let library = try device.makeLibrary(source: program.rawValue, options: nil)
        entry.libraries[program] = library
        return library
    }

    private func withResources<T>(for device: any MTLDevice, _ body: (DeviceResources) throws -> T) rethrows -> T {
        try lock.withLock {
            if let existing = table.object(forKey: device) { return try body(existing) }
            let entry = DeviceResources()
            table.setObject(entry, forKey: device)
            return try body(entry)
        }
    }
}

public extension MTLDevice {
    func createColorfulLibrary() throws -> MTLLibrary {
        try MetalResourceCache.shared.library(for: self, program: .colorful)
    }
}
