import Accelerate
import CoreGraphics
import Foundation

public struct MatchResult: Equatable, Sendable {
    public let score: Double
    public let rect: CGRect
}

public enum ImageMatcherError: Error, LocalizedError {
    case tooSmall
    case flatImage

    public var errorDescription: String? {
        switch self {
        case .tooSmall: return "That reference image is too small. Pick at least 24 × 24 pixels."
        case .flatImage: return "That reference image doesn't have enough detail to recognize. Pick a sharper crop."
        }
    }
}

public enum ImageMatcher {
    private static let scales: [Double] = [0.83, 1.0, 1.2]

    public static func validate(template: CGImage) throws {
        guard template.width >= 24, template.height >= 24 else { throw ImageMatcherError.tooSmall }
        let gray = grayscaleFloats(template)
        var sum: Float = 0, sumSq: Float = 0
        vDSP_sve(gray, 1, &sum, vDSP_Length(gray.count))
        vDSP_svesq(gray, 1, &sumSq, vDSP_Length(gray.count))
        let n = Float(gray.count)
        let variance = sumSq / n - (sum / n) * (sum / n)
        guard variance > 30 else { throw ImageMatcherError.flatImage }
    }

    /// Zero-mean normalized cross-correlation over a few scales using Accelerate vDSP.
    public static func match(template: CGImage, frame: CGImage, threshold: Double = 0.82) -> MatchResult? {
        guard template.width >= 4, template.height >= 4,
              frame.width >= template.width, frame.height >= template.height else { return nil }

        let frameScale = min(1.0, 240.0 / Double(frame.width))
        let workFrame = frameScale < 1.0
            ? resize(frame, to: CGSize(width: Double(frame.width) * frameScale,
                                      height: Double(frame.height) * frameScale))
            : frame
        let frameGray = grayscaleFloats(workFrame)
        let W = workFrame.width, H = workFrame.height
        guard !frameGray.isEmpty else { return nil }

        // Row prefix sums make patch variance O(th) instead of O(tw * th).
        var rowSum = [Float](repeating: 0, count: (W + 1) * H)
        var rowSq = [Float](repeating: 0, count: (W + 1) * H)
        for y in 0..<H {
            var s: Float = 0, sq: Float = 0
            for x in 0..<W {
                let v = frameGray[y * W + x]
                s += v
                sq += v * v
                rowSum[y * (W + 1) + x + 1] = s
                rowSq[y * (W + 1) + x + 1] = sq
            }
        }

        var best = MatchResult(score: -1, rect: .zero)

        for scale in scales {
            let tw = max(4, Int((Double(template.width) * frameScale * scale).rounded()))
            let th = max(4, Int((Double(template.height) * frameScale * scale).rounded()))
            guard tw <= W, th <= H else { continue }
            let tpl = grayscaleFloats(resize(template, to: CGSize(width: tw, height: th)))
            guard tpl.count == tw * th else { continue }

            var tMean: Float = 0
            vDSP_sve(tpl, 1, &tMean, vDSP_Length(tpl.count))
            tMean /= Float(tpl.count)
            var t0 = [Float](repeating: 0, count: tpl.count)
            for i in 0..<tpl.count { t0[i] = tpl[i] - tMean }
            var tNormSq: Float = 0
            vDSP_svesq(t0, 1, &tNormSq, vDSP_Length(t0.count))
            guard tNormSq > 1 else { continue }
            let tNorm = sqrt(tNormSq)
            let area = Float(tw * th)

            frameGray.withUnsafeBufferPointer { fg in
                t0.withUnsafeBufferPointer { tg in
                    for y in 0...(H - th) {
                        for x in 0...(W - tw) {
                            var patchSum: Float = 0, patchSq: Float = 0
                            for row in y..<(y + th) {
                                let r = row * (W + 1)
                                patchSum += rowSum[r + x + tw] - rowSum[r + x]
                                patchSq += rowSq[r + x + tw] - rowSq[r + x]
                            }
                            let variance = patchSq - patchSum * patchSum / area
                            guard variance > 1 else { continue }

                            var dot: Float = 0
                            var rowDot: Float = 0
                            for row in 0..<th {
                                let fPtr = fg.baseAddress! + (y + row) * W + x
                                let tPtr = tg.baseAddress! + row * tw
                                vDSP_dotpr(fPtr, 1, tPtr, 1, &rowDot, vDSP_Length(tw))
                                dot += rowDot
                            }
                            let score = Double(dot / (tNorm * sqrt(variance)))
                            if score > best.score {
                                best = MatchResult(
                                    score: score,
                                    rect: CGRect(x: Double(x) / frameScale,
                                                 y: Double(y) / frameScale,
                                                 width: Double(tw) / frameScale,
                                                 height: Double(th) / frameScale)
                                )
                            }
                        }
                    }
                }
            }
        }
        return best.score >= threshold ? best : nil
    }

    private static func grayscaleFloats(_ image: CGImage) -> [Float] {
        let w = image.width, h = image.height
        let cs = CGColorSpaceCreateDeviceGray()
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                            bytesPerRow: w, space: cs, bitmapInfo: 0)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return [] }
        let bytes = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h)
        var floats = [Float](repeating: 0, count: w * h)
        vDSP_vfltu8(bytes.baseAddress!, 1, &floats, 1, vDSP_Length(w * h))
        return floats
    }

    private static func resize(_ image: CGImage, to size: CGSize) -> CGImage {
        let w = max(1, Int(size.width)), h = max(1, Int(size.height))
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                            bytesPerRow: 0, space: cs,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? image
    }
}
