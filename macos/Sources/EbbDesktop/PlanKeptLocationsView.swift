import EbbCore
import SwiftUI

struct PlanKeptLocationsView: View {
    private enum AppGroup: String, CaseIterable {
        case kept = "Kept by ebb"
        case unselected = "Not selected"
        case recorded = "Other recorded locations"

        init(disposition: String?) {
            switch disposition {
            case "kept": self = .kept
            case "unselected": self = .unselected
            default: self = .recorded
            }
        }
    }

    let appLocations: [AppReviewLocation]
    let onClose: () -> Void
    @State private var query = ""
    @FocusState private var backFocused: Bool

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = term.isEmpty ? appLocations : appLocations.filter {
            $0.path.localizedStandardContains(term) || $0.reason.localizedStandardContains(term)
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onClose) {
                    Label("Back to items", systemImage: "chevron.left")
                        .foregroundStyle(EbbTheme.tide)
                        .padding(.horizontal, 7).frame(height: 26)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: backFocused))
                .focused($backFocused).modifier(QuietFocusStyle())
                Text("Outside this review").font(EbbTheme.heading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                let count = appLocations.count.formatted()
                Text(term.isEmpty ? "\(count) \(appLocations.count == 1 ? "location" : "locations")" : "\(visible.count.formatted()) of \(count) locations")
                    .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                    .fixedSize()
                EbbSearchField(prompt: "Find location or reason", text: $query).frame(width: 218)
            }.padding(.horizontal, 24).frame(height: 46)
            WorkspaceDivider()
            ScrollViewReader { scroll in
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("outsideReviewTop").accessibilityHidden(true)
                        let groups = Dictionary(grouping: visible) { AppGroup(disposition: $0.disposition) }
                        ForEach(AppGroup.allCases, id: \.self) { group in
                            if let locations = groups[group] {
                                Section {
                                    ForEach(locations, id: \.path) { location in
                                        row(location.path, reason: location.reason, symbol: group == .kept ? "lock" : "minus.circle")
                                    }
                                } header: {
                                    groupHeading(group.rawValue, count: locations.count)
                                }
                            }
                        }
                        if visible.isEmpty {
                            Text(term.isEmpty ? "No recorded locations outside this review" : "No matching locations or reasons")
                                .foregroundStyle(EbbTheme.secondary).padding(.vertical, 16)
                        }
                    }.padding(.horizontal, 24)
                }.frame(maxHeight: .infinity)
                    .onChange(of: term) { _ in scroll.scrollTo("outsideReviewTop", anchor: .top) }
            }
        }
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
        .onAppear { backFocused = true }
    }

    private func groupHeading(_ title: String, count: Int) -> some View {
        HStack {
            Text(title).fontWeight(.semibold)
            Spacer(minLength: 8)
            Text(count.formatted()).monospacedDigit()
        }
        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
        .padding(.horizontal, 10).frame(height: 28)
        .background(EbbTheme.raised)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(count.formatted()) \(count == 1 ? "location" : "locations")")
        .accessibilityAddTraits(.isHeader)
    }

    private func row(_ path: String, reason: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(EbbTheme.secondary)
                .frame(width: 16).padding(.top, 2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                PathDetailLocation(path: path, showsFullPath: true, title: (path as NSString).lastPathComponent)
                Text(reason).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.vertical, 12)
            .overlay(alignment: .bottom) { WorkspaceDivider() }
    }
}
