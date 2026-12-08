import SwiftUI

struct CleanupSelectionPanel: View {
    let choices: CleanupSelectionChoices
    let availability: CleanupReviewAvailability
    @Binding var showsIgnored: Bool
    @ObservedObject var input: WindowKeyboardInput.State
    let matchesPaths: Bool
    let choose: (CleanupSelectionChoices.Action) -> Void
    @FocusState private var focusedPreset: CleanupSelectionChoices.Preset?

    static let width: CGFloat = 378

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Check items for review").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text("Review the exact changes before confirming.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 8)

            if availability != .available {
                Text(availability.summaryHint).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 8)
            }
            VStack(spacing: 0) {
                ForEach(CleanupSelectionChoices.Preset.allCases) { preset in
                    if preset == .appGenerated { WorkspaceDivider().padding(.horizontal, 8) }
                    row(preset)
                }
            }

            WorkspaceDivider().padding(.horizontal, 8)
            if let outside = choices.checkedOutside, !outside.isEmpty, outside.count < choices.checkedCount {
                Button("Uncheck \(outside.count.formatted()) outside this view") { choose(.uncheckOutside) }
                    .buttonStyle(EbbButtonStyle(tone: .quiet))
                    .accessibilityIdentifier("cleanup.selection.uncheck-outside")
                    .padding(.horizontal, 8)
            }
            HStack(spacing: 12) {
                Toggle("Show ignored", isOn: $showsIgnored).toggleStyle(.checkbox)
                    .font(EbbTheme.caption)
                    .accessibilityHint("Show suggestions you’ve ignored. They remain outside the selection.")
                Spacer(minLength: 4)
                if choices.checkedCount > 0 {
                    Button("Clear \(choices.checkedCount.formatted()) checked") { choose(.clear) }
                        .buttonStyle(EbbButtonStyle(tone: .quiet))
                        .help("Clear the checked cleanup items across all filters.")
                        .accessibilityIdentifier("cleanup.selection.clear")
                }
            }.frame(minHeight: 22).padding(.horizontal, 8)
        }
        .padding(14).frame(width: Self.width)
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.panel).tint(EbbTheme.tide)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func row(_ preset: CleanupSelectionChoices.Preset) -> some View {
        let choice = choices[preset]
        let count = choice.additions?.count ?? 0
        let context = description(preset, choice: choice)
        let amount = count == 0 ? nil : "+\(count.formatted())"
        return Button { choose(.add(preset)) } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: preset.symbol).font(.system(size: 15, weight: .medium))
                    .foregroundStyle(EbbTheme.tide).frame(width: 22, height: 18).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(preset.title).font(EbbTheme.body.weight(.semibold))
                        Spacer(minLength: 0)
                        if let amount {
                            Text(amount).font(EbbTheme.body.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(EbbTheme.tide).fixedSize()
                        }
                    }
                    Text(context).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    if let consequence = choice.consequence {
                        Text(consequence).font(EbbTheme.caption).foregroundStyle(EbbTheme.warning)
                    }
                }.fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 8).padding(.vertical, 8)
                .frame(minHeight: 64, alignment: .topLeading)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 8, focused: input.usesKeyboard && focusedPreset == preset))
        .focused($focusedPreset, equals: preset).modifier(QuietFocusStyle())
        .disabled(count == 0 || availability != .available)
        .accessibilityLabel(preset.title)
        .accessibilityValue(amount == nil ? context : "\(count.formatted()) more · \(context)")
        .accessibilityHint(choice.consequence ?? "")
        .accessibilityIdentifier("cleanup.selection.\(preset.rawValue)")
    }

    private func description(_ preset: CleanupSelectionChoices.Preset, choice: CleanupSelectionChoices.Choice) -> String {
        guard let additions = choice.additions else { return "Looking up matching locations…" }
        guard !additions.isEmpty else {
            return preset == .shown ? "No more reviewable items in this view." : "No more reviewable app-generated items."
        }
        if preset == .shown {
            return matchesPaths ? "Includes all reviewable locations of each matching item." : "Only items in this view"
        }
        return choice.outside > 0 ? "\(choice.outside.formatted()) outside current filters" : "Across all filters"
    }
}
