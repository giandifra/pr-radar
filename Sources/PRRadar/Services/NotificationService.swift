import Foundation
import AppKit
import UserNotifications

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let urlString = response.notification.request.content.userInfo["url"] as? String,
           let url = URL(string: urlString) {
            DispatchQueue.main.async {
                NSWorkspace.shared.open(url)
            }
        }
        completionHandler()
    }
}

enum NotificationPermissionStatus: String {
    case notBundled = "Fallback AppleScript (avvia PRRadar.app per click diretto)"
    case authorized = "Native macOS autorizzate"
    case denied = "Bloccate (uso fallback AppleScript)"
    case notDetermined = "Non autorizzate (uso fallback AppleScript)"
    case provisional = "Provvisorie"
    case unknown = "Fallback AppleScript attivo"
}

enum NotificationService {
    /// `UNUserNotificationCenter` requires a bundled `.app` target; calling it from a raw `swift run` binary crashes.
    static var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static func setupAndRequestPermissionIfPossible() {
        guard isBundledApp else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = NotificationDelegate.shared
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func checkPermissionStatus() async -> NotificationPermissionStatus {
        guard isBundledApp else { return .notBundled }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        case .provisional: return .provisional
        default: return .unknown
        }
    }

    static func openSystemNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    static func notify(title: String, body: String, identifier: String, url: URL? = nil) {
        Task {
            if isBundledApp {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
                    let content = UNMutableNotificationContent()
                    content.title = title
                    content.body = body
                    content.sound = .default
                    if let url {
                        content.userInfo = ["url": url.absoluteString]
                    }

                    let request = UNNotificationRequest(
                        identifier: identifier,
                        content: content,
                        trigger: nil
                    )
                    try? await UNUserNotificationCenter.current().add(request)
                    return
                }
            }

            // Fallback that works reliably on macOS even for ad-hoc signed / menu bar apps.
            sendViaAppleScript(title: title, body: body)
        }
    }

    static func sendTestNotification() async -> String {
        if isBundledApp {
            let center = UNUserNotificationCenter.current()
            center.delegate = NotificationDelegate.shared
            if let granted = try? await center.requestAuthorization(options: [.alert, .sound, .badge]), granted {
                notify(
                    title: "🔔 Test PRRadar",
                    body: "Le notifiche native macOS funzionano!",
                    identifier: "test-\(UUID().uuidString)"
                )
                return "Notifica nativa inviata."
            }
        }

        let sent = await sendViaAppleScriptAsync(
            title: "🔔 Test PRRadar",
            body: "Notifica inviata tramite fallback macOS!"
        )
        return sent
            ? "Notifica inviata via fallback macOS (per notifiche native cliccabili abilita PRRadar in Impostazioni → Notifiche)."
            : "Impossibile inviare notifica: verifica Impostazioni di Sistema → Notifiche (e Script Editor)."
    }

    private static func sendViaAppleScript(title: String, body: String) {
        Task.detached(priority: .utility) {
            _ = runAppleScriptNotification(title: title, body: body)
        }
    }

    private static func sendViaAppleScriptAsync(title: String, body: String) async -> Bool {
        await Task.detached(priority: .utility) {
            runAppleScriptNotification(title: title, body: body)
        }.value
    }

    private static func runAppleScriptNotification(title: String, body: String) -> Bool {
        let escapedTitle = escapeAppleScript(title)
        let escapedBody = escapeAppleScript(body)
        let script = "display notification \"\(escapedBody)\" with title \"\(escapedTitle)\" sound name \"Glass\""

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func escapeAppleScript(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
