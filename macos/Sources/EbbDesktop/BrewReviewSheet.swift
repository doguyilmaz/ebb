import EbbRuntime
import SwiftUI

struct BrewReviewSheet: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @StateObject private var activity = AppActivity()
    let review: BrewReview
    init(store: EbbStore, review: BrewReview) { self.store = store; state = store.brewState; self.review = review }
    private var checkingActivity: Bool { !review.applications.isEmpty && activity.isChecking }
    private var unavailableReason: String? {
        guard let status = store.status else { return "Connect to ebb before continuing." }
        if status.sandboxed { return "Homebrew changes are paused in Demo." }
        if store.working { return "Wait for the current task to finish." }
        if review.package != nil && state.inventoryNeedsRefresh { return "Read the inventory again before making a change." }
        return nil
    }
    var body: some View {
        BrewReviewView(review: review, allowed: unavailableReason == nil, context: store.section == .apps ? .applications : .packages,
                       running: activity.runningApplications, checkingActivity: checkingActivity, unavailableReason: unavailableReason,
                       quit: { activity.requestQuit(applications: review.applications) }) {
            Task { if unavailableReason == nil && !checkingActivity { await state.perform(review) } }
        }
    }
}
