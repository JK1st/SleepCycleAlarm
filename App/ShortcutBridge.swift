import Foundation
import UIKit

enum ShortcutBridge {
    /// Builds the URL to run the Apple Shortcut with the target wake-up time (HH:mm) as input.
    static func shortcutURL(shortcutName: String, wakeTime: Date) -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let timeString = formatter.string(from: wakeTime)

        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [
            URLQueryItem(name: "name", value: shortcutName),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: timeString)
        ]
        return components.url
    }

    @MainActor
    static func triggerAlarmShortcut(shortcutName: String, wakeTime: Date) {
        guard let url = shortcutURL(shortcutName: shortcutName, wakeTime: wakeTime) else { return }
        UIApplication.shared.open(url)
    }
}
