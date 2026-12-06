import EbbCore

extension SourceNode {
    var sourceTitle: String { column == 2 ? EbbCategory.title(label) : label }
    var sourceRole: String { ["Place", "Owner", "Kind"][min(2,max(0,column))] }
}
