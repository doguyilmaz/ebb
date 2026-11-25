import Foundation

extension PreferencesState {
    func save(using store: EbbStore) async {
        guard !saving, dirty, newerSettings == nil, let draft, let baseline, let client = store.client, !Task.isCancelled else { return }
        if !store.supportsEscapedProtection {
            let addedRules = Set(draft.protect).subtracting(baseline.protect)
            if addedRules.contains(where: { ProtectionRule(pattern: $0).requiresEscapedProtectionSupport }) {
                saveError = ProtectionRule.FolderIssue.updateEngine.localizedDescription
                return
            }
        }
        saving = true; saved = false; saveError = nil
        defer { saving = false }
        if await store.saveSettings(draft, matching: baseline), let settings = store.settings {
            accept(settings, force: true); saved = true
        } else if store.client !== client {
            saveError = "The connection changed before the save could be confirmed. Your edits are still here. Reconnect and check the current preferences before trying again."
        } else if Task.isCancelled {
            saveError = "The save was interrupted before confirmation. Your edits are still here. Check the current preferences before trying again."
        } else if newerSettings == nil {
            saveError = store.error ?? "Couldn’t confirm the save. Your edits are still here; check the connection and try again."
        }
    }
}
