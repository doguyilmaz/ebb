import EbbRuntime

struct BrewUpdateCounts: Equatable {
    let reported: Int
    let reviewable: Int

    init(_ packages: [BrewPackage]) {
        var reported = 0
        var reviewable = 0
        for package in packages where package.reportsUpdate {
            reported += 1
            if package.canUpgrade { reviewable += 1 }
        }
        self.reported = reported
        self.reviewable = reviewable
    }

    subscript(scope: BrewUpdateScope) -> Int {
        switch scope {
        case .all: reported
        case .reviewable: reviewable
        case .needsAttention: reported - reviewable
        }
    }
}
