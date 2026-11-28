import SwiftUI

struct AppSelectionPanel: View {
    let inventory: AppFileInventory
    let selection: Set<String>
    @ObservedObject var input: WindowKeyboardInput.State
    let choose: (AppSelectionPreset?) -> Void
    @FocusState private var focusedPreset: AppSelectionPreset?

    static let width: CGFloat = 362

    var body: some View {
        let selected = selection.intersection(inventory.removablePaths)
        let choices = AppSelectionPreset.allCases.compactMap { preset -> (AppSelectionPreset, Set<String>)? in
            let paths = preset.paths(in: inventory)
            return paths.isEmpty ? nil : (preset, paths)
        }
        let current = choices.first { $0.1 == selected }?.0
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose files for review")
                    .font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text("A choice replaces all checked items, including those hidden by filters.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 8)
            WorkspaceDivider().padding(.horizontal, 8)
            if choices.isEmpty {
                Text("Check individual files in the list.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 6)
            } else {
                VStack(spacing: 2) {
                    ForEach(choices, id: \.0) { preset, paths in
                        choice(preset, count: paths.count, current: preset == current)
                    }
                }
            }
            WorkspaceDivider().padding(.horizontal, 8)
            HStack(spacing: 12) {
                Text(selected.isEmpty ? "Nothing checked" : "\(selected.count.formatted()) currently checked")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).monospacedDigit()
                Spacer(minLength: 0)
                Button("Deselect all") { choose(nil) }
                    .buttonStyle(EbbButtonStyle(tone: .quiet)).disabled(selection.isEmpty)
            }.padding(.horizontal, 8)
        }
        .padding(14).frame(width: Self.width)
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func choice(_ preset: AppSelectionPreset, count: Int, current: Bool) -> some View {
        let amount = "\(count.formatted()) \(count == 1 ? "item" : "items")"
        return Button { choose(preset) } label: {
            HStack(spacing: 10) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.title).font(EbbTheme.body.weight(.semibold))
                    Text(preset.detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }.fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .monospacedDigit().fixedSize()
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(EbbTheme.tide)
                    .opacity(current ? 1 : 0).frame(width: 13).accessibilityHidden(true)
            }
            .padding(.horizontal, 8).padding(.vertical, 7).frame(minHeight: 46)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 8, selected: current,
                                          focused: input.usesKeyboard && focusedPreset == preset))
        .focused($focusedPreset, equals: preset).modifier(QuietFocusStyle())
        .accessibilityLabel(preset.title)
        .accessibilityValue(current ? amount + ", currently checked" : amount)
        .accessibilityHint(preset.detail)
        .accessibilityIdentifier("apps.selection.\(preset.rawValue)")
    }
}
