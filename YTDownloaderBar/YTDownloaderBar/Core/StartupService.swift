import Foundation
import ServiceManagement

final class StartupService {
    private let statusProvider: (() -> Bool)?
    private let setter: ((Bool) -> Bool)?
    private let systemStatusProvider: () -> Bool
    private let systemSetter: (Bool) -> Bool

    init(
        statusProvider: (() -> Bool)? = nil,
        setter: ((Bool) -> Bool)? = nil,
        systemStatusProvider: @escaping () -> Bool = StartupService.defaultSystemStatusProvider,
        systemSetter: @escaping (Bool) -> Bool = StartupService.defaultSystemSetter
    ) {
        self.statusProvider = statusProvider
        self.setter = setter
        self.systemStatusProvider = systemStatusProvider
        self.systemSetter = systemSetter
    }

    var isEnabled: Bool {
        if let statusProvider {
            return statusProvider()
        }
        return systemStatusProvider()
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        if let setter {
            return setter(enabled)
        }
        return systemSetter(enabled)
    }

    private static func defaultSystemStatusProvider() -> Bool {
        guard #available(macOS 13.0, *) else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    private static func defaultSystemSetter(_ enabled: Bool) -> Bool {
        guard #available(macOS 13.0, *) else { return false }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}
