import EbbCore

extension ApplicationMetadata {
    func matchesInspection(of observed: ApplicationMetadata) -> Bool {
        guard FilePathKey.matches(path, observed.path), bundleId == observed.bundleId else { return false }
        if let metadataRevision { return metadataRevision == observed.metadataRevision }
        if let version, let observedVersion = observed.version { return version == observedVersion }
        return true
    }
}
