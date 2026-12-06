extension EngineServerRecord {
    var isValid: Bool { pid > 0 && pid <= Int(Int32.max) && (1...65_535).contains(port) }

    func belongsTo(pid: Int, port: Int) -> Bool { isValid && self.pid == pid && self.port == port }
}
