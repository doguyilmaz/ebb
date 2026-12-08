import AppKit
import EbbCore
import EbbRuntime
import SwiftUI

struct ServiceReviewView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: ServiceReviewState
    let request: ServiceReviewRequest
    let confirm: (ServiceReview) -> Void
    @State private var showingDetails: Bool
    init(store: EbbStore, state: ServiceReviewState, request: ServiceReviewRequest, initiallyShowingDetails: Bool = false, confirm: @escaping (ServiceReview) -> Void) {
        self.store = store; self.state = state; self.request = request; self.confirm = confirm; _showingDetails = State(initialValue: initiallyShowingDetails)
    }
    private var review: ServiceReview? { if case .result(let value) = state.phase { value } else { nil } }
    private var action: ServiceAction { state.request?.action ?? request.action }
    private var startsService: Bool { action == .restart && review?.available == true && (review?.currentVersion ?? "").isEmpty }
    private var changesVersion: Bool {
        guard action == .restart, let current = review?.currentVersion, !current.isEmpty, let candidate = review?.candidateVersion, !candidate.isEmpty else { return false }
        return current != candidate
    }
    private var title: String {
        switch action {
        case .install: "Run ebb in the background"
        case .restart: review?.reason == "older-service" ? "Update background service" : startsService ? "Start background service" : changesVersion ? "Change background service version" : "Restart background service"
        case .uninstall: "Turn off background service"
        case .recover: "Restore previous setup"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(systemName: "gearshape.2.fill").font(.system(size: 25)).foregroundStyle(EbbTheme.tide)
                Text(title).font(EbbTheme.title)
            }
            WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch state.phase {
                case .checking:
                    HStack(spacing: 12) { ProgressView().controlSize(.small); Text("Checking the app and current setup…") }.font(.system(size: 14))
                case .result(let review):
                    VStack(alignment: .leading, spacing: 16) {
                        let olderService = review.reason == "older-service"
                        if review.currentVersion != nil || review.candidateVersion != nil {
                            HStack(spacing: 18) {
                                version("Current", review.currentVersion ?? (olderService ? store.status?.version : nil))
                                if action != .uninstall { Image(systemName: "arrow.right").foregroundStyle(EbbTheme.muted); version(action == .recover ? "Previous" : "Included with this app", review.candidateVersion) }
                                Spacer(minLength: 0)
                            }
                        }
                        Text(review.available ? consequence : review.message).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                        if review.available {
                            Label("Your files and saved scans stay in place.", systemImage: "checkmark.shield").font(.system(size: 14)).foregroundStyle(EbbTheme.tide)
                            Text("Active work or pending cleanup reviews must finish before the change can start.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        if olderService, let command = review.detail, !command.isEmpty {
                            HStack(spacing: 12) {
                                Text(command).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                Button("Copy") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(command, forType: .string)
                                }.help("Copy the command, then paste it in Terminal.")
                            }.padding(12).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 8))
                        } else if let detail = review.detail, !detail.isEmpty {
                            DisclosureGroup("Details", isExpanded: $showingDetails) { Text(detail).font(.system(size: 13)).textSelection(.enabled).padding(.top, 6) }
                        }
                    }
                case .failed(let message):
                    VStack(alignment: .leading, spacing: 12) {
                        Label("The service could not be checked.", systemImage: "exclamationmark.circle").foregroundStyle(EbbTheme.orange)
                        Text(message).font(.system(size: 14)).lineLimit(5).textSelection(.enabled).help(message)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .topLeading)
            }.frame(minHeight: 210, maxHeight: .infinity)
            HStack(spacing: 12) {
                Button("Cancel") { state.close(id: request.id) }.keyboardShortcut(.cancelAction)
                Spacer()
                if review?.reason == "recovery-required" { Button("Review recovery…") { state.recheck(action: .recover, client: store.client) } }
                if state.phase != .checking {
                    Button("Check again") { state.recheck(client: store.client) }
                }
                if review?.available == true {
                    Button(changesVersion ? "Use version \(review?.candidateVersion ?? "")" : action == .uninstall ? "Turn off" : action == .recover ? "Restore setup" : action == .install ? "Enable service" : startsService ? "Start" : "Restart") {
                        guard !store.working, let review = state.confirmation(request.id, client: store.client) else { return }; confirm(review)
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction).disabled(store.working || !state.matches(store.client))
                }
            }.font(.system(size: 14))
        }.padding(26).frame(width: 520, height: 390).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
            .task(id: "\(request.id)|\(state.attempt)") { if let current = state.request, current.id == request.id { await state.check(current) } }
            .onDisappear { state.close(id: request.id) }
    }
    private var consequence: String {
        switch action {
        case .install: "ebb will start at login and keep scans fresh in the background. It never cleans files by itself."
        case .restart: startsService ? "The background service will start using the copy included with this app and keep starting at login." : "The background service will restart using the copy included with this app. If activation fails, ebb will try to restore the previous setup."
        case .uninstall: "The background service will stop and will no longer start at login. You can still use ebb while the app is open."
        case .recover: "ebb will restore the service setup saved before the unfinished change."
        }
    }
    private func version(_ label: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(label).font(.system(size: 12)).foregroundStyle(EbbTheme.muted); Text(value ?? "Not running").font(EbbTheme.heading.weight(.medium)).monospacedDigit() }
    }
}
