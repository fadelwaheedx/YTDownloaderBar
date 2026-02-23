import Foundation

enum FeatureFlag: String, CaseIterable {
    case minimalistInput = "minimalist_input"
    case experimentalHistoryUI = "experimental_history_ui"
    case enhancedAnimations = "enhanced_animations"
}

final class ABTestingService {
    static let shared = ABTestingService()
    
    private var flags: [String: String] = [:]
    
    private init() {}
    
    func setFlags(_ flags: [String: String]) {
        self.flags = flags
    }
    
    func isEnabled(_ flag: FeatureFlag) -> Bool {
        return flags[flag.rawValue] == "true"
    }
    
    func value(for flag: String) -> String? {
        return flags[flag]
    }
}
