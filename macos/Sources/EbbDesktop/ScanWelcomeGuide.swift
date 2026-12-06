import SwiftUI

struct ScanWelcomeGuide: View {
    private struct Folder: Identifiable {
        let id: String
        let gigabytes: Int
    }

    private static let folders = [
        Folder(id: "Projects", gigabytes: 27),
        Folder(id: "Photos", gigabytes: 16),
        Folder(id: "Downloads", gigabytes: 5)
    ]
    private static let largestFolder = max(1, folders.map(\.gigabytes).max() ?? 0)
    private static let mark = EbbBrandMark.image(size: 188, bands: true, monochrome: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("After the scan").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Example folder").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
            .padding(.bottom, 17)

            HStack(spacing: 16) {
                artwork
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Self.folders) { folder in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 5) {
                                Text(folder.id)
                                Spacer(minLength: 0)
                                Text("\(folder.gigabytes) GB")
                                    .fontWeight(.medium).monospacedDigit().fixedSize()
                            }
                            .font(EbbTheme.caption)
                            GeometryReader { geometry in
                                Capsule().fill(EbbTheme.line)
                                Capsule().fill(EbbTheme.tide)
                                    .frame(width: geometry.size.width * CGFloat(folder.gigabytes) / CGFloat(Self.largestFolder))
                            }
                            .frame(height: 3)
                            .accessibilityHidden(true)
                        }.accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 20)

            WorkspaceDivider().accessibilityHidden(true)
            HStack(alignment: .top, spacing: 20) {
                step("Explore your storage", "See which files and folders take up space.")
                step("Review what could go", "See each file and action before you confirm.")
            }
            .padding(.top, 17)
        }
        .padding(24)
        .frame(width: 392)
        .modifier(StorageWorkspacePanel())
    }

    private var artwork: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [EbbTheme.tide.opacity(0.08), .clear],
                                         center: .center, startRadius: 20, endRadius: 102))
            Circle().strokeBorder(EbbTheme.line.opacity(0.7), lineWidth: 1)
            Image(nsImage: Self.mark).frame(width: 188, height: 188)
        }
        .frame(width: 206, height: 206)
        .accessibilityHidden(true)
    }

    private func step(_ title: String, _ description: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(EbbTheme.body.weight(.semibold))
            Text(description).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
