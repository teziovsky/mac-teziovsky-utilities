import AppKit
import Combine
import SwiftUI

/// The landing screen: the workflows, and whether what they need is ready.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ScreenColumn {
            PageHeader(.home, AppBranding.appName, AppRoute.home.subtitle)
            RowGroup {
                ForEach(AppRoute.workflows, id: \.self, content: workflowRow)
            }
            RowGroup("Status") {
                photosRow
                driveRow
                handBrakeRow
            }
        }
        .toolbar { TitleBarHeightItem() }
        .onAppear(perform: appState.refreshHomeStatus)
        .onChange(of: appState.photosService.authorizationState) { appState.refreshHomeStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appState.refreshHomeStatus()
        }
        .onReceive(volumeChanges) { _ in appState.refreshHomeStatus() }
    }

    private var volumeChanges: some Publisher<Notification, Never> {
        let center = NSWorkspace.shared.notificationCenter
        return center.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: center.publisher(for: NSWorkspace.didUnmountNotification))
            .receive(on: DispatchQueue.main)
    }

    private func workflowRow(_ route: AppRoute) -> some View {
        Button {
            appState.run(.openWorkflow(route))
        } label: {
            GroupRow(route.title, subtitle: route.subtitle, minHeight: 56) {
                RouteTile(route: route, size: 30)
            } trailing: {
                RowChevron()
            }
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityLabel(route.title)
        .accessibilityHint(route.subtitle)
    }

    private var photosRow: some View {
        let status = appState.homeStatus.photos
        return GroupRow("Photos access") {
            StatusLabel(status)
            switch appState.photosService.authorizationState {
            case .limited, .denied, .restricted:
                if status.level == .warning {
                    Button("Open System Settings…", action: PhotosPrivacySettings.open)
                        .buttonStyle(.small)
                }
            case .notDetermined:
                if status.level == .neutral {
                    Button("Grant Access…") { Task { await appState.requestPhotosAccess() } }
                        .buttonStyle(.small)
                }
            case .authorized:
                EmptyView()
            }
        }
    }

    private var driveRow: some View {
        let status = appState.homeStatus.drive
        return GroupRow("Archive drive") {
            StatusLabel(status)
            if status.level == .neutral {
                Button("Choose…") { appState.showSettings(.externalDrive) { openSettings() } }
                    .buttonStyle(.small)
            }
        }
    }

    private var handBrakeRow: some View {
        let status = appState.homeStatus.handBrake
        return GroupRow("HandBrakeCLI") {
            StatusLabel(status)
            if status.level != .good {
                Button("Locate…") { appState.showSettings(.drone) { openSettings() } }
                    .buttonStyle(.small)
                    .help("Open Settings to choose the HandBrake command-line tool")
            }
        }
    }
}
