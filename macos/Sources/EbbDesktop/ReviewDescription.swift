import EbbCore
import Foundation

@MainActor
struct ReviewDescription {
    let review: PendingReview

    var title: String {
        switch review.plan.source {
        case "native-apps": return appSubject + " · removal"
        case "native-app-reset": return appSubject + " · app data"
        case "native-left-behind": return appSubject + " · files left behind"
        default: return review.plan.items.first.flatMap { $0.title ?? URL(fileURLWithPath: $0.path).lastPathComponent } ?? "Cleanup review"
        }
    }

    private var appSubject: String {
        if let name = review.plan.appReview?.name, !name.isEmpty { return name }
        if let name = review.plan.items.compactMap(\.appContext?.name).first(where: { !$0.isEmpty }) { return name }
        if let bundle = review.plan.items.first(where: { URL(fileURLWithPath: $0.path).pathExtension == "app" }) {
            return URL(fileURLWithPath: bundle.path).deletingPathExtension().lastPathComponent
        }
        return review.plan.items.first?.title ?? "Application"
    }

    var source: String {
        switch review.plan.source {
        case "ui", "native-apps", "native-app-reset", "native-left-behind": "Prepared in ebb"
        case "mcp": "Assistant request"
        case "cli": "Terminal request"
        default: "Another client"
        }
    }

    var status: String {
        if review.state == "running" { return "Running · wait for the result" }
        if review.state == "approved", review.approvalOnly { return "Approved · waiting for the client" }
        // The planner places every Empty Trash action before other actions.
        let known = review.plan.items.prefix { $0.action.kind == "empty-trash" }.allSatisfy { PlanItemPresentation(item: $0).reviewedBytes != nil }
        let size = known ? DiskFormat.bytes(review.plan.bytes) : "Size unavailable"
        return "\(review.plan.items.count.formatted()) \(review.plan.items.count == 1 ? "item" : "items") · \(size)"
    }
}
