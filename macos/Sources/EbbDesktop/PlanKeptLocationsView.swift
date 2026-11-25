import SwiftUI

struct PlanKeptLocationsView: View {
    let paths: [String]
    let onClose: () -> Void
    var title = "Copies staying in place"
    var reasons: [String: String] = [:]
    @FocusState private var backFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onClose) {
                    Label("Back to items", systemImage: "chevron.left")
                        .foregroundStyle(EbbTheme.tide)
                        .padding(.horizontal, 7).frame(height: 26)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: backFocused))
                .focused($backFocused).modifier(QuietFocusStyle())
                Text(title).font(EbbTheme.heading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }.padding(.horizontal, 24).frame(height: 46)
            WorkspaceDivider()
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(paths, id: \.self) { path in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: reasons[path] == nil ? "checkmark.circle.fill" : "minus.circle")
                                .foregroundStyle(reasons[path] == nil ? EbbTheme.tide : EbbTheme.secondary)
                                .padding(.top, 2)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 6) {
                                PathDetailLocation(path: path, showsFullPath: true, title: (path as NSString).lastPathComponent)
                                if let reason = reasons[path] {
                                    Text(reason).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) { WorkspaceDivider() }
                    }
                }.padding(.horizontal, 24)
            }.frame(maxHeight: .infinity)
        }
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
        .onAppear { backFocused = true }
    }
}
