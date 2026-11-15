import EbbRuntime

enum ApplicationArchitecturePhase: Equatable {
    case idle, reading, ready(ApplicationArchitectureReport), unavailable
}
