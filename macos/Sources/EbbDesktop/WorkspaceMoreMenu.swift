import SwiftUI

struct WorkspaceMoreMenu: View {
    @Binding var selection: SidebarSection
    @Binding var showing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach([SidebarSection.sources, .history, .activity]) { section in
                Button { selection = section; showing = false } label: {
                    HStack(spacing: 12) {
                        Image(systemName: section.symbol).font(.system(size: 16)).frame(width: 22)
                        Text(section.rawValue).font(.system(size: 14))
                        Spacer()
                        if selection == section { Image(systemName: "checkmark").foregroundStyle(EbbTheme.tide) }
                    }.padding(11).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(7).frame(width: 210).foregroundStyle(EbbTheme.ink)
    }
}
