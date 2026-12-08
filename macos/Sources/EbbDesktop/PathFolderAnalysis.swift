import EbbCore
import SwiftUI

struct PathFolderAnalysis: View {
    @ObservedObject var state: PathDetailState
    let client: EbbClient?
    let path: String
    var resultsRevision = 0
    @State private var revision = 0
    private let plotHeight: CGFloat = 224

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Age of files").font(EbbTheme.heading)
            switch state.ages {
            case .idle, .loading:
                ProgressView("Reading file ages…").frame(maxWidth: .infinity, minHeight: plotHeight)
            case .loaded(let distribution):
                if distribution.buckets.contains(where: { $0.bytes > 0 }) {
                    AgeChartPlot(buckets: distribution.buckets, overviewHeight: plotHeight)
                } else {
                    Text("No allocated file data to compare in this scan.").foregroundStyle(EbbTheme.muted)
                }
            case .failed(let error):
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("File ages could not be read").font(.system(size: 14, weight: .medium))
                        Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
                    }
                    Spacer(minLength: 0)
                    Button("Retry ages") { revision += 1 }.disabled(client == nil)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: plotHeight + 33, alignment: .topLeading)
        .task(id: PathDetailRequestID(path: path, client: client, revision: revision, resultsRevision: resultsRevision)) {
            await state.loadAges(client: client, path: path)
        }
    }
}
