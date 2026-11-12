import SwiftUI

struct NativeHelpView: View {
    @ObservedObject var store: EbbStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("A quick guide to ebb").font(EbbTheme.strong(22))
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    EbbCard {
                        Text("Scan, explore, review").font(EbbTheme.strong(15))
                        Text("Scan this Mac or choose a folder. Explore shows where the space goes; Findings explains what can be removed and what it costs. Add items to the cleanup tray, then review the exact plan before it runs.")
                        Text("Items moved to Trash can be restored from Activity. Tool commands and permanent deletion cannot be undone.").foregroundStyle(EbbTheme.secondary)
                    }
                    EbbCard {
                        Text("Full Disk Access").font(EbbTheme.strong(15))
                        Text(store.status?.fullDiskAccess == true ? "ebb can read protected Library folders." : "Without access, app containers, Mail and Messages may count as not visible.")
                        if store.status?.fullDiskAccess != true {
                            Text("Open System Settings → Privacy & Security → Full Disk Access. Add ebb, enable it, reopen the app and scan again.")
                            Button("Open Full Disk Access") { store.openPrivacySettings() }
                        }
                    }
                    EbbCard {
                        Text("Reading the numbers").font(EbbTheme.strong(15))
                        Text("Allocated is the space a file occupies on disk. Unique excludes blocks shared with copies elsewhere. Shared space can remain after a copy is removed.")
                        Text("Not visible is disk space the scan cannot account for, including protected folders and filesystem data. It is not a cleanup estimate.")
                        Text("Age means the last recorded modification, not when you last opened a file.")
                    }
                    EbbCard {
                        Text("Keyboard").font(EbbTheme.strong(15))
                        Text("⌘K  Search files, folders and commands\n⌘1–9  Switch sections\n⌘R  Refresh results\n⇧⌘R  Scan again\nEsc  Close a sheet or command palette")
                            .font(EbbTheme.mono(12)).textSelection(.enabled)
                    }
                }
            }
        }.padding(22).frame(width: 680, height: 640).font(EbbTheme.body(13)).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
    }
}
