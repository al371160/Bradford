// Draws the logo's B as Support/AppIcon.icns. Run through scripts/make-icon.sh.
import AppKit
import SwiftUI

@main
struct MakeIcon {
    @MainActor
    static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        // Apple's icon grid: an 824 pt rounded square inside a 1024 pt canvas.
        let art = ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.23), Color(white: 0.09)], startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
            ClefB().fill(.white).frame(width: 500, height: 500)
        }
        .frame(width: 1024, height: 1024)

        for points in [16, 32, 128, 256, 512] {
            for factor in [1, 2] {
                let renderer = ImageRenderer(content: art)
                renderer.scale = CGFloat(points * factor) / 1024
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { continue }
                let name = "icon_\(points)x\(points)\(factor == 2 ? "@2x" : "").png"
                try png.write(to: out.appendingPathComponent(name))
            }
        }
    }
}
