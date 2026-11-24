import EbbRuntime
import SwiftUI

struct BrewReviewSheet: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @StateObject private var activity = AppActivity()
    let review: BrewReview
    init(store: EbbStore, review: BrewReview) { self.store = store; state = store.brewState; self.review = review }
    private var checkingActivity: Bool { !review.applications.isEmpty && activity.isChecking }
    var body: some View {
        BrewReviewView(review: review, allowed: store.status?.sandboxed == false && !store.working, context: store.section == .apps ? .applications : .packages, running: activity.runningApplications, checkingActivity: checkingActivity, quit: { activity.requestQuit(applications: review.applications) }) {
            Task { if store.status?.sandboxed == false && !store.working && !checkingActivity { await state.perform(review) } }
        }
    }
}
