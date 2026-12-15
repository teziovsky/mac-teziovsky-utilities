import SwiftUI

/// The panes of the Settings window, in sidebar order.
enum SettingsPane: String, CaseIterable, Identifiable {
    case photos
    case localMedia
    case externalDrive
    case drone

    /// The `@AppStorage` key of the open pane, so other screens can open Settings at one.
    static let selectionKey = "settingsSelectedPane"

    var id: Self { self }

    var title: String {
        switch self {
        case .photos: "Photos"
        case .localMedia: "Local Media"
        case .externalDrive: "External Drive"
        case .drone: "Drone"
        }
    }

    /// The workflow the pane belongs to; it lends the pane its icon.
    var route: AppRoute {
        switch self {
        case .photos: .photos
        case .localMedia: .localPhotos
        case .externalDrive: .externalDrive
        case .drone: .drone
        }
    }
}

/// Laid out like System Settings: a sidebar of panes and the open pane as groups of rows.
/// Settings apply as soon as they change, so a scan or an export never runs with stale values.
struct SettingsView: View {
    @AppStorage(SettingsPane.selectionKey) private var selectedPane: SettingsPane = .photos

    var body: some View {
        NavigationSplitView {
            sidebar
                .sidebarPanel(width: 212)
        } detail: {
            ScreenColumn(step: selectedPane) {
                switch selectedPane {
                case .photos: PhotosSettings()
                case .localMedia: LocalMediaSettings()
                case .externalDrive: ExternalDriveSettings()
                case .drone: DroneSettings()
                }
            }
            .background(Palette.window, ignoresSafeAreaEdges: .all)
            .overlay(alignment: .top) { ToolbarScrim(height: 56) }
            .navigationTitle(selectedPane.title)
            .toolbar(removing: .title)
            .toolbar { TitleBarHeightItem() }
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 508, idealHeight: 688)
        .font(.system(size: 13))
        .tint(Palette.fill)
        .foregroundStyle(Palette.text)
        .containerBackground(Palette.window, for: .window)
        // The Settings scene ignores `windowToolbarStyle` and gives its window a taller title bar.
        .background(WindowAccessor { $0?.toolbarStyle = .unified })
        .windowMinimizeBehavior(.enabled)
        .windowResizeBehavior(.enabled)
    }

    private var sidebar: some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(SettingsPane.allCases) { pane in
                    SidebarRow(isSelected: pane == selectedPane) {
                        selectedPane = pane
                    } label: {
                        RouteTile(route: pane.route)
                        Text(pane.title)
                    }
                    .accessibilityAddTraits(pane == selectedPane ? .isSelected : [])
                }
            }
            .padding(.horizontal, 9)
            .padding(.bottom, 9)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

extension Binding where Value: Sendable {
    /// Also stores every new value, e.g. in `AppSettings`.
    @MainActor
    func saving(_ save: @escaping @MainActor (Value) -> Void) -> Binding<Value> {
        Binding(
            get: { wrappedValue },
            set: { newValue in
                wrappedValue = newValue
                save(newValue)
            }
        )
    }
}

/// A row with a switch at its right edge.
struct SettingsToggle: View {
    let title: String
    var subtitle: String?
    var minHeight: CGFloat = 44
    @Binding var isOn: Bool

    var body: some View {
        GroupRow(title, subtitle: subtitle, minHeight: minHeight) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}

/// An editable value at a row's right edge.
struct SettingsField: View {
    let label: String
    @Binding var text: String
    var width: CGFloat = 170

    var body: some View {
        TextField(label, text: $text, prompt: Text(""))
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .labelsHidden()
            .frame(width: width, height: 26)
            .accessibilityLabel(label)
    }
}
