import EbbCore
import SwiftUI

struct FindingsSafetyPicker: View {
    let findings: [FindingView]
    @Binding var selection: String
    private let kinds = ["all", "regenerable", "caution", "user-data"]
    private let titles = ["All findings", "Rebuilds itself", "Check first", "Your data"]
    private let symbols = ["square.stack.3d.up", "arrow.clockwise", "hand.raised", "person.crop.square"]
    private let colors = [EbbTheme.blue, EbbTheme.tide, EbbTheme.warning, EbbTheme.rose]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(kinds.indices, id: \.self) { index in
                let kind = kinds[index]
                let items = findings.filter { kind == "all" || $0.safety == kind || (kind == "user-data" && ($0.safety == "system" || $0.safety == "userdata")) }
                Button { selection = kind } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 7) {
                            Image(systemName: symbols[index]).foregroundStyle(colors[index])
                            Text(titles[index]).font(.system(size: 11, weight: .medium))
                            Spacer(minLength: 0)
                            if selection == kind { Image(systemName: "checkmark.circle.fill").foregroundStyle(colors[index]).font(.system(size: 11)) }
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(DiskFormat.bytes(items.reduce(0) { $0 + $1.bytes })).font(EbbTheme.number(21)).monospacedDigit()
                            Spacer(minLength: 0)
                            Text("\(items.count) items").font(.system(size: 10)).foregroundStyle(EbbTheme.muted)
                        }
                    }.padding(13).frame(maxWidth: .infinity, alignment: .leading)
                        .background(selection == kind ? colors[index].opacity(0.09) : EbbTheme.panel, in: RoundedRectangle(cornerRadius: 11))
                        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(selection == kind ? colors[index].opacity(0.5) : EbbTheme.line.opacity(0.5), lineWidth: selection == kind ? 1 : 0.5))
                        .contentShape(RoundedRectangle(cornerRadius: 11))
                }.buttonStyle(.plain).accessibilityAddTraits(selection == kind ? [.isSelected] : [])
            }
        }
    }
}
