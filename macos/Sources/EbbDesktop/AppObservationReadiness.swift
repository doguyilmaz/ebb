import Foundation

@MainActor
final class AppObservationReadiness {
    private var active: Set<AppObservationActivity> = []
    var changed: (Bool) -> Void = { _ in }
    var isEligible: Bool { active.isEmpty }

    func setBusy(_ activity: AppObservationActivity, _ value: Bool) {
        if value { active.insert(activity) } else { active.remove(activity) }
        // Status checkpoints also wake a read deferred by an external helper
        // lease. No extra polling/retry timer or lost false→true edge is needed.
        changed(active.isEmpty)
    }
}
