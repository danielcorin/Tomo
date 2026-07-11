import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

// The original icon's three-bar chat rhythm (blue user row, light assistant
// row, blue user row, per MessageView.messageBackground), refreshed with
// gradients and depth.
struct IconView: View {
    private let rowWidth: CGFloat = 470
    private let rowHeight: CGFloat = 110
    private let rowCorner: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185.4, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x3E4653), Color(hex: 0x14181F)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 185.4, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.14), .white.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .center
                            ),
                            lineWidth: 4
                        )
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.3), radius: 22, y: 12)

            RoundedRectangle(cornerRadius: rowCorner, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x6FB0FF), Color(hex: 0x2B62D9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: rowWidth, height: rowHeight)
                .position(x: 512, y: 360)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 8)

            RoundedRectangle(cornerRadius: rowCorner, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xF4F7FB), Color(hex: 0xC7D1DF)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: rowWidth, height: rowHeight)
                .position(x: 512, y: 512)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 7)

            RoundedRectangle(cornerRadius: rowCorner, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x5A9BF2), Color(hex: 0x2352BE)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: rowWidth, height: rowHeight)
                .position(x: 512, y: 664)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
        }
        .frame(width: 1024, height: 1024)
    }
}

// Menu bar template image: the same three-row rhythm as the app icon.
// Geometry is pixel-aligned for the 22pt status item canvas. Only the alpha
// channel matters for template rendering; the system tints the bars to match
// the menu bar appearance.
struct MenuBarIconView: View {
    var body: some View {
        ZStack {
            ForEach(0..<3) { row in
                RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                    .fill(.black)
                    .frame(width: 16, height: 4)
                    .position(x: 11, y: 5 + CGFloat(row) * 6)
            }
        }
        .frame(width: 22, height: 22)
    }
}

let outputs: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

let menuBarOutputs: [(String, CGFloat)] = [
    ("menubar-icon.png", 1),
    ("menubar-icon@2x.png", 2),
]

let outputDir =
    CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Tomo/Assets.xcassets/AppIcon.appiconset"

let menuBarOutputDir =
    CommandLine.arguments.count > 2
    ? CommandLine.arguments[2]
    : "Tomo/Assets.xcassets/MenuBarIcon.imageset"

@MainActor
func write(view: some View, scale: CGFloat, to url: URL) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    renderer.isOpaque = false
    guard let cgImage = renderer.cgImage else {
        fatalError("Failed to render \(url.lastPathComponent)")
    }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    rep.size = NSSize(width: cgImage.width, height: cgImage.height)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode \(url.lastPathComponent)")
    }
    do {
        try data.write(to: url)
        print("wrote \(url.path) (\(cgImage.width)px)")
    } catch {
        fatalError("Failed to write \(url.lastPathComponent): \(error)")
    }
}

MainActor.assumeIsolated {
    let dirURL = URL(fileURLWithPath: outputDir, isDirectory: true)
    for (name, pixels) in outputs {
        write(view: IconView(), scale: pixels / 1024, to: dirURL.appendingPathComponent(name))
    }

    let menuBarDirURL = URL(fileURLWithPath: menuBarOutputDir, isDirectory: true)
    for (name, scale) in menuBarOutputs {
        write(view: MenuBarIconView(), scale: scale, to: menuBarDirURL.appendingPathComponent(name))
    }
}
