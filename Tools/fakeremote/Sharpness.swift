import AppKit
import VideoToolbox

/// Decodifica lo stream e misura quanto somiglia allo schermo vero (PSNR della luminanza: >40 dB = indistinguibile, <32 = sgranato).
final class Sharpness {
    private var format: CMVideoFormatDescription?
    private var session: VTDecompressionSession?
    private let lock = NSLock()
    private var last: CVPixelBuffer?

    func setParameterSets(_ sets: [Data]) {
        let buffers = sets.map { [UInt8]($0) }
        let pointers = buffers.map { bytes in let p = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count); p.initialize(from: bytes, count: bytes.count); return UnsafePointer(p) }
        defer { pointers.forEach { $0.deallocate() } }
        var new: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: sets.count, parameterSetPointers: pointers,
                                                            parameterSetSizes: buffers.map(\.count), nalUnitHeaderLength: 4, extensions: nil, formatDescriptionOut: &new)
        guard let new, format.map({ !CMFormatDescriptionEqual($0, otherFormatDescription: new) }) ?? true else { return }
        format = new
        let attributes = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA] as CFDictionary
        VTDecompressionSessionCreate(allocator: nil, formatDescription: new, decoderSpecification: nil, imageBufferAttributes: attributes, outputCallback: nil, decompressionSessionOut: &session)
    }

    func decode(_ data: Data) {
        guard let format, let session else { return }
        var block: CMBlockBuffer?, sample: CMSampleBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: data.count, flags: 0, blockBufferOut: &block)
        data.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: data.count) }
        var size = data.count
        CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
                                  sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
        VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample!, flags: [], infoFlagsOut: nil) { [weak self] _, _, image, _, _ in
            guard let self, let image else { return }
            self.lock.withLock { self.last = image }
        }
    }

    /// Confronta la zona `rect` (punti, origine in alto) con una cattura fatta adesso.
    func psnr(in rect: CGRect) -> Double {
        guard let image = lock.withLock({ last }) else { return 0 }
        let file = FileManager.default.temporaryDirectory.appending(path: "sharpness.png")
        defer { try? FileManager.default.removeItem(at: file) }
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-R\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width)),\(Int(rect.height))", file.path]
        try? capture.run(); capture.waitUntilExit()
        var received: CGImage?
        VTCreateCGImageFromCVPixelBuffer(image, options: nil, imageOut: &received)
        let scale = CGFloat(CVPixelBufferGetWidth(image)) / CGDisplayBounds(CGMainDisplayID()).width
        let crop = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        guard let a = received?.cropping(to: crop), let b = NSImage(contentsOf: file)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return 0 }
        let (x, y) = (gray(a, a.width, a.height), gray(b, a.width, a.height))
        // Retta di regressione: toglie lo scarto uniforme di tono fra profilo del monitor e sRGB, resta la perdita di dettaglio.
        let n = Double(x.count), mx = x.reduce(0.0) { $0 + Double($1) } / n, my = y.reduce(0.0) { $0 + Double($1) } / n
        let (cov, varX) = zip(x, y).reduce((0.0, 0.0)) { let d = Double($1.0) - mx; return ($0.0 + d * (Double($1.1) - my), $0.1 + d * d) }
        let gain = varX > 0 ? cov / varX : 1
        let error = zip(x, y).reduce(0.0) { let d = (Double($1.0) - mx) * gain + my - Double($1.1); return $0 + d * d } / n
        if ProcessInfo.processInfo.environment["VERBOSE"] != nil {
            func range(_ v: [UInt8]) -> String { let s = v.sorted(); return "p1=\(s[s.count / 100]) p50=\(s[s.count / 2]) p99=\(s[s.count * 99 / 100])" }
            print("  ricevuto \(range(x))  schermo \(range(y))  dimensioni \(a.width)x\(a.height) / \(b.width)x\(b.height)  matrice \(CVBufferCopyAttachment(image, kCVImageBufferYCbCrMatrixKey, nil) as Any) spazio \(received?.colorSpace?.name as Any) / \(b.colorSpace?.name as Any)")
        }
        return error == 0 ? 99 : 10 * log10(255 * 255 / error)
    }

    private func gray(_ image: CGImage, _ width: Int, _ height: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixels
    }
}
