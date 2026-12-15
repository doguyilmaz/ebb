import Foundation

struct FixtureEngine {
    private let desktop: Bool
    private let port: Int

    init(app: URL, port: Int) {
        desktop = Bundle(url: app)?.object(forInfoDictionaryKey: "EbbDesktopEngine") as? Bool == true
        self.port = port
    }

    func pid(at record: URL) -> Int32? {
        guard let data = try? Data(contentsOf: record),
              let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pid = value["pid"] as? Int32, pid > 1,
              (value["desktop"] as? Bool == true) == desktop,
              value["port"] as? Int == (desktop ? 0 : port) else { return nil }
        if desktop {
            guard value["daemon"] as? Bool == false,
                  (value["instance"] as? String)?.utf8.count == 48 else { return nil }
        }
        return pid
    }
}
