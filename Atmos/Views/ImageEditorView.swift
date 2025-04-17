//
//  ImageEditorView.swift
//  Atmos
//
//  Created by AI on 4/17/25.
//

import SwiftUI

enum DrawingTool {
    case pen
    case line
    case rectangle
    case circle
    case arrow
}

struct DrawingPath: Identifiable {
    let id = UUID()
    var path: Path
    var color: Color
    var lineWidth: CGFloat
    var tool: DrawingTool
    var startPoint: CGPoint?
    var endPoint: CGPoint?
}

struct ImageEditorView: View {
    let originalImage: NSImage
    @Binding var editedImage: NSImage?
    @Environment(\.dismiss) private var dismiss

    @State private var currentPath = Path()
    @State private var paths: [DrawingPath] = []
    @State private var selectedColor: Color = .red
    @State private var lineWidth: CGFloat = 3
    @State private var imageSize: CGSize = .zero
    @State private var scale: CGFloat = 1.0
    @State private var selectedTool: DrawingTool = .pen
    @State private var startPoint: CGPoint?
    @State private var draggedPoint: CGPoint?

    let colors: [Color] = [.red, .orange, .yellow, .green, .blue, .purple, .black, .white]
    let tools: [(tool: DrawingTool, icon: String)] = [
        (.pen, "scribble"),
        (.line, "line.diagonal"),
        (.rectangle, "rectangle"),
        (.circle, "circle"),
        (.arrow, "arrow.right")
    ]

    var body: some View {
        VStack(spacing: 8) {
            // Header
            HStack {
                Button("Cancel") {
                    dismiss()
                }

                Spacer()

                Button("Done") {
                    saveEditedImage()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            // Toolbar
            HStack(spacing: 8) {
                // Drawing tools
                ForEach(tools, id: \.tool) { toolInfo in
                    Button(action: {
                        selectedTool = toolInfo.tool
                    }) {
                        Image(systemName: toolInfo.icon)
                            .font(.system(size: 16))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .background(selectedTool == toolInfo.tool ? Color.gray.opacity(0.3) : Color.clear)
                    .cornerRadius(4)
                }

                Divider().frame(height: 24)

                // Colors
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(colors, id: \.self) { color in
                            ColorButton(color: color, selectedColor: $selectedColor)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .frame(height: 38)

                Divider().frame(height: 24)

                // Line width
                HStack(spacing: 4) {
                    Text("Width:")
                        .font(.caption)
                    Slider(value: $lineWidth, in: 1...10)
                        .frame(width: 80)
                    Text("\(Int(lineWidth))")
                        .font(.caption)
                        .frame(width: 20)
                }

                Spacer()

                // Actions
                Button(action: {
                    if !paths.isEmpty {
                        paths.removeLast()
                    }
                }) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 16))
                }
                .disabled(paths.isEmpty)

                Button(action: {
                    paths.removeAll()
                    currentPath = Path()
                }) {
                    Image(systemName: "trash")
                        .font(.system(size: 16))
                }
                .disabled(paths.isEmpty)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(Color.gray.opacity(0.1))

            // Image canvas
            GeometryReader { geometry in
                ZStack {
                    Image(nsImage: originalImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .onAppear {
                            let aspectRatio = originalImage.size.width / originalImage.size.height
                            if aspectRatio > 1 {
                                imageSize = CGSize(
                                    width: min(geometry.size.width, originalImage.size.width),
                                    height: min(geometry.size.width / aspectRatio, originalImage.size.height)
                                )
                            } else {
                                imageSize = CGSize(
                                    width: min(geometry.size.height * aspectRatio, originalImage.size.width),
                                    height: min(geometry.size.height, originalImage.size.height)
                                )
                            }
                        }

                    Canvas { context, size in
                        // Draw saved paths
                        for path in paths {
                            if path.tool == .arrow {
                                // Special handling for arrows to ensure arrow heads are visible
                                if let start = path.startPoint, let end = path.endPoint {
                                    // Draw the main shaft
                                    var mainLine = Path()
                                    mainLine.move(to: start)
                                    mainLine.addLine(to: end)
                                    context.stroke(
                                        mainLine,
                                        with: .color(path.color),
                                        lineWidth: path.lineWidth
                                    )

                                    // Draw arrow heads
                                    let arrowLength: CGFloat = 15
                                    let arrowAngle: CGFloat = CGFloat.pi / 6 // 30 degrees
                                    let angle = atan2(end.y - start.y, end.x - start.x)

                                    // First arrow head
                                    var arrowHead1 = Path()
                                    let x1 = end.x - arrowLength * cos(angle + arrowAngle)
                                    let y1 = end.y - arrowLength * sin(angle + arrowAngle)
                                    arrowHead1.move(to: end)
                                    arrowHead1.addLine(to: CGPoint(x: x1, y: y1))
                                    context.stroke(
                                        arrowHead1,
                                        with: .color(path.color),
                                        lineWidth: path.lineWidth
                                    )

                                    // Second arrow head
                                    var arrowHead2 = Path()
                                    let x2 = end.x - arrowLength * cos(angle - arrowAngle)
                                    let y2 = end.y - arrowLength * sin(angle - arrowAngle)
                                    arrowHead2.move(to: end)
                                    arrowHead2.addLine(to: CGPoint(x: x2, y: y2))
                                    context.stroke(
                                        arrowHead2,
                                        with: .color(path.color),
                                        lineWidth: path.lineWidth
                                    )
                                }
                            } else {
                                context.stroke(
                                    path.path,
                                    with: .color(path.color),
                                    lineWidth: path.lineWidth
                                )
                            }
                        }

                        // Draw current freehand path
                        if selectedTool == .pen {
                            context.stroke(
                                currentPath,
                                with: .color(selectedColor),
                                lineWidth: lineWidth
                            )
                        }

                        // Draw shape preview
                        if let start = startPoint, let end = draggedPoint, selectedTool != .pen {
                            if selectedTool == .arrow {
                                // Preview for arrow with separate paths
                                var mainLine = Path()
                                mainLine.move(to: start)
                                mainLine.addLine(to: end)
                                context.stroke(
                                    mainLine,
                                    with: .color(selectedColor),
                                    lineWidth: lineWidth
                                )

                                // Draw arrow heads
                                let arrowLength: CGFloat = 15
                                let arrowAngle: CGFloat = CGFloat.pi / 6 // 30 degrees
                                let angle = atan2(end.y - start.y, end.x - start.x)

                                // First arrow head
                                var arrowHead1 = Path()
                                let x1 = end.x - arrowLength * cos(angle + arrowAngle)
                                let y1 = end.y - arrowLength * sin(angle + arrowAngle)
                                arrowHead1.move(to: end)
                                arrowHead1.addLine(to: CGPoint(x: x1, y: y1))
                                context.stroke(
                                    arrowHead1,
                                    with: .color(selectedColor),
                                    lineWidth: lineWidth
                                )

                                // Second arrow head
                                var arrowHead2 = Path()
                                let x2 = end.x - arrowLength * cos(angle - arrowAngle)
                                let y2 = end.y - arrowLength * sin(angle - arrowAngle)
                                arrowHead2.move(to: end)
                                arrowHead2.addLine(to: CGPoint(x: x2, y: y2))
                                context.stroke(
                                    arrowHead2,
                                    with: .color(selectedColor),
                                    lineWidth: lineWidth
                                )
                            } else {
                                let previewPath = createPath(start: start, end: end, tool: selectedTool)
                                context.stroke(
                                    previewPath,
                                    with: .color(selectedColor),
                                    lineWidth: lineWidth
                                )
                            }
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let location = value.location

                                if value.translation == .zero {
                                    // Start new gesture
                                    startPoint = location

                                    if selectedTool == .pen {
                                        currentPath = Path()
                                        currentPath.move(to: location)
                                    }
                                } else {
                                    // Continue gesture
                                    draggedPoint = location

                                    if selectedTool == .pen {
                                        currentPath.addLine(to: location)
                                    }
                                }
                            }
                            .onEnded { value in
                                if selectedTool == .pen {
                                    // Add freehand path
                                    paths.append(DrawingPath(
                                        path: currentPath,
                                        color: selectedColor,
                                        lineWidth: lineWidth,
                                        tool: .pen,
                                        startPoint: nil,
                                        endPoint: nil
                                    ))
                                    currentPath = Path()
                                } else if let start = startPoint, let end = draggedPoint {
                                    // Add shape
                                    let shapePath = createPath(start: start, end: end, tool: selectedTool)
                                    paths.append(DrawingPath(
                                        path: shapePath,
                                        color: selectedColor,
                                        lineWidth: lineWidth,
                                        tool: selectedTool,
                                        startPoint: start,
                                        endPoint: end
                                    ))
                                }

                                // Reset state
                                startPoint = nil
                                draggedPoint = nil
                            }
                    )
                    .frame(width: imageSize.width, height: imageSize.height)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .frame(width: 800, height: 600)
    }

    private func createPath(start: CGPoint, end: CGPoint, tool: DrawingTool) -> Path {
        var path = Path()

        switch tool {
        case .pen:
            // Already handled with direct drawing
            break

        case .line:
            path.move(to: start)
            path.addLine(to: end)

        case .rectangle:
            let rect = CGRect(
                x: min(start.x, end.x),
                y: min(start.y, end.y),
                width: abs(end.x - start.x),
                height: abs(end.y - start.y)
            )
            path.addRect(rect)

        case .circle:
            let rect = CGRect(
                x: min(start.x, end.x),
                y: min(start.y, end.y),
                width: abs(end.x - start.x),
                height: abs(end.y - start.y)
            )
            path.addEllipse(in: rect)

        case .arrow:
            // Draw the main line
            path.move(to: start)
            path.addLine(to: end)

            // Calculate the arrow head
            let arrowLength: CGFloat = 15
            let arrowAngle: CGFloat = CGFloat.pi / 6 // 30 degrees

            // Calculate the angle of the line
            let angle = atan2(end.y - start.y, end.x - start.x)

            // Create a separate path for the arrow head
            // Draw the first arrow head line
            let x1 = end.x - arrowLength * cos(angle + arrowAngle)
            let y1 = end.y - arrowLength * sin(angle + arrowAngle)
            path.move(to: end)
            path.addLine(to: CGPoint(x: x1, y: y1))

            // Draw the second arrow head line
            let x2 = end.x - arrowLength * cos(angle - arrowAngle)
            let y2 = end.y - arrowLength * sin(angle - arrowAngle)
            path.move(to: end)
            path.addLine(to: CGPoint(x: x2, y: y2))
        }

        return path
    }

    private func saveEditedImage() {
        // Create a renderer to combine the original image with drawings
        let renderer = ImageRenderer(content:
            ZStack {
                Image(nsImage: originalImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: imageSize.width, height: imageSize.height)

                Canvas { context, size in
                    for path in paths {
                        context.stroke(
                            path.path,
                            with: .color(path.color),
                            lineWidth: path.lineWidth
                        )
                    }

                    // Draw current shape preview if applicable
                    if let start = startPoint, let end = draggedPoint, selectedTool != .pen {
                        let previewPath = createPath(start: start, end: end, tool: selectedTool)
                        context.stroke(
                            previewPath,
                            with: .color(selectedColor),
                            lineWidth: lineWidth
                        )
                    }
                }
                .frame(width: imageSize.width, height: imageSize.height)
            }
            .frame(width: imageSize.width, height: imageSize.height)
        )

        if let nsImage = renderer.nsImage {
            editedImage = nsImage
            dismiss()
        }
    }
}

struct ColorButton: View {
    let color: Color
    @Binding var selectedColor: Color

    var body: some View {
        Button(action: {
            selectedColor = color
        }) {
            Circle()
                .fill(color)
                .frame(width: 24, height: 24)
                .overlay(
                    Circle()
                        .stroke(Color.white, lineWidth: 2)
                        .opacity(selectedColor == color ? 1 : 0)
                )
                .shadow(color: Color.black.opacity(0.3), radius: 1, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .padding(2)
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var editedImage: NSImage? = nil

        var body: some View {
            ImageEditorView(
                originalImage: NSImage(systemSymbolName: "photo", accessibilityDescription: nil)!,
                editedImage: $editedImage
            )
        }
    }

    return PreviewWrapper()
}
