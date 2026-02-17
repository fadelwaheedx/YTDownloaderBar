import Foundation
import Combine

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
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitest") {
            // Keep UI tests deterministic regardless of host user defaults.
            self.model = .default()
        } else if let data = defaults.data(forKey: key),
                  let model = try? JSONDecoder().decode(SettingsModel.self, from: data) {
            self.model = model
        } else {
            self.model = .default()
        }
        if arguments.contains("--uitest-reset-onboarding") {
            defaults.set(false, forKey: onboardingKey)
        } else if arguments.contains("--uitest") {
            // Keep UI tests deterministic by bypassing first-run onboarding unless explicitly requested.
            defaults.set(true, forKey: onboardingKey)
        }
        if defaults.object(forKey: onboardingKey) == nil {
            self.didCompleteOnboarding = false
        } else {
            self.didCompleteOnboarding = defaults.bool(forKey: onboardingKey)
        }
    }

    func save() {
        var persisted = model
        // Avoid persisting proxy secrets in plaintext user defaults.
        persisted.proxyPassword = ""
        guard let data = try? JSONEncoder().encode(persisted) else { return }
        defaults.set(data, forKey: key)
    }

    var backingDefaults: UserDefaults {
        defaults
    }
}
