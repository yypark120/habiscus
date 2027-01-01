// Renders Habiscus's creatures, hillside and app icon at four times of day. Run through tools/render_art.sh.
// Usage: art [quality 0.1...1] [creatures|hill|icons|all] [times, such as 2,3] [one creature, such as outdoor]
// Times: 0 midday, 1 night, 2 morning, 3 evening.
import AppKit
import Metal
import simd

typealias V = SIMD3<Float>
struct Params { var w: Int32 = 0, h: Int32 = 0, kind: Int32 = 0, asleep: Int32 = 0, night: Int32 = 0, spp: Int32 = 0, seed: Int32 = 0, backdrop: Int32 = 0; var tris: Float = 0; var layer: Int32 = 0; var look: Int32 = 0; var near: Int32 = 0 }
struct RNG { var s: UInt64; mutating func f(_ a: Float = 0, _ b: Float = 1) -> Float { s = s &* 6364136223846793005 &+ 1442695040888963407; return a + (b - a) * Float((s >> 33) & 0xFFFFFF) / Float(0xFFFFFF) } }
func lin(_ h: UInt32) -> V { let c = V(Float(h >> 16 & 255), Float(h >> 8 & 255), Float(h & 255)) / 255; return V(pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2)) }

struct Mesh {
    var v: [MTLPackedFloat3] = [], c: [MTLPackedFloat3] = []
    mutating func tri(_ a: V, _ b: V, _ d: V, _ ca: V, _ cb: V, _ cd: V) { for p in [a, b, d] { v.append(MTLPackedFloat3Make(p.x, p.y, p.z)) }; for p in [ca, cb, cd] { c.append(MTLPackedFloat3Make(p.x, p.y, p.z)) } }
    /// One curved, tapering blade of grass.
    mutating func blade(_ at: V, _ len: Float, _ width: Float, _ r: inout RNG) {
        let a = r.f(0, 2 * .pi), bend = r.f(0.15, 0.75) * len, lean = V(cos(a), 0, sin(a)), t = r.f(0, 2 * .pi), side = V(cos(t), 0, sin(t)) * width
        let hue = r.f(), base = lin(0x22381A), tip = hue < 0.12 ? lin(0xA39C5A) : lin(0x55803A) * (1 - hue) + lin(0x8DAE52) * hue, n = 4
        func p(_ k: Int) -> (V, Float, V) { let s = Float(k) / Float(n); return (at + V(0, len * s * (1 - 0.18 * s * bend / len), 0) + lean * bend * s * s, 1 - s * s, base + (tip - base) * min(1, s * 1.25)) }
        for k in 0..<n { let (a, wa, ca) = p(k), (b, wb, cb) = p(k + 1); tri(a - side * wa, a + side * wa, b + side * wb, ca, ca, cb); if k < n - 1 { tri(a - side * wa, b + side * wb, b - side * wb, ca, cb, cb) } }
    }
    mutating func clover(_ at: V, _ h: Float, _ size: Float, _ r: inout RNG) {
        let top = at + V(r.f(-0.05, 0.05), h, r.f(-0.05, 0.05)), g = lin(0x4A7D3A) * r.f(0.8, 1.3), a0 = r.f(0, 6.28)
        for k in 0..<3 { let a = a0 + Float(k) * 2.094, m = top + V(cos(a), 0.10, sin(a)) * size
            for j in 0..<8 { func q(_ j: Int) -> V { let b = Float(j) / 8 * 2 * .pi; return m + V(cos(b), 0.15 * cos(b - a), sin(b)) * size * 0.92 }; tri(m, q(j), q(j + 1), g * 1.35, g, g) } }
        tri(at, at + V(0.015, 0, 0), top, g, g, g)
    }
}
func ground(_ x: Float, _ z: Float) -> Float { 0.28 * sin(x * 0.33 + 1) * cos(z * 0.21) + 0.12 * sin(x * 0.9 + z * 0.6) + 0.5 * sin(x * 0.16 + 0.6) * min(1, max(0, -(z + 4) / 20)) - (z < -24 ? 0.03 * (z + 24) * (z + 24) : 0) }
func hill() -> Mesh {
    var m = Mesh(), r = RNG(s: 75)
    let s: Float = 0.5
    for i in 0..<80 { for j in 0..<100 { let x = -20 + Float(i) * s, z = 16 - Float(j) * s
        func p(_ a: Float, _ b: Float) -> V { V(a, ground(a, b) - 0.02, b) }; let c = lin(0x24401A)
        tri3(&m, p(x, z), p(x + s, z), p(x + s, z - s), p(x, z - s), c) } }
    for _ in 0..<190_000 { let z = r.f(-32, 15), x = r.f(-17, 17), patch = sin(x * 0.8 + 2) * sin(z * 0.55) ; m.blade(V(x, ground(x, z) - 0.03, z), r.f(0.16, 0.40) * (1 + 0.45 * patch), r.f(0.016, 0.032), &r) }
    for _ in 0..<2600 { let z = r.f(-20, 15), x = r.f(-16, 16); if sin(x * 0.7) * cos(z * 0.5 + 1) > 0.15 { m.clover(V(x, ground(x, z), z), r.f(0.22, 0.42), r.f(0.06, 0.10), &r) } }
    return m
}
func tri3(_ m: inout Mesh, _ a: V, _ b: V, _ c: V, _ d: V, _ k: V) { m.tri(a, b, c, k, k, k); m.tri(a, c, d, k, k, k) }
/// Grass around a creature's feet; deeper when it is asleep.
func tuft(_ kind: Int, asleep: Bool) -> Mesh {
    var m = Mesh(), r = RNG(s: UInt64(100 + kind))
    for _ in 0..<(asleep ? 620 : 420) {
        let a = r.f(0, 2 * .pi), q = r.f() * 1.05, x = cos(a) * q, z = sin(a) * q * 0.75, front = z > 0.12
        let edge = 1 - 0.55 * q, tall: Float = asleep ? (front ? 0.46 : 0.60) : (front ? 0.24 : 0.36)
        m.blade(V(x, -0.03, z), r.f(0.55, 1.1) * tall * edge + 0.06, r.f(0.014, 0.028), &r)
    }
    for _ in 0..<7 { let a = r.f(0, 2 * .pi), q = r.f(0.55, 0.9); m.clover(V(cos(a) * q, 0, sin(a) * q * 0.7), r.f(0.12, 0.24), r.f(0.05, 0.08), &r) }
    return m
}

let dev = MTLCreateSystemDefaultDevice()!, queue = dev.makeCommandQueue()!
let pipe = try! dev.makeComputePipelineState(function: dev.makeLibrary(source: String(contentsOfFile: "tools/art.metal", encoding: .utf8), options: nil).makeFunction(name: "render")!)

func render(_ p0: Params, _ mesh: Mesh, samples: Int) -> CGImage {
    var p = p0; p.tris = Float(mesh.v.count / 3)
    let w = Int(p.w), h = Int(p.h)
    let vb = dev.makeBuffer(bytes: mesh.v, length: mesh.v.count * 12)!, cb = dev.makeBuffer(bytes: mesh.c, length: mesh.c.count * 12)!, acc = dev.makeBuffer(length: w * h * 16)!
    let g = MTLAccelerationStructureTriangleGeometryDescriptor(); g.vertexBuffer = vb; g.vertexStride = 12; g.triangleCount = mesh.v.count / 3
    let d = MTLPrimitiveAccelerationStructureDescriptor(); d.geometryDescriptors = [g]
    let size = dev.accelerationStructureSizes(descriptor: d), acs = dev.makeAccelerationStructure(size: size.accelerationStructureSize)!
    let b = queue.makeCommandBuffer()!, e = b.makeAccelerationStructureCommandEncoder()!
    e.build(accelerationStructure: acs, descriptor: d, scratchBuffer: dev.makeBuffer(length: size.buildScratchBufferSize, options: .storageModePrivate)!, scratchBufferOffset: 0); e.endEncoding(); b.commit(); b.waitUntilCompleted()
    let passes = max(1, samples / 4)
    for i in 0..<passes {
        p.seed = Int32(i + 1); p.spp = 4
        let b = queue.makeCommandBuffer()!, e = b.makeComputeCommandEncoder()!
        e.setComputePipelineState(pipe); e.setBytes(&p, length: MemoryLayout<Params>.stride, index: 0); e.setBuffer(acc, offset: 0, index: 1); e.setAccelerationStructure(acs, bufferIndex: 2)
        e.setBuffer(vb, offset: 0, index: 3); e.setBuffer(cb, offset: 0, index: 4); e.useResource(acs, usage: .read)
        e.dispatchThreads(.init(width: w, height: h, depth: 1), threadsPerThreadgroup: .init(width: 16, height: 8, depth: 1)); e.endEncoding(); b.commit(); b.waitUntilCompleted()
        if let err = b.error { fatalError("GPU: \(err)") }
    }
    let a = acc.contents().bindMemory(to: SIMD4<Float>.self, capacity: w * h), exposure: Float = p.night == 1 ? 1.25 : 0.92
    var px = [UInt8](repeating: 0, count: w * h * 4)
    for i in 0..<(w * h) {
        let s = a[i] / Float(passes * 4), al = min(s.w, 1); guard al > 0 else { continue }
        let x = V(s.x, s.y, s.z) / s.w * exposure, t = simd_clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), V(repeating: 0), V(repeating: 1))
        for k in 0..<3 { px[i * 4 + k] = UInt8(pow(t[k], 1 / 2.2) * al * 255 + 0.5) }; px[i * 4 + 3] = UInt8(al * 255 + 0.5)
    }
    return CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
}
func save(_ i: CGImage, _ path: String) { try! NSBitmapImageRep(cgImage: i).representation(using: path.hasSuffix("jpg") ? .jpeg : .png, properties: [.compressionFactor: 0.9])!.write(to: URL(fileURLWithPath: path)) }
func canvas(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGImage { let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!; c.interpolationQuality = .high; draw(c); return c.makeImage()! }
/// The second picture, clear wherever it is the same as the first.
func changed(_ a: CGImage, _ b: CGImage) -> CGImage {
    let w = a.width, h = a.height
    func bytes(_ i: CGImage) -> [UInt8] { let d = i.dataProvider!.data! as Data; return [UInt8](d) }
    let p = bytes(a); var q = bytes(b)
    for i in 0..<(w * h) where (0..<4).allSatisfy({ abs(Int(p[i * 4 + $0]) - Int(q[i * 4 + $0])) < 3 }) { for k in 0..<4 { q[i * 4 + k] = 0 } }
    return CGContext(data: &q, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
}
var assets = "Habiscus/Assets.xcassets"
/// Morning and evening are separate images. Midday and night share one that switches with light and dark mode.
func store(_ name: String, _ i: [Int: CGImage], _ ext: String) {
    if let day = i[0], let night = i[1] { store(name, day, night, ext) }
    for (n, part) in [(2, "morning"), (3, "evening")] { if let im = i[n] {
        let d = "\(assets)/\(name)-\(part).imageset"; try! FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true); save(im, "\(d)/\(part).\(ext)")
        try! #"{"images":[{"filename":"\#(part).\#(ext)","idiom":"universal"}],"info":{"author":"xcode","version":1}}"#.write(toFile: "\(d)/Contents.json", atomically: true, encoding: .utf8)
    } }
}
func store(_ name: String, _ day: CGImage, _ night: CGImage, _ ext: String) {
    let d = "\(assets)/\(name).imageset"; try? FileManager.default.removeItem(atPath: d); try! FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
    save(day, "\(d)/day.\(ext)"); save(night, "\(d)/night.\(ext)")
    try! #"{"images":[{"filename":"day.\#(ext)","idiom":"universal"},{"appearances":[{"appearance":"luminosity","value":"dark"}],"filename":"night.\#(ext)","idiom":"universal"}],"info":{"author":"xcode","version":1}}"#.write(toFile: "\(d)/Contents.json", atomically: true, encoding: .utf8)
}

@main struct Main { static func main() {
    let q = CommandLine.arguments.count > 1 ? Float(CommandLine.arguments[1])! : 1, part = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "all"
    let kinds = ["water", "main", "outdoor", "diet", "reading", "photo"], t0 = Date()
    let times = CommandLine.arguments.count > 3 ? CommandLine.arguments[3].split(separator: ",").compactMap { Int($0) } : [0, 1, 2, 3]
    let only = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : nil
    if part == "all" || part == "creatures" {
        var all: [[CGImage]] = Array(repeating: [], count: times.count * 2)
        for (k, name) in kinds.enumerated() where only == nil || only == name { for s in 0...1 {
            let m = tuft(k, asleep: s == 1), px = Int32(480 * max(q, 0.6))
            // Three layers, so the app can move the creature and leave the grass where it is.
            var i: [Int: [CGImage]] = [:]
            for n in times { i[n] = (1...3).map { render(Params(w: px, h: px, kind: Int32(k), asleep: Int32(s), night: Int32(n), layer: Int32($0)), m, samples: Int(($0 == 2 ? 320 : 160) * q)) } }
            if q >= 1 { for (l, part) in ["-grass", "", "-front"].enumerated() { store("\(name)-\(s == 0 ? "awake" : "asleep")\(part)", i.mapValues { $0[l] }, "png") } }
            for (j, n) in times.enumerated() { all[j * 2 + s].append(contentsOf: i[n]!) }
        }; print(name, Int(Date().timeIntervalSince(t0)), "s") }
        save(canvas(1680, all.count * 280) { c in for (r, row) in all.enumerated() { c.setFillColor((times[r / 2] == 1 ? NSColor(srgbRed: 0.10, green: 0.21, blue: 0.20, alpha: 1) : NSColor(srgbRed: 0.47, green: 0.64, blue: 0.29, alpha: 1)).cgColor); c.fill(.init(x: 0, y: (all.count - 1 - r) * 280, width: 1680, height: 280))
            for (i, im) in row.enumerated() { c.draw(im, in: .init(x: i / 3 * 280, y: (all.count - 1 - r) * 280, width: 280, height: 280)) } } }, "build/cast.png")
    }
    // Eyes looking left, right and up: only the pixels that differ from the creature looking ahead, to lay over it.
    if part == "all" || part == "eyes" {
        for (k, name) in kinds.enumerated() where only == nil || only == name {
            let m = tuft(k, asleep: false)
            func eyes(_ n: Int, _ look: Int) -> CGImage { render(Params(w: 480, h: 480, kind: Int32(k), night: Int32(n), layer: 2, look: Int32(look), near: 1), m, samples: 320) }
            let ahead = Dictionary(uniqueKeysWithValues: times.map { ($0, eyes($0, 0)) })
            for (way, side) in ["left", "right", "up"].enumerated() {
                store("\(name)-look-\(side)", Dictionary(uniqueKeysWithValues: times.map { ($0, changed(ahead[$0]!, eyes($0, way + 1))) }), "png")
            }
            // Closed, for the widgets, which show everything smaller.
            assets = "HabiscusWidgets/Assets.xcassets"; defer { assets = "Habiscus/Assets.xcassets" }
            store("\(name)-look-shut", Dictionary(uniqueKeysWithValues: times.map { ($0, changed(ahead[$0]!, eyes($0, 4))) }), "png")
            print("eyes", name, Int(Date().timeIntervalSince(t0)), "s")
        }
    }
    if part == "all" || part == "hill" {
        let m = hill(), w = Int32(1290 * max(q, 0.5)), h = Int32(1524 * max(q, 0.5))
        let i = Dictionary(uniqueKeysWithValues: times.map { n in (n, render(Params(w: w, h: h, night: Int32(n), backdrop: 1), m, samples: Int(200 * q))) })
        if q >= 1 { store("hill", i, "jpg") }
        for (n, im) in i { save(im, "build/hill-\(["day", "night", "morning", "evening"][n]).png") }; print("hill", Int(Date().timeIntervalSince(t0)), "s")
    }
    // App icons: each creature on the hill. The hibiscus is the one the app starts with.
    if part == "all" || part == "icons" {
        let back = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: "\(assets)/hill.imageset/day.jpg")))!.cgImage!
        for (k, name) in kinds.enumerated() where only == nil || only == name {
            let one = render(Params(w: 1000, h: 1000, kind: Int32(k)), tuft(k, asleep: false), samples: Int(200 * q)), s = 1024 / CGFloat(back.width) * 1.5
            let icon = canvas(1024, 1024) { c in c.draw(back, in: .init(x: -260, y: -330, width: CGFloat(back.width) * s, height: CGFloat(back.height) * s)); let side: CGFloat = name == "outdoor" ? 960 : 1060; c.draw(one, in: .init(x: 512 - side / 2, y: 20, width: side, height: side)) }
            guard q >= 1 else { save(icon, "build/icon-\(name).png"); continue }
            for (folder, side, entry) in [("AppIcon\(name == "outdoor" ? "" : "-" + name).appiconset", 1024, #""platform":"ios","size":"1024x1024""#), ("icon-\(name).imageset", 240, #""scale":"1x""#)] {
                let d = "\(assets)/\(folder)"; try! FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
                save(canvas(side, side) { $0.draw(icon, in: .init(x: 0, y: 0, width: side, height: side)) }, "\(d)/icon.png")
                try! #"{"images":[{"filename":"icon.png","idiom":"universal",\#(entry)}],"info":{"author":"xcode","version":1}}"#.write(toFile: "\(d)/Contents.json", atomically: true, encoding: .utf8)
            }
            print("icon", name, Int(Date().timeIntervalSince(t0)), "s")
        }
    }
} }
