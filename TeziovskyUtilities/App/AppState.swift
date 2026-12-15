import AppKit
import Foundation
import Photos
import SwiftUI

enum MediaGridMoveDirection: Sendable {
    case left, right, up, down
}

@MainActor
@Observable
final class AppState {
    let photosService = PhotosService()
    let organizeExporter = OrganizeExporter()
    let droneWorkflow = DroneWorkflowCoordinator()
    let localPhotosService = LocalPhotosService()
    let externalDriveService = ExternalDriveTransferService()

    @ObservationIgnored
    private var albumLoadGeneration = 0
    private var currentAlbumAssets: [String: PHAsset] = [:]
    @ObservationIgnored
    private var sidebarSelectionTask: Task<Void, Never>?

    var route: AppRoute = .home
    /// Banner explaining why a shortcut or button could not run right now.
    var notice: AppNotice?
    var playsAlertSound = true
    /// True while a sheet, dialog, panel or another window is in front of the main window.
    @ObservationIgnored
    var isPresentingModalUI: () -> Bool = { false }
    /// The app's main window, captured by `RootView`; used to tell it apart from sheets,
    /// panels and the Settings window.
    @ObservationIgnored
    weak var mainWindow: NSWindow?
    var hasDismissedPermissionsOnboarding = false
    var selectedAlbum: PhotoAlbum?
    var mediaItems: [MediaItem] = []
    var isLoadingMedia = false
    var selectedMediaID: String?
    var mediaError: String?
    var quickLookError: String?
    var showOrganizeSheet = false
    var thumbnailDisplayMode: ThumbnailDisplayMode = AppSettings.thumbnailDisplayMode
    var omittedFromOrganizeAlbumIDs: Set<String> = AppSettings.omittedFromOrganizeAlbumIDs
    var mediaGridColumnCount = AppSettings.mediaGridColumnCount
    var columnVisibility: NavigationSplitViewVisibility = .all
    private(set) var homeStatus = HomeStatusReport()

    var selectableAlbums: [PhotoAlbum] {
        photosService.albums.filter { !omittedFromOrganizeAlbumIDs.contains($0.id) }
    }

    init() {
        isPresentingModalUI = { [weak self] in self?.modalUIIsPresented() ?? false }
    }

    func bootstrap() async {
        await photosService.refreshAuthorizationStatus()
    }

    // MARK: - Launch onboarding

    /// True until the user grants/denies Photos access or chooses to continue without it.
    var showsPermissionsOnboarding: Bool {
        photosService.needsAuthorizationPrompt && !hasDismissedPermissionsOnboarding
    }

    /// Triggers the system Photos permission dialog, then proceeds to the home screen.
    func requestPhotosAccess() async {
        await photosService.requestAuthorization()
        hasDismissedPermissionsOnboarding = true
    }

    /// Proceeds without granting Photos access (drone and local-media modes do not need it).
    func continueWithoutPhotosAccess() {
        hasDismissedPermissionsOnboarding = true
    }

    /// Re-reads what the home screen's Status group shows.
    func refreshHomeStatus() {
        homeStatus = .current(photos: photosService.authorizationState)
    }

    // MARK: - Routing

    func goHome() {
        route = .home
        Task { await selectAlbum(nil) }
    }

    func enterPhotosMode() {
        route = .photos
        Task { await photosService.refreshAuthorizationStatus() }
    }

    /// Steps back one level in Photos mode: deselect photo → deselect album → home.
    func photosEscapeBack() {
        if selectedAlbum != nil, selectedMediaID != nil {
            selectedMediaID = nil
            return
        }
        if selectedAlbum != nil {
            Task { await selectAlbum(nil) }
            return
        }
        goHome()
    }

    func asset(for item: MediaItem) -> PHAsset? {
        currentAlbumAssets[item.id]
    }

    func selectAlbum(_ album: PhotoAlbum?) async {
        albumLoadGeneration += 1
        let generation = albumLoadGeneration

        selectedMediaID = nil
        mediaError = nil

        guard let album else {
            isLoadingMedia = false
            selectedAlbum = nil
            mediaItems = []
            currentAlbumAssets = [:]
            await ThumbnailLoader.shared.clearMemoryCache()
            return
        }

        isLoadingMedia = true
        selectedAlbum = album
        mediaItems = []
        currentAlbumAssets = [:]

        defer {
            if generation == albumLoadGeneration {
                isLoadingMedia = false
            }
        }

        await ThumbnailLoader.shared.clearMemoryCache(forAlbumID: album.id)

        do {
            let contents = try await photosService.albumContents(for: album)
            guard generation == albumLoadGeneration else { return }
            mediaItems = contents.items
            currentAlbumAssets = contents.assetsByID
            selectedMediaID = mediaItems.first?.id
        } catch {
            guard generation == albumLoadGeneration else { return }
            mediaError = error.localizedDescription
            mediaItems = []
            currentAlbumAssets = [:]
            selectedMediaID = nil
        }
    }

    /// ⌘1–⌘9: select album by index; does not deselect when already selected (use Escape).
    func selectAlbum(at index: Int) async {
        let albums = selectableAlbums
        guard albums.indices.contains(index) else { return }
        let album = albums[index]
        guard selectedAlbum?.id != album.id else { return }
        await selectAlbum(album)
    }

    var canSelectNextAlbum: Bool {
        let albums = selectableAlbums
        guard !albums.isEmpty else { return false }
        guard let selected = selectedAlbum,
              let index = albums.firstIndex(where: { $0.id == selected.id }) else { return true }
        return index < albums.count - 1
    }

    var canSelectPreviousAlbum: Bool {
        let albums = selectableAlbums
        guard !albums.isEmpty else { return false }
        guard let selected = selectedAlbum,
              let index = albums.firstIndex(where: { $0.id == selected.id }) else { return true }
        return index > 0
    }

    func selectNextAlbum() async {
        let albums = selectableAlbums
        guard !albums.isEmpty else { return }

        if let selected = selectedAlbum,
           let index = albums.firstIndex(where: { $0.id == selected.id }),
           index < albums.count - 1 {
            await selectAlbum(albums[index + 1])
        } else {
            await selectAlbum(albums[0])
        }
    }

    func selectPreviousAlbum() async {
        let albums = selectableAlbums
        guard !albums.isEmpty else { return }

        if let selected = selectedAlbum,
           let index = albums.firstIndex(where: { $0.id == selected.id }),
           index > 0 {
            await selectAlbum(albums[index - 1])
        } else {
            await selectAlbum(albums[albums.count - 1])
        }
    }

    func toggleSidebarVisibility() {
        withAnimation(.easeInOut(duration: 0.28)) {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        }
    }

    func toggleThumbnailDisplayMode() {
        withAnimation(.smooth(duration: 0.35)) {
            thumbnailDisplayMode.toggle()
            AppSettings.thumbnailDisplayMode = thumbnailDisplayMode
        }
    }

    func setExportDirectory(_ url: URL) {
        AppSettings.setExportDirectory(url)
    }

    func previewSelectedMedia() async {
        guard let id = selectedMediaID,
              let item = mediaItems.first(where: { $0.id == id }) else { return }
        quickLookError = nil
        do {
            try await QuickLookHelper.preview(item: item, asset: asset(for: item))
        } catch {
            quickLookError = error.localizedDescription
            NSSound.beep()
        }
    }

    var selectedAlbumMediaSummary: String? {
        guard selectedAlbum != nil, !mediaItems.isEmpty else { return nil }
        return MediaSummary.text(for: mediaItems)
    }

    var canDecreaseMediaGridColumnCount: Bool {
        mediaGridColumnCount > AppSettings.mediaGridColumnCountMin
    }

    var canIncreaseMediaGridColumnCount: Bool {
        mediaGridColumnCount < AppSettings.mediaGridColumnCountMax
    }

    func decreaseMediaGridColumnCount() {
        guard canDecreaseMediaGridColumnCount else { return }
        withAnimation(.smooth(duration: 0.4)) {
            mediaGridColumnCount -= 1
            AppSettings.mediaGridColumnCount = mediaGridColumnCount
        }
    }

    func increaseMediaGridColumnCount() {
        guard canIncreaseMediaGridColumnCount else { return }
        withAnimation(.smooth(duration: 0.4)) {
            mediaGridColumnCount += 1
            AppSettings.mediaGridColumnCount = mediaGridColumnCount
        }
    }

    func moveMediaSelection(_ direction: MediaGridMoveDirection) {
        let items = mediaItems
        guard !items.isEmpty else { return }

        let columns = min(
            max(mediaGridColumnCount, AppSettings.mediaGridColumnCountMin),
            AppSettings.mediaGridColumnCountMax
        )
        let currentIndex: Int
        if let selectedMediaID,
           let index = items.firstIndex(where: { $0.id == selectedMediaID }) {
            currentIndex = index
        } else {
            selectedMediaID = items[0].id
            return
        }

        let newIndex: Int
        switch direction {
        case .left:
            newIndex = max(currentIndex - 1, 0)
        case .right:
            newIndex = min(currentIndex + 1, items.count - 1)
        case .up:
            newIndex = max(currentIndex - columns, 0)
        case .down:
            newIndex = min(currentIndex + columns, items.count - 1)
        }

        guard newIndex != currentIndex else { return }
        selectedMediaID = items[newIndex].id
    }

    func isAlbumOmittedFromOrganize(_ album: PhotoAlbum) -> Bool {
        omittedFromOrganizeAlbumIDs.contains(album.id)
    }

    func syncOmittedFromOrganizeAlbums(_ ids: Set<String>) {
        omittedFromOrganizeAlbumIDs = ids
        AppSettings.omittedFromOrganizeAlbumIDs = ids

        guard let selected = selectedAlbum, ids.contains(selected.id) else { return }
        Task { await selectAlbum(nil) }
    }

    var canOrganizeSelectedAlbum: Bool {
        guard let album = selectedAlbum else { return false }
        return photosService.canAccessLibrary
            && !isAlbumOmittedFromOrganize(album)
            && PhotosService.destinationAlbumTitle(forSourceAlbumNamed: album.name) != nil
    }

    /// Shows the export folder picker, then exports and organizes into the chosen folder.
    func promptExportDirectoryAndOrganize() {
        guard prepareOrganize() else { return }
        guard promptExportDirectory() else { return }
        startOrganize()
    }

    func startOrganize() {
        guard prepareOrganize() else { return }
        guard AppSettings.resolveExportDirectory() != nil else { return }
        showOrganizeSheet = true
        guard let exportURL = AppSettings.resolveExportDirectory(),
              let album = selectedAlbum else { return }

        let sourceAlbumID = album.id
        let assets = currentAlbumAssets
        organizeExporter.organize(
            items: mediaItems,
            assetsByID: assets,
            sourceAlbum: album,
            to: exportURL,
            photosService: photosService
        ) { [weak self] in
            guard let self else { return }
            if selectableAlbums.contains(where: { $0.id == sourceAlbumID }) {
                if let refreshed = selectableAlbums.first(where: { $0.id == sourceAlbumID }) {
                    await selectAlbum(refreshed)
                }
            } else {
                await selectAlbum(nil)
            }
        }
    }

    @discardableResult
    private func prepareOrganize() -> Bool {
        guard canOrganizeSelectedAlbum, let album = selectedAlbum, !isAlbumOmittedFromOrganize(album) else {
            return false
        }
        guard photosService.canAccessLibrary else { return false }
        guard !mediaItems.isEmpty else { return false }
        guard !organizeExporter.isRunning else { return false }
        return true
    }

    @discardableResult
    private func promptExportDirectory() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Export Here"
        panel.message = "Choose the folder where photos and videos from this album will be exported."
        panel.directoryURL = AppSettings.resolveExportDirectory()
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        setExportDirectory(url)
        return true
    }
}

extension AppState {
    func enterDroneMode() {
        route = .drone
    }

    func enterLocalPhotosMode() {
        route = .localPhotos
    }

    func enterExternalDriveMode() {
        route = .externalDrive
        externalDriveService.check()
    }

    /// Opens the Move to External Drive source folder in Organize Local Media. No-op without a source.
    func openSourceInLocalMedia() {
        guard let source = externalDriveService.sourceURL else { return }
        if let busy = busyReason() { return showNotice(busy) }
        leaveCurrentMode()
        route = .localPhotos
        localPhotosService.scan(directory: source)
    }
}

extension AppState {
    /// The album toolbar's Back button: one click leaves the album, where Esc first clears
    /// the photo selection. It goes through the Back decision, so while work runs it shows the
    /// same banner as ⌘[ and Esc, and an open Quick Look panel closes first.
    func closeAlbumFromToolbar() {
        if decision(for: .back) == .perform, !QuickLookHelper.isPanelVisible {
            selectedMediaID = nil
        }
        run(.back)
    }

    /// Sidebar selection (click or arrow keys): the highlight moves at once, the album loads
    /// once the selection settles, so arrowing through large albums does not load each one.
    func selectAlbumFromSidebar(_ album: PhotoAlbum?) {
        sidebarSelectionTask?.cancel()
        guard let album else {
            sidebarSelectionTask = Task { await selectAlbum(nil) }
            return
        }
        albumLoadGeneration += 1
        let generation = albumLoadGeneration
        selectedAlbum = album
        selectedMediaID = nil
        mediaItems = []
        currentAlbumAssets = [:]
        mediaError = nil
        isLoadingMedia = true
        sidebarSelectionTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            // Any other selection (Esc, Back, ⌘1–9, ⌘↑/⌘↓, Home) goes through `selectAlbum`,
            // which bumps the generation: this one is stale then and must not win.
            guard !Task.isCancelled, generation == albumLoadGeneration else { return }
            await selectAlbum(album)
        }
    }
}
