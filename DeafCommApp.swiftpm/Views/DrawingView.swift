import SwiftUI
import PencilKit

struct DrawingView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.textSize) private var sizeRaw = TextSizeLevel.xlarge.rawValue

    let onSave: (Data) -> Void

    @State private var canvas = PKCanvasView()
    @State private var erasing = false
    @State private var isEmpty = true

    private var size: TextSizeLevel { TextSizeLevel.from(sizeRaw) }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button("閉じる（保存しない）") { dismiss() }
                    .buttonStyle(BigButtonStyle(color: Palette.neutral, minHeight: 72))
                Button(erasing ? "ペン" : "✓ ペン") { erasing = false }
                    .buttonStyle(BigButtonStyle(color: erasing ? Palette.neutral : Palette.listen, minHeight: 72))
                Button(erasing ? "✓ 消しゴム" : "消しゴム") { erasing = true }
                    .buttonStyle(BigButtonStyle(color: erasing ? Palette.listen : Palette.neutral, minHeight: 72))
                Button("全部消す") {
                    canvas.drawing = PKDrawing()
                    isEmpty = true
                }
                .buttonStyle(BigButtonStyle(color: Palette.no, minHeight: 72))
                Button("保存") { save() }
                    .buttonStyle(BigButtonStyle(color: isEmpty ? Palette.neutral.opacity(0.4) : Palette.yes, minHeight: 72))
                    .disabled(isEmpty)
            }
            .font(.system(size: size.button, weight: .bold))

            CanvasView(canvas: canvas, erasing: erasing) {
                isEmpty = canvas.drawing.strokes.isEmpty
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.separator), lineWidth: 2))
            .accessibilityLabel("手書きボード")
        }
        .padding(16)
        .background(Color(.systemBackground))
    }

    private func save() {
        let bounds = canvas.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        var ink = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            ink = canvas.drawing.image(from: bounds, scale: 2)
        }
        let renderer = UIGraphicsImageRenderer(size: bounds.size)
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: bounds.size))
            ink.draw(in: CGRect(origin: .zero, size: bounds.size))
        }
        if let data = image.pngData() { onSave(data) }
        dismiss()
    }
}

struct CanvasView: UIViewRepresentable {
    let canvas: PKCanvasView
    let erasing: Bool
    let onChange: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.backgroundColor = .white
        canvas.isOpaque = true
        canvas.overrideUserInterfaceStyle = .light
        canvas.alwaysBounceVertical = false
        canvas.delegate = context.coordinator
        return canvas
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {
        context.coordinator.onChange = onChange
        view.tool = erasing ? PKEraserTool(.vector) : PKInkingTool(.pen, color: .black, width: 10)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var onChange: () -> Void
        init(onChange: @escaping () -> Void) { self.onChange = onChange }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { onChange() }
    }
}
