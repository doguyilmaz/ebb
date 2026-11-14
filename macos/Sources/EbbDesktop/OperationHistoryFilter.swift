enum OperationHistoryFilter: String, CaseIterable {
    case all, restorable, restored, attention
    var title: String {
        switch self {
        case .all: "All receipts"
        case .restorable: "Can put back"
        case .restored: "Restored"
        case .attention: "Attention"
        }
    }
    func includes(_ receipt: OperationReceipt) -> Bool {
        switch self {
        case .all: true
        case .restorable: receipt.canRestore
        case .restored: receipt.restored
        case .attention: receipt.needsAttention
        }
    }
}
