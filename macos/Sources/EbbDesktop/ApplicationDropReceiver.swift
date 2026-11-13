import AppKit

@MainActor
enum ApplicationDropReceiver {
    static func receive(_ providers: [NSItemProvider], then receive: @escaping @MainActor @Sendable (Result<URL, ApplicationDropError>) -> Void) -> Bool {
        guard providers.count == 1, let provider = providers.first, provider.canLoadObject(ofClass: NSURL.self) else { return false }
        provider.loadObject(ofClass: NSURL.self) { value, _ in
            let result: Result<URL, ApplicationDropError> = (value as? URL).map { .success($0) } ?? .failure(.unreadable)
            DispatchQueue.main.async { receive(result) }
        }
        return true
    }
}
