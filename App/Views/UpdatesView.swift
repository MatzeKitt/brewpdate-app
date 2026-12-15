import BrewpdateKit
import SwiftUI

/// The outdated packages, each with a checkbox, and the button that upgrades the checked ones.
struct UpdatesView: View {
    @Environment(AppModel.self) private var model
    @State private var showsLog = false

    private static let rowHeight: CGFloat = 38
    private static let maxListHeight: CGFloat = 320

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.outdated.isEmpty {
                emptyState
            } else {
                selectAll
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                Divider()
                list
                Divider()
                upgradeBar
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }

            if let problem = model.problem {
                ProblemView(message: problem)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }

            if !model.log.isEmpty {
                Divider()
                DisclosureGroup("Output", isExpanded: $showsLog) {
                    LogView(text: model.log)
                }
                .font(.callout)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
        .onChange(of: model.activity) { _, activity in
            if activity == .upgrading {
                showsLog = true
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        Group {
            if model.activity == .checking {
                ProgressView("Checking for updates…")
                    .controlSize(.small)
            } else if model.lastChecked == nil {
                ContentUnavailableView("Not checked yet", systemImage: "mug")
            } else {
                ContentUnavailableView(
                    "Everything is up to date",
                    systemImage: "checkmark.circle",
                    description: Text("All installed formulae and casks are at their newest version.")
                )
            }
        }
        .frame(maxWidth: .infinity, minHeight: 140)
    }

    /// Checked when all upgradable packages are, mixed when some are.
    @ViewBuilder
    private var selectAll: some View {
        let bindings = model.upgradable.map { package in
            Binding(
                get: { model.isSelected(package) },
                set: { model.setSelected(package, $0) }
            )
        }
        if bindings.isEmpty {
            // Only pinned formulae: a toggle with no sources would show as checked.
            Toggle("Select all", isOn: .constant(false))
                .toggleStyle(.checkbox)
                .disabled(true)
        } else {
            Toggle("Select all", sources: bindings, isOn: \.self)
                .toggleStyle(.checkbox)
                .disabled(model.activity == .upgrading)
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.outdated) { package in
                    PackageRow(package: package)
                        .frame(height: Self.rowHeight)
                        .padding(.horizontal, 14)
                }
            }
        }
        .frame(height: min(CGFloat(model.outdated.count) * Self.rowHeight, Self.maxListHeight))
        .scrollBounceBehavior(.basedOnSize)
        .disabled(model.activity == .upgrading)
    }

    private var upgradeBar: some View {
        HStack {
            if model.activity == .upgrading {
                ProgressView()
                    .controlSize(.small)
                Text("Updating \(model.selected.count) packages…")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                Spacer()
                Button {
                    Task { await model.upgradeSelected() }
                } label: {
                    Text("Update \(model.selected.count) packages")
                        .frame(minWidth: 140)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(model.selected.isEmpty || model.activity != .idle)
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(.callout)
    }
}

private struct PackageRow: View {
    let package: OutdatedPackage
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Toggle(isOn: Binding(
                get: { model.isSelected(package) },
                set: { model.setSelected(package, $0) }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: package.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(verbatim: "\(package.installedVersion) → \(package.currentVersion)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .toggleStyle(.checkbox)
            .disabled(package.isPinned)

            Spacer(minLength: 4)

            if package.isPinned {
                Image(systemName: "pin.fill")
                    .foregroundStyle(.secondary)
                    .help("Pinned. Unpin it with “brew unpin \(package.name)” to update it.")
            }
            if package.kind == .cask {
                Text("Cask")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
            }
        }
    }
}

/// The output of an upgrade, following its end while it runs.
private struct LogView: View {
    let text: String

    var body: some View {
        ScrollView {
            Text(verbatim: text)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .frame(height: 160)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 6))
        .padding(.top, 6)
    }
}
