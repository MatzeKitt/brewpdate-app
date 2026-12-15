import BrewpdateKit
import SwiftUI

/// The services of the installed formulae, with buttons to start, stop and restart them.
struct ServicesView: View {
    @Environment(AppModel.self) private var model

    private static let rowHeight: CGFloat = 38
    /// Higher than in `UpdatesView` by what that has around its list, so that the menu keeps its size
    /// when switching between two long lists.
    private static let maxListHeight: CGFloat = 403

    var body: some View {
        VStack(spacing: 0) {
            if model.services.isEmpty {
                Group {
                    if !model.hasLoadedServices {
                        ProgressView("Loading services…")
                            .controlSize(.small)
                    } else {
                        ContentUnavailableView(
                            "No services",
                            systemImage: "gearshape.2",
                            description: Text("Formulae that come with a service, like databases and web servers, show up here.")
                        )
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.services) { service in
                            ServiceRow(service: service)
                                .frame(height: Self.rowHeight)
                                .padding(.horizontal, 14)
                        }
                    }
                }
                .frame(height: min(CGFloat(model.services.count) * Self.rowHeight, Self.maxListHeight))
                .scrollBounceBehavior(.basedOnSize)
            }

            if let problem = model.servicesProblem {
                Divider()
                ProblemView(message: problem)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
        }
    }
}

private struct ServiceRow: View {
    let service: BrewService
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: service.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                statusText
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            if model.busyServices.contains(service.id) {
                ProgressView()
                    .controlSize(.small)
            } else if service.status.isActive {
                button(.restart, systemImage: "arrow.clockwise", help: "Restart")
                button(.stop, systemImage: "stop.fill", help: "Stop")
            } else {
                button(.start, systemImage: "play.fill", help: "Start")
            }
        }
    }

    private func button(_ action: BrewService.Action, systemImage: String, help: LocalizedStringKey) -> some View {
        Button {
            Task { await model.perform(action, on: service) }
        } label: {
            Image(systemName: systemImage)
                .frame(width: 18)
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(Text(help))
    }

    private var color: Color {
        switch service.status {
        case .started: .green
        case .scheduled: .blue
        case .error: .red
        case .stopped, .none, .other: .secondary.opacity(0.5)
        }
    }

    private var statusText: Text {
        let status: Text = switch service.status {
        case .started: Text("Running")
        case .stopped: Text("Stopped")
        case .none: Text("Not started")
        case .scheduled: Text("Scheduled")
        case .error:
            if let exitCode = service.exitCode {
                Text("Error, exit code \(exitCode)")
            } else {
                Text("Error")
            }
        case .other(let raw): Text(verbatim: raw.capitalized)
        }
        // A service started with `sudo` runs as root, and only `sudo brew services` controls it.
        if let user = service.user, user != NSUserName() {
            return Text("\(status) as \(user)")
        }
        return status
    }
}
