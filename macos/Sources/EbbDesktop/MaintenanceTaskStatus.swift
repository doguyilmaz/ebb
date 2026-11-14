import EbbRuntime
import SwiftUI

struct MaintenanceTaskStatus: View {
    let phase: MaintenancePhase
    let kind: MaintenanceKind
    var preparing=false
    var failureTitle="The request couldn’t be completed."
    let stop: () -> Void
    @State private var details=false
    private var failure: String? {if case .failed(let message)=phase{return message};return nil}
    var body: some View {
        HStack(alignment:.top,spacing:10) {
            Group {
                if phase.isRunning || preparing {ProgressView().controlSize(.small)}
                else if case .completed=phase {Image(systemName:"checkmark.circle").foregroundStyle(EbbTheme.tide)}
                else if failure != nil {Image(systemName:"exclamationmark.circle").foregroundStyle(EbbTheme.orange)}
                else {Image(systemName:"info.circle").foregroundStyle(EbbTheme.muted)}
            }.font(.system(size:13)).frame(width:16,height:18).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:6) {
                Text(preparing ? "Reading folder details…":failure == nil ? phase.message(for:kind):failureTitle).font(.system(size:14)).foregroundStyle(failure == nil ? EbbTheme.secondary:EbbTheme.orange).lineLimit(2)
                if case .completed(let time)=phase {Text(time.formatted(date:.abbreviated,time:.shortened)).font(.system(size:13)).foregroundStyle(EbbTheme.secondary)}
            }.frame(maxWidth:.infinity,alignment:.leading)
            Group {
                if phase.isRunning || preparing {Button(preparing ? "Cancel":"Stop",action:stop).disabled(phase == .stopping)}
                else if let failure {Button("Details…"){details=true}.popover(isPresented:$details){MaintenanceFailureDetails(message:failure)}}
                else {Color.clear.accessibilityHidden(true)}
            }.frame(width:82,height:26)
        }.frame(height:64,alignment:.top).padding(.top,4)
            .onChange(of:phase){_ in if failure == nil {details=false}}
    }
}
