import AppKit
import CoreGraphics
import Foundation
@testable import RobaltCore

func runImageMatcherTests() {
    let pattern = makePattern(size: CGSize(width: 60, height: 60))
    let frame = makeFrame(with: pattern, at: CGPoint(x: 90, y: 45))

    test("exactTemplateFoundWithHighScoreAndCorrectRect") {
        let result = ImageMatcher.match(template: pattern, frame: frame, threshold: 0.90)
        try expect(result != nil, "exact template should match")
        try expect(result!.score >= 0.99, "score was \(result?.score ?? 0)")
        // CGContext draws from bottom-left; MatchResult.rect is in top-left image coordinates.
        let expectedTopLeftY = 180.0 - 45.0 - 60.0
        try expect(abs(result!.rect.origin.x - 90) <= 3, "x was \(result!.rect.origin.x)")
        try expect(abs(result!.rect.origin.y - expectedTopLeftY) <= 3, "y was \(result!.rect.origin.y)")
    }

    test("shiftedAndScaledTemplateStillMatches") {
        let scaled = scaleImage(pattern, to: CGSize(width: 72, height: 72))
        let shiftedFrame = makeFrame(with: scaled, at: CGPoint(x: 40, y: 70))
        let result = ImageMatcher.match(template: pattern, frame: shiftedFrame, threshold: 0.80)
        try expect(result != nil, "1.2x scaled template should still match")
        try expect(result!.score >= 0.80, "score was \(result?.score ?? 0)")
    }

    test("unrelatedFrameReturnsNil") {
        let noise = makeNoise(size: CGSize(width: 240, height: 180))
        let result = ImageMatcher.match(template: pattern, frame: noise, threshold: 0.90)
        try expect(result == nil, "unrelated frame should not match, got \(String(describing: result))")
    }

    test("validateRejectsTinyAndFlatTemplates") {
        let tiny = makePattern(size: CGSize(width: 10, height: 10))
        var rejectedTiny = false
        do { try ImageMatcher.validate(template: tiny) } catch { rejectedTiny = true }
        try expect(rejectedTiny, "template under 24px should be rejected")

        let flat = makeSolid(size: CGSize(width: 64, height: 64))
        var rejectedFlat = false
        do { try ImageMatcher.validate(template: flat) } catch { rejectedFlat = true }
        try expect(rejectedFlat, "flat-variance template should be rejected")

        do { try ImageMatcher.validate(template: pattern) } catch {
            throw ExpectFailure(description: "valid pattern rejected: \(error)")
        }
    }
}

private func makePattern(size: CGSize) -> CGImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.1, green: 0.12, blue: 0.22, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: size))
    ctx.setFillColor(CGColor(red: 0.95, green: 0.65, blue: 0.2, alpha: 1))
    ctx.fill(CGRect(x: 8, y: 8, width: 22, height: 30))
    ctx.setFillColor(CGColor(red: 0.2, green: 0.9, blue: 0.75, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: 28, y: 22, width: 24, height: 24))
    ctx.setFillColor(CGColor(red: 0.98, green: 0.98, blue: 1, alpha: 1))
    ctx.fill(CGRect(x: 14, y: 42, width: 32, height: 6))
    return ctx.makeImage()!
}

private func makeFrame(with template: CGImage, at origin: CGPoint) -> CGImage {
    let size = CGSize(width: 240, height: 180)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: size))
    // Deterministic background stripes to make the match non-trivial.
    ctx.setFillColor(CGColor(red: 0.14, green: 0.18, blue: 0.30, alpha: 1))
    for x in stride(from: 0, to: Int(size.width), by: 24) {
        ctx.fill(CGRect(x: x, y: 0, width: 8, height: Int(size.height)))
    }
    let rect = CGRect(origin: origin, size: CGSize(width: template.width, height: template.height))
    ctx.draw(template, in: rect)
    return ctx.makeImage()!
}

private func makeSolid(size: CGSize) -> CGImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: size))
    return ctx.makeImage()!
}

private func makeNoise(size: CGSize) -> CGImage {
    let w = Int(size.width), h = Int(size.height)
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    var seed: UInt64 = 0x9E3779B97F4A7C15
    for i in 0..<(w * h) {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        let v = UInt8((seed >> 33) & 0xFF)
        bytes[i * 4] = v
        bytes[i * 4 + 1] = v
        bytes[i * 4 + 2] = v
        bytes[i * 4 + 3] = 255
    }
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8,
                        bytesPerRow: w * 4, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    return ctx.makeImage()!
}

private func scaleImage(_ image: CGImage, to size: CGSize) -> CGImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(origin: .zero, size: size))
    return ctx.makeImage()!
}
