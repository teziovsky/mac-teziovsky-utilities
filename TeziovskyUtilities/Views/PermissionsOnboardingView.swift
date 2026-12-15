import SwiftUI

/// Shown on first launch (before Photos access is granted): explains why the app wants
/// Photos access and lets the user grant it or continue without it (the other workflows need none).
struct PermissionsOnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var isRequesting = false

    var body: some View {
        VStack(spacing: 20) {
            PageHeader(
                .photos, "Welcome to \(AppBranding.appName)",
                "Full access to your Photos library lets the app list albums, show thumbnails, "
                    + "export and move items between albums."
            )
            .frame(width: 400)
            RowGroup {
                GroupRow("Photos library", subtitle: "Needed only for Export iCloud Photos", minHeight: 56) {
                    RouteTile(route: .photos, size: 30)
                } trailing: {
                    StatusLabel(HomeStatus.photos(.notDetermined))
                }
                GroupRow("Folders and drives", subtitle: "You choose each one. No permission needed", minHeight: 56) {
                    RouteTile(route: .localPhotos, size: 30)
                } trailing: {
                    StatusLabel("Ready", glyph: .checkmark, color: Palette.green)
                }
            }
            HStack(spacing: 8) {
                Button("Continue Without Photos", action: appState.continueWithoutPhotosAccess)
                    .plainGlass()
                Button {
                    isRequesting = true
                    Task {
                        await appState.requestPhotosAccess()
                        isRequesting = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isRequesting {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text("Grant Photos Access")
                    }
                }
                .prominentGlass()
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.extraLarge)
            .font(.system(size: 13))
            .disabled(isRequesting)
        }
        .padding(.top, 8)
        .padding(.horizontal, 32)
        .padding(.bottom, 30)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}
