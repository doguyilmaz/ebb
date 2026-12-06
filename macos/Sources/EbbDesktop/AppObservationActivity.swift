enum AppObservationActivity: Hashable {
    case connection, scan, scanProgress, duplicates, cleanup, action, loading, review, appPicker
    case inspection, maintenance, package, helper, maintenancePicker
    case packageReview, helperReview, maintenanceReview
}
