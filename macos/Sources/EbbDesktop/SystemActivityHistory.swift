struct SystemActivityHistory {
    private(set) var points: [SystemActivityPoint] = []

    mutating func append(_ point: SystemActivityPoint) {
        guard point.uptime.isFinite else { return }
        points.removeAll { $0.uptime >= point.uptime || point.uptime - $0.uptime > 240 }
        points.append(point)
        if points.count > 120 { points.removeFirst(points.count - 120) }
    }
}
