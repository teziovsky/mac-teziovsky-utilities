import AppKit
import SwiftUI

/// The main window: the launch permissions explainer first (while Photos access is undetermined),
/// then a sidebar of workflows beside the open one.
struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if appState.showsPermissionsOnboarding {
                PermissionsOnboardingView()
                    .toolbar(removing: .title)
            } else {
                MainWindowView()
            }
        }
        .tint(Palette.fill)
        .foregroundStyle(Palette.text)
        .containerBackground(Palette.window, for: .window)
        .background {
            WindowAccessor { appState.mainWindow = $0 }
            if !appState.showsPermissionsOnboarding {
                MainWindowKeyboardShortcuts()
            }
        }
        .animation(.smooth(duration: 0.25), value: appState.showsPermissionsOnboarding)
    }
}

private struct MainWindowView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        NavigationSplitView(columnVisibility: $appState.columnVisibility) {
            SidebarView()
                .sidebarPanel(width: 232)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.window, ignoresSafeAreaEdges: .all)
                // The screens name themselves; the window keeps the title for the Window menu
                // and Mission Control.
                .navigationTitle(appState.route == .home ? AppBranding.appName : appState.route.title)
                .toolbar(removing: .title)
                .overlay(alignment: .top) { ToolbarScrim(height: appState.route == .home ? 56 : 68) }
                .overlay(alignment: .bottom) { notice }
        }
        // 588 plus the 52-point toolbar: the window goes down to 900 × 640.
        .frame(minWidth: 900, maxWidth: .infinity, minHeight: 588, maxHeight: .infinity)
        .animation(.smooth(duration: 0.2), value: appState.notice)
    }

    @ViewBuilder
    private var detail: some View {
        switch appState.route {
        case .home: HomeView()
        case .photos: PhotosScreen()
        case .localPhotos: LocalMediaScreen(service: appState.localPhotosService)
        case .externalDrive: ExternalDriveScreen(service: appState.externalDriveService)
        case .drone: DroneScreen(workflow: appState.droneWorkflow)
        }
    }

    @ViewBuilder
    private var notice: some View {
        if let notice = appState.notice {
            NoticeBanner(message: notice.message) {
                appState.notice = nil
            }
            .id(notice.id)
            .padding(.bottom, 20)
            .padding(.horizontal, 24)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Explains why a shortcut or button could not run right now. Click to dismiss; it also
/// fades out on its own.
private struct NoticeBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        Button(action: dismiss) {
            HStack(spacing: 10) {
                RowIcon(.warning, color: Palette.orange)
                Text(message)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 13))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
        .frame(maxWidth: 460)
        .help("Dismiss")
        .accessibilityLabel(message)
        .accessibilityHint("Dismisses the message")
    }
}

/// Reports the `NSWindow` hosting the SwiftUI hierarchy: commands tell the main window apart
/// from sheets, panels and Settings, and Settings picks its toolbar style.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> WindowReportingView {
        let view = WindowReportingView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: WindowReportingView, context: Context) {
        nsView.onWindow = onWindow
    }

    final class WindowReportingView: NSView {
        var onWindow: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }
}
