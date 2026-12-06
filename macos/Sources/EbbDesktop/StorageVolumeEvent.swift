import AppKit
import Combine

enum StorageVolumeEvent {
    case mounted(String)
    case unmounted(String)
    case woke

    static func publisher(in center: NotificationCenter) -> AnyPublisher<Self, Never> {
        center.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: center.publisher(for: NSWorkspace.didUnmountNotification))
            .merge(with: center.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main)
            .compactMap { notification in
                if notification.name == NSWorkspace.didWakeNotification { return .woke }
                guard let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL,
                      url.isFileURL, url.path.hasPrefix("/"), url.path != "/" else { return nil }
                return notification.name == NSWorkspace.didMountNotification ? .mounted(url.path) : .unmounted(url.path)
            }
            .eraseToAnyPublisher()
    }
}
