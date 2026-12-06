import EbbCore

struct PathDetailRequestID: Hashable {
    let path: String
    let clientID: ObjectIdentifier?
    let revision: Int
    let resultsRevision: Int

    init(path: String, client: EbbClient?, revision: Int = 0, resultsRevision: Int = 0) {
        self.path = path
        clientID = client.map(ObjectIdentifier.init)
        self.revision = revision
        self.resultsRevision = resultsRevision
    }
}
