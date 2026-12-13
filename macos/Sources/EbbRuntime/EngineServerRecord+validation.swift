extension EngineServerRecord {
    var isValid: Bool { pid > 0 && pid <= Int(Int32.max) && (desktop == true ? port == 0 && !daemon && instance?.utf8.count == 48 : (1...65_535).contains(port)) }

    func belongsTo(pid: Int, port: Int) -> Bool { isValid && self.pid == pid && (desktop == true || self.port == port) }
}
