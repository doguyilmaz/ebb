import EbbRuntime

struct SystemActivityPoint: Identifiable, Equatable {
    let uptime: Double
    let cpu: Double?
    let memory: Double?
    let diskRead: Double?
    let diskWrite: Double?
    let download: Double?
    let upload: Double?
    var id: Double { uptime }

    init(_ snapshot: SystemActivitySnapshot) {
        uptime = snapshot.uptime
        cpu = snapshot.cpuUsage
        memory = snapshot.memory.flatMap { $0.total > 0 ? Double($0.inUse) / Double($0.total) : nil }
        diskRead = snapshot.diskRate?.read; diskWrite = snapshot.diskRate?.write
        download = snapshot.networkRate?.read; upload = snapshot.networkRate?.write
    }
}
