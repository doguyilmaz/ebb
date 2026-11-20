import SwiftUI

struct MaintenanceFailureDetails: View {
    let message: String
    var body: some View {
        WorkspaceScrollView {Text(message).font(.system(size:14)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading).padding(20)}
            .frame(width:390,height:240).background(EbbTheme.panel)
            .modifier(PopoverInitialFocusReset())
    }
}
