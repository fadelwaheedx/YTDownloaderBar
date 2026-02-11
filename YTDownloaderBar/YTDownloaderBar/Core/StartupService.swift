import Foundation
import ServiceManagement

final class StartupService {
    private let statusProvider: (() -> Bool)?
    private let setter: ((Bool) -> Bool)?

    init(statusProvider: (() -> Bool)? = nil, setter: ((Bool) -> Bool)? = nil) {
        self.statusProvider = statusProvider
        self.setter = setter
    }

    var isEnabled: Bool {
        if let statusProvider {
            return statusProvider()
        }
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Bool {
        if let setter {
            return setter(enabled)
        }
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
