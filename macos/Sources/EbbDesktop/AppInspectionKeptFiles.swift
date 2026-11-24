import EbbCore
import SwiftUI

/// Read-only explanation of one inspection. It never supplies removal choices.
struct AppInspectionKeptFiles: View {
    let report: ApplicationInspectionReport
    var isCurrent = true
    let onClose: (() -> Void)?
    @State private var query = ""
    @State private var selectedPath: String?
    @State private var showsNotes = false
    @FocusState private var backFocused: Bool

    init(report: ApplicationInspectionReport, isCurrent: Bool = true, initialPage: AppInspectionEvidencePage? = nil, onClose: (() -> Void)? = nil) {
        self.report = report; self.isCurrent = isCurrent
        self.onClose = onClose
        _showsNotes = State(initialValue: initialPage.map { $0 == .notes } ?? (!report.issues.isEmpty && report.locations.allSatisfy(\.canSelectForRemoval)))
    }

    var body: some View {
        let presentation = AppKeptFilesPresentation(report: report, query: query)
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    if let onClose {
                        Button(action: onClose) { Label("App files", systemImage: "chevron.left") }
                            .buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.tide)
                            .focused($backFocused).modifier(QuietFocusStyle())
                            .overlay { RoundedRectangle(cornerRadius: 4).stroke(EbbTheme.tide.opacity(backFocused ? 1 : 0), lineWidth: 1).padding(-4) }
                            .keyboardShortcut(.cancelAction).accessibilityLabel("Back to app files")
                            .padding(.bottom, 5)
                    }
                    Text("Kept on your Mac").font(EbbTheme.heading)
                    Text(report.application.name).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8)
                if !isCurrent { Label("Earlier check", systemImage: "clock").font(.system(size: 12)).foregroundStyle(EbbTheme.orange) }
                Picker("Inspection notes", selection: $showsNotes) {
                    Text("Files · \(presentation.kept.count)").tag(false)
                    Text("Notes · \(report.issues.count)").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 210)
            }.padding(20).frame(height: onClose == nil ? 86 : 112)
            Divider()
            ZStack {
                HStack(spacing: 0) {
                    locationList(presentation).frame(width: onClose == nil ? 270 : 244)
                    Divider()
                    if let location = presentation.selected(selectedPath) {
                        AppFileEvidenceView(node: presentation.node(for: location), isCurrent: isCurrent, embedded: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: query.isEmpty ? "folder" : "magnifyingglass").font(.system(size: 24)).foregroundStyle(EbbTheme.muted)
                            Text(query.isEmpty ? "No kept locations in this check" : "No matching locations").font(.system(size: 14, weight: .medium))
                            Text(query.isEmpty ? "Review the notes for anything that couldn’t be checked." : "Try a name, folder or reason.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }.opacity(showsNotes ? 0 : 1).allowsHitTesting(!showsNotes).disabled(showsNotes).accessibilityHidden(showsNotes)
                if showsNotes { notes }
            }
            Divider()
            HStack {
                Image(systemName: "lock").accessibilityHidden(true)
                Text(isCurrent ? "These files are excluded from removal. Nothing changes here." : "Earlier results. Check the app again for current file details.")
                Spacer(minLength: 0)
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 20).frame(height: 42)
        }.frame(width: onClose == nil ? 704 : nil, height: onClose == nil ? 470 : nil)
            .frame(maxWidth: onClose == nil ? nil : .infinity, maxHeight: onClose == nil ? nil : .infinity)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .accessibilityElement(children: .contain).accessibilityLabel("Kept app files")
            .onAppear { backFocused = onClose != nil }
    }

    private func locationList(_ presentation: AppKeptFilesPresentation) -> some View {
        return VStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(EbbTheme.secondary).accessibilityHidden(true)
                TextField("Find kept files", text: $query).textFieldStyle(.plain).font(.system(size: 13))
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).help("Clear search").accessibilityLabel("Clear search") }
            }.padding(9).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 7)).padding(.horizontal, 12).padding(.top, 12)
            AppKeptFilesList(locations: presentation.visible, selectedPath: $selectedPath)
        }
    }

    private var notes: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if report.issues.isEmpty {
                    Text(report.complete ? "No additional notes from this check." : "Some locations could not be checked. Open Files to see which reported locations are kept.")
                        .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                }
                ForEach(Array(report.issues.enumerated()), id: \.offset) { _, issue in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(issue.message).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                        if !issue.path.isEmpty { Text(issue.path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(20).padding(.trailing, 8)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
