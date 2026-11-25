import SwiftUI

struct PlanKeptCopiesView: View {
    let paths: [String]
    let onClose: () -> Void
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
                .focused($backFocused)
                Text("Copies staying in place").font(EbbTheme.heading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }.padding(.horizontal, 24).frame(height: 46)
            WorkspaceDivider()
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(paths, id: \.self) { path in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(EbbTheme.tide)
                                .padding(.top, 2)
                                .accessibilityHidden(true)
                            PathDetailLocation(path: path, showsFullPath: true, title: (path as NSString).lastPathComponent)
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
