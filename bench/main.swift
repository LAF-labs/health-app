import Metal
import Foundation
let dev = MTLCreateSystemDefaultDevice()!, q = dev.makeCommandQueue()!
print("::notice title=gpu::\(dev.name)")
let kinds = ["water": "waterGlass(p, half4(1), size, float3(-.07,.997,0), float2(0), float4(.1,0,.4,.5), 2.+t, .2, -.35)",
             "moon": "moon(p, half4(1), size, 4.+t, .8, float2(.1))",
             "heart": "glassHeart(p, half4(1), size, 4.+t, .66, .2, .5)"]
func source(_ f: String, _ call: String, _ salt: Int) -> String {
    let s = try! String(contentsOfFile: "bench/\(f).metal", encoding: .utf8)
        .replacingOccurrences(of: "#include <SwiftUI/SwiftUI_Metal.h>", with: "")
        .replacingOccurrences(of: "[[ stitchable ]]", with: "static")
    return s + "\nkernel void k(texture2d<half, access::write> o [[texture(0)]], constant float &t [[buffer(0)]], uint2 g [[thread_position_in_grid]]) { float2 size = float2(1020), p = float2(g) + .5; o.write(\(call) * \(1.0 - Double(salt) * 1e-4), g); }"
}
let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: 1020, height: 1020, mipmapped: false)
d.usage = [.shaderWrite]; d.storageMode = .private
let tex = dev.makeTexture(descriptor: d)!
var compile: [String: [Double]] = [:], draw: [String: [Double]] = [:]
let salt0 = Int(Date().timeIntervalSince1970) % 1000
let files = ["before", "cur", "A", "C", "D", "E", "H"]
for round in 0..<4 { for name in ["water", "heart"] { for f in (round % 2 == 0 ? files : files.reversed()) where name == "water" ? f != "H" : ["before", "cur", "H"].contains(f) {
    let lib = try! dev.makeLibrary(source: source(f, kinds[name]!, salt0 + round), options: nil)
    let t0 = Date()
    let p = try! dev.makeComputePipelineState(function: lib.makeFunction(name: "k")!)
    compile["\(name) \(f)", default: []].append(Date().timeIntervalSince(t0) * 1000)
    var times: [Double] = []
    for i in 0..<30 {
        let b = q.makeCommandBuffer()!, e = b.makeComputeCommandEncoder()!
        var t = Float(i) * 0.02
        e.setComputePipelineState(p); e.setTexture(tex, index: 0); e.setBytes(&t, length: 4, index: 0)
        e.dispatchThreads(MTLSize(width: 1020, height: 1020, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        e.endEncoding(); b.commit(); b.waitUntilCompleted()
        if i >= 5 { times.append((b.gpuEndTime - b.gpuStartTime) * 1000) }
    }
    draw["\(name) \(f)", default: []].append(times.sorted()[times.count / 2])
}}}
let line = compile.keys.sorted().map { k in "\(k): compile \(compile[k]!.map { String(format: "%.0f", $0) }.joined(separator: "/")) ms, frame \(draw[k]!.map { String(format: "%.2f", $0) }.joined(separator: "/")) ms" }.joined(separator: " | ")
print("::notice title=bench::\(line)")
