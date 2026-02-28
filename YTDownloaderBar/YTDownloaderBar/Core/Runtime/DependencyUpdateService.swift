import Foundation

enum DependencyUpdateMode: Equatable {
    case installMissing
    case updateAll
}

enum DependencyUpdateError: Error, Equatable {
    case blockedWhileQueueActive
}

protocol DependencyUpdating {
    func perform(mode: DependencyUpdateMode, channel: EngineChannel, queueIsIdle: Bool) throws -> ManagedDependencyOperationReport
}

final class DependencyUpdateService: DependencyUpdating {
    private let managedDependencyService: ManagedDependencyServicing

    init(managedDependencyService: ManagedDependencyServicing = ManagedDependencyService()) {
        self.managedDependencyService = managedDependencyService
    }

    func perform(mode: DependencyUpdateMode, channel: EngineChannel, queueIsIdle: Bool) throws -> ManagedDependencyOperationReport {
        guard queueIsIdle else {
            throw DependencyUpdateError.blockedWhileQueueActive
        }

        switch mode {
        case .installMissing:
            return managedDependencyService.installMissing(channel: channel)
        case .updateAll:
            return managedDependencyService.updateAll(channel: channel)
        }
    }
}
