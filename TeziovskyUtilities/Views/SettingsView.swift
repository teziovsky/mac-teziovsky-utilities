import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var excludedSuffix: String = AppSettings.excludedAlbumSuffix
    @State private var doneAlbumsFolderName: String = AppSettings.doneAlbumsFolderName
    @State private var omittedAlbumIDs: Set<String> = AppSettings.omittedFromOrganizeAlbumIDs
    @State private var organizeByYearEnabled: Bool = AppSettings.organizeByYearEnabled
    @State private var droneCompressedSuffix: String = AppSettings.droneCompressedSuffix
    @State private var droneRawDirectoryName: String = AppSettings.droneRawDirectoryName
    @State private var droneExportDirectoryName: String = AppSettings.droneExportDirectoryName
    @State private var droneVerticalDirectoryName: String = AppSettings.droneVerticalDirectoryName
    @State private var droneHorizontalDirectoryName: String = AppSettings.droneHorizontalDirectoryName
    @State private var droneHandBrakeCLIPath: String = AppSettings.droneHandBrakeCLIPath
    @State private var droneResolveAppPath: String = AppSettings.droneResolveAppPath
    @State private var droneHandBrakeOutputExtension: String = AppSettings.droneHandBrakeOutputExtension
    @State private var droneKeepRawAfterFinalize: Bool = AppSettings.droneKeepRawAfterFinalize
    @State private var dronePreserveOrientationOnFlatten: Bool = AppSettings.dronePreserveOrientationOnFlatten
    @State private var localMediaExtensions: String = AppSettings.localMediaExtensions
    @State private var convertHEIC = AppSettings.localConvertHEIC
    @State private var convertLegacyVideos = AppSettings.localConvertLegacyVideos
    @State private var keepOriginalsAfterConversion = AppSettings.localKeepOriginalsAfterConversion
    @State private var localVideoOutputContainer = AppSettings.localVideoOutputContainer
    @State private var localVideoCodec = AppSettings.localVideoCodec

    @AppStorage("settingsSelectedPane") private var selectedPane: SettingsPane = .photos

    var body: some View {
        // Laid out like System Settings: a sidebar of panes, each with its icon on a colored
        // tile, and the selected pane as a grouped form.
        NavigationSplitView {
            List(SettingsPane.allCases, selection: paneSelection) { pane in
                SettingsPaneLabel(pane: pane)
                    .tag(pane)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 215, max: 260)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            paneContent
                .navigationTitle(selectedPane.title)
        }
        .frame(minWidth: 715, idealWidth: 760, minHeight: 600, idealHeight: 680)
        .onAppear {
            excludedSuffix = AppSettings.excludedAlbumSuffix
            doneAlbumsFolderName = AppSettings.doneAlbumsFolderName
            omittedAlbumIDs = AppSettings.omittedFromOrganizeAlbumIDs
            organizeByYearEnabled = AppSettings.organizeByYearEnabled
            droneCompressedSuffix = AppSettings.droneCompressedSuffix
            droneRawDirectoryName = AppSettings.droneRawDirectoryName
            droneExportDirectoryName = AppSettings.droneExportDirectoryName
            droneVerticalDirectoryName = AppSettings.droneVerticalDirectoryName
            droneHorizontalDirectoryName = AppSettings.droneHorizontalDirectoryName
            droneHandBrakeCLIPath = AppSettings.droneHandBrakeCLIPath
            droneResolveAppPath = AppSettings.droneResolveAppPath
            droneHandBrakeOutputExtension = AppSettings.droneHandBrakeOutputExtension
            droneKeepRawAfterFinalize = AppSettings.droneKeepRawAfterFinalize
            dronePreserveOrientationOnFlatten = AppSettings.dronePreserveOrientationOnFlatten
            localMediaExtensions = AppSettings.localMediaExtensions
            convertHEIC = AppSettings.localConvertHEIC
            convertLegacyVideos = AppSettings.localConvertLegacyVideos
            keepOriginalsAfterConversion = AppSettings.localKeepOriginalsAfterConversion
            localVideoOutputContainer = AppSettings.localVideoOutputContainer
            localVideoCodec = AppSettings.localVideoCodec
            loadAlbumsIfNeeded()
        }
        .onChange(of: omittedAlbumIDs) { _, newValue in
            appState.syncOmittedFromOrganizeAlbums(newValue)
        }
        .task(id: excludedSuffix) {
            // The suffix filters the sidebar; reload once typing pauses, not per keystroke.
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            await appState.photosService.reloadAlbums()
        }
    }

    /// A sidebar selection is never cleared: clicking empty space keeps the current pane.
    private var paneSelection: Binding<SettingsPane?> {
        Binding(get: { selectedPane }, set: { if let pane = $0 { selectedPane = pane } })
    }

    @ViewBuilder
    private var paneContent: some View {
        switch selectedPane {
        case .photos:
            PhotosSettingsTab(
                excludedSuffix: persisted($excludedSuffix) { AppSettings.excludedAlbumSuffix = $0 },
                doneAlbumsFolderName: persisted($doneAlbumsFolderName) { AppSettings.doneAlbumsFolderName = $0 },
                omittedAlbumIDs: $omittedAlbumIDs,
                organizeByYearEnabled: persisted($organizeByYearEnabled) { AppSettings.organizeByYearEnabled = $0 }
            )
        case .localMedia:
            LocalPhotosSettingsTab(
                extensions: persisted($localMediaExtensions) { AppSettings.localMediaExtensions = $0 },
                convertHEIC: persisted($convertHEIC) { AppSettings.localConvertHEIC = $0 },
                convertLegacyVideos: persisted($convertLegacyVideos) { AppSettings.localConvertLegacyVideos = $0 },
                keepOriginalsAfterConversion: persisted($keepOriginalsAfterConversion) {
                    AppSettings.localKeepOriginalsAfterConversion = $0
                },
                videoOutputContainer: persisted($localVideoOutputContainer) {
                    AppSettings.localVideoOutputContainer = $0
                },
                videoCodec: persisted($localVideoCodec) { AppSettings.localVideoCodec = $0 }
            )
        case .externalDrive:
            ExternalDriveSettingsTab()
        case .drone:
            DroneSettingsTab(
                compressedSuffix: persisted($droneCompressedSuffix) { AppSettings.droneCompressedSuffix = $0 },
                rawDirectoryName: persisted($droneRawDirectoryName) { AppSettings.droneRawDirectoryName = $0 },
                exportDirectoryName: persisted($droneExportDirectoryName) { AppSettings.droneExportDirectoryName = $0 },
                verticalDirectoryName: persisted($droneVerticalDirectoryName) {
                    AppSettings.droneVerticalDirectoryName = $0
                },
                horizontalDirectoryName: persisted($droneHorizontalDirectoryName) {
                    AppSettings.droneHorizontalDirectoryName = $0
                },
                handBrakeCLIPath: persisted($droneHandBrakeCLIPath) { AppSettings.droneHandBrakeCLIPath = $0 },
                resolveAppPath: persisted($droneResolveAppPath) { AppSettings.droneResolveAppPath = $0 },
                handBrakeOutputExtension: persisted($droneHandBrakeOutputExtension) {
                    AppSettings.droneHandBrakeOutputExtension = $0
                },
                keepRawAfterFinalize: persisted($droneKeepRawAfterFinalize) {
                    AppSettings.droneKeepRawAfterFinalize = $0
                },
                preserveOrientationOnFlatten: persisted($dronePreserveOrientationOnFlatten) {
                    AppSettings.dronePreserveOrientationOnFlatten = $0
                }
            )
        }
    }

    /// Settings apply immediately (not when the window closes), so an open Settings window
    /// never leaves a scan or export running with stale values.
    private func persisted<Value>(_ state: Binding<Value>, save: @escaping (Value) -> Void) -> Binding<Value> {
        Binding(
            get: { state.wrappedValue },
            set: { newValue in
                state.wrappedValue = newValue
                save(newValue)
            }
        )
    }

    private func loadAlbumsIfNeeded() {
        guard appState.photosService.canAccessLibrary,
              appState.photosService.albums.isEmpty else { return }
        Task { await appState.photosService.reloadAlbums() }
    }
}

private struct PhotosSettingsTab: View {
    @Environment(AppState.self) private var appState
    @Binding var excludedSuffix: String
    @Binding var doneAlbumsFolderName: String
    @Binding var omittedAlbumIDs: Set<String>
    @Binding var organizeByYearEnabled: Bool
    @AppStorage(AppSettings.photosExportEditedVersionsKey) private var exportEditedVersions = true
    @AppStorage(AppSettings.photosExportCompanionFilesKey) private var exportCompanionFiles = true

    private var sortedAlbums: [PhotoAlbum] {
        appState.photosService.albums.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle("Organize into year folders", isOn: $organizeByYearEnabled)
                    .help(
                        "When enabled, exports into year subfolders "
                            + "unless the chosen folder name already contains a year."
                    )
            } header: {
                Text("Organize export")
            } footer: {
                Text(
                    "When on, photos are placed in a YEAR subfolder based on creation date. "
                        + "If the export folder name already contains a year (e.g. 2026 or 2026_10_test), "
                        + "all items go directly into that folder. "
                        + "When off, everything exports flat into the chosen folder."
                )
            }

            Section {
                Toggle("Export edited versions when available", isOn: $exportEditedVersions)
                    .help("When off, the unmodified original is exported even if the photo was edited.")
                Toggle("Include Live Photo videos and RAW originals", isOn: $exportCompanionFiles)
                    .help("Saved next to the photo with the same name, e.g. IMG_0001.HEIC + IMG_0001.MOV.")
            } header: {
                Text("Exported files")
            } footer: {
                Text(
                    "Files are written exactly as stored in Photos; only Finder Created and Modified "
                        + "dates are set."
                )
            }

            Section {
                TextField("Excluded album suffix", text: $excludedSuffix)
                    .help("Albums whose names end with this suffix are hidden from the list.")
                TextField("Folder for done albums", text: $doneAlbumsFolderName)
                    .help("New albums with the suffix are created inside this Photos folder.")
            } header: {
                Text("Album list")
            } footer: {
                Text(
                    "Albums ending with the suffix are hidden from the list. New done albums are created "
                        + "in the folder, which is created if missing; existing albums are not moved. Leave "
                        + "the folder blank to keep new albums at the top level. Default for both: _zgrane"
                )
            }

            Section("Omit from Organize") {
                Text("Omitted albums are hidden from the sidebar and cannot use Organize.")
                    .font(AlbumListRowStyle.detailFont)
                    .foregroundStyle(.secondary)

                organizeAlbumList
            }
        }
        .formStyle(.grouped)
        .onAppear { loadAlbumsIfNeeded() }
    }

    @ViewBuilder
    private var organizeAlbumList: some View {
        switch appState.photosService.authorizationState {
        case .notDetermined:
            ProgressView("Connecting to Photos…")
                .controlSize(.small)
        case .limited:
            PhotosLimitedAccessView()
                .frame(maxHeight: 200)
        case .denied, .restricted:
            PhotosAccessUnavailableView(
                title: "Photos Access Required",
                description: "Allow access in System Settings to manage omitted albums."
            )
            .frame(maxHeight: 200)
        case .authorized:
            if appState.photosService.isLoadingAlbums && sortedAlbums.isEmpty {
                AlbumsLoadingView()
                    .frame(maxHeight: 200)
            } else if sortedAlbums.isEmpty {
                let message = OrganizeCompleteMessaging.settingsAlbumList
                OrganizeCompleteEmptyView(title: message.title, description: message.description)
                    .frame(maxHeight: 200)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(sortedAlbums) { album in
                            OmitAlbumSettingsRow(
                                album: album,
                                omittedAlbumIDs: $omittedAlbumIDs
                            )
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .frame(maxHeight: 320)
            }
        }
    }

    private func loadAlbumsIfNeeded() {
        guard appState.photosService.canAccessLibrary,
              appState.photosService.albums.isEmpty else { return }
        Task { await appState.photosService.reloadAlbums() }
    }
}

private struct OmitAlbumSettingsRow: View {
    let album: PhotoAlbum
    @Binding var omittedAlbumIDs: Set<String>
    @State private var isHovered = false

    private var isOmitted: Bool {
        omittedAlbumIDs.contains(album.id)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            AlbumListRowLabels(album: album)

            Toggle("Omit", isOn: omitBinding)
                .toggleStyle(.checkbox)
                .font(AlbumListRowStyle.detailFont)
        }
        .albumListRowChrome(backgroundFill: isHovered ? AlbumListRowStyle.hoverFill : .clear)
        .onHover { isHovered = $0 }
        .accessibilityLabel(album.name)
        .accessibilityValue(isOmitted ? "Omitted from Organize" : "Included in Organize")
    }

    private var omitBinding: Binding<Bool> {
        Binding(
            get: { isOmitted },
            set: { omit in
                if omit {
                    omittedAlbumIDs.insert(album.id)
                } else {
                    omittedAlbumIDs.remove(album.id)
                }
            }
        )
    }
}
