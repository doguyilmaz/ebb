import Combine

extension EbbStore {
    func bindApplicationObservation() {
        removedApps.canRead = { [weak self] in self?.applicationObservationMayRead == true }
        removedApps.changed = { [weak self] in self?.reconcileRemovedApplicationInspection($0) }
        observationReadiness.changed = { [weak self] value in
            self?.removedApps.setEligible(value)
            if value { self?.startApplicationObservationIfNeeded() }
        }
        bindObservation($connection.map { if case .ready = $0 { false } else { true } }, .connection)
        bindObservation($status.map { $0?.scan.running == true }, .scan)
        bindObservation(liveScan.$progress.map { $0 != nil }, .scanProgress)
        bindObservation($duplicates.map { $0?.running == true }, .duplicates)
        bindObservation($cleaning, .cleanup)
        bindObservation($busyAction.map { $0 != nil }, .action)
        bindObservation($loading, .loading)
        bindObservation($reviewPlan.map { $0 != nil }, .review)
        bindObservation(appsState.$choosingApplication, .appPicker)
        bindObservation(appInspection.$phase.map(\.isBusy), .inspection)
        bindObservation(maintenanceState.$phases.map { $0.values.contains(where: \.isRunning) }, .maintenance)
        bindObservation(maintenanceState.$preparingFolder.combineLatest(maintenanceState.$choosingFolder).map { $0 || $1 }, .maintenancePicker)
        bindObservation(maintenanceState.$proposedFolder.map { $0 != nil }, .maintenanceReview)
        bindObservation(brewState.$work.map { $0 != nil }, .package)
        bindObservation(brewState.$review.map { $0 != nil }, .packageReview)
        bindObservation(backgroundItemsState.$work.map { $0 != nil }, .helper)
        bindObservation(backgroundItemsState.$review.map { $0 != nil }, .helperReview)
    }
    private func bindObservation<P: Publisher>(_ publisher: P, _ activity: AppObservationActivity) where P.Output == Bool, P.Failure == Never {
        publisher.sink { [weak readiness = observationReadiness] in readiness?.setBusy(activity, $0) }.store(in: &observationActivitySubscriptions)
    }
}
