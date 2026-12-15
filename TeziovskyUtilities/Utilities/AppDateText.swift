import Foundation

/// Dates as the screens show them: one English format ("14 Jul 2019, 18:05"), whatever the Mac's region.
enum AppDateText {
    static func dateTime(_ date: Date) -> String { string(date, "d MMM yyyy, HH:mm") }

    static func day(_ date: Date) -> String { string(date, "d MMM yyyy") }

    /// Both ends of a date change; with seconds when the minutes alone would look identical.
    static func change(from old: Date, to new: Date) -> (old: String, new: String) {
        let short = (old: dateTime(old), new: dateTime(new))
        guard short.old == short.new else { return short }
        let format = "d MMM yyyy, HH:mm:ss"
        return (string(old, format), string(new, format))
    }

    private static func string(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

/// Counts and paths as the screens show them.
enum AppText {
    /// "1,284": grouped the English way, like the rest of the interface.
    static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_US")))
    }

    /// "1 file", "2 files".
    static func count(_ value: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(number(value)) \(value == 1 ? singular : plural ?? singular + "s")"
    }

    static func size(_ bytes: Int64?) -> String {
        guard let bytes else { return "Unknown size" }
        return bytes.formatted(.byteCount(style: .file).locale(Locale(identifier: "en_US")))
    }

    /// The path with the home folder as "~".
    static func path(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
