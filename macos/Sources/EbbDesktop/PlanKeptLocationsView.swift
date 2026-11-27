import EbbCore
import SwiftUI

struct PlanKeptLocationsView: View {
    enum Mode { case outsideReview, selectionChanges }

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
    var mode: Mode = .outsideReview
    var onClose: (() -> Void)? = nil
    @State private var query = ""
    @State private var expandedEvidence: Set<String> = []
    @FocusState private var backFocused: Bool

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = term.isEmpty ? appLocations : appLocations.filter { matches($0, term: term) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: mode == .outsideReview ? 14 : 9) {
                if let onClose {
                    Button(action: onClose) {
                        Label(mode == .outsideReview ? "Back to items" : "Back to files", systemImage: "chevron.left")
                            .foregroundStyle(EbbTheme.tide)
                            .padding(.horizontal, 7).frame(height: 26)
                    }
                    .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: backFocused))
                    .focused($backFocused).modifier(QuietFocusStyle())
                    .fixedSize(horizontal: mode == .selectionChanges, vertical: false)
                }
                Text(mode == .outsideReview ? (onClose == nil ? "Locations and reasons" : "Outside this review") : "Selections cleared").font(EbbTheme.heading)
                    .lineLimit(1).fixedSize(horizontal: mode == .selectionChanges, vertical: false)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                let count = appLocations.count.formatted()
                let locationCount = term.isEmpty ? "\(count) \(appLocations.count == 1 ? "location" : "locations")" : "\(visible.count.formatted()) of \(count) locations"
                let shortCount = "\(visible.count.formatted()) of \(count)"
                Text(mode == .selectionChanges && !term.isEmpty ? shortCount : locationCount)
                    .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                    .fixedSize()
                    .accessibilityLabel(locationCount)
                EbbSearchField(prompt: mode == .outsideReview ? "Find locations or evidence" : "Find locations", text: $query)
                    .frame(width: mode == .outsideReview ? 218 : 148)
            }.padding(.horizontal, 24).frame(height: 46)
            WorkspaceDivider()
            ScrollViewReader { scroll in
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("outsideReviewTop").accessibilityHidden(true)
                        if mode == .selectionChanges {
                            ForEach(visible, id: \.path) { location in
                                row(location, symbol: "minus.circle")
                            }
                        } else {
                            let groups = Dictionary(grouping: visible) { AppGroup(disposition: $0.disposition) }
                            ForEach(AppGroup.allCases, id: \.self) { group in
                                if let locations = groups[group] {
                                    Section {
                                        ForEach(locations, id: \.path) { location in
                                            row(location, symbol: group == .kept ? "lock" : "minus.circle")
                                        }
                                    } header: {
                                        groupHeading(group.rawValue, count: locations.count)
                                    }
                                }
                            }
                        }
                        if visible.isEmpty {
                            Text(term.isEmpty ? (mode == .outsideReview ? "No recorded locations outside this review" : "No selections cleared") : "No matching locations or reasons")
                                .foregroundStyle(EbbTheme.secondary).padding(.vertical, 16)
                        }
                    }.padding(.horizontal, 24)
                }.frame(maxHeight: .infinity)
                    .onChange(of: term) { _ in scroll.scrollTo("outsideReviewTop", anchor: .top) }
            }
        }
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
        .onAppear { if onClose != nil { backFocused = true } }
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

    private func row(_ location: AppReviewLocation, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(EbbTheme.secondary)
                .frame(width: 16).padding(.top, 2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                PathDetailLocation(path: location.path, showsFullPath: true, title: (location.path as NSString).lastPathComponent)
                Text(location.reason).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if location.otherApplication != nil || location.launchAgent != nil {
                    evidence(for: location)
                }
            }
        }.padding(.vertical, 12)
            .overlay(alignment: .bottom) { WorkspaceDivider() }
    }

    private func evidence(for location: AppReviewLocation) -> some View {
        let expanded = expandedEvidence.contains(location.path)
        let shortPath = (location.path as NSString).lastPathComponent
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if let match = location.otherApplication {
                    Text("Matching app · \(match.name)").lineLimit(1).help(match.name)
                }
                if let service = location.launchAgent {
                    Text(service.label.map { "Service · " + $0 } ?? "Recorded service")
                        .lineLimit(1).help(service.label ?? "Recorded service")
                }
                Spacer(minLength: 8)
                Button {
                    if expanded { expandedEvidence.remove(location.path) }
                    else { expandedEvidence.insert(location.path) }
                } label: {
                    Label(expanded ? "Hide evidence" : "Show evidence", systemImage: expanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                .accessibilityLabel("\(expanded ? "Hide" : "Show") evidence for \(shortPath)")
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            if expanded {
                if let match = location.otherApplication { AppMatchingApplicationEvidence(match: match) }
                if let service = location.launchAgent { AppRecordedServiceEvidence(service: service) }
            }
        }.padding(.top, 4)
    }

    private func matches(_ location: AppReviewLocation, term: String) -> Bool {
        let match = location.otherApplication
        let service = location.launchAgent
        return [location.path, location.reason, match?.name, match?.path, match?.bundleId,
                service?.label, service?.target, service?.conflictPath]
            .contains { $0?.localizedStandardContains(term) == true }
    }
}
