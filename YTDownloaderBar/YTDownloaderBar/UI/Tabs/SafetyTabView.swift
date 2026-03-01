import SwiftUI

struct SafetyTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var strictPIN = ""
    @State private var strictOverridePIN = ""

    var body: some View {
        let settings = $viewModel.settingsStore.model
        let policy = settings.safetyPolicy

        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Safety Mode", subtitle: "Adult-content policy and strict controls") {
                Picker("Safety mode", selection: settings.safetyMode) {
                    Text("Off").tag(SafetyMode.off)
                    Text("Balanced").tag(SafetyMode.balanced)
                    Text("Strict").tag(SafetyMode.strictAllowlistOnly)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("safety-tab-mode-picker")

                Toggle(
                    "Block generic extractor unless allowlisted",
                    isOn: Binding(
                        get: { policy.wrappedValue.blockGenericExtractorUnlessAllowlisted },
                        set: {
                            var next = policy.wrappedValue
                            next.blockGenericExtractorUnlessAllowlisted = $0
                            policy.wrappedValue = next
                        }
                    )
                )
                .accessibilityIdentifier("safety-generic-extractor-toggle")
                .disabled(settings.safetyMode.wrappedValue != .strictAllowlistOnly)
            }

            DSSectionCard(title: "Rules", subtitle: "Domain, extractor, and keyword controls") {
                commaSeparatedEditor(
                    title: "Allowed domains (strict mode)",
                    value: Binding(
                        get: { policy.wrappedValue.allowlistDomains.joined(separator: ", ") },
                        set: {
                            var next = policy.wrappedValue
                            next.allowlistDomains = SafetyRulesCSVParser.parse($0)
                            policy.wrappedValue = next
                        }
                    ),
                    accessibilityID: "safety-allowlist"
                )
                commaSeparatedEditor(
                    title: "Blocked domains",
                    value: Binding(
                        get: { policy.wrappedValue.denylistDomains.joined(separator: ", ") },
                        set: {
                            var next = policy.wrappedValue
                            next.denylistDomains = SafetyRulesCSVParser.parse($0)
                            policy.wrappedValue = next
                        }
                    ),
                    accessibilityID: "safety-denylist"
                )
                commaSeparatedEditor(
                    title: "Blocked extractor keys",
                    value: Binding(
                        get: { policy.wrappedValue.denyExtractorKeys.joined(separator: ", ") },
                        set: {
                            var next = policy.wrappedValue
                            next.denyExtractorKeys = SafetyRulesCSVParser.parse($0)
                            policy.wrappedValue = next
                        }
                    ),
                    accessibilityID: "safety-extractor-denylist"
                )
                commaSeparatedEditor(
                    title: "Keyword filters",
                    value: Binding(
                        get: { policy.wrappedValue.keywordFilters.joined(separator: ", ") },
                        set: {
                            var next = policy.wrappedValue
                            next.keywordFilters = SafetyRulesCSVParser.parse($0)
                            policy.wrappedValue = next
                        }
                    ),
                    accessibilityID: "safety-keyword-filters"
                )
            }

            DSSectionCard(title: "Strict PIN", subtitle: "Override protection and audit") {
                HStack {
                    SecureField("Set strict PIN", text: $strictPIN)
                        .accessibilityIdentifier("safety-set-pin-input")
                    Button("Set PIN") {
                        if viewModel.configureStrictPIN(strictPIN) {
                            strictPIN = ""
                        }
                    }
                    .accessibilityIdentifier("safety-set-pin")
                }

                HStack {
                    SecureField("Override PIN", text: $strictOverridePIN)
                        .accessibilityIdentifier("safety-override-pin-input")
                    Button("Override once") {
                        viewModel.requestStrictOverride(pin: strictOverridePIN)
                        strictOverridePIN = ""
                    }
                    .disabled(!viewModel.isStrictPINConfigured)
                    .accessibilityIdentifier("safety-override-once")
                    Spacer()
                }

                if let message = viewModel.strictOverrideStatusMessage {
                    DSHelperText(text: message)
                }
            }

            DSSectionCard(title: "Policy Bundle", subtitle: "Enterprise-style export/import of safety rules") {
                HStack(spacing: DS.Spacing.md) {
                    DSButton(title: "Export Policy…", icon: "square.and.arrow.up", style: .secondary) {
                        _ = viewModel.exportSafetyPolicyBundleViaPanel()
                    }
                    .accessibilityIdentifier("safety-export-policy-bundle")

                    DSButton(title: "Import Policy…", icon: "square.and.arrow.down", style: .secondary) {
                        _ = viewModel.importSafetyPolicyBundleViaPanel()
                    }
                    .accessibilityIdentifier("safety-import-policy-bundle")
                    Spacer()
                }
                if let status = viewModel.safetyPolicyBundleStatusMessage {
                    DSHelperText(text: status)
                } else {
                    DSHelperText(text: "Bundles include safety mode + policy lists and can be applied across environments.")
                }
            }

            DSSectionCard(title: "Safety Audit", subtitle: "Most recent policy decisions") {
                if viewModel.safetyAuditEvents.isEmpty {
                    DSHelperText(text: "No safety audit events yet.")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            ForEach(viewModel.safetyAuditEvents.prefix(100)) { event in
                                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                                    DSBadge(text: event.decision.rawValue.capitalized, color: color(for: event.decision))
                                    Text(event.reasonCode.rawValue)
                                        .font(DS.Typography.caption)
                                    if let domain = event.domain {
                                        Text(domain)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.secondaryText)
                                    }
                                    Spacer()
                                    Text(event.timestamp, style: .time)
                                        .font(DS.Typography.caption)
                                        .foregroundStyle(DS.Colors.secondaryText)
                                }
                            }
                        }
                    }
                    .frame(minHeight: 120, maxHeight: 260)
                    .accessibilityIdentifier("safety-audit-list")
                }
            }
        }
        .onAppear {
            viewModel.refreshSafetyAuditEvents(limit: 100)
        }
    }

    private func color(for decision: PolicyDecision) -> Color {
        switch decision {
        case .allow:
            return DS.Colors.success
        case .warn:
            return DS.Colors.warning
        case .block:
            return DS.Colors.danger
        }
    }

    @ViewBuilder
    private func commaSeparatedEditor(title: String, value: Binding<String>, accessibilityID: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(title)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
            TextField("comma,separated,values", text: value)
                .accessibilityIdentifier(accessibilityID)
        }
    }
}
