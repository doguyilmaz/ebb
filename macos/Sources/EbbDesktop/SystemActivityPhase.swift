enum SystemActivityPhase: Equatable {
    case loading, live, paused, unavailable(String)
}
