import SwiftUI

struct ScanMosaicView: View {
    let mosaic: StorageMosaic
    @State private var hovered: Int?
    @State private var pinned: Int?

    private var active: Int? {
        guard let index = hovered ?? pinned, mosaic.bands.indices.contains(index) else { return nil }
        return index
    }

    private func toggle(_ index: Int) {
        pinned = pinned == index ? nil : index
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Inside the last scan").font(EbbTheme.body.weight(.medium))
                Spacer()
                if let active {
                    let band = mosaic.bands[active]
                    Text(verbatim: band.title).lineLimit(1).truncationMode(.middle)
                    Text((Double(band.bytes) / Double(mosaic.total)).formatted(.percent.precision(.fractionLength(1))))
                        .foregroundStyle(band.kind.color).monospacedDigit()
                } else {
                    Text(DiskFormat.bytes(mosaic.total)).monospacedDigit()
                }
            }.font(EbbTheme.caption).lineLimit(1)
            StorageMosaicField(mosaic: mosaic, detailed: true, highlight: active, hover: { hovered = $0 }, select: toggle)
                .frame(height: 96)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24), count: 3), spacing: 3) {
                ForEach(mosaic.bands.indices, id: \.self) { index in
                    let band = mosaic.bands[index]
                    Button { toggle(index) } label: {
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 2).fill(band.kind.color).frame(width: 9, height: 9)
                            Text(verbatim: band.title).lineLimit(1).truncationMode(.middle)
                            if pinned == index { Image(systemName: "pin.fill").font(.system(size: 10)) }
                            Spacer(minLength: 4)
                            Text(DiskFormat.bytes(band.bytes)).monospacedDigit().fixedSize()
                        }
                        .font(EbbTheme.caption).padding(.horizontal, 6).frame(height: 25)
                        .background(band.kind.color.opacity(active == index ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(pinned == index ? .isSelected : [])
                    .help("Highlight " + band.title + " in the scan")
                    .onHover { inside in
                        if inside { hovered = index }
                        else if hovered == index { hovered = nil }
                    }
                }
            }
        }
    }
}
