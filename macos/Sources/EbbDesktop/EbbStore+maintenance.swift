extension EbbStore {
    func refreshFinderPreviews() async {
        guard !working, status?.sandboxed == false else { return }
        busyAction = "Refreshing Finder previews…"
        defer { busyAction = nil }
        await maintenanceState.run()
    }
}
