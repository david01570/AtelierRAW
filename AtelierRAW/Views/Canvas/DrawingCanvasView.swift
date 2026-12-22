import SwiftUI
import PencilKit

/// SwiftUI wrapper around PKCanvasView with Apple Pencil & finger support and live PKToolPicker.
struct DrawingCanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var isActive: Bool
    var onCanvasSizeChanged: (CGSize) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(drawing: $drawing)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .white, width: 6)
        canvas.drawing = drawing
        canvas.delegate = context.coordinator
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if uiView.drawing.dataRepresentation() != drawing.dataRepresentation() {
            uiView.drawing = drawing
        }
        uiView.isUserInteractionEnabled = isActive

        DispatchQueue.main.async {
            if uiView.bounds.size.width > 1 && uiView.bounds.size.height > 1 {
                onCanvasSizeChanged(uiView.bounds.size)
            }
            if isActive {
                context.coordinator.toolPicker.setVisible(true, forFirstResponder: uiView)
                context.coordinator.toolPicker.addObserver(uiView)
                if !uiView.isFirstResponder {
                    uiView.becomeFirstResponder()
                }
            } else {
                context.coordinator.toolPicker.setVisible(false, forFirstResponder: uiView)
                context.coordinator.toolPicker.removeObserver(uiView)
                if uiView.isFirstResponder {
                    uiView.resignFirstResponder()
                }
            }
        }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        @Binding var drawing: PKDrawing
        let toolPicker = PKToolPicker()

        init(drawing: Binding<PKDrawing>) {
            self._drawing = drawing
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            drawing = canvasView.drawing
        }
    }
}
