import Foundation

extension PreferencesState {
    var staleDaysIssue: String? {
        isUnloaded(staleDays) || Self.wholeNumber(staleDays, in: 1...3650) != nil ? nil : "Enter 1–3650 whole days."
    }
    var lowSpaceIssue: String? {
        isUnloaded(lowSpace) || Self.wholeNumber(lowSpace, in: 0...100_000) != nil ? nil : "Enter 0–100000 GB, using whole numbers."
    }
    var workersIssue: String? {
        (0...64).contains(threads) ? nil : "Choose automatic or 1–64 workers."
    }
    var firstInvalidPage: PreferencesPage? {
        if lowSpaceIssue != nil { return .general }
        return staleDaysIssue != nil || workersIssue != nil ? .scanning : nil
    }
    var validationSummary: String? {
        let scanning = staleDaysIssue != nil || workersIssue != nil
        if lowSpaceIssue != nil { return scanning ? "Check General and Scanning." : "Check Space reminders in General." }
        return scanning ? "Check highlighted values in Scanning." : nil
    }

    private func isUnloaded(_ text: String) -> Bool { baseline == nil && text.isEmpty }

    static func wholeNumber(_ text: String, in range: ClosedRange<Int>) -> Int? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var value = 0
        for character in text {
            guard character.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }),
                  let digit = character.wholeNumberValue else { return nil }
            let (timesTen, multiplicationOverflow) = value.multipliedReportingOverflow(by: 10)
            let (next, additionOverflow) = timesTen.addingReportingOverflow(digit)
            guard !multiplicationOverflow, !additionOverflow, next <= range.upperBound else { return nil }
            value = next
        }
        return range.contains(value) ? value : nil
    }
}
