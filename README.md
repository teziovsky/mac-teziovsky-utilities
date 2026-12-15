# Teziovsky Utilities

Native macOS app for organizing media. Pick a workflow on the home screen or in the sidebar, which also lists the steps of the open workflow (or its albums). Home shows whether Photos access, the archive drive and HandBrakeCLI are ready.

- **Export iCloud Photos** — review iCloud Photos albums and export them to a folder.
- **Organize Local Media** — convert legacy media, repair dates, and organize files into year folders.
- **Move to External Drive** — check organized media, then move it to an archive drive with verified dates and metadata.
- **Organize Drone Footage** — finalize a graded project folder (fully native, no external tools).

> The Xcode target, scheme, and Swift module are all named `TeziovskyUtilities`; the user-facing app name is **Teziovsky Utilities** and the bundle ID is `com.teziovsky.utilities`.

## Features

### Export iCloud Photos

- Browse non-empty albums (hide albums ending with a configurable suffix, default `_zgrane`)
- Lazy thumbnail **views** for large albums (PhotoKit loads item metadata per album; grid rows render on demand)
- Choose an export folder and **Organize** to copy files with progress and cancel
- Files are written byte-for-byte as stored in Photos (no re-encoding, no metadata rewrite); only Finder Created/Modified are set, from the file's own EXIF capture time
- Edited photos export their edited render by default; turn this off in Settings → Photos to export unmodified originals
- Live Photo motion (`.MOV`) and RAW alternates are saved next to the photo with the same base name (Settings → Photos)
- Quick Look preview for the selected item (Space or ⌘Y toggles it, or double-click)
- Videos show their duration

### Organize Local Media

Choose a folder to scan supported media recursively. Hidden entries, packages, and symbolic links are skipped. Nothing changes during scanning. The workflow separately previews media conversion, date repairs, and file organization, and only applies a step after explicit confirmation.

HEIC/HEIF images can be converted to JPEG at maximum quality. Videos in old containers (M4V, 3GP, MTS, …) that already use modern streams are rewrapped into MP4/MOV without re-encoding; videos with legacy codecs are re-encoded as H.264 + AAC in MP4 by default for widest compatibility. Videos macOS cannot read (e.g. MKV, WMV, FLV, WebM) are listed as unsupported instead of failing mid-conversion, and a file that already has its converted twin next to it is not converted again. Android HEVC video tagged `hev1`, which macOS can't decode, is rewrapped losslessly as `hvc1` (no re-encoding). Settings → Local Media can disable either conversion, select H.264 or HEVC, select MP4 or QuickTime MOV, and choose whether originals are kept. Converted files inherit the original filesystem dates. When originals are not kept, each copy first gets the same full check as *Replace Originals* below (it decodes completely and the file is complete), and only then does the original go to the Trash; nothing is deleted permanently. Keeping originals is enabled by default.

**Replacing kept originals.** Once you have checked the converted copies (possibly in a later session), the Convert step lists every kept original whose converted copy is still next to it under *Copies ready to replace originals*. Pairs are found only through the marker the conversion leaves on the original, never by guessing from names. *Replace N Originals…* (confirmed first) checks each ticked copy again (images: it decodes completely at the original's pixel size; videos: it plays to the end and its duration matches), moves the original to the Trash, and renames the copy to the original's name with the copy's extension, e.g. `Mia_32-converted.mp4` → `Mia_32.mp4`. Nothing is deleted permanently and the rename never overwrites a file: if the name is taken, the copy keeps its name and the pair is reported. The run shows progress and can be cancelled; afterwards the folder is rescanned and a summary lists anything that was not replaced, with the reason.

For date repair, the app compares Finder Created, Finder Modified, and available EXIF, TIFF, or video-container dates. EXIF dates are read together with their `OffsetTime*` fields, so photos taken in another time zone are not shifted. Placeholder timestamps from zeroed fields or reset clocks (1904, 1970 and 1980 epochs, the GPS epoch of 6 January 1980, midnight on 1 January 2000/2001) are ignored. Files whose dates do not all match the oldest valid date are listed with the current date, proposed date, and source. Repair synchronizes those dates to the oldest valid date found. Image metadata is rewritten without re-encoding (pixels stay identical) and existing offsets are kept. The original file is backed up during each repair so a failed metadata rewrite can be rolled back.

For organization, a file outside any year folder uses that same oldest valid date; inside a year folder the year-folder rule below decides. Photos move to `CURRENT_PARENT/YYYY/`; videos move to `CURRENT_PARENT/YYYY/_Filmy/`. Only 4-digit names from 1900 to next year count as year folders. The motion part of a Live Photo (a `.MOV` with the same name as a HEIC/JPEG in the same folder) stays next to its still and keeps the still's final name. Files already in the computed destination are skipped. A file under an incorrect year moves to the correct sibling year; if that sibling lies outside the scanned folder, the file is reported instead. Existing destination names are preserved by numbering the incoming file, for example `photo (1).jpg`. Empty source folders are left in place. Scans also report backups and temporary files left by an interrupted repair. Supported extensions are editable in Settings → Local Media.

**Year folders are trusted.** Inside a year folder only an embedded EXIF capture date (Date Taken or Digitized) or a video-container date can move a file to another year. A TIFF Date/Time alone can't: editors rewrite it, so it counts like a Finder date there. If a file has no such date and only its Finder (or TIFF) dates disagree with the folder, it stays where it is and is listed in a collapsed row, *N files stay in their year folder*; nothing is changed for it. A New Year window, from 31 December 12:00 to 1 January 12:00 local time, accepts either adjacent year folder, so a New Year's Eve shoot is not moved. Otherwise a file dated 1 January between 00:00:01 and 05:59:59 local time goes to the previous year; exactly 00:00:00 is treated as a "year only" placeholder and stays in its own year. After a date repair the Organize preview is rebuilt from the repaired dates.

**Review lists are folder trees.** Files to convert, repair or organize are shown grouped by folder. Folders with a single child are merged into one row (`2023/Trips`), and each folder header can be collapsed. The folder checkbox has three states and selects or clears the files shown under the current filter. Long lists show the first 300 file rows until you choose *Show all*.

### Move to External Drive

Start it from the home screen (it never runs on its own). Choose the two folders in Settings → External Drive: the source folder to move from and the folder on the drive to move to. Both are remembered as sandbox bookmarks; ⌘O picks another source folder for the current session only. Files keep their relative path, so `2024/IMG_0001.jpg` goes to the same place on the drive.

**The check.** Opening the workflow checks the source folder with the Organize Local Media scanner and sorts every file into a bucket: *ready to move*, *need organizing*, *already on the drive*, *not media* (left in place) and *problems*. A file is ready only if it sits in the right `YYYY` (or `YYYY/_Filmy`) folder, its dates are consistent (a file kept in its year folder because only its file-system dates disagree counts as organized), no conversion is pending and a usable date was found. A file with no year folder above it (for example when the chosen source is a year folder itself) needs organizing: choose a folder above the year folders. Files that need work can be opened in Organize Local Media. A Live Photo's still and motion part move together as one unit.

**The move.** Each file is copied to a hidden `.partial` file next to its destination, renamed to its final name without overwriting anything, then its extended attributes, dates and flags are restored. Before the original goes to the Trash the app verifies size, dates, flags, every extended attribute and the SHA-256 of the content. A unit is all-or-nothing: if any file fails, nothing of it is kept on the drive and the original stays. An existing file on the drive is never overwritten.

**Date precision.** On exFAT drives Finder Created is stored to the whole second and Modified to 10 ms. That is a file-system limit and is the same as copying in Finder; the check compares dates at the drive's resolution.

**Originals already on the drive.** *Trash Originals…* is offered only for files whose copy on the drive is identical (same size, dates, flags, extended attributes and content); it asks first.

**While it runs.** Progress and an ETA are shown, Cancel stops right away; the file in flight is rolled back and files already moved stay moved, and the Mac is kept awake. If the drive is disconnected, or another drive is mounted in its place, the run stops. Eject the drive in Finder before unplugging it. At the end you get one notification and a summary; **Show Log** reveals the log of every file in Finder.

**After a crash or force quit.** A unit cut off mid-copy can leave a leftover on the drive while its original stays in the source folder: a hidden `.<name>.partial` file, a 0-byte file with the final name, or a copy that was never verified. A `.partial` is replaced by the next move of that file. A leftover under the final name shows as *Already on <drive>*, and *Trash Originals…* reports it as a different file instead of trashing the original. To clean up, delete the leftover on the drive (⇧⌘. shows hidden files in Finder), then press Check Again (⌘R).

### Organize Drone Footage

Point the app at a project folder that contains a `raw/` and an `export/` subfolder (names configurable in Settings → Drone). The finalize action runs fully natively:

1. For every compressed file in `export/` (name ending with the configurable suffix, default `_COMPRESSED`), match its source original, copy the source's creation/modification dates (and, for video, best-effort QuickTime creation date / location via AVFoundation passthrough) onto the compressed file, move the source to the Trash, and rename the compressed file to drop the suffix. A compressed video only replaces its original after it is verified to be playable and as long as the original.
2. Move the remaining images and videos from `export/` up into the project folder (keeping `vertical/` / `horizontal/` unless disabled in Settings).
3. Move `export/` to the Trash once it is empty, and `raw/` only if "Keep raw/ after finalize" is off (it is kept by default). Files that are not part of the delivery (e.g. `.drp`, `.srt`, naming conflicts) are listed in the preview and left in `export/`, which is then kept.

A preview lists every planned action before anything is changed, destructive steps ask for confirmation, and each step can be reverted with **Undo Last Step** (⌥⌘Z). Esc and Go Back (⌘[) only navigate; they never change files.

Compression runs HandBrakeCLI with per-file progress and ETA. Output is written to a hidden `.partial` file and only renamed after HandBrakeCLI succeeds, so a failed, cancelled or interrupted encode never looks like a finished compressed copy. Cancel stops the running encode, and the Mac is kept awake while compressing.

### Keyboard shortcuts

Every workflow uses the same shortcuts, all listed in the menu bar. When a shortcut can't run right now — work is in progress, a dialog is open, or it belongs to another workflow — a banner at the bottom of the window says why instead of the key doing nothing.

| Shortcut | Command | Export iCloud Photos | Organize Local Media | Move to External Drive | Organize Drone Footage |
|----------|---------|----------------------|-----------------------|------------------------|------------------------|
| ⇧⌘H | Go → Home | ✓ | ✓ (scan results are discarded) | ✓ | ✓ |
| ⌘[ / Esc | Go → Back one level (Esc in a text field first leaves the field) | photo → album → home; closes Quick Look | previous step; leaves from the first step only before a scan | summary → review → home; never changes files | previous step; never changes files |
| ⌘O | File → Open … Folder | — (folder is chosen when organizing) | choose & scan a media folder | File → Choose Source Folder for This Session…: another source for this session only (the review's Choose Source Folder… saves it in Settings) | choose a project folder |
| ⇧⌘R | File → Reveal in Finder | export folder | media folder | source folder | project folder |
| ⌘R | View → Refresh | reload albums | rescan the folder | Check Again | re-check the current step |
| ↩ | Primary action of the current step | — | continue / convert… / organize… (confirmed first) | Choose Source Folder… (or Choose Drive Folder…) until both are set; Move N Files… (confirmed first) when files are ready; otherwise Check Again; Done on the summary | continue / run step (destructive steps confirmed first) |
| ⌥⌘Z | Edit → Undo Last Finalize Step | — | — | — | ✓ |
| ⌘S | View → Toggle Sidebar | ✓ | ✓ | ✓ | ✓ |
| ⌘T | View → Toggle Thumbnail Display | ✓ | — | — | — |
| ⌘+ / ⌘= and ⌘− | View → Larger / Smaller Thumbnails | ✓ | — | — | — |
| Space / ⌘Y | View → Quick Look | ✓ | — | — | — |
| ⌘E | View → Organize Album… | ✓ | — | — | — |
| ⌘1…⌘9 | Albums → album 1–9 | ✓ | — | — | — |
| ⌘↓ / ⌘↑ | Albums → Next / Previous Album (bound in this window only, so text fields keep them) | ✓ | — | — | — |
| ←↑↓→ | Move the selection in the grid | ✓ | — | — | — |

Home and Back are blocked while work that must finish (or be cancelled with its Cancel button) is running: organizing an album, scanning/converting/repairing/organizing local media or replacing its originals, checking or moving files to the external drive, HandBrake compression, or a finalize step.

### First launch

On first launch (before Photos access is granted) the app shows a short explainer with a button to grant Photos access. Drone and local-media organizing need no Photos permission, so you can continue without granting it.

## Requirements

- macOS 26+
- Xcode 26+ (Swift 6 language mode)
- [pnpm](https://pnpm.io) 11 for the scripts in `package.json` (`pnpm run …` is rejected by its `devEngines` check)
- Photos library access (only for the Export iCloud Photos workflow)

## SwiftLint

Style and conventions are enforced with [SwiftLint](https://realm.github.io/SwiftLint/). Configuration lives in [`.swiftlint.yml`](.swiftlint.yml).

| Command | Description |
|---------|-------------|
| `pnpm run lint` | Lint `TeziovskyUtilities/` and `Tests/` |
| `pnpm run lint:fix` | Auto-fix correctable issues, then lint again |

SwiftLint also runs during **Xcode** builds (Run Script phase after compile) and **SPM** builds via the [SwiftLintPlugins](https://github.com/SimplyDanny/SwiftLintPlugins) build-tool plugin (version **0.63.3**). The Xcode script uses the package’s bundled `swiftlint` binary when available, otherwise Homebrew’s.

For CI / unattended `xcodebuild`, pass `-skipPackagePluginValidation` when using the SPM plugin.

## Build & run

### Xcode

```bash
pnpm run open
```

Select the **TeziovskyUtilities** scheme and press **Run** (⌘R).

### pnpm scripts (Xcode — full `.app` bundle)

| Script | Description |
|--------|-------------|
| `pnpm run clean` | Remove `build/`, `dist/`, and run `xcodebuild clean` |
| `pnpm run build` | Debug build → `build/DerivedData/Build/Products/Debug/TeziovskyUtilities.app` |
| `pnpm run clean:build` | Clean, then debug build |
| `pnpm run run` | Debug build and launch the app |
| `pnpm run build:production` | Release build (optimized) |
| `pnpm run release` | Release build, copy `.app` to `dist/`, create `dist/TeziovskyUtilities-macOS.zip` |
| `pnpm run install` | Release build and install to `/Applications/Teziovsky Utilities.app` |
| `pnpm run install:open` | Same as `install`, then launch the app |

```bash
pnpm run run
pnpm run install
```

### Swift Package Manager (compile only)

This repo includes a [`Package.swift`](Package.swift) so you can compile from the CLI:

```bash
swift build          # or: pnpm run swift:build
swift package clean  # or: pnpm run swift:clean
```

SPM builds a bare executable in `.build/debug/` — **not** a signed `.app` with icons and Photos entitlements. To run the real app, use **`pnpm run run`** or Xcode (⌘R).

Set your development team in Xcode for signed release builds outside this repo (scripts use `CODE_SIGNING_ALLOWED=NO` for local CLI builds).

## App identity

- **Bundle ID:** `com.teziovsky.utilities`
- **Icons:** `TeziovskyUtilities/Assets.xcassets/AppIcon.appiconset` (also copied under `TeziovskyUtilities/Resources/AppIcon/`)

## Settings

- **Excluded album suffix** — albums whose names end with this suffix are hidden (default: `_zgrane`); organized items move to `<album><suffix>`, so Organize is disabled while it is empty
- **Folder for done albums** — Photos folder new `<album><suffix>` albums are created in (default: `_zgrane`); the folder is created if missing, existing albums are not moved, blank keeps new albums at the top level
- **Albums shown in Export iCloud Photos** — switch an album off to hide it from the sidebar and disable Organize for it
- **Export edited versions when available** — export the edited render (default) or the unmodified original
- **Include Live Photo videos and RAW originals** — save companion files next to the exported photo (default on)
- **Drone → Compressed suffix** — suffix HandBrake adds to compressed files (default: `_COMPRESSED`)
- **Drone → Raw / Export folder names** — subfolder names used by the drone finalize step (defaults: `raw`, `export`)
- **External Drive → Source / Drive folder** — the folder to move from and the folder on the drive to move to (remembered as sandbox bookmarks)
- **Local Media → File extensions** — media extensions included by local conversion, date repair, and organization
- **Local Media → Media conversion** — enable each conversion, keep or replace originals, and choose codec/container

## Notes

The previous Raycast extension prototype was removed. This SwiftUI app uses PhotoKit directly for better performance on large holiday albums.
