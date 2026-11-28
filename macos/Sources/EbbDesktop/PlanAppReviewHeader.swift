import AppKit
import EbbCore
import SwiftUI

enum PlanAppReviewPage: Hashable {
    case items, outside
}

struct PlanAppReviewHeader: View {
    static let height: CGFloat = 66

    let scope: AppReviewScope
    let applicationItem: PlanItem?
    let itemCount: Int
    let page: PlanAppReviewPage
    let unavailable: Bool
    let focus: FocusState<PlanAppReviewPage?>.Binding
    let select: (PlanAppReviewPage) -> Void
    var requiresFreshCheck = false
    var showsKeyboardFocus = false
    @FocusState private var copyFocused: Bool

    private var outcome: (title: String, symbol: String, tint: Color) {
        if requiresFreshCheck {
            return ("App check required", "exclamationmark.circle", EbbTheme.warning)
        }
        if scope.applicationMissing {
            return ("Earlier installation", "clock.arrow.circlepath", EbbTheme.ink)
        }
        guard let applicationItem else {
            return ("The app stays installed", "checkmark.shield", EbbTheme.tide)
        }
        if applicationItem.blocked != nil {
            return ("App stays · removal blocked", "lock", EbbTheme.warning)
        }
        if applicationItem.action.kind == "manual" {
            return ("Finder removal required", "folder", EbbTheme.warning)
        }
        if applicationItem.action.kind == "trash" {
            let title = scope.otherInstallations.isEmpty ? "The app moves to Trash" : "This copy moves to Trash"
            return (title, "trash", EbbTheme.warning)
        }
        return ("Review the app and its data", "doc.text.magnifyingglass", EbbTheme.ink)
    }

    var body: some View {
        let outcome = outcome
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    Text(scope.name).font(EbbTheme.heading).lineLimit(1).truncationMode(.middle)
                        .help(scope.name)
                    if !scope.complete {
                        Label("Partial check", systemImage: "exclamationmark.circle")
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning).fixedSize()
                            .help("Some related locations could not be checked.")
                    }
                }
                HStack(spacing: 6) {
                    Text(scope.path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(1).truncationMode(.middle).help(scope.path)
                        .accessibilityLabel(scope.applicationMissing ? "Earlier app location" : "App location")
                        .accessibilityValue(scope.path)
                    Button {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        pasteboard.setString(scope.path, forType: .string)
                    } label: {
                        Image(systemName: "document.on.document").font(.system(size: 12)).frame(width: 22, height: 20)
                    }
                    .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 5, focused: showsKeyboardFocus && copyFocused))
                    .focused($copyFocused).modifier(QuietFocusStyle()).foregroundStyle(EbbTheme.tide)
                    .help("Copy app location").accessibilityLabel("Copy app location")
                    .disabled(unavailable)
                    if !scope.otherInstallations.isEmpty {
                        AppOtherInstallationsButton(installations: scope.otherInstallations,
                                                    showsKeyboardFocus: showsKeyboardFocus)
                            .disabled(unavailable)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                Label(outcome.title, systemImage: outcome.symbol)
                    .font(EbbTheme.caption.weight(.semibold))
                    .foregroundStyle(outcome.tint)
                    .fixedSize()
                    .help(requiresFreshCheck ? outcome.title : applicationItem?.blocked ?? applicationItem?.action.hint ?? outcome.title)
                if !scope.outside.isEmpty {
                    HStack(spacing: 4) {
                        pageButton(.items, title: "Review items", count: itemCount)
                        pageButton(.outside, title: "Outside this review", count: scope.outside.count)
                    }.padding(3)
                        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 9))
                        .disabled(unavailable)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.height)
        .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(EbbTheme.line, lineWidth: 1).allowsHitTesting(false) }
    }

    @ViewBuilder private func pageButton(_ target: PlanAppReviewPage, title: String, count: Int) -> some View {
        let selected = page == target
        let button = Button { select(target) } label: {
            HStack(spacing: 7) {
                Text(title)
                Text(count.formatted()).monospacedDigit()
                    .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
            }.font(EbbTheme.caption.weight(.semibold))
                .foregroundStyle(selected ? EbbTheme.ink : EbbTheme.secondary)
                .padding(.horizontal, 9).frame(height: 28)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: selected, showsBorder: true,
                                         focused: focus.wrappedValue == target))
        .focused(focus, equals: target).modifier(QuietFocusStyle()).fixedSize()
        .accessibilityLabel("\(title), \(count.formatted()) \(count == 1 ? "location" : "locations")")
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityIdentifier(target == .items ? "review.apps.items" : "review.apps.outside")
        if target == .items && page == .outside {
            button.keyboardShortcut(.cancelAction).help("Review items · Esc")
        } else if target == .outside {
            button.keyboardShortcut("2", modifiers: .command).help("Outside this review · ⌘2")
        } else {
            button
        }
    }
}
