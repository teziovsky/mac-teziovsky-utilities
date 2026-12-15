import Foundation

/// Top-level destination shown in the main window's detail area once launch onboarding is done.
enum AppRoute: Sendable, Hashable {
    case home
    case photos
    case drone
    case localPhotos
    case externalDrive

    /// Every destination, in sidebar order.
    static let sidebar: [AppRoute] = [.home, .photos, .localPhotos, .externalDrive, .drone]
    /// The workflows listed on the home screen.
    static let workflows = Array(sidebar.dropFirst())

    var title: String {
        switch self {
        case .home: "Home"
        case .photos: AppBranding.photosModeTitle
        case .localPhotos: AppBranding.localPhotosModeTitle
        case .externalDrive: AppBranding.externalDriveModeTitle
        case .drone: AppBranding.droneModeTitle
        }
    }

    var subtitle: String {
        switch self {
        case .home: "Choose what you want to organize."
        case .photos: AppBranding.photosModeSubtitle
        case .localPhotos: AppBranding.localPhotosModeSubtitle
        case .externalDrive: AppBranding.externalDriveModeSubtitle
        case .drone: AppBranding.droneModeSubtitle
        }
    }
}
