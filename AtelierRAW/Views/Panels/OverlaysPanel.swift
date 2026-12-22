import SwiftUI

struct OverlaysPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    private var selectedOverlayIndex: Int? {
        guard let id = viewModel.selectedOverlayID else { return nil }
        return viewModel.editState.overlayItems.firstIndex { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 10) {
            // Sub-tab bar
            HStack(spacing: 8) {
                ForEach(LayerSubTool.allCases) { tab in
                    let isSelected = viewModel.activeLayerTab == tab
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.activeLayerTab = tab
                            viewModel.isDrawingActive = (tab == .draw)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 12, weight: .semibold))
                            Text(tab.title)
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(isSelected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(isSelected ? Theme.accent : Theme.surface)
                        )
                    }
                }
            }
            .padding(.horizontal, 14)

            Group {
                switch viewModel.activeLayerTab {
                case .draw:
                    drawSection
                case .text:
                    textSection
                case .stickers:
                    stickersSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .onDisappear {
            viewModel.isDrawingActive = false
        }
    }

    private var drawSection: some View {
        VStack(spacing: 8) {
            HStack {
                Toggle(isOn: $viewModel.isDrawingActive) {
                    Label("Palette PencilKit active", systemImage: "pencil.and.outline")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                }
                .tint(Theme.accent)
            }

            HStack {
                Text("\(viewModel.drawing.strokes.count) trait(s) sur le calque")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
                Button {
                    viewModel.clearDrawing()
                } label: {
                    Label("Tout effacer", systemImage: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(viewModel.drawing.strokes.isEmpty ? Theme.textMuted : Theme.danger)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.surface))
                }
                .disabled(viewModel.drawing.strokes.isEmpty)
            }
        }
    }

    private var textSection: some View {
        VStack(spacing: 10) {
            Button {
                viewModel.beginAddText()
            } label: {
                Label("Ajouter un texte", systemImage: "plus.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent))
            }

            if let idx = selectedOverlayIndex {
                selectedOverlayInspector(index: idx)
            } else {
                Text("Astuce : glisse, pince et pivote un texte directement sur la photo. Double-tape pour l'éditer.")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var stickersSection: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(OverlayShapeType.allCases) { shape in
                        Button {
                            viewModel.addShapeOverlay(shape)
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: shape.symbolName)
                                    .font(.system(size: 16, weight: .semibold))
                                Text(shape.displayName)
                                    .font(.system(size: 9))
                            }
                            .foregroundColor(Theme.textPrimary)
                            .frame(width: 54, height: 48)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.surface))
                        }
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(OverlayItem.stickerSymbols, id: \.self) { symbol in
                        Button {
                            viewModel.addSymbolOverlay(symbol)
                        } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(Theme.accent)
                                .frame(width: 40, height: 40)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.surface))
                        }
                    }
                }
            }

            if let idx = selectedOverlayIndex {
                selectedOverlayInspector(index: idx)
            }
        }
    }

    @ViewBuilder
    private func selectedOverlayInspector(index: Int) -> some View {
        let item = viewModel.editState.overlayItems[index]
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(OverlayItem.presetColors, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 20, height: 20)
                        .overlay(
                            Circle()
                                .stroke(item.colorHex == hex ? Theme.accent : Color.white.opacity(0.25), lineWidth: 2)
                        )
                        .onTapGesture {
                            viewModel.mutateState { $0.overlayItems[index].colorHex = hex }
                        }
                }

                Spacer()

                if item.kind == .shape {
                    Button {
                        viewModel.mutateState { $0.overlayItems[index].isFilled.toggle() }
                    } label: {
                        Text(item.isFilled ? "Plein" : "Contour")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Theme.surface))
                    }
                }

                if item.kind == .text {
                    Button {
                        viewModel.beginEditText(item)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                            .padding(6)
                            .background(Circle().fill(Theme.surface))
                    }
                }

                Button {
                    viewModel.deleteOverlay(item.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.danger)
                        .padding(6)
                        .background(Circle().fill(Theme.surface))
                }
            }

            if item.kind == .text {
                HStack(spacing: 6) {
                    ForEach(OverlayFontStyle.allCases) { style in
                        let selected = item.fontStyle == style
                        Button {
                            viewModel.mutateState { $0.overlayItems[index].fontStyle = style }
                        } label: {
                            Text(style.rawValue)
                                .font(.system(size: 10, weight: .semibold, design: style.design))
                                .foregroundColor(selected ? .white : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(selected ? Theme.accent : Theme.surface))
                        }
                    }
                }
            }
        }
    }
}
