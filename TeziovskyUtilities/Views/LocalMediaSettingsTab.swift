import SwiftUI

struct LocalPhotosSettingsTab: View {
    @Binding var extensions: String
    @Binding var convertHEIC: Bool
    @Binding var convertLegacyVideos: Bool
    @Binding var keepOriginalsAfterConversion: Bool
    @Binding var videoOutputContainer: LocalVideoOutputContainer
    @Binding var videoCodec: LocalVideoCodec

    var body: some View {
        Form {
            Section {
                FileExtensionTagsInput(extensions: $extensions)
                Button("Restore Defaults") {
                    extensions = FileDateRepairExtensions.defaults.joined(separator: ", ")
                }
            } header: {
                Text("Supported files")
            } footer: {
                Text(
                    "Only matching files are scanned. Enter extensions without a leading dot; "
                        + "type a comma or semicolon to add each extension."
                )
            }

            Section("Date repair") {
                Text(
                    "Repair synchronizes Finder Created, Finder Modified, and every existing EXIF, TIFF, "
                        + "or video-container date to the oldest valid date found."
                )
                    .font(AlbumListRowStyle.detailFont)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Convert HEIC/HEIF images to JPEG", isOn: $convertHEIC)
                Toggle("Convert legacy or unsupported videos", isOn: $convertLegacyVideos)
                Toggle("Keep original files after conversion", isOn: $keepOriginalsAfterConversion)
                    .help("When off, an original moves to the Trash once its converted copy fully checks out.")
                Picker("Legacy video output", selection: $videoOutputContainer) {
                    ForEach(LocalVideoOutputContainer.allCases, id: \.self) { container in
                        Text(container.label).tag(container)
                    }
                }
                .disabled(!convertLegacyVideos)
                Picker("Legacy video codec", selection: $videoCodec) {
                    ForEach(LocalVideoCodec.allCases, id: \.self) { codec in
                        Text(codec.label).tag(codec)
                    }
                }
                .disabled(!convertLegacyVideos)
            } header: {
                Text("Media conversion")
            } footer: {
                Text(
                    "HEIC images are converted to JPEG at maximum quality. Legacy or unsupported "
                        + "videos are re-encoded at the highest available quality."
                )
            }

            Section("Organization") {
                Text(
                    "Photos move into a YYYY directory under their current parent. Videos move into "
                        + "YYYY/_Filmy. Existing destinations receive a collision-safe numbered filename."
                )
                    .font(AlbumListRowStyle.detailFont)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct FileExtensionTagsInput: View {
    @Binding var extensions: String
    @State private var draft = ""
    @FocusState private var isDraftFocused: Bool

    private var tags: [String] {
        FileDateRepairExtensions.parse(extensions).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsFlowLayout(spacing: 7) {
                ForEach(tags, id: \.self) { fileExtension in
                    extensionChip(fileExtension)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(0.04))
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isDraftFocused = true
            }

            TextField("Extension", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($isDraftFocused)
                .accessibilityLabel("Add file extension")
                .onSubmit(commitDraft)
                .onChange(of: draft) { _, value in
                    commitValuesBeforeLastDelimiter(in: value)
                }
        }
        .help("Type an extension, then comma, semicolon, or Return.")
    }

    private func extensionChip(_ fileExtension: String) -> some View {
        HStack(spacing: 4) {
            Text(".\(fileExtension)")
                .font(.callout.monospaced())
            Button {
                remove(fileExtension)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove .\(fileExtension)")
        }
        .padding(.leading, 9)
        .padding(.trailing, 7)
        .padding(.vertical, 5)
        .foregroundStyle(Color.accentColor)
        .background(Color.accentColor.opacity(0.12), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(Color.accentColor.opacity(0.25))
        }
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

struct SettingsFlowLayout: Layout {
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
