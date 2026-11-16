import EbbCore

enum StoragePickerAction {
    case scan(StorageSelection, EbbClient), chooseFolder
}
