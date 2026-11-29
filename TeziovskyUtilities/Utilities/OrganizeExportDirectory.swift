import Foundation

enum OrganizeExportDirectory {
    static func nameContainsYear(_ name: String) -> Bool {
        name.contains(#/(19|20)\d{2}/#)
    }

    static func exportDirectory(
        base: URL,
        selectedDirectoryName: String,
        creationDate: Date,
        organizeByYearEnabled: Bool
    ) -> URL {
        guard organizeByYearEnabled, !nameContainsYear(selectedDirectoryName) else {
            return base
        }
        // Gregorian like the rest of the app: a Buddhist or Japanese system calendar would
        // otherwise turn 2024 into "2567" or "6".
        let year = Calendar(identifier: .gregorian).component(.year, from: creationDate)
        return base.appendingPathComponent(String(year), isDirectory: true)
    }
}
