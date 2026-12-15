import Foundation

/// The words the Organize Local Media screens show. Pure, so the copy is tested.
enum LocalMediaText {
    /// How many dates one run repairs; nil repairs every file in the list.
    static let chunkSizes: [Int?] = [nil, 25, 100, 250, 500]

    static func chunkTitle(_ size: Int?) -> String {
        size.map { "\($0) files" } ?? "All files"
    }

    static func convertSubtitle(count: Int, summary: LocalMediaConversionSummary?) -> String {
        guard count > 0 else {
            guard let summary else { return "No media needs conversion." }
            let text = "\(AppText.number(summary.converted)) converted, \(AppText.number(summary.failed)) failed."
            return summary.wasCancelled ? text + " The run was cancelled." : text
        }
        let what = count == 1
            ? "1 HEIC image or legacy video needs conversion."
            : "\(AppText.number(count)) HEIC images or legacy videos need conversion."
        return what + " Nothing is converted until you confirm."
    }

    static func conversionDetail(destination: String, keepsOriginal: Bool, renamed: Bool) -> String {
        let name = (destination as NSString).lastPathComponent
        let rename = renamed ? ", renamed because the name is taken" : ""
        let original = keepsOriginal ? "Original is kept" : "Original goes to the Trash after verification"
        return "Becomes \(name)\(rename). \(original)"
    }

    static func replacementDetail(_ pair: LocalMediaReplaceablePair) -> String {
        let copy = pair.copyURL.lastPathComponent
        return pair.finalName == copy
            ? "Copy \(copy) will take its place"
            : "Copy \(copy) will take its place as \(pair.finalName)"
    }

    static func replacementSummary(_ summary: LocalMediaReplacementSummary) -> String {
        var parts = ["\(AppText.number(summary.replaced)) replaced"]
        if summary.keptCopyName > 0 { parts.append("\(AppText.number(summary.keptCopyName)) kept the copy's name") }
        parts.append("\(AppText.number(summary.failed)) failed")
        if summary.cancelled > 0 { parts.append("\(AppText.number(summary.cancelled)) cancelled") }
        return parts.joined(separator: ", ")
    }

    static func repairSubtitle(scanned: Int, wrong: Int, repaired: Int, remaining: Int) -> String {
        let files = "\(AppText.count(scanned, "file")) scanned"
        guard wrong > 0 else { return "\(files). No incorrect dates found." }
        guard repaired > 0 else {
            let verb = wrong == 1 ? "1 has a wrong date" : "\(AppText.number(wrong)) have a wrong date"
            return "\(files), \(verb). Nothing changes until you confirm."
        }
        let done = "\(files), \(AppText.number(repaired)) of \(AppText.number(wrong)) dates repaired"
        return remaining > 0 ? "\(done), \(AppText.number(remaining)) remaining." : done + "."
    }

    static func source(_ source: FileDateSource) -> String {
        source == .containerCreation ? "video container" : source.label
    }

    static func organizeSubtitle(moves: Int, scanned: Int, alreadyOrganized: Int) -> String {
        guard moves > 0 else { return "All \(AppText.number(scanned)) scanned files are already organized." }
        return "\(AppText.count(moves, "move")) planned from \(AppText.count(scanned, "file")), "
            + "\(AppText.number(alreadyOrganized)) already organized. Videos go under YYYY/_Filmy."
    }

    static func organizationDetail(
        destination: String, date: Date, source: FileDateSource, renamed: Bool
    ) -> String {
        renamed
            ? "Moves to \(destination), renamed because the name is taken"
            : "Moves to \(destination), \(AppDateText.day(date)) from \(self.source(source))"
    }

    static func summaryHeader(_ summary: LocalMediaOrganizationSummary?) -> (title: String, subtitle: String) {
        guard let summary else {
            return ("Nothing to organize", "Every scanned file is already in its year folder.")
        }
        let title = "\(AppText.count(summary.moved, "file")) organized"
        if summary.wasCancelled {
            return (title, "Cancelled. Files already moved stay in their year folders.")
        }
        guard summary.failed > 0 else { return (title, "Every file is in its year folder.") }
        return (title, summary.failed == 1
            ? "1 file could not be moved. It stayed where it was."
            : "\(AppText.number(summary.failed)) files could not be moved. They stayed where they were.")
    }
}
