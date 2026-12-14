// Compile with the real MenuBarGlyphImage.swift; no app launch or capture needed.
import CoreGraphics
import Foundation
import ImageIO

@main
struct MenuBarGlyphImageTests {
    static func makeImage(background: CGFloat, colored: Bool = false, empty: Bool = false, strokeOnly: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(gray: background, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 48, height: 48))
        if !empty {
            if colored {
                context.setFillColor(red: 1, green: 0.05, blue: 0.1, alpha: 1)
            } else {
                context.setFillColor(CGColor(gray: background < 0.5 ? 1 : 0, alpha: 1))
            }
            if !strokeOnly { context.fillEllipse(in: CGRect(x: 12, y: 12, width: 24, height: 24)) }
            context.fill(CGRect(x: 4, y: 4, width: 1, height: 12))
        }
        return context.makeImage()!
    }

    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        precondition(condition(), message)
        print("PASS: \(message)")
    }

    static func capture(scale: Int, marks: [(CGRect, CGFloat)]) -> CGImage {
        let context = CGContext(data: nil, width: 34 * scale, height: 24 * scale, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        context.setFillColor(CGColor(gray: 0.4, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 34, height: 24))
        for (rect, opacity) in marks {
            context.setFillColor(CGColor(gray: 1, alpha: opacity))
            context.fill(rect)
        }
        return context.makeImage()!
    }

    static func testCaptureIntegrity(scale: Int) {
        let middle = CGRect(x: 10, y: 5, width: 14, height: 14)
        let edge = CGRect(x: 0, y: 6, width: 5, height: 12)
        func valid(_ rects: [CGRect]) -> Bool {
            MenuBarGlyphImage.isCompleteCapture(capture(scale: scale, marks: rects.map { ($0, 1) }))
        }
        check(valid([middle]), "a complete centered icon is accepted at \(scale)x")
        check(!valid([edge]), "a clipped fragment is rejected")
        check(!valid([edge, edge.offsetBy(dx: 29, dy: 0)]), "two half icons cannot pass as a centered glyph")
        check(!valid([edge, middle]), "a neighboring fragment invalidates the crop")
        check(!valid([middle.offsetBy(dx: 6, dy: 0)]), "moving ink inside a stationary AX frame is rejected")
        check(!valid([middle.offsetBy(dx: 0, dy: -5)]), "vertically clipped art is rejected")
        check(!valid([]), "blank artwork cannot replace a known-good capture")
        check(valid([CGRect(x: 16, y: 4, width: 2, height: 16)]), "a narrow centered symbol survives")

        let dots = capture(scale: scale, marks: [
            (CGRect(x: 10, y: 10, width: 4, height: 4), 0.3),
            (CGRect(x: 20, y: 10, width: 4, height: 4), 1),
        ])
        let glyph = MenuBarGlyphImage.make(from: dots)!
        let data = [UInt8](glyph.image.dataProvider!.data! as Data)
        func alpha(_ x: Int) -> UInt8 { data[(12 * scale * glyph.image.width + x * scale) * 4 + 3] }
        check(alpha(12) > 40 && alpha(12) < alpha(22), "dim detached status marks retain their lower opacity")
        check(alpha(17) == 0, "space between detached marks stays clear")
        check(MenuBarGlyphImage.isCompleteCapture(dots), "a two-tone status glyph is complete")
    }

    static func main() {
        setbuf(stdout, nil)
        testCaptureIntegrity(scale: 1)
        testCaptureIntegrity(scale: 2)
        for background: CGFloat in [0.12, 0.35, 0.8, 0.95] {
            let result = MenuBarGlyphImage.make(from: makeImage(background: background))!
            check(result.isTemplate, "monochrome glyph is a template on background \(background)")
            let pixels = [UInt8](result.image.dataProvider!.data! as Data)
            check(pixels[3] == 0, "background is transparent")
            check(pixels[(24 * 48 + 24) * 4 + 3] > 240, "solid glyph survives")
            check((0..<48).filter { pixels[($0 * 48 + 4) * 4 + 3] > 200 }.count >= 10, "one-pixel stroke survives")
        }
        let colored = MenuBarGlyphImage.make(from: makeImage(background: 0.2, colored: true))!
        check(!colored.isTemplate, "colored glyph is not flattened to a template")
        let pixels = [UInt8](colored.image.dataProvider!.data! as Data)
        check(pixels[3] == 0, "colored glyph has a transparent background")
        let center = (24 * 48 + 24) * 4
        print("Colored center RGBA: \(Array(pixels[center..<(center + 4)]))")
        check(pixels[center] > 200 && pixels[center + 1] < 40, "colored glyph retains its red foreground")
        check(MenuBarGlyphImage.make(from: makeImage(background: 0.3, empty: true)) == nil, "blank capture is rejected")
        check(MenuBarGlyphImage.make(from: makeImage(background: 0.3, strokeOnly: true)) != nil, "a sparse glyph is not mistaken for an empty image")

        if CommandLine.arguments.count > 2 {
            let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, nil)!
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
            let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[2])
            let fixtures: [(String, CGRect)] = [
                ("volume", CGRect(x: 1273, y: 4, width: 24, height: 24)),
                ("fan", CGRect(x: 1311, y: 4, width: 24, height: 24)),
                ("wifi", CGRect(x: 1393, y: 5, width: 22, height: 22)),
                ("battery", CGRect(x: 1431, y: 5, width: 26, height: 22)),
                ("spotlight", CGRect(x: 1464, y: 4, width: 34, height: 24)),
                ("input", CGRect(x: 1496, y: 4, width: 46, height: 24)),
            ]
            for (name, bounds) in fixtures {
                let rect = bounds.applying(CGAffineTransform(scaleX: 2, y: 2))
                let crop = image.cropping(to: rect)!
                let result = MenuBarGlyphImage.make(from: crop)!
                let destination = CGImageDestinationCreateWithURL(outputDirectory.appendingPathComponent("\(name)-glyph.png") as CFURL, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(destination, result.image, nil)
                precondition(CGImageDestinationFinalize(destination))
                print("Real fixture \(name): template=\(result.isTemplate)")
            }
        }
    }
}
