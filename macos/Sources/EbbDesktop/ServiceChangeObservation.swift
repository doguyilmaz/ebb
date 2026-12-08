import EbbCore

enum ServiceChangeObservation: Equatable {
    case finished(ServiceChange)
    case superseded(ServiceChange)
    case timedOut
}
