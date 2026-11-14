import EbbCore

struct PathDetailRequestID: Hashable {
    let path: String
    let clientID: ObjectIdentifier?
    let revision: Int

    init(path: String, client: EbbClient?, revision: Int = 0) {
        self.path = path
        clientID = client.map(ObjectIdentifier.init)
        self.revision = revision
    }
}
