import AppKit
import MetalKit
import simd
import ImageIO
import UniformTypeIdentifiers

private let shader = """
#include <metal_stdlib>
using namespace metal;
struct VertexIn { float3 position [[attribute(0)]]; float3 normal [[attribute(1)]]; float4 color [[attribute(2)]]; float4 material [[attribute(3)]]; };
struct Uniforms { float4x4 vp; float4 eyeWetness; float4 atmosphere; float4 right; float4 up; float4 forward; };
struct SkyOut { float4 position [[position]]; float2 uv; };
vertex SkyOut sky_vertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return {float4(p * 2.0 - 1.0, 0.999, 1.0), p};
}
float2 skyUV(float3 ray) {
    return float2(atan2(ray.z, ray.x) / (2.0 * M_PI_F) + 0.5, acos(clamp(ray.y, -1.0, 1.0)) / M_PI_F);
}
fragment float4 sky_fragment(SkyOut in [[stage_in]], constant Uniforms &u [[buffer(1)]], texture2d<float> sky [[texture(2)]], sampler skySampler [[sampler(0)]]) {
    float2 screen = in.uv * 2.0 - 1.0;
    float3 ray = normalize(u.forward.xyz + u.right.xyz * screen.x * u.atmosphere.y * 0.57735027 + u.up.xyz * screen.y * 0.57735027);
    float3 color = sky.sample(skySampler, skyUV(ray)).rgb;
    return float4(color * mix(float3(1.0), float3(0.76,0.57,0.50), u.atmosphere.x),1.0);
}
struct Out { float4 position [[position]]; float3 world; float3 normal; float4 color; float4 material; };
vertex Out district_vertex(VertexIn in [[stage_in]], constant Uniforms &u [[buffer(1)]]) {
    return {u.vp * float4(in.position, 1), in.position, in.normal, in.color, in.material};
}
fragment float4 district_fragment(Out in [[stage_in]], constant Uniforms &u [[buffer(1)]], texture2d<float> asphalt [[texture(0)]], texture2d<float> brick [[texture(1)]], texture2d<float> sky [[texture(2)]], sampler materialSampler [[sampler(0)]]) {
    float3 n = normalize(in.normal); float3 light = normalize(float3(-0.4, 0.8, -0.3));
    float diffuse = 0.36 + 0.64 * max(dot(n, light), 0.0);
    float grain = fract(sin(dot(floor(in.world * 8.0), float3(12.9898,78.233,37.719))) * 43758.5453);
    float roughness = clamp(in.material.x, 0.04, 1.0);
    float rain = clamp(u.eyeWetness.w * in.material.y, 0.0, 1.0);
    // Road materials supply exposure; sheltered surfaces remain dry.
    float3 surface = float3(1.0);
    if (in.material.z > 0.5 && in.material.z < 1.5) surface = mix(float3(1.0), asphalt.sample(materialSampler, in.world.xz * 0.22).rgb * 1.5, 0.65);
    if (in.material.z > 2.5 && in.material.z < 3.5) {
        float2 uv = abs(n.x) > abs(n.z) ? in.world.zy : in.world.xy;
        surface = mix(float3(1.0), brick.sample(materialSampler, uv * 0.32).rgb * 1.4, 0.65);
    }
    float3 base = in.color.rgb * surface * (0.92 + grain * 0.12) * (1.0 - rain * 0.24);
    float3 eye = normalize(u.eyeWetness.xyz - in.world);
    float spec = pow(max(dot(reflect(-light,n),eye),0.0), mix(5.0, 65.0, 1.0 - roughness + rain * roughness * 0.65));
    float3 daylight = mix(float3(1.0,0.99,0.94),float3(1.0,0.75,0.54),u.atmosphere.x);
    float3 lit = base * diffuse * daylight * (1.0 - u.atmosphere.x * 0.22) + spec * (0.04 + 0.27 * rain) * float3(1.0,0.84,0.64);
    if (rain > 0.001 && n.y > 0.8) {
        float3 reflectedSky = sky.sample(materialSampler, skyUV(reflect(-eye,n))).rgb;
        lit += reflectedSky * rain * 0.20;
    }
    float fog = clamp((distance(u.eyeWetness.xyz, in.world) - 40.0) / 160.0, 0.0, 0.72);
    return float4(mix(lit, float3(0.47,0.55,0.56),fog), in.color.a);
}
"""
private struct Uniforms { var vp: simd_float4x4; var eyeWetness: SIMD4<Float>; var atmosphere: SIMD4<Float>; var right: SIMD4<Float>; var up: SIMD4<Float>; var forward: SIMD4<Float> }
private func perspective(_ aspect: Float) -> simd_float4x4 {
    let y: Float = 1 / tan(.pi / 6), x = y / aspect, n: Float = 0.1, f: Float = 250
    return simd_float4x4(columns: (SIMD4(x,0,0,0), SIMD4(0,y,0,0), SIMD4(0,0,f/(n-f),-1), SIMD4(0,0,n*f/(n-f),0)))
}
private func view(eye: SIMD3<Float>, target: SIMD3<Float>) -> simd_float4x4 {
    let z = simd_normalize(eye - target), x = simd_normalize(simd_cross(SIMD3<Float>(0,1,0), z)), y = simd_cross(z,x)
    return simd_float4x4(columns: (SIMD4(x.x,y.x,z.x,0), SIMD4(x.y,y.y,z.y,0), SIMD4(x.z,y.z,z.z,0), SIMD4(-simd_dot(x,eye),-simd_dot(y,eye),-simd_dot(z,eye),1)))
}
struct CameraControl { var mode = 0; var orbit: Float = 0 }
private func clippedCamera(_ eye: SIMD3<Float>, _ target: SIMD3<Float>) -> SIMD3<Float> {
    func blocked(_ p: SIMD3<Float>) -> Bool {
        let x = p.x, z = p.z
        if p.y > 3.8 { return false }
        if x > 5.30 && x < 5.90 && ((z > -0.3 && z < 6.25) || (z > 8.75 && z < 15.3)) { return true }
        if x > 11.0 && x < 11.8 && z > -0.3 && z < 15.3 { return true }
        if x > 5.3 && x < 11.8 && ((z > -0.3 && z < 0.5) || (z > 14.5 && z < 15.3)) { return true }
        for cell in 1...5 {
            let start = Float(cell) * 24
            if x > 6.2 && x < 11.8 && z > start + 4.7 && z < start + 13.3 { return true }
            if x > 7 && x < 10.6 && z > start + 17.3 && z < start + 20.7 { return true }
        }
        return false
    }
    var safe = target
    for step in 1...40 {
        let p = simd_mix(target, eye, SIMD3<Float>(repeating: Float(step) / 40))
        if blocked(p) { break }; safe = p
    }
    return safe
}
private func camera(_ world: DistrictWorld, _ control: CameraControl) -> (SIMD3<Float>, SIMD3<Float>) {
    let car = world.car, s = sin(car.heading), c = cos(car.heading)
    func local(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3(car.x+x*c+z*s, y, car.z-x*s+z*c) }
    if control.mode == 1 { return (local(3.2,1.65,-1.45), local(0.75,1.05,-0.35)) }
    if control.mode == 2 { return (local(2.2,2.15,2.6), local(0.35,1.15,0.0)) }
    let target = SIMD3(world.playerX, Float(1.15), world.playerZ)
    let angle = world.heading + control.orbit
    var eye = target + SIMD3(-sin(angle) * (world.inCar ? 7 : 4.5), world.inCar ? 3.3 : 1.1, -cos(angle) * (world.inCar ? 7 : 4.5))
    // Follow camera cannot cross the workshop shell; the doorway is intentionally open.
    if world.playerX > 5.7 && world.playerZ < 15 {
        eye.x = min(11.0, max(5.95, eye.x)); eye.z = min(14.3, max(0.7, eye.z)); eye.y = min(3.15, eye.y)
    } else if eye.x > 5.25 && eye.z < 15 && !(eye.z > 6.3 && eye.z < 8.7) { eye.x = 5.25 }
    let focus = target + SIMD3(sin(angle)*1.5, 0, cos(angle)*1.5)
    return (clippedCamera(eye, target), focus)
}
final class DistrictRenderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let skyPipeline: MTLRenderPipelineState
    private let asphaltTexture: MTLTexture
    private let brickTexture: MTLTexture
    private let skyTexture: MTLTexture
    private let materialSampler: MTLSamplerState
    private let skySampler: MTLSamplerState
    private let depth: MTLDepthStencilState
    private let slots = DispatchSemaphore(value: 3)
    private let lock = NSLock()
    private(set) var gpuMilliseconds: [Double] = []
    private(set) var errors: [String] = []
    private var pending = DispatchGroup()
    private var staticBuffers: [Int: (MTLBuffer, Int)] = [:]
    private var dynamicBuffers: [MTLBuffer?] = [nil, nil, nil]
    private var nextSlot = 0
    private let collectMetrics: Bool
    private var previousEye: SIMD3<Float>?
    private(set) var staticBuilds = 0
    private(set) var staticHits = 0
    private(set) var staticEvictions = 0
    init(device: MTLDevice, collectMetrics: Bool = true) throws {
        self.device = device
        self.collectMetrics = collectMetrics
        guard let queue = device.makeCommandQueue() else { throw RenderError.message("Metal command queue unavailable") }; self.queue = queue
        func loadSurface(_ name: String) throws -> MTLTexture {
            guard let data = districtTextureData(name),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let bitmap = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
                throw RenderError.message("Cannot decode embedded sRGB surface: \(name)")
            }
            bitmap.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: image.width, height: image.height, mipmapped: true)
            desc.storageMode = .shared; desc.usage = .shaderRead
            guard let pixels = bitmap.data, let tex = device.makeTexture(descriptor: desc),
                  let cmd = queue.makeCommandBuffer(), let blit = cmd.makeBlitCommandEncoder() else {
                throw RenderError.message("Cannot allocate embedded surface: \(name)")
            }
            tex.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: pixels, bytesPerRow: bitmap.bytesPerRow)
            blit.generateMipmaps(for: tex); blit.endEncoding(); cmd.commit(); cmd.waitUntilCompleted()
            guard cmd.status == .completed else { throw RenderError.message("Cannot generate mipmaps for \(name)") }
            return tex
        }
        asphaltTexture = try loadSurface("asphalt"); brickTexture = try loadSurface("brick"); skyTexture = try loadSurface("sky")
        let sm = MTLSamplerDescriptor(); sm.minFilter = .linear; sm.magFilter = .linear; sm.mipFilter = .linear; sm.maxAnisotropy = 8; sm.sAddressMode = .repeat; sm.tAddressMode = .repeat
        let ss = MTLSamplerDescriptor(); ss.minFilter = .linear; ss.magFilter = .linear; ss.mipFilter = .linear; ss.sAddressMode = .repeat; ss.tAddressMode = .clampToEdge
        guard let material = device.makeSamplerState(descriptor: sm), let sky = device.makeSamplerState(descriptor: ss) else { throw RenderError.message("Metal sampler unavailable") }
        materialSampler = material; skySampler = sky
        let lib = try device.makeLibrary(source: shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor(); descriptor.vertexFunction = lib.makeFunction(name: "district_vertex"); descriptor.fragmentFunction = lib.makeFunction(name: "district_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb; descriptor.depthAttachmentPixelFormat = .depth32Float
        let vd = MTLVertexDescriptor()
        for (index, offset, format) in [(0,0,MTLVertexFormat.float3), (1,16,.float3), (2,32,.float4), (3,48,.float4)] {
            vd.attributes[index].format = format; vd.attributes[index].offset = offset; vd.attributes[index].bufferIndex = 0
        }
        vd.layouts[0].stride = MemoryLayout<DistrictVertex>.stride; descriptor.vertexDescriptor = vd
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let skyDescriptor = MTLRenderPipelineDescriptor(); skyDescriptor.vertexFunction = lib.makeFunction(name: "sky_vertex"); skyDescriptor.fragmentFunction = lib.makeFunction(name: "sky_fragment"); skyDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb; skyDescriptor.depthAttachmentPixelFormat = .depth32Float
        skyPipeline = try device.makeRenderPipelineState(descriptor: skyDescriptor)
        let dd = MTLDepthStencilDescriptor(); dd.depthCompareFunction = .less; dd.isDepthWriteEnabled = true
        guard let ds = device.makeDepthStencilState(descriptor: dd) else { throw RenderError.message("Metal depth state unavailable") }; depth = ds
    }
    func render(world: DistrictWorld, color: MTLTexture, depthTexture: MTLTexture, drawable: CAMetalDrawable? = nil, cameraControl: CameraControl = CameraControl()) throws {
        slots.wait()
        do {
            let residents = Set(world.visualCells)
            for key in Array(staticBuffers.keys) where !residents.contains(key) { staticBuffers.removeValue(forKey: key); staticEvictions += 1 }
            for cell in world.visualCells {
                if staticBuffers[cell] != nil { staticHits += 1; continue }
                let vertices = districtStaticVertices(cell: cell)
                guard !vertices.isEmpty, let buffer = device.makeBuffer(bytes: vertices, length: vertices.count * MemoryLayout<DistrictVertex>.stride) else { throw RenderError.message("Static cell allocation failed") }
                staticBuffers[cell] = (buffer, vertices.count); staticBuilds += 1
            }
            let vertices = districtDynamicVertices(world: world)
            let length = vertices.count * MemoryLayout<DistrictVertex>.stride, slot = nextSlot
            nextSlot = (nextSlot + 1) % 3
            if dynamicBuffers[slot] == nil || dynamicBuffers[slot]!.length < length { dynamicBuffers[slot] = device.makeBuffer(length: max(length * 2, 4096), options: .storageModeShared) }
            guard !vertices.isEmpty, let buffer = dynamicBuffers[slot], let command = queue.makeCommandBuffer() else { throw RenderError.message("Metal frame allocation failed") }
            vertices.withUnsafeBytes { if let source = $0.baseAddress { memcpy(buffer.contents(), source, length) } }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = color; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.47, green: 0.55, blue: 0.56, alpha: 1)
            pass.depthAttachment.texture = depthTexture; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .dontCare; pass.depthAttachment.clearDepth = 1
            guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { throw RenderError.message("Metal encoder unavailable") }
            let (desiredEye, target) = camera(world, cameraControl)
            let smoothedEye = previousEye.map { simd_mix($0, desiredEye, SIMD3<Float>(repeating: 0.18)) } ?? desiredEye
            let eye = cameraControl.mode == 0 ? clippedCamera(smoothedEye, SIMD3(world.playerX, 1.15, world.playerZ)) : smoothedEye
            previousEye = eye
            let dusk = min(1, max(0, (world.time - 20) / 40))
            let forward = simd_normalize(target-eye), right = simd_normalize(simd_cross(forward, SIMD3<Float>(0,1,0))), up = simd_cross(right,forward)
            var u = Uniforms(vp: perspective(Float(color.width) / Float(color.height)) * view(eye: eye, target: target), eyeWetness: SIMD4(eye.x, eye.y, eye.z, world.wetness), atmosphere: SIMD4(dusk, Float(color.width)/Float(color.height),0,0), right: SIMD4(right,0), up: SIMD4(up,0), forward: SIMD4(forward,0))
            encoder.setRenderPipelineState(skyPipeline); encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1); encoder.setFragmentTexture(skyTexture, index: 2); encoder.setFragmentSamplerState(skySampler, index: 0); encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.setRenderPipelineState(pipeline); encoder.setDepthStencilState(depth); encoder.setCullMode(.none)
            encoder.setFragmentTexture(asphaltTexture, index: 0); encoder.setFragmentTexture(brickTexture, index: 1)
            encoder.setFragmentTexture(skyTexture, index: 2); encoder.setFragmentSamplerState(materialSampler, index: 0)
            encoder.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1); encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
            for cell in world.visualCells { if let item = staticBuffers[cell] { encoder.setVertexBuffer(item.0, offset: 0, index: 0); encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: item.1) } }
            encoder.setVertexBuffer(buffer, offset: 0, index: 0); encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertices.count); encoder.endEncoding()
            if let drawable { command.present(drawable) }
            pending.enter(); command.addCompletedHandler { [self] cb in
                lock.lock(); if collectMetrics && cb.gpuEndTime > cb.gpuStartTime { gpuMilliseconds.append((cb.gpuEndTime - cb.gpuStartTime) * 1000) }
                if cb.status == .error && errors.count < 16 { errors.append(cb.error?.localizedDescription ?? "unknown GPU error") }
                lock.unlock(); slots.signal(); pending.leave()
            }; command.commit()
        } catch { slots.signal(); throw error }
    }
    func drain() { pending.wait() }
    func resetMeasurements() { drain(); lock.lock(); gpuMilliseconds.removeAll(); errors.removeAll(); lock.unlock(); staticBuilds = 0; staticHits = 0; staticEvictions = 0; previousEye = nil }
    func resetCamera() { previousEye = nil }
    var cacheInfo: [String: Int] { ["builds": staticBuilds, "hits": staticHits, "evictions": staticEvictions, "resident_cells": staticBuffers.count, "resident_bytes": staticBuffers.values.reduce(0) { $0 + $1.0.length }] }
    func pixelEvidence(_ texture: MTLTexture, pngURL: URL? = nil) throws -> [String: Any] {
        drain()
        let row = ((texture.width * 4 + 255) / 256) * 256
        guard let buffer = device.makeBuffer(length: row * texture.height, options: .storageModeShared), let command = queue.makeCommandBuffer(), let blit = command.makeBlitCommandEncoder() else { throw RenderError.message("Pixel verification allocation failed") }
        blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0), sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1), to: buffer, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * texture.height)
        blit.endEncoding(); command.commit(); command.waitUntilCompleted()
        guard command.status == .completed else { throw RenderError.message("Pixel verification blit failed") }
        let bytes = buffer.contents().assumingMemoryBound(to: UInt8.self)
        var colors = Set<UInt32>(), checksum: UInt64 = 0
        for y in 0..<texture.height { for x in 0..<texture.width { let p = y * row + x * 4; let value = UInt32(bytes[p]) | UInt32(bytes[p+1]) << 8 | UInt32(bytes[p+2]) << 16 | UInt32(bytes[p+3]) << 24; colors.insert(value); checksum = checksum &+ UInt64(value) } }
        guard colors.count > 2 else { throw RenderError.message("Offscreen output has fewer than three distinct colors") }
        if let url = pngURL {
            let data = Data(bytes: bytes, count: row * texture.height) as CFData
            guard let provider = CGDataProvider(data: data), let colorSpace = CGColorSpace(name: CGColorSpace.sRGB), let image = CGImage(width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent), let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw RenderError.message("PNG creation failed") }
            CGImageDestinationAddImage(dest, image, nil); guard CGImageDestinationFinalize(dest) else { throw RenderError.message("PNG write failed") }
        }
        return ["distinct_colors": colors.count, "pixel_checksum": checksum, "note": "Non-uniform output only; not human visual validation"]
    }
}
enum RenderError: Error { case message(String) }
func makeTargets(device: MTLDevice, width: Int, height: Int) throws -> (MTLTexture, MTLTexture) {
    let c = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false); c.usage = [.renderTarget, .shaderRead]; c.storageMode = .private
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false); d.usage = .renderTarget; d.storageMode = .private
    guard let color = device.makeTexture(descriptor: c), let depth = device.makeTexture(descriptor: d) else { throw RenderError.message("Metal textures unavailable") }; return (color, depth)
}
