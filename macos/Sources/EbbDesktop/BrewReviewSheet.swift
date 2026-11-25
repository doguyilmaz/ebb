import EbbRuntime
import SwiftUI

struct BrewReviewSheet: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @StateObject private var activity = AppActivity()
    let review: BrewReview
    init(store: EbbStore, review: BrewReview) { self.store = store; state = store.brewState; self.review = review }
    private var checkingActivity: Bool { !review.applications.isEmpty && activity.isChecking }
    private var allowed: Bool {
        store.status?.sandboxed == false && !store.working && (review.package == nil || !state.inventoryNeedsRefresh)
    }
    var body: some View {
        BrewReviewView(review: review, allowed: allowed, context: store.section == .apps ? .applications : .packages, running: activity.runningApplications, checkingActivity: checkingActivity, quit: { activity.requestQuit(applications: review.applications) }) {
            Task { if allowed && !checkingActivity { await state.perform(review) } }
        }
    }
}
