import Foundation
import Combine
import SwiftUI

final class SettingsStore: ObservableObject {
    @Published var model: SettingsModel {
        didSet { save() }
    }
    @Published var didCompleteOnboarding: Bool {
        didSet { defaults.set(didCompleteOnboarding, forKey: onboardingKey) }
    }

    private let defaults: UserDefaults
    private let key = "SettingsModel"
    private let onboardingKey = "DidCompleteOnboarding"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let model = try? JSONDecoder().decode(SettingsModel.self, from: data) {
            self.model = model
        } else {
            self.model = .default()
        }
        if defaults.object(forKey: onboardingKey) == nil {
            self.didCompleteOnboarding = false
        } else {
            self.didCompleteOnboarding = defaults.bool(forKey: onboardingKey)
        }
        
        processLaunchArguments()
    }

    private func processLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        let isUITest = args.contains("--uitest")

        if args.contains("--uitest-reset-settings") {
            defaults.removeObject(forKey: key)
            defaults.removeObject(forKey: onboardingKey)
            model = .default()
            didCompleteOnboarding = false
        }

        // UI tests should avoid Finder popups that can steal AX focus and destabilize host-driven runs.
        if isUITest {
            model.openFolderWhenDone = false
            model.showCompletionDialog = false
            model.clipboardMonitor.enabled = false
        }
        
        // Skip launch argument processing when running unit tests, unless it's a UI test.
        if !isUITest && NSClassFromString("XCTestCase") != nil { return }
        
        if args.contains("--uitest-show-debug") {
            model.showDebugSettings = true
        }
        if args.contains("--uitest-pro-mode") {
            model.appMode = .pro
        }
        if args.contains("--uitest-reset-onboarding") {
            didCompleteOnboarding = false
        }
    }

    func save() {
        var persisted = model
        // Avoid persisting proxy secrets in plaintext user defaults.
        persisted.proxyPassword = ""
        persisted.customHTTPHeaders = sanitizeHeadersForPersistence(persisted.customHTTPHeaders)
        guard let data = try? JSONEncoder().encode(persisted) else { return }
        defaults.set(data, forKey: key)
    }

    var backingDefaults: UserDefaults {
        defaults
    }

    func binding<T>(for keyPath: WritableKeyPath<SettingsModel, T>) -> SwiftUI.Binding<T> {
        SwiftUI.Binding(
            get: { self.model[keyPath: keyPath] },
            set: { self.model[keyPath: keyPath] = $0 }
        )
    }

    private func sanitizeHeadersForPersistence(_ raw: String?) -> String? {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let redacted = raw
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { line -> String in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let separator = trimmed.firstIndex(of: ":") else {
                    return String(line)
                }
                let name = trimmed[..<separator].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if name == "authorization" || name == "cookie" || name == "x-forwarded-for" {
                    return "\(trimmed[..<separator]): <redacted>"
                }
                return String(line)
            }
            .joined(separator: "\n")
        return redacted.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty ? nil : redacted
    }
}
