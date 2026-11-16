import EbbCore
import Foundation

@MainActor
struct ReviewDescription {
    let review: PendingReview

    var title: String {
        switch review.plan.source {
        case "native-apps": return appSubject + " · removal"
        case "native-app-reset": return appSubject + " · app data"
        default: return review.plan.items.first.flatMap { $0.title ?? URL(fileURLWithPath: $0.path).lastPathComponent } ?? "Cleanup review"
        }
    }

    private var appSubject: String {
        if let name = review.plan.items.compactMap(\.appContext?.name).first(where: { !$0.isEmpty }) { return name }
        if let bundle = review.plan.items.first(where: { URL(fileURLWithPath: $0.path).pathExtension == "app" }) {
            return URL(fileURLWithPath: bundle.path).deletingPathExtension().lastPathComponent
        }
        return review.plan.items.first?.title ?? "Application"
    }

    var source: String {
        switch review.plan.source {
        case "ui", "native-apps", "native-app-reset": "Prepared in ebb"
        case "mcp": "Assistant request"
        case "cli": "Terminal request"
        default: "Another client"
        }
    }

    var status: String {
        if review.state == "running" { return "Running · wait for the result" }
        if review.state == "approved", review.approvalOnly { return "Approved · waiting for the client" }
        return "\(review.plan.items.count.formatted()) \(review.plan.items.count == 1 ? "item" : "items") · \(DiskFormat.bytes(review.plan.bytes))"
    }
}
