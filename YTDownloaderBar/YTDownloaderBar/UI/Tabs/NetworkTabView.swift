import SwiftUI
import UniformTypeIdentifiers

struct NetworkTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var showingCookiesFileImporter = false

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "Authentication", subtitle: "Cookies and browser sessions") {
            Picker("Auth Mode", selection: settings.authMode) {
                Text("None").tag(AuthMode.none)
                Text("Cookies from Browser").tag(AuthMode.cookiesFromBrowser)
                Text("Cookies File").tag(AuthMode.cookiesFile)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("network-auth-mode-picker")
            DSHelperText(text: "Default is on-demand browser cookies. Optional imported cookies can be provided when needed.")

            if settings.authMode.wrappedValue == .cookiesFromBrowser {
                TextField("Browser (chrome, firefox, safari)", text: Binding(
                    get: { settings.browserName.wrappedValue ?? "chrome" },
                    set: { settings.browserName.wrappedValue = $0 }
                ))
                .accessibilityIdentifier("network-browser-name-field")
            }
            if settings.authMode.wrappedValue == .cookiesFile {
                HStack {
                    TextField("Cookies file path", text: Binding(
                        get: { settings.cookiesFilePath.wrappedValue ?? "" },
                        set: { settings.cookiesFilePath.wrappedValue = $0.isEmpty ? nil : $0 }
                    ))
                    .accessibilityIdentifier("network-cookies-file-field")
                    DSButton(title: "Choose…", icon: "doc.fill", style: .secondary) {
                        showingCookiesFileImporter = true
                    }
                    .accessibilityIdentifier("network-cookies-file-choose")
                }
            }
        }

        DSSectionCard(title: "Proxy / Socks", subtitle: "Advanced network routing") {
            Picker("Proxy Type", selection: settings.proxyType) {
                Text("No Proxy").tag(ProxyType.none)
                Text("HTTP Proxy").tag(ProxyType.http)
                Text("Socks5").tag(ProxyType.socks5)
                Text("Socks4").tag(ProxyType.socks4)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("network-proxy-type-picker")

            HStack {
                TextField("Address", text: settings.proxyAddress)
                    .accessibilityIdentifier("network-proxy-address-field")
                TextField("Port", value: settings.proxyPort, formatter: NumberFormatter())
                    .frame(width: 100)
                    .accessibilityIdentifier("network-proxy-port-field")
            }
            HStack {
                TextField("User", text: settings.proxyUser)
                    .accessibilityIdentifier("network-proxy-user-field")
                SecureField("Password", text: settings.proxyPassword)
                    .accessibilityIdentifier("network-proxy-password-field")
            }
            DSHelperText(text: "Proxy host, port, and user are stored locally. Proxy password is kept in-memory for the current run and is not persisted.")
        }

        DSSectionCard(title: "Request Headers Policy", subtitle: "Custom headers with safety guardrails") {
            Picker("Header policy", selection: settings.networkHeaderPolicy) {
                Text("Safe default").tag(NetworkHeaderPolicy.safeDefault)
                Text("Allow Authorization").tag(NetworkHeaderPolicy.allowAuthorization)
                Text("Unrestricted").tag(NetworkHeaderPolicy.unrestricted)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("network-header-policy-picker")

            TextEditor(text: Binding(
                get: { settings.customHTTPHeaders.wrappedValue ?? "" },
                set: { settings.customHTTPHeaders.wrappedValue = $0.isEmpty ? nil : $0 }
            ))
            .font(DS.Typography.mono)
            .frame(minHeight: 92, maxHeight: 132)
            .padding(DS.Spacing.xs)
            .background(DS.Colors.secondaryBackground)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
            .accessibilityIdentifier("network-custom-headers-editor")

            DSHelperText(text: "One header per line as `Name: Value`. Safe mode blocks `Cookie`, `Authorization`, and `X-Forwarded-For` by policy.")
        }

        DSSectionCard(title: "Clipboard Domain Filters", subtitle: "Allow/deny monitoring scope") {
            TextField(
                "Allowlist domains (comma-separated)",
                text: Binding(
                    get: { settings.clipboardMonitor.wrappedValue.allowlist.joined(separator: ",") },
                    set: {
                        var next = settings.clipboardMonitor.wrappedValue
                        next.allowlist = SafetyRulesCSVParser.parse($0)
                        settings.clipboardMonitor.wrappedValue = next
                    }
                )
            )
            .accessibilityIdentifier("network-allowlist-domains")
            TextField(
                "Denylist domains (comma-separated)",
                text: Binding(
                    get: { settings.clipboardMonitor.wrappedValue.denylist.joined(separator: ",") },
                    set: {
                        var next = settings.clipboardMonitor.wrappedValue
                        next.denylist = SafetyRulesCSVParser.parse($0)
                        settings.clipboardMonitor.wrappedValue = next
                    }
                )
            )
            .accessibilityIdentifier("network-denylist-domains")
            DSHelperText(text: "When allowlist is not empty, only listed domains are auto-queued. Denylist is always blocked.")
        }
        .fileImporter(
            isPresented: $showingCookiesFileImporter,
            allowedContentTypes: [.plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            viewModel.settingsStore.model.cookiesFilePath = url.path
        }
    }
}
