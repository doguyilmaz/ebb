import SwiftUI

struct AppSelectionPanel: View {
    private struct Proposal {
        let preset: AppSelectionPreset?
        let before: Set<String>
        let after: Set<String>
    }

    private enum Focus: Hashable {
        case preset(AppSelectionPreset), clear, cancel, apply
    }

    let inventory: AppFileInventory
    let selection: Set<String>
    @ObservedObject var input: WindowKeyboardInput.State
    let cancel: () -> Void
    let choose: (AppSelectionPreset?) -> Void
    @State private var proposal: Proposal?
    @FocusState private var focus: Focus?

    static let width: CGFloat = 394

    var body: some View {
        let selected = selection.intersection(inventory.removablePaths)
        let choices = AppSelectionPreset.allCases.compactMap { preset -> (AppSelectionPreset, Set<String>)? in
            let paths = preset.paths(in: inventory)
            return paths.isEmpty ? nil : (preset, paths)
        }
        let pending = proposal.flatMap { proposal -> Set<String>? in
            let available = proposal.preset?.paths(in: inventory) ?? []
            return proposal.before == selected && proposal.after == available ? available : nil
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Choose files for review")
                    .font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Button { proposal = Proposal(preset: nil, before: selected, after: []) } label: {
                    Text("Deselect all").font(EbbTheme.caption.weight(.medium))
                        .padding(.horizontal, 7).frame(height: 24)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 5, selected: pending?.isEmpty == true,
                                                  focused: input.usesKeyboard && focus == .clear))
                .focused($focus, equals: .clear).modifier(QuietFocusStyle())
                .foregroundStyle(selected.isEmpty ? EbbTheme.muted : EbbTheme.tide).disabled(selected.isEmpty)
                .accessibilityIdentifier("apps.selection.clear")
            }.padding(.horizontal, 8)
            WorkspaceDivider().padding(.horizontal, 8)
            if choices.isEmpty {
                Text("Check individual files in the list.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 6)
            } else {
                VStack(spacing: 2) {
                    ForEach(choices, id: \.0) { preset, paths in
                        choice(preset, paths: paths, selected: selected, previewing: pending != nil && proposal?.preset == preset)
                    }
                }
            }
            WorkspaceDivider().padding(.horizontal, 8)
            footer(selected: selected, pending: pending)
        }
        .padding(14).frame(width: Self.width)
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
        .onChange(of: selected) { _ in proposal = nil }
        .onChange(of: inventory.removablePaths) { _ in proposal = nil }
    }

    private func footer(selected: Set<String>, pending: Set<String>?) -> some View {
        let change: String
        if let pending {
            let added = pending.subtracting(selected).count
            let removed = selected.subtracting(pending).count
            if added == 0, removed == 0 { change = "Already checked" }
            else if added == 0 { change = "Uncheck \(removed.formatted())" }
            else if removed == 0 { change = "Add \(added.formatted())" }
            else { change = "Add \(added.formatted()) · Uncheck \(removed.formatted())" }
        } else {
            change = "Preview a selection"
        }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(selected.isEmpty ? "Nothing checked" : "\(selected.count.formatted()) currently checked")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                Text(change).font(EbbTheme.caption.weight(.medium))
                    .foregroundStyle(pending == nil ? EbbTheme.secondary : EbbTheme.ink)
            }.monospacedDigit()
            Spacer(minLength: 4)
            Button("Cancel", action: cancel)
                .font(EbbTheme.caption)
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: input.usesKeyboard && focus == .cancel))
                .focused($focus, equals: .cancel).modifier(QuietFocusStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("apps.selection.cancel")
            Button {
                guard let proposal, let pending, pending != selected else { return }
                choose(proposal.preset)
            } label: {
                Text("Use selection").font(EbbTheme.caption.weight(.semibold))
                    .padding(.horizontal, 10).frame(height: 29)
            }
            .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: pending != nil && pending != selected,
                                              focused: input.usesKeyboard && focus == .apply))
            .focused($focus, equals: .apply).modifier(QuietFocusStyle())
            .foregroundStyle(pending != nil && pending != selected ? EbbTheme.tide : EbbTheme.muted)
            .disabled(pending == nil || pending == selected)
            .accessibilityHint(change)
            .accessibilityIdentifier("apps.selection.apply")
        }.frame(height: 36).padding(.horizontal, 8)
    }

    private func choice(_ preset: AppSelectionPreset, paths: Set<String>, selected: Set<String>, previewing: Bool) -> some View {
        let amount = "\(paths.count.formatted()) \(paths.count == 1 ? "item" : "items")"
        let size = inventory.measuredBytes(in: paths).map(DiskFormat.bytes)
        let current = paths == selected
        return Button { proposal = Proposal(preset: preset, before: selected, after: paths) } label: {
            HStack(spacing: 10) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.title).font(EbbTheme.body.weight(.semibold))
                    Text(preset.detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }.fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(amount)
                    Text(size ?? "—")
                }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .monospacedDigit().fixedSize()
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(EbbTheme.tide)
                    .opacity(current ? 1 : 0).frame(width: 13).accessibilityHidden(true)
            }
            .padding(.horizontal, 8).padding(.vertical, 7).frame(minHeight: 46)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 8, selected: previewing,
                                          focused: input.usesKeyboard && focus == .preset(preset)))
        .focused($focus, equals: .preset(preset)).modifier(QuietFocusStyle())
        .accessibilityLabel(preset.title)
        .accessibilityValue([amount, size ?? "Size unavailable", current ? "Currently checked" : nil,
                             previewing ? "Preview" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(previewing ? [.isSelected] : [])
        .accessibilityHint(preset.detail)
        .accessibilityIdentifier("apps.selection.\(preset.rawValue)")
    }
}
