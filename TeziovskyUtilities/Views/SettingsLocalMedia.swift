import SwiftUI

/// Settings → Local Media: what is scanned and how it is converted.
struct LocalMediaSettings: View {
    @State private var extensions = AppSettings.localMediaExtensions
    @State private var convertsHEIC = AppSettings.localConvertHEIC
    @State private var convertsVideos = AppSettings.localConvertLegacyVideos
    @State private var keepsOriginals = AppSettings.localKeepOriginalsAfterConversion
    @State private var container = AppSettings.localVideoOutputContainer
    @State private var codec = AppSettings.localVideoCodec

    var body: some View {
        PageHeader(.localPhotos, "Local Media", "What is scanned and how it is converted.")
        FileExtensionsGroup(extensions: $extensions.saving { AppSettings.localMediaExtensions = $0 })
        RowGroup("Conversion") {
            SettingsToggle(
                title: "Convert HEIC and HEIF images to JPEG",
                isOn: $convertsHEIC.saving { AppSettings.localConvertHEIC = $0 }
            )
            .help("Images are converted at maximum quality.")
            SettingsToggle(
                title: "Convert legacy or unsupported videos",
                isOn: $convertsVideos.saving { AppSettings.localConvertLegacyVideos = $0 }
            )
            .help("Videos are re-encoded at the highest available quality.")
            GroupRow("Video format") {
                ValueMenu(
                    label: "Video format", selection: $container.saving { AppSettings.localVideoOutputContainer = $0 },
                    options: LocalVideoOutputContainer.allCases, valueTitle: \.shortLabel, title: \.label
                )
                .disabled(!convertsVideos)
            }
            GroupRow("Video codec") {
                ValueMenu(
                    label: "Video codec", selection: $codec.saving { AppSettings.localVideoCodec = $0 },
                    options: LocalVideoCodec.allCases, valueTitle: \.shortLabel, title: \.label
                )
                .disabled(!convertsVideos)
            }
            SettingsToggle(
                title: "Keep original files", subtitle: "When off, originals go to the Trash after verification",
                minHeight: 49,
                isOn: $keepsOriginals.saving { AppSettings.localKeepOriginalsAfterConversion = $0 }
            )
        }
    }
}

/// The scanned file extensions as removable tags, with a field that adds more.
private struct FileExtensionsGroup: View {
    @Binding var extensions: String
    @State private var draft = ""
    @FocusState private var isDraftFocused: Bool

    private var tags: [String] {
        FileDateRepairExtensions.parse(extensions).sorted()
    }

    var body: some View {
        RowGroup(
            "Supported files",
            footer: "Only matching files are scanned. Dates are set to the oldest valid date found in each file."
        ) {
            SettingsFlowLayout(spacing: 6) {
                ForEach(tags, id: \.self, content: tag)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            GroupRow("Add extension") {
                TextField("Add extension", text: $draft, prompt: Text(""))
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .labelsHidden()
                    .focused($isDraftFocused)
                    .frame(width: 170, height: 26)
                    .onSubmit(commitDraft)
                    .onChange(of: draft) { _, value in
                        commitValuesBeforeLastDelimiter(in: value)
                    }
            }
            .onTapGesture { isDraftFocused = true }
            .help("Type an extension, then press Return or type a comma.")
        } accessory: {
            Button("Restore Defaults") {
                extensions = FileDateRepairExtensions.defaults.joined(separator: ", ")
            }
            .buttonStyle(.small)
        }
    }

    private func tag(_ fileExtension: String) -> some View {
        HStack(spacing: 6) {
            Text(fileExtension)
                .font(.system(size: 12))
            Button {
                remove(fileExtension)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 14, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(fileExtension)")
        }
        .padding(.leading, 9)
        .padding(.trailing, 6)
        .frame(height: 24)
        .background(Palette.control, in: Capsule())
    }

    private func commitValuesBeforeLastDelimiter(in value: String) {
        guard let delimiterIndex = value.lastIndex(where: { $0 == "," || $0 == ";" }) else {
            return
        }
        let committed = String(value[...delimiterIndex])
        let remainder = String(value[value.index(after: delimiterIndex)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        add(committed)
        draft = remainder
    }

    private func commitDraft() {
        add(draft)
        draft = ""
    }

    private func add(_ value: String) {
        let additions = FileDateRepairExtensions.parse(value)
        guard !additions.isEmpty else { return }
        extensions = Set(tags)
            .union(additions)
            .sorted()
            .joined(separator: ", ")
    }

    private func remove(_ fileExtension: String) {
        extensions = tags
            .filter { $0 != fileExtension }
            .joined(separator: ", ")
    }
}

private struct SettingsFlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let availableWidth = proposal.width ?? .greatestFiniteMagnitude
        var position = CGPoint.zero
        var rowHeight: CGFloat = 0
        var contentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if position.x > 0, position.x + spacing + size.width > availableWidth {
                position.x = 0
                position.y += rowHeight + spacing
                rowHeight = 0
            }
            if position.x > 0 {
                position.x += spacing
            }
            position.x += size.width
            rowHeight = max(rowHeight, size.height)
            contentWidth = max(contentWidth, position.x)
        }

        return CGSize(
            width: proposal.width ?? contentWidth,
            height: position.y + rowHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var position = CGPoint(x: bounds.minX, y: bounds.minY)
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if position.x > bounds.minX,
               position.x + spacing + size.width > bounds.maxX {
                position.x = bounds.minX
                position.y += rowHeight + spacing
                rowHeight = 0
            }
            if position.x > bounds.minX {
                position.x += spacing
            }
            subview.place(
                at: position,
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            position.x += size.width
            rowHeight = max(rowHeight, size.height)
        }
    }
}
