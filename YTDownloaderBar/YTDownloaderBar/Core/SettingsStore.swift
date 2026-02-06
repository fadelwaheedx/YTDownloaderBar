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
        if let data = defaults.data(forKey: key),
           let model = try? JSONDecoder().decode(SettingsModel.self, from: data) {
            self.model = model
        } else {
            self.model = .default()
        }
        if ProcessInfo.processInfo.arguments.contains("--uitest-reset-onboarding") {
            defaults.set(false, forKey: onboardingKey)
        }
        if defaults.object(forKey: onboardingKey) == nil {
            self.didCompleteOnboarding = false
        } else {
            self.didCompleteOnboarding = defaults.bool(forKey: onboardingKey)
        }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(model) else { return }
        defaults.set(data, forKey: key)
    }
}
