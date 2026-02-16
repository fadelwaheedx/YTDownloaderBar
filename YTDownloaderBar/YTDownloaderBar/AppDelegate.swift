import AppKit
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let launchArguments = Set(ProcessInfo.processInfo.arguments)
        if launchArguments.contains("--uitest") {
            // UI automation is more reliable when the app can become active.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            NSApp.setActivationPolicy(.accessory)
        }
        DownloadNotificationService.shared.configure()
        statusBarController = StatusBarController()
    }
}

final class DownloadNotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = DownloadNotificationService()

    private let successCategoryID = "DOWNLOAD_SUCCESS_ACTIONS"
    private let failureCategoryID = "DOWNLOAD_FAILURE_ACTIONS"

    private override init() {
        super.init()
    }

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }

        let openFolder = UNNotificationAction(identifier: "OPEN_FOLDER", title: "Open folder", options: [.foreground])
        let openLog = UNNotificationAction(identifier: "OPEN_LOG", title: "Open log", options: [.foreground])
        let openHelp = UNNotificationAction(identifier: "OPEN_HELP", title: "Help", options: [.foreground])
        let successCategory = UNNotificationCategory(
            identifier: successCategoryID,
            actions: [openFolder, openLog],
            intentIdentifiers: []
        )
        let failureCategory = UNNotificationCategory(
            identifier: failureCategoryID,
            actions: [openLog, openHelp],
            intentIdentifiers: []
        )
        center.setNotificationCategories([successCategory, failureCategory])
    }

    func notifySuccess(outputFolder: String, logPath: String) {
        let content = UNMutableNotificationContent()
        content.title = "Download finished"
        content.body = "Your queued item completed successfully."
        content.sound = .default
        content.categoryIdentifier = successCategoryID
        content.userInfo = [
            "outputFolder": outputFolder,
            "logPath": logPath
        ]
        schedule(content: content)
    }

    func notifyFailure(message: String, logPath: String) {
        let content = UNMutableNotificationContent()
        content.title = "Download failed"
        content.body = message
        content.sound = .default
        content.categoryIdentifier = failureCategoryID
        content.userInfo = ["logPath": logPath]
        schedule(content: content)
    }

    private func schedule(content: UNMutableNotificationContent) {
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        switch response.actionIdentifier {
        case "OPEN_FOLDER":
            if let path = userInfo["outputFolder"] as? String {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            }
        case "OPEN_LOG":
            if let path = userInfo["logPath"] as? String {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            }
        case "OPEN_HELP":
            if let url = URL(string: "https://github.com/yt-dlp/yt-dlp/wiki/FAQ") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }
}
