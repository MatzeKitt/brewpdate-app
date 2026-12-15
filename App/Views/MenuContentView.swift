import SwiftUI

/// The window that opens from the menu bar icon.
struct MenuContentView: View {
    enum Tab: String {
        case updates
        case services
    }

    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @AppStorage("selectedTab") private var tab = Tab.updates

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            Picker("View", selection: $tab) {
                Text(model.outdated.isEmpty ? "Updates" : "Updates (\(model.upgradable.count))")
                    .tag(Tab.updates)
                Text("Services").tag(Tab.services)
            }
            .tabsPickerStyle()
            .controlSize(.large)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            Divider()

            Group {
                if model.brew == nil {
                    HomebrewMissingView()
                } else {
                    switch tab {
                    case .updates: UpdatesView()
                    case .services: ServicesView()
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Divider()

            footer
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        .frame(width: 380)
        .task {
            await model.refreshServices()
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Brewpdate")
                    .font(.headline)
                status
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.activity == .checking {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button {
                    Task {
                        async let services: Void = model.refreshServices()
                        await model.checkForUpdates()
                        await services
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .disabled(model.activity != .idle || model.brew == nil)
                .help("Check for updates")
                .keyboardShortcut("r")
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch model.activity {
        case .checking:
            Text("Checking for updates…")
        case .upgrading:
            Text("Updating…")
        case .idle:
            if let lastChecked = model.lastChecked {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    // The named presentation says "now", which reads oddly after "Checked".
                    if context.date.timeIntervalSince(lastChecked) < 60 {
                        Text("Checked just now")
                    } else {
                        Text("Checked \(lastChecked.formatted(.relative(presentation: .named)))")
                    }
                }
            } else {
                Text("Not checked yet")
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("Settings…") {
                NSApp.activate()
                openSettings()
            }
            .keyboardShortcut(",")
            Spacer()
            Button("Quit Brewpdate") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .buttonStyle(.borderless)
        .font(.callout)
    }
}

private extension View {
    /// The tabs style, which VoiceOver announces as tabs, or a segmented control before macOS 27.
    @ViewBuilder
    func tabsPickerStyle() -> some View {
        if #available(macOS 27.0, *) {
            pickerStyle(.tabs)
        } else {
            pickerStyle(.segmented)
        }
    }
}

private struct HomebrewMissingView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Homebrew isn't installed", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Brewpdate looks for brew in /opt/homebrew and /usr/local.")
        } actions: {
            Link("Install Homebrew", destination: URL(string: "https://brew.sh")!)
        }
        .padding(.vertical, 20)
    }
}

/// An error message below a list, with its text selectable for a search or a bug report.
struct ProblemView: View {
    let message: String

    var body: some View {
        Label {
            Text(verbatim: message)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
