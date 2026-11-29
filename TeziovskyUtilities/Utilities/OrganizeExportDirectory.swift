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
        let year = Calendar.current.component(.year, from: creationDate)
        return base.appendingPathComponent(String(year), isDirectory: true)
    }
}
