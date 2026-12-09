import CoreGraphics
import Foundation
import Testing

@testable import RDPKitUI

/// Cursors, program icons, and the reconnection picture all go through
/// BGRAImage, so a wrong byte order would turn red into blue in all three.
struct BGRAImageTests {
    /// Blue, green, red, alpha for each pixel: red, green, blue, and half
    /// transparent white, left to right and top to bottom.
    private let fourPixels: [UInt8] = [0, 0, 255, 255, 0, 255, 0, 255, 255, 0, 0, 255, 255, 255, 255, 128]

    /// The image's pixels drawn into RGBA memory, straight alpha recovered
    /// from premultiplied, top row first.
    private func rgba(_ image: CGImage) throws -> [[UInt8]] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(
                CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            )
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return stride(from: 0, to: bytes.count, by: 4).map { index in
            let alpha = bytes[index + 3]
            func straight(_ value: UInt8) -> UInt8 {
                alpha == 0 ? 0 : UInt8((Int(value) * 255 + Int(alpha) / 2) / Int(alpha))
            }
            return [straight(bytes[index]), straight(bytes[index + 1]), straight(bytes[index + 2]), alpha]
        }
    }

    @Test func colorsAndAlphaReadAsTheRemoteComputerSentThem() throws {
        let image = try #require(BGRAImage.make(pixels: Data(fourPixels), width: 2, height: 2, hasAlpha: true))
        let pixels = try rgba(image)
        #expect(pixels[0] == [255, 0, 0, 255])
        #expect(pixels[1] == [0, 255, 0, 255])
        #expect(pixels[2] == [0, 0, 255, 255])
        #expect(pixels[3][3] == 128)
        #expect(pixels[3][0...2].allSatisfy { abs(Int($0) - 255) <= 2 }, "\(pixels[3])")
    }

    @Test func withoutAlphaTheFourthByteIsIgnored() throws {
        let image = try #require(BGRAImage.make(pixels: Data(fourPixels), width: 2, height: 2, hasAlpha: false))
        let pixels = try rgba(image)
        #expect(pixels[0] == [255, 0, 0, 255])
        #expect(pixels[3] == [255, 255, 255, 255])
    }

    @Test func tooFewBytesOrNoSizeGiveNoImage() {
        #expect(BGRAImage.make(pixels: Data(fourPixels.prefix(15)), width: 2, height: 2, hasAlpha: true) == nil)
        #expect(BGRAImage.make(pixels: Data(), width: 0, height: 0, hasAlpha: true) == nil)
        // More bytes than the size needs: the first rows are used.
        #expect(BGRAImage.make(pixels: Data(fourPixels), width: 2, height: 1, hasAlpha: true) != nil)
    }
}
