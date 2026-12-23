import SwiftUI
import PhotosUI

struct WelcomeEmptyView: View {
    @Binding var selectedPhotoItem: PhotosPickerItem?
    let recentProjects: [SavedProjectEntry]
    let onOpenFiles: () -> Void
    let onOpenDemo: () -> Void
    let onReopenProject: (SavedProjectEntry) -> Void
    let onDeleteProject: (UUID) -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 24) {
                Spacer(minLength: 36)

                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.surfaceElevated, Theme.panel],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 88, height: 88)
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
                            .shadow(color: Theme.accent.opacity(0.24), radius: 24)

                        Image(systemName: "camera.aperture")
                            .font(.system(size: 42, weight: .light))
                            .foregroundColor(.white)
                    }

                    HStack(spacing: 8) {
                        Text("AtelierRAW")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                        Text("3.0")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(Theme.rawAmber)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.rawAmber.opacity(0.16)))
                    }

                    Text("RAW · Auto Ultra-HD · Courbes & HSL · Dégradés · Perspective · Batch")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                // Format capability chips
                HStack(spacing: 7) {
                    formatChip("DNG / RAW", color: Theme.rawAmber)
                    formatChip("LUT .cube", color: Theme.accent)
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
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.accent))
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
                        .padding(.vertical, 6)
                    }
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 28)

                // Recent saved non-destructive projects
                if !recentProjects.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Projets récents", systemImage: "clock.arrow.circlepath")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Theme.textPrimary)
                            Spacer()
                            Text("\(recentProjects.count)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                        }
                        .padding(.horizontal, 24)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(recentProjects) { entry in
                                    VStack(alignment: .leading, spacing: 5) {
                                        ZStack(alignment: .topTrailing) {
                                            Group {
                                                if let thumb = ProjectStore.loadThumbnail(for: entry) {
                                                    Image(uiImage: thumb)
                                                        .resizable()
                                                        .scaledToFill()
                                                } else {
                                                    Rectangle()
                                                        .fill(Theme.surfaceElevated)
                                                        .overlay(Image(systemName: "photo").foregroundColor(Theme.textMuted))
                                                }
                                            }
                                            .frame(width: 116, height: 84)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .stroke(Color.white.opacity(0.1), lineWidth: 0.7)
                                            )

                                            Button {
                                                onDeleteProject(entry.id)
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.system(size: 16))
                                                    .foregroundColor(.white.opacity(0.9))
                                                    .background(Circle().fill(Color.black.opacity(0.6)))
                                            }
                                            .padding(4)
                                        }
                                        Text(entry.name)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(Theme.textPrimary)
                                            .lineLimit(1)
                                            .frame(width: 116, alignment: .leading)
                                        Text(entry.formatLabel)
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(entry.isRAW ? Theme.rawAmber : Theme.textMuted)
                                    }
                                    .onTapGesture {
                                        onReopenProject(entry)
                                    }
                                }
                            }
                            .padding(.horizontal, 24)
                        }
                    }
                    .padding(.top, 6)
                }

                Spacer(minLength: 24)

                Text("100 % hors-ligne · Pipeline Metal RGBA16F · iPhone & iPad")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textMuted)
                    .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity)
        }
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
