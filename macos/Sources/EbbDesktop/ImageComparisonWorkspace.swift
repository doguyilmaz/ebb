import AppKit
import EbbRuntime
import SwiftUI

struct ImageComparisonWorkspace: View {
    let result: ImageCatalogComparisonResult
    let projection: ImageCandidateProjection
    @ObservedObject var choices: ImageSearchChoices
    let owner: ImageSearch
    let reveal: (String) -> Void
    @State private var linkedCandidate: DuplicatePreviewRequest?
    @State private var location: DuplicateLocationSheet.Selection?
    @StateObject private var inspection = DuplicateImageViewportLink()
    @StateObject private var pdfPreview = PDFComparisonPreviewState()
    @State private var pageRetry = 0
    @State private var showsPhotoWipe = false
    @State private var sendsFocusToDivider = false
    @FocusState private var overlayFocused: Bool
    private struct PDFLoad: Equatable {
        let request: PDFComparisonPreviewRequest?
        let retry: Int
    }
    private var isPDF: Bool { result.comparison.pdfPageCount != nil }
    private var items: String { isPDF ? "PDFs" : "images" }
    private var page: Int { choices.pdfPage(in: result) }
    var body: some View {
        let rows = projection.rows
        let selected = choices.comparedCandidate(in: result)
        let comparedPath = selected?.candidate.path
        let selection = comparedPath.flatMap(projection.index(for:))
        let outsideFilter = comparedPath != nil && selection == nil
        let reference = result.comparison.reference.selectingPage(page)
        let candidate = selected?.candidate.selectingPage(page)
        let pdfRequest = isPDF ? PDFComparisonPreviewRequest(resultID: result.id, reference: reference, candidate: candidate) : nil
        let displayed = pdfRequest.flatMap(pdfPreview.displayed)
        let retainedReference = pdfRequest.flatMap(pdfPreview.referenceFrame)
        let failure = pdfPreview.failure.flatMap { $0.request == pdfRequest ? $0 : nil }
        let canLoad = owner.canLoadPreviews(for: result.id)
        let photoWipe = !isPDF && showsPhotoWipe ? candidate.map {
            PhotoWipeRequest(resultID: result.id, reference: reference, candidate: $0)
        } : nil
        let pdfLoading = pdfRequest != nil && canLoad && displayed?.request != pdfRequest && failure == nil
        let pdfStatus = pdfLoading
            ? (displayed == nil && retainedReference != nil ? "Opening comparison…" : "Opening page \(page)…")
            : nil
        let shownPage = displayed?.request.page ?? page
        let canInspectPDF = canLoad && displayed?.request == pdfRequest && failure == nil
        GeometryReader { geometry in
            let listWidth = choices.expanded ? 0.0 : floor(min(300, max(240, geometry.size.width * 0.27)))
            let detailWidth = max(0, geometry.size.width - listWidth - (choices.expanded ? 0 : 1))
            let cardWidth = max(0, floor((detailWidth - 56) / 2))
            HStack(spacing: 0) {
                if !choices.expanded {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 6) {
                            Text(outsideFilter ? "Outside this filter" : "Closest first").font(EbbTheme.heading).lineLimit(1)
                                .accessibilityLabel(outsideFilter ? "Compared file outside this filter" : "Closest first")
                            Spacer(minLength: 0)
                            Text(rows.count.formatted()).font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                        }
                        EbbSearchField(prompt: "Filter " + items, text: $choices.filter)
                        ImageCandidateList(projection: projection, comparedPath: comparedPath, choices: choices, isPDF: isPDF)
                            .overlay(alignment: .topLeading) {
                                if rows.isEmpty && !projection.query.isEmpty {
                                    Text("No matches for this filter").font(EbbTheme.body)
                                        .foregroundStyle(EbbTheme.secondary).padding(.top, 8)
                                }
                            }
                    }.padding(16).frame(width: listWidth)
                    Divider()
                }
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Compare " + items).font(EbbTheme.heading).lineLimit(1)
                        Spacer(minLength: 8)
                        if let selection {
                            DuplicateComparisonNavigation(subject: projection.query.isEmpty ? .candidate : .filteredResult,
                                                          position: selection + 1, count: rows.count) {
                                choices.stepCandidate(forward: $0, in: projection, result: result)
                            }
                        } else if outsideFilter {
                            Button("Show in results") { choices.showComparedCandidate(in: projection, result: result) }
                                .buttonStyle(EbbButtonStyle(tone: .quiet)).fixedSize()
                                .help("Clear the filter and show the compared file in the list")
                                .accessibilityLabel("Show compared file in results")
                                .accessibilityHint("Clears the filter and opens the results list.")
                                .accessibilityIdentifier("duplicates.show-compared-result")
                        }
                        if let count = result.comparison.pdfPageCount {
                            pageControls(count: count, showing: shownPage, largestChange: selected?.largestDifferencePage)
                        }
                        else if let candidate {
                            photoWipeButton(available: canLoad)
                            ComparisonLinkButton(linked: linkedCandidate == candidate) {
                                if linkedCandidate == candidate { unlinkInspection() }
                                else {
                                    linkedCandidate = candidate
                                    inspection.link(keeping: reference, compared: candidate)
                                }
                            }.disabled(photoWipe != nil)
                        }
                        if choices.expanded && !showsPhotoWipe { resizeButton.keyboardShortcut(.cancelAction) }
                        else { resizeButton }
                    }.frame(height: 24)
                    if let pageCount = result.comparison.pdfPageCount {
                        PDFComparisonPageStrip(pageCount: pageCount, page: shownPage, differences: selected?.pdfPageDifferences,
                            status: pdfStatus, failure: failure,
                            retry: canLoad ? { pageRetry += 1 } : nil, selectPage: showPage)
                            .disabled(!canLoad)
                    }
                    HStack(spacing: 16) {
                        previewCard(reference, role: "Reference", comparedWith: candidate?.path, width: cardWidth,
                                    pdfFrame: displayed?.frames.first ?? retainedReference,
                                    pdfLoading: pdfLoading, canInspectPDF: canInspectPDF, photoPreviewActive: photoWipe == nil)
                        if let candidate {
                            previewCard(candidate, role: "Comparison", comparedWith: reference.path, width: cardWidth,
                                        pdfFrame: displayed?.frames.dropFirst().first, pdfLoading: pdfLoading, canInspectPDF: canInspectPDF,
                                        photoPreviewActive: photoWipe == nil)
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: isPDF ? "doc.on.doc" : "photo.on.rectangle").font(.system(size: 28, weight: .light))
                                Text(choices.filter.isEmpty ? "No other \(items) to compare" : "No \(items) in this view").font(.system(size: 14, weight: .medium))
                                if !choices.filter.isEmpty { Button("Clear filter") { choices.filter = "" }.buttonStyle(.borderless) }
                            }.foregroundStyle(EbbTheme.secondary).frame(width: cardWidth).frame(maxHeight: .infinity)
                        }
                    }.frame(maxHeight: .infinity)
                        .opacity(photoWipe == nil ? 1 : 0)
                        .allowsHitTesting(photoWipe == nil)
                        .accessibilityHidden(photoWipe != nil)
                        .disabled(photoWipe != nil)
                        .overlay {
                            if let photoWipe {
                                PhotoWipeComparison(request: photoWipe, available: canLoad, root: result.summary.root,
                                    showLocation: { path, role in location = .init(path: path, title: role + " file") },
                                    exit: closePhotoWipe,
                                    takeDividerFocus: sendsFocusToDivider && overlayFocused ? { sendsFocusToDivider = false } : nil,
                                    load: owner.loadPhotoPair)
                                    .id(photoWipe)
                            }
                        }
                }.padding(20).frame(width: detailWidth)
            }.frame(width: geometry.size.width, height: geometry.size.height)
                .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16)).clipShape(RoundedRectangle(cornerRadius: 16))
        }.task(id: PDFLoad(request: canLoad ? pdfRequest : nil, retry: pageRetry)) {
            if canLoad, let pdfRequest { await pdfPreview.load(pdfRequest, read: owner.loadPDFPages) }
        }.sheet(item: $location) { value in
            DuplicateLocationSheet(selection: value) { location = nil }
        }.onExitCommand {
            if location != nil { location = nil }
            else if showsPhotoWipe { closePhotoWipe() }
            else { choices.expanded = false }
        }
            .onChange(of: candidate) { incoming in
                if linkedCandidate != incoming { unlinkInspection() }
                if incoming == nil { showsPhotoWipe = false }
            }
            .onAppear { choices.reconcilePDFPage(in: result) }
            .onChange(of: result.id) { _ in
                choices.reconcilePDFPage(in: result)
                unlinkInspection()
                showsPhotoWipe = false
            }
    }

    private func previewCard(_ request: DuplicatePreviewRequest, role: String, comparedWith: String?, width: CGFloat,
                             pdfFrame: PDFComparisonPreviewFrame?, pdfLoading: Bool, canInspectPDF: Bool,
                             photoPreviewActive: Bool) -> some View {
        let folder = ImageComparisonFileDetails.folder(for: request.path, comparedWith: comparedWith, root: result.summary.root, width: width)
        let canRead = owner.disconnectedResultID != result.id
        return ImageSearchPreviewCard(request: request, role: role, folder: folder, cache: choices.previews, owner: owner,
            resultID: result.id, reveal: { path in
                if owner.canRevealResult(result.id) { reveal(path) }
            }, showLocation: {
                location = .init(path: request.path, title: role + " file")
            }, viewportLink: !isPDF && comparedWith != nil ? inspection : nil,
            pdfFrame: pdfFrame, pdfLoading: pdfLoading, canInspectPDF: canInspectPDF, photoPreviewActive: photoPreviewActive,
            allowsLiveReads: canRead,
            invalidatePDF: { [weak pdfPreview] request, message in
                pdfPreview?.invalidate(request, resultID: result.id, message: message)
            })
            .frame(width: width).id(result.id + request.path)
    }

    private func unlinkInspection() {
        linkedCandidate = nil
        inspection.unlink()
    }

    private func photoWipeButton(available: Bool) -> some View {
        Button {
            sendsFocusToDivider = !showsPhotoWipe && overlayFocused
            showsPhotoWipe.toggle()
        } label: {
            Label("Overlay", systemImage: "rectangle.split.2x1")
                .font(EbbTheme.caption.weight(.medium))
                .foregroundStyle(showsPhotoWipe ? EbbTheme.tide : EbbTheme.secondary)
                .padding(.horizontal, 7).frame(height: 24)
                .background(showsPhotoWipe ? EbbTheme.selected : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        }.buttonStyle(.borderless)
            .fixedSize()
            .focused($overlayFocused)
            .disabled(!showsPhotoWipe && !available)
            .accessibilityLabel(showsPhotoWipe ? "Return to side-by-side photos" : "Compare photos with a divider")
            .accessibilityValue(showsPhotoWipe ? "On" : "Off")
            .accessibilityIdentifier("duplicates.photo-wipe")
            .help(showsPhotoWipe ? "Return to side by side · Esc" : "Drag a divider to compare photos in one frame")
    }

    private func closePhotoWipe() {
        sendsFocusToDivider = false
        showsPhotoWipe = false
        overlayFocused = true
    }
    private func pageControls(count: Int, showing shownPage: Int, largestChange: Int?) -> some View {
        HStack(spacing: 8) {
            Group {
                if let target = largestChange, target > 0 && target <= count {
                    Button { showPage(target) } label: { Image(systemName: "text.magnifyingglass") }
                        .help("Go to the largest visual change · page \(target)")
                        .accessibilityLabel("Go to the largest visual change on page \(target)")
                        .disabled(page == target)
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }.frame(width: 20, height: 20)
            Button { showPage(page - 1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous page in both PDFs").disabled(page <= 1)
            Text("Page \(shownPage) of \(count)").monospacedDigit()
                .font(.system(size: 12)).lineLimit(1).frame(minWidth: 78)
            Button { showPage(page + 1) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Next page in both PDFs").disabled(page >= count)
        }.buttonStyle(.borderless).disabled(!owner.canLoadPreviews(for: result.id))
    }

    private func showPage(_ page: Int) {
        guard owner.canLoadPreviews(for: result.id) else { return }
        choices.selectPDFPage(page, in: result)
    }
    private var resizeButton: some View {
        Button { choices.expanded.toggle() } label: {
            Image(systemName: choices.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
        }.buttonStyle(.borderless)
            .help(choices.expanded ? "Show results list · Esc" : "Enlarge comparison")
            .accessibilityLabel(choices.expanded ? "Show results list" : "Enlarge comparison")
    }
}
