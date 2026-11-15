import AppKit
import SwiftUI

struct PreferencePatternEditor: NSViewRepresentable {
    @Binding var text: String
    func makeCoordinator() -> PreferencePatternEditorCoordinator { .init(text: $text) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        let editor = scroll.documentView as! NSTextView
        editor.isRichText = false
        editor.allowsUndo = true
        editor.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        editor.textContainerInset = NSSize(width: 10, height: 10)
        editor.drawsBackground = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isGrammarCheckingEnabled = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isAutomaticDataDetectionEnabled = false
        editor.smartInsertDeleteEnabled = false
        editor.setAccessibilityLabel("Folders excluded from cleanup")
        editor.delegate = context.coordinator
        context.coordinator.editor = editor
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard !context.coordinator.detached, let editor = context.coordinator.editor else { return }
        context.coordinator.text = $text
        editor.isEditable = context.environment.isEnabled
        editor.textColor = .labelColor
        editor.insertionPointColor = .labelColor
        if editor.string != text { editor.string = text; editor.undoManager?.removeAllActions() }
    }
    static func dismantleNSView(_ scroll: NSScrollView, coordinator: PreferencePatternEditorCoordinator) { coordinator.detach() }
}
