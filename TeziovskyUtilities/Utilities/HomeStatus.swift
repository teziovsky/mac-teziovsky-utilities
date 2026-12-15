import Foundation

/// One line of the home screen's Status group.
struct HomeStatus: Equatable {
    enum Level: Equatable {
        case good
        case warning
        case neutral
    }

    let level: Level
    let text: String

    static func photos(_ state: PhotosAuthorizationState) -> HomeStatus {
        switch state {
        case .authorized: HomeStatus(level: .good, text: "Allowed")
        case .limited: HomeStatus(level: .warning, text: "Limited access")
        case .denied, .restricted: HomeStatus(level: .warning, text: "Not allowed")
        case .notDetermined: HomeStatus(level: .neutral, text: "Not asked yet")
        }
    }

    static func drive(name: String, preflight: ExternalDrivePreflight) -> HomeStatus {
        switch preflight {
        case .ready: HomeStatus(level: .good, text: "\(name) connected")
        case .notConnected: HomeStatus(level: .warning, text: "\(name) not connected")
        case .notChosen: HomeStatus(level: .neutral, text: "Not chosen")
        }
    }

    static func tool(_ status: DroneToolStatus) -> HomeStatus {
        status.url == nil ? HomeStatus(level: .warning, text: "Not found") : HomeStatus(level: .good, text: "Found")
    }
}

/// Everything the home screen's Status group shows.
struct HomeStatusReport: Equatable {
    var photos = HomeStatus.photos(.notDetermined)
    var drive = HomeStatus(level: .neutral, text: "Not chosen")
    var handBrake = HomeStatus(level: .warning, text: "Not found")

    /// Looks at the saved drive folder and the HandBrake tool as they are right now.
    static func current(photos: PhotosAuthorizationState) -> HomeStatusReport {
        let folder = AppSettings.resolveExternalDriveFolder(.destination)
        return HomeStatusReport(
            photos: .photos(photos),
            drive: .drive(name: folder.name, preflight: ExternalDriveLocations.preflight(destination: folder)),
            handBrake: .tool(DroneToolPaths.handBrakeStatus(configuredPath: AppSettings.droneHandBrakeCLIPath))
        )
    }
}
