import Foundation

enum BrewTestInventory {
    static func data(version: String = "1.0.0", latest: String = "2.0.0", token: String = "studio/tools/sample", pinned: Bool = false) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["formulae": [["name": "sample", "full_name": token, "desc": "Owned sample tool", "installed": [["version": version]], "versions": ["stable": latest], "revision": 1, "outdated": true, "pinned": pinned, "disabled": false, "dependencies": ["libsample"]]], "casks": [["token": "sample", "name": ["Sample app"], "installed": "3.0.0", "version": "4.0.0", "outdated": true, "auto_updates": true, "pinned": false, "disabled": false]]])
    }
}
