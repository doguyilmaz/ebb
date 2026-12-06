import EbbRuntime

struct SystemActivityReading {
    var latest: SystemActivitySnapshot?
    var history = SystemActivityHistory()
    var phase: SystemActivityPhase = .loading
}
