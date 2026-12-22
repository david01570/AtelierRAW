import SwiftUI
import PhotosUI

struct WelcomeEmptyView: View {
    @Binding var selectedPhotoItem: PhotosPickerItem?
    let onOpenFiles: () -> Void
    let onOpenDemo: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(
                            LinearGradient(
                                colors: [Theme.surfaceElevated, Theme.panel],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 92, height: 92)
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke(
                                    LinearGradient(
                                        colors: [Theme.accent.opacity(0.8), Theme.rawAmber.opacity(0.8)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.5
                                )
                        )
                        .shadow(color: Theme.accent.opacity(0.22), radius: 24)

                    Image(systemName: "camera.aperture")
                        .font(.system(size: 44, weight: .light))
                        .foregroundColor(.white)
                }

                Text("AtelierRAW")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)

                Text("Studio photo pro · RAW · TIFF 16 bits · IA locale · Upscale 4×")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            // Format capability chips
            HStack(spacing: 8) {
                formatChip("DNG / RAW", color: Theme.rawAmber)
                formatChip("TIFF 16-bit", color: Theme.accent)
                formatChip("WebP", color: Theme.success)
                formatChip("Vision IA", color: Theme.aiPurple)
            }

            // Import action buttons
            VStack(spacing: 12) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Ouvrir depuis Photos")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Theme.accent)
                    )
                }

                Button(action: onOpenFiles) {
                    HStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Importer RAW / DNG / TIFF (Fichiers)")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundColor(Theme.rawAmber)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Theme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Theme.rawAmber.opacity(0.35), lineWidth: 1)
                            )
                    )
                }

                Button(action: onOpenDemo) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles.rectangle.stack")
                        Text("Essayer avec la photo démo")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 28)

            Spacer()

            Text("100 % hors-ligne · Traitement Metal RGBA16F sur l'iPhone")
                .font(.system(size: 11))
                .foregroundColor(Theme.textMuted)
                .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }

    private func formatChip(_ label: String, color: Color) -> some View {
        Text(label)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(color.opacity(0.14))
                    .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 0.7))
            )
    }
}
