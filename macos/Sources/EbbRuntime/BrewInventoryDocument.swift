import Foundation

struct BrewInventoryDocument: Decodable {
    let formulae: [BrewFormulaDocument]
    let casks: [BrewCaskDocument]
    func packages() throws -> [BrewPackage] { try formulae.compactMap { try $0.package() } + casks.compactMap { try $0.package() } }
    static func validToken(_ value: String) -> Bool {
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789+_.@-")
        return (1...3).contains(parts.count) && parts.allSatisfy { part in
            guard let first = part.first, first.isASCII, first.isLetter || first.isNumber else { return false }
            return part.allSatisfy { allowed.contains($0) } && part != "." && part != ".."
        }
    }
}
