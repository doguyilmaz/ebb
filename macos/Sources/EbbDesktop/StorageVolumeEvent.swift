import AppKit
import Combine

enum StorageVolumeEvent {
    case mounted(String)
    case unmounted(String)

    static func publisher(in center: NotificationCenter) -> AnyPublisher<Self, Never> {
        center.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: center.publisher(for: NSWorkspace.didUnmountNotification))
            .receive(on: DispatchQueue.main)
            .compactMap { notification in
                guard let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL,
                      url.isFileURL, url.path.hasPrefix("/"), url.path != "/" else { return nil }
                return notification.name == NSWorkspace.didMountNotification ? .mounted(url.path) : .unmounted(url.path)
            }
            .eraseToAnyPublisher()
    }
}
