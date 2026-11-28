import EbbCore

enum StoragePickerAction {
    case scan(StorageSelection, EbbClient), chooseFolder
    case chooseSyncedFolder(EbbClient)
    case rescanRemounted(Meta, EbbClient)
}
