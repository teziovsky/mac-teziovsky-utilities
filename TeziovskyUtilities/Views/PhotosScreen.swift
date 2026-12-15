import AppKit
import SwiftUI

/// Export iCloud Photos: the open album's grid, or what to do when there is none to show.
struct PhotosScreen: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings

    private var photos: PhotosService { appState.photosService }

    var body: some View {
        @Bindable var appState = appState
        content
            .toolbar {
                BackToolbarItem(help: "Back (⌘[ or Esc)", action: appState.closeAlbumFromToolbar)
                if let album = appState.selectedAlbum {
                    albumTitle(album)
                }
                ToolbarSpacer(.flexible)
                if appState.selectedAlbum != nil {
                    thumbnailButtons
                }
                if photos.canAccessLibrary {
                    SecondaryToolbarItem(
                        "Refresh", symbol: "arrow.clockwise", help: "Reload albums from Photos (⌘R)",
                        isDisabled: photos.isLoadingAlbums
                    ) { appState.run(.refresh) }
                }
                if appState.selectedAlbum != nil {
                    PrimaryToolbarItem(
                        "Organize", help: "Export, move to the done album and remove from this one (⌘E)"
                    ) { appState.run(.organize) }
                }
            }
            .sheet(isPresented: $appState.showOrganizeSheet) {
                OrganizeSheet()
                    .environment(appState)
            }
            .alert("Quick Look Failed", isPresented: quickLookErrorBinding) {
                Button("OK", role: .cancel) { appState.quickLookError = nil }
            } message: {
                Text(appState.quickLookError ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if appState.selectedAlbum != nil {
            MediaGridView()
        } else {
            switch photos.authorizationState {
            case .notDetermined:
                PhotosLoadingView(message: "Connecting to Photos…")
            case .limited, .denied, .restricted:
                EmptyScreen(
                    .lock, color: Palette.orange, title: "Photos access required",
                    message: "Allow full access to your Photos library in System Settings. "
                        + "The other workflows work without it."
                ) {
                    Button("Open System Settings", action: PhotosPrivacySettings.open)
                        .prominentGlass()
                        .keyboardShortcut(.defaultAction)
                }
            case .authorized:
                albumPlaceholder
            }
        }
    }

    @ViewBuilder
    private var albumPlaceholder: some View {
        if !appState.selectableAlbums.isEmpty {
            EmptyScreen(
                .photo, title: "Select an album",
                message: "Choose an album from the sidebar to review its photos before organizing."
            )
        } else if photos.isLoadingAlbums {
            PhotosLoadingView(message: "Loading albums…")
        } else {
            let message = OrganizeCompleteMessaging.sidebar(
                allAlbums: photos.albums, selectableAlbums: appState.selectableAlbums
            )
            EmptyScreen(.checkmark, color: Palette.green, title: message.title, message: message.description) {
                Button("Album Settings…") { appState.showSettings(.photos) { openSettings() } }
                    .plainGlass()
            }
        }
    }

    private func albumTitle(_ album: PhotoAlbum) -> some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            VStack(alignment: .leading, spacing: 0) {
                Text(album.name)
                    .font(.system(size: 14, weight: .bold))
                    .frame(height: 16)
                Text(appState.selectedAlbumMediaSummary ?? album.mediaSummary)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.secondary)
                    .frame(height: 14)
            }
            .lineLimit(1)
            .padding(.leading, 6)
            .accessibilityElement(children: .combine)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    @ToolbarContentBuilder
    private var thumbnailButtons: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                appState.run(.smallerThumbnails)
            } label: {
                Label("Smaller Thumbnails", systemImage: "minus")
            }
            .help("More columns, smaller thumbnails (⌘−)")
            Button {
                appState.run(.largerThumbnails)
            } label: {
                Label("Larger Thumbnails", systemImage: "plus")
            }
            .help("Fewer columns, larger thumbnails (⌘+)")
        }
        SecondaryToolbarItem(
            appState.thumbnailDisplayMode.toolbarLabel, symbol: "arrow.down.left.and.arrow.up.right.square",
            help: "Toggle square cropped or full aspect ratio thumbnails (⌘T)"
        ) { appState.run(.toggleThumbnails) }
    }

    private var quickLookErrorBinding: Binding<Bool> {
        Binding(
            get: { appState.quickLookError != nil },
            set: { if !$0 { appState.quickLookError = nil } }
        )
    }
}

struct PhotosLoadingView: View {
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(message)
                .foregroundStyle(Palette.secondary)
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum PhotosPrivacySettings {
    static func open() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// What to say when no album is left to organize.
enum OrganizeCompleteMessaging {
    static func sidebar(
        allAlbums: [PhotoAlbum], selectableAlbums: [PhotoAlbum]
    ) -> (title: String, description: String) {
        if !allAlbums.isEmpty && selectableAlbums.isEmpty {
            return ("No albums shown", "Every album is switched off. Switch one on in Settings to organize it.")
        }
        let suffix = AppSettings.excludedAlbumSuffix.trimmingCharacters(in: .whitespacesAndNewlines)
        return ("All organized", suffix.isEmpty
            ? "Nothing left to organize. Your library is caught up."
            : "No albums left without the “\(suffix)” suffix. Your library is caught up.")
    }
}
