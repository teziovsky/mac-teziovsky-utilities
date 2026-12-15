import AppKit
import Foundation

/// Sidebar navigation: opening a workflow and moving between its steps. Like Back, it only navigates;
/// while work runs it shows the same "busy" banner.
extension AppState {
    /// The open workflow's steps; nil where there are none (home, photos).
    var workflowSteps: WorkflowSteps? {
        switch route {
        case .home, .photos:
            nil
        case .localPhotos:
            .localMedia(
                step: localPhotosService.workflowStep,
                isReviewing: localPhotosService.directory != nil && localPhotosService.lastScanCompleted
            )
        case .externalDrive:
            .externalDrive(externalDriveService.step)
        case .drone:
            .drone(
                hasProject: droneWorkflow.hasProject,
                phase: droneWorkflow.phase,
                finalizeStep: droneWorkflow.finalizer.step
            )
        }
    }

    func openWorkflowDecision(_ target: AppRoute) -> CommandDecision {
        target == route && target != .photos ? .perform : busyReason().map(CommandDecision.notice) ?? .perform
    }

    func openWorkflow(_ target: AppRoute) {
        guard target != route else {
            if target == .photos { Task { await selectAlbum(nil) } }
            return
        }
        leaveCurrentMode()
        switch target {
        case .home: break
        case .photos: enterPhotosMode()
        case .localPhotos: enterLocalPhotosMode()
        case .externalDrive: enterExternalDriveMode()
        case .drone: enterDroneMode()
        }
    }

    func openStepDecision(_ index: Int) -> CommandDecision {
        guard let steps = workflowSteps, steps.titles.indices.contains(index) else {
            return .notice("There are no steps here.")
        }
        if let busy = busyReason() { return index == steps.current ? .perform : .notice(busy) }
        switch route {
        case .localPhotos: return localStepDecision(index, current: steps.current)
        case .drone: return droneStepDecision(index, current: steps.current)
        case .externalDrive:
            if index <= steps.current { return .perform }
            return .notice("Finish this step first. Move starts with the button at the top of the review.")
        case .home, .photos: return .perform
        }
    }

    /// Every preview is ready after one scan, so the steps open in any order; the summary needs a run.
    private func localStepDecision(_ index: Int, current: Int) -> CommandDecision {
        if localPhotosService.directory == nil { return .notice("Choose a media folder first (⌘O).") }
        if current < 0 { return .notice("Scan the folder first (⌘R).") }
        let isSummary = index == LocalPhotosWorkflowStep.complete.rawValue
        if isSummary, localPhotosService.organizationSummary == nil, !localPhotosService.organizationItems.isEmpty {
            return .notice("The summary appears after the files are organized.")
        }
        return .perform
    }

    private func droneStepDecision(_ index: Int, current: Int) -> CommandDecision {
        guard droneWorkflow.hasProject else { return .notice("Choose a project folder first (⌘O).") }
        if index == current { return .perform }
        if index > current { return .notice("Finish this step first. Later steps open one by one.") }
        if droneWorkflow.finalizer.canUndo || droneWorkflow.phase == .done {
            return .notice(
                "Files were already changed. Use Undo Last Step (⌥⌘Z) to revert a step, or ⇧⌘H to go home."
            )
        }
        return .perform
    }

    func openStep(_ index: Int) {
        guard let steps = workflowSteps, index != steps.current else { return }
        switch route {
        case .localPhotos:
            if let step = LocalPhotosWorkflowStep(rawValue: index) { localPhotosService.workflowStep = step }
        case .externalDrive:
            _ = externalDriveService.goBack()
        case .drone:
            droneWorkflow.goBack(toPhase: index)
        case .home, .photos:
            break
        }
    }

    /// Local Media's summary → Move to External Drive, with the folder just organized as this session's source.
    func moveOrganizedFolderToDrive() {
        guard let folder = localPhotosService.directory else { return }
        if case let .notice(message) = decision(for: .openWorkflow(.externalDrive)) {
            return showNotice(message)
        }
        leaveCurrentMode()
        route = .externalDrive
        externalDriveService.useSource(folder)
    }

    /// Opens Settings at a pane. `open` is SwiftUI's `openSettings` action.
    func showSettings(_ pane: SettingsPane, open: () -> Void) {
        UserDefaults.standard.set(pane.rawValue, forKey: SettingsPane.selectionKey)
        open()
    }
}

extension AppState {
    func isAlbumShown(_ album: PhotoAlbum) -> Bool {
        !omittedFromOrganizeAlbumIDs.contains(album.id)
    }

    func setAlbum(_ album: PhotoAlbum, shown: Bool) {
        var hidden = omittedFromOrganizeAlbumIDs
        if shown {
            hidden.remove(album.id)
        } else {
            hidden.insert(album.id)
        }
        syncOmittedFromOrganizeAlbums(hidden)
    }
}

extension AppState {
    var refreshTitle: String {
        switch route {
        case .localPhotos: return "Rescan Folder"
        case .externalDrive: return "Check Again"
        case .drone: return "Refresh Step"
        default: return "Refresh Albums"
        }
    }

    var openFolderTitle: String {
        switch route {
        case .drone: return "Open Project Folder…"
        case .externalDrive: return "Choose Source Folder for This Session…"
        default: return "Open Media Folder…"
        }
    }
}
