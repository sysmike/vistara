import SwiftUI

@main
struct VistaraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var coordinator = SessionCoordinator.shared
    @State private var library = LibraryModel.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        // The primary window, one per app. Window > Connections (Command-0)
        // brings it back; see LibraryCommands.
        Window("Connections", id: "connections") {
            ConnectionsView(
                model: library, alternatePlacement: coordinator.defaultPlacement.other
            ) { connection, placement in
                coordinator.open(SessionTarget(connection: connection), placement: placement)
                Task { await library.recordConnection(connection.id) }
            } saved: { connection in
                coordinator.connectionChanged(SessionTarget(connection: connection))
            }
            .task {
                await library.load()
                // Nothing from an earlier run can be undone any more.
                library.removeOrphanedCredentials(from: coordinator.credentialStore)
                coordinator.editConnection = { id in
                    openWindow(id: "connections")
                    library.editorRequest = .edit(id)
                }
                coordinator.showConnections = { openWindow(id: "connections") }
                coordinator.renewSharedFolders = { id, renewals in
                    Task { await library.renewSharedFolders(of: id, renewals) }
                }
                coordinator.programIconArrived = { id, png in
                    Task { await library.setProgramIcon(of: id, to: png) }
                }
            }
        }
        .defaultSize(width: 780, height: 480)
        .commands {
            AboutCommands()
            SidebarCommands()
            LibraryCommands()
            SessionCommands(coordinator: coordinator)
            HelpCommands()
        }

        Settings {
            SettingsView(trustStore: coordinator.trustStore, library: library)
        }
    }
}
