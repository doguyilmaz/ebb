import EbbRuntime

enum BackgroundResponse {
    case checked(String, BackgroundLaunchState)
    case review(BackgroundControlReview)
    case completed(String, String, BackgroundControlAction, BackgroundLaunchState)
}
