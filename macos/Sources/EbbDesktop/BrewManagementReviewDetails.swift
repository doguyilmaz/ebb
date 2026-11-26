import EbbRuntime
import SwiftUI

struct BrewManagementReviewDetails: View {
    let action: BrewReviewAction
    @State private var showPreview = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch action {
            case .pin(let package):
                Text("Homebrew will keep the installed version until you allow updates again. Nothing is removed.")
                Text(package.kind == .cask ? "An app’s own updater can still change its version." : "Keeping this version may prevent newer dependent packages from installing or running.").foregroundStyle(EbbTheme.secondary)
            case .unpin:
                Text("Allow Homebrew to update this package again. This changes its pin setting; it doesn’t install an update now.")
            case .remove(let package, let assessment):
                switch assessment {
                case .blocked(let dependents):
                    Text("\(dependents.count) installed package\(dependents.count == 1 ? " needs" : "s need") this package").fontWeight(.semibold)
                    Text("Keep this package while those dependents are installed. Nothing will be removed.").foregroundStyle(EbbTheme.secondary)
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(dependents.indices, id: \.self) { index in
                            Text(dependents[index]).font(EbbTheme.mono).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                case .ready:
                    Text(package.kind == .cask ? "Homebrew will remove the package and run its uninstall steps, which can stop helpers and remove files outside the app. Save your work and keep the listed apps closed." : "Homebrew will remove all listed installed versions. Dependent packages are checked again before removal.")
                    Text("Personal-data cleanup and removal of unused dependencies are off. Package uninstall steps can still change files or services.").foregroundStyle(EbbTheme.secondary)
                    Button("View Homebrew’s removal preview…") { showPreview = true }
                        .popover(isPresented: $showPreview) {
                            if case .remove(_, .ready(let text)) = action { BrewRemovalPreviewView(text: text) }
                        }
                }
            default: EmptyView()
            }
        }.font(EbbTheme.body)
    }
}
