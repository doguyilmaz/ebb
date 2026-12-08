import EbbRuntime

enum BrewResponse {
    case inventory(BrewInventory)
    case review(BrewReview)
}
