import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct CleanupWorkspaceLayoutTests {
    @Test func retainedDraftKeepsOneDecisionAreaThroughRecheckAndBusyWork() throws {
        for (width, appearance) in [(1112.0, NSAppearance.Name.aqua), (1340.0, .darkAqua)] {
            let store = CleanupWorkspaceFixture.store(long: true)
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-cleanup-draft")
            store.connection = .ready(client)
            store.status = Status(version: "0.8.515", scan: .init(running: false),
                last: Meta(id: "owned", time: "", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true,
                access: .init(kind: "app"), askAvailable: false, sandboxed: true)
            store.section = .findings
            let findings = store.findingsState.all
            store.acceptCleanupFindings(.init(findings: findings, scanId: "owned"), includesIgnored: false)
            let draft = Set(["cache-previews", "installers"])
            store.selectedFindings = draft
            store.findingsState.filter = "Archive"
            let (host, window) = AppLibraryFixture.mount(FindingsView(store: store)
                .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
                .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: .init(width: width, height: 704),
                appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let outline = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
            let scroll = try #require(outline.enclosingScrollView)
            let initialFrame = scroll.convert(scroll.bounds, to: host)
            let footer = CGRect(x: 24, y: host.isFlipped ? host.bounds.height - 94 : 14, width: 420, height: 80)

            for phase in ["ready", "failed", "reading", "busy", "recovered"] {
                store.findingsState.read.error = phase == "failed" || phase == "reading" ? "Owned read failed" : nil
                store.loading = phase == "reading"
                store.busyAction = phase == "busy" ? "Preparing an operation…" : nil
                if phase == "recovered" {
                    store.acceptCleanupFindings(.init(findings: findings, scanId: "owned"), includesIgnored: false)
                }
                host.layoutSubtreeIfNeeded()
                #expect(scroll.convert(scroll.bounds, to: host) == initialFrame, "\(phase) · \(appearance)")
                #expect(store.selectedFindings == draft && store.findingsState.filter == "Archive")
                let action = switch phase {
                case "failed": "Read again"
                case "reading": "Reading items"
                case "busy": "Paused"
                default: "Review all 2"
                }
                let footerText = try RenderedViewText.frames(in: host, labels: [action, "1 outside filter"], region: footer)
                #expect(footerText[action] != nil, "\(phase) · \(appearance) · \(action)")
                #expect(footerText["1 outside filter"] != nil)
                let isAvailable = phase == "ready" || phase == "recovered"
                let availability = try RenderedViewText.frames(in: host, labels: ["Your selection"])
                #expect((availability["Your selection"] != nil) == isAvailable, "\(phase) · \(appearance)")
                let checkbox = try #require(nativeViews(in: outline).compactMap { $0 as? CleanupNameCell }.first?.check)
                #expect(checkbox.isEnabled == isAvailable, "\(phase) · \(appearance)")
                if phase == "failed", let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let image = try #require(bitmap.representation(using: .png, properties: [:]))
                    try image.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-review-recheck-\(appearance.rawValue).png"))
                }
            }
        }
    }

    @Test func pathSearchOpensTheMatchedLocationsAndKeepsTheFullReviewSelection() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let store = CleanupWorkspaceFixture.store()
            store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "cleanup-path-fixture"))
            let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
            store.findings += [mixed, kept]
            let state = store.findingsState
            store.selectedFindings = ["installers"]
            let (host, window) = AppLibraryFixture.mount(FindingsView(store: store).environment(\.colorScheme, scheme)
                .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: CGSize(width: 1112, height: 704),
                appearance: NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let table = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
            let tableFrame = table.enclosingScrollView?.frame
            #expect(try RenderedViewText.frames(in: host, labels: ["Find item or path"])["Find item or path"] != nil)
            state.filter = "/scan/Studio [A]/"
            let query = try #require(store.cleanupReviewScope.locationQuery)
            let request = CleanupPathSearchRequest(readID: state.read.id, query: query, findings: store.findings)
            host.layoutSubtreeIfNeeded()
            let pending = try RenderedViewText.frames(in: host, labels: ["Matching paths", "outside filter", "Show selected"])
            #expect(pending["Matching paths"] != nil && pending["Show selected"] != nil)
            #expect(pending["outside filter"] == nil && table.enclosingScrollView?.frame == tableFrame)
            await state.searchLocations(request)
            host.layoutSubtreeIfNeeded()
            #expect(table.numberOfRows == 2 && table.enclosingScrollView?.frame == tableFrame)
            let item = try #require((0..<table.numberOfRows).first { (table.item(atRow: $0) as? CleanupOutlineNode)?.key == "finding:" + mixed.id })
            table.selectRowIndexes(IndexSet(integer: item), byExtendingSelection: false)
            #expect(state.inspectedKey == "finding:" + mixed.id && state.inspectorPage == .locations)
            #expect(state.locations.presentation.options.query == query)
            for _ in 0..<150 {
                host.layoutSubtreeIfNeeded()
                if state.locations.phase.isReady { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            host.layoutSubtreeIfNeeded()
            let locations = try #require(nativeViews(in: host).compactMap { $0 as? NativeFileTableView }.first)
            #expect(locations.numberOfRows == 1 && state.locations.phase.rows == [mixed.targets[0]])
            #expect(state.locations.phase.rows.first?.cleanupProtection != nil)
            #expect(store.selectedFindings == ["installers"])
            let labels = ["Matching items", "with matching paths", "Select whole item", "1 outside filter"]
            let text = try RenderedViewText.frames(in: host, labels: labels + ["Review whole item"])
            for label in labels { #expect(text[label] != nil, "\(label)") }
            #expect(text["Review whole item"] == nil, "The selection footer is the only remove action while items are selected")
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-path-search-\(appearance).png"))
            }
            state.showsSelection = true
            host.layoutSubtreeIfNeeded()
            #expect(table.numberOfRows == 1 && state.inspectorPage == .overview)
            state.showsSelection = false
            host.layoutSubtreeIfNeeded()
            #expect(table.numberOfRows == 2 && state.inspectorPage == .locations && state.locations.presentation.options.query == query)
            #expect(store.selectedFindings == ["installers"] && table.enclosingScrollView?.frame == tableFrame)
        }
    }

    @Test func ejectRetainsCleanupSelectionAndOffersALocationInsteadOfReview() throws {
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "cleanup-ejected")
        let root = "/Volumes/Studio"
        let (finding, _) = CleanupWorkspaceFixture.protectedFindings()
        let store = EbbStore()
        store.connection = .ready(client)
        store.status = Status(version: "0.8.334", scan: .init(running: false),
            last: Meta(id: "saved", time: "", root: root, rootIdentity: "owned-mount"),
            defaultRoot: root, fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
        store.acceptCleanupFindings(FindingsResponse(findings: [finding]), includesIgnored: false)
        store.selectedFindings = [finding.id]
        store.section = .findings
        store.pages.loadedSections.insert(.findings)
        store.revealDisplayedSectionIfReady()
        for scheme in [ColorScheme.light, .dark] {
            store.liveScan.savedLocationIssue = nil
            let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).environment(\.colorScheme, scheme),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let table = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
            let originalFrame = table.convert(table.bounds, to: host)
            #expect(store.canReviewCleanupFindings)
            let footerRegion = CGRect(x: 0, y: host.isFlipped ? host.bounds.height - 36 : 0,
                                      width: host.bounds.width, height: 36)
            store.liveScan.savedLocationIssue = .unmounted(root)
            host.layoutSubtreeIfNeeded()
            let labels = ["Scan location disconnected", "Choose location", "1 selected", "Saved suggestions", "Review selected"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels.dropLast() { #expect(frames[label] != nil, "\(label)") }
            #expect(frames["Review selected"] == nil)
            let footer = try RenderedViewText.frames(in: host, labels: ["Review", "Saved scan"], region: footerRegion)
            #expect(footer["Review"] == nil && footer["Saved scan"] != nil)
            #expect(table.convert(table.bounds, to: host) == originalFrame)
            #expect(store.selectedFindings == [finding.id])
            #expect(store.canAnnotateCleanupFindings && !store.canReviewCleanupFindings)
        }
    }

    @Test func locationAccessRecoveryKeepsTheInspectorAndSelectionAtTheSameSize() throws {
        for (width, appearance) in [(1000.0, NSAppearance.Name.aqua), (1340.0, .darkAqua)] {
            let store = CleanupWorkspaceFixture.store()
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "cleanup-location-recovery")
            let saved = Meta(id: "owned", time: "", root: "/scan", rootIdentity: "original")
            store.connection = .ready(client)
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.status = Status(version: "0.8.591", scan: .init(running: false), last: saved,
                defaultRoot: saved.root, fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
            store.section = .findings
            store.acceptCleanupFindings(.init(findings: store.findingsState.all, scanId: saved.id), includesIgnored: false)
            store.selectedFindings = ["cache-previews"]
            store.findingsState.filter = "Archive Studio"
            store.findingsState.inspect("finding:cache-previews")
            let (host, window) = AppLibraryFixture.mount(FindingsView(store: store)
                .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
                .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: CGSize(width: width, height: 704),
                appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let table = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
            let scroll = try #require(table.enclosingScrollView)
            let frame = scroll.convert(scroll.bounds, to: host)
            let footer = CGRect(x: 24, y: host.isFlipped ? host.bounds.height - 94 : 14, width: 420, height: 80)
            let inspector = CGRect(x: 445, y: 0, width: width - 445, height: 704)
            let initialHeading = try #require(RenderedViewText.frames(in: host, labels: ["Archive Studio previews"],
                region: inspector)["Archive Studio previews"])

            for phase in ["denied", "checking", "remounted", "changed", "recovered"] {
                store.liveScan.savedLocationIssue = switch phase {
                case "denied", "checking": .diagnosed(saved.root, .accessDenied)
                case "remounted": .diagnosed(saved.root, .remounted)
                case "changed": .changed(saved.root)
                default: nil
                }
                store.liveScan.checkingSavedLocation = phase == "checking"
                host.layoutSubtreeIfNeeded()
                let labels = ["Check connection", "Checking", "Rescan location", "Choose location", "Review selected", "1 selected"]
                let text = try RenderedViewText.frames(in: host, labels: labels, region: footer)
                let primary = switch phase {
                case "denied": "Check connection"
                case "checking": "Checking"
                case "remounted": "Rescan location"
                case "changed": "Choose location"
                default: "Review selected"
                }
                let button = try #require(text[primary], "\(phase) · \(appearance)")
                let count = try #require(text["1 selected"])
                #expect(footer.contains(button) && !count.intersects(button))
                #expect((text["Review selected"] != nil) == (phase == "recovered"))
                #expect((text["Choose location"] != nil) == (phase != "recovered"))
                #expect(store.canReviewCleanupFindings == (phase == "recovered"))
                #expect(store.findingsState.inspectedKey == "finding:cache-previews")
                #expect(store.findingsState.filter == "Archive Studio" && store.selectedFindings == ["cache-previews"])
                #expect(scroll.convert(scroll.bounds, to: host) == frame)
                let heading = try #require(RenderedViewText.frames(in: host, labels: ["Archive Studio previews"],
                    region: inspector)["Archive Studio previews"])
                #expect(abs(heading.minX - initialHeading.minX) < 2 && abs(heading.minY - initialHeading.minY) < 2,
                        "\(phase) · \(appearance)")
            }
        }
    }

    @Test func emptyFindingsDistinguishAFilterAnEmptyScanAndAReadFailure() throws {
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "cleanup-empty-states")
        let status = Status(version: "0.8.16", scan: ScanState(running: false), last: Meta(id: "empty", time: "", root: "/scan"),
                            defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for fixture in ["empty-scan", "filtered", "failed", "retained"] {
                let store = EbbStore()
                store.status = status
                store.connection = .ready(client)
                let hasFindings = fixture == "filtered" || fixture == "retained"
                store.acceptCleanupFindings(FindingsResponse(findings: hasFindings ? CleanupWorkspaceFixture.findings() : []), includesIgnored: true)
                if fixture == "filtered" { store.findingsState.filter = "No such item" }
                if fixture == "failed" || fixture == "retained" { store.findingsState.read.error = "Owned read failed" }
                let labels: [String]
                switch fixture {
                case "empty-scan": labels = ["No cleanup items in this scan", "Browse this scan"]
                case "filtered": labels = ["No matching cleanup items", "Clear filters"]
                case "failed": labels = ["read cleanup items", "Try again"]
                default: labels = ["Showing the previous list", "Read again", "Cleanup summary"]
                }
                let (host, window) = AppLibraryFixture.mount(FindingsView(store: store).environment(\.colorScheme, scheme)
                    .background(EbbTheme.paper), appearance: NSAppearance(named: name == "dark" ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { #expect(frames[label] != nil, "\(fixture) · \(name) · \(label)") }
                let outline = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
                #expect((outline.numberOfRows > 0) == (fixture == "retained"))
                if fixture == "retained" {
                    let checkbox = try #require(nativeViews(in: outline).compactMap { $0 as? CleanupNameCell }.first?.check)
                    #expect(!checkbox.isEnabled)
                }
            }
        }
    }

    @Test func openingCleanupLeavesInspectionToTheUserAndPreservesTheirReviewToggles() async throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let store = CleanupWorkspaceFixture.store(ignored: true)
            store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-cleanup-opening"))
            let build = FindingView(id: "build-output", ruleId: "build", title: "Old build output", category: "build-artifact",
                safety: "regenerable", bytes: 8_589_934_592, alloc: 8_589_934_592,
                targets: [Target(path: "/Users/sample/Projects/Archive/.build", bytes: 8_589_934_592, alloc: 8_589_934_592)],
                why: "The build generated this folder.", impact: "The project will rebuild when you next open it.",
                actions: [.init(kind: "delete")])
            store.findings.insert(build, at: 0)
            store.findingsState.all.insert(build, at: 0)
            let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
            let tool = FindingView(id: "tool", ruleId: "app-tool", title: "Index cleanup", category: "app-cache",
                safety: "caution", bytes: 4096, alloc: 4096, why: "Generated index.", impact: "It can be rebuilt.", actions: [.init(kind: "command")])
            let future = FindingView(id: "future", ruleId: "app-metadata", title: "Generated metadata", category: "app-cache",
                safety: "caution", bytes: 4096, alloc: 4096, why: "The app generated this metadata.",
                impact: "The app can rebuild it.", actions: [.init(kind: "compact")])
            let supplemental = [mixed, kept, tool, future]
            store.findings.append(contentsOf: supplemental)
            store.findingsState.all.append(contentsOf: supplemental)
            let (host, window) = AppLibraryFixture.mount(FindingsView(store: store).buttonStyle(EbbButtonStyle())
                .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }

            let outline = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
            let area = CGRect(x: 435, y: 112, width: 670, height: 582)
            let labels = ["Cleanup summary", "Ready to clean up", "Guidance only", "Ignored", "Review this item"]
            let actionLabels = ["What happens", "Delete permanently", "Cannot be undone", "Move to Trash",
                                "Still uses disk space", "Use an app cleanup tool", "Action explained in review"]
            let keptLabels = ["Stays in place", "Kept in place", "Excluded from review", "Guidance only", "Ignored"]
            let initial = try RenderedViewText.frames(in: host, labels: labels + ["1 protected location"], region: area)
            let actionArea = CGRect(x: area.minX, y: area.minY, width: area.width, height: 489)
            let actions = try RenderedViewText.frames(in: host, labels: actionLabels, region: actionArea)
            #expect(outline.selectedRow == -1)
            #expect(store.selectedFindings.isEmpty)
            for label in labels.prefix(2) { #expect(initial[label] != nil, "\(label) · \(appearance)") }
            #expect(initial["1 protected location"] != nil)
            for label in actionLabels { #expect(actions[label] != nil, "\(label) · \(appearance)") }
            let permanent = try #require(actions["Delete permanently"])
            let trash = try #require(actions["Move to Trash"])
            let proposed = try #require(actions["What happens"])
            #expect(proposed.maxY < permanent.minY)
            #expect(permanent.maxY < trash.minY)
            let summaryScroll = try #require(nativeViews(in: host).compactMap { $0 as? NSScrollView }
                .first { $0 !== outline.enclosingScrollView && area.contains(CGPoint(x: $0.convert($0.bounds, to: host).midX, y: $0.convert($0.bounds, to: host).midY)) })
            summaryScroll.contentView.scroll(to: CGPoint(x: 0, y: (summaryScroll.documentView?.frame.height ?? 0) - summaryScroll.contentSize.height)); summaryScroll.reflectScrolledClipView(summaryScroll.contentView)
            host.layoutSubtreeIfNeeded()
            let keptFrames = try RenderedViewText.frames(in: host, labels: keptLabels, region: area, retryMissing: true)
            for label in keptLabels { #expect(keptFrames[label] != nil, "\(label) · \(appearance)") }
            let unchanged = try #require(keptFrames["Stays in place"])
            let keptLocation = try #require(keptFrames["Kept in place"])
            #expect(unchanged.maxY < keptLocation.minY)
            summaryScroll.contentView.scroll(to: .zero); summaryScroll.reflectScrolledClipView(summaryScroll.contentView)
            host.layoutSubtreeIfNeeded()
            #expect(area.contains(permanent) && area.contains(trash))
            #expect(initial["Review this item"] == nil)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-proposed-kept-\(appearance.rawValue).png"))
            }
            let outlineScroll = try #require(outline.enclosingScrollView)
            let before = outlineScroll.frame
            let root = try #require(outline.item(atRow: 0) as? CleanupOutlineNode)
            #expect(root.key == "category:build-artifact")

            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            #expect(store.findingsState.inspectedKey == root.key)
            #expect(store.selectedFindings.isEmpty)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let inspected = try RenderedViewText.frames(in: host, labels: labels + ["Delete permanently"], region: area)
            #expect(inspected["Delete permanently"] != nil)
            #expect(inspected["Review this item"] != nil)
            #expect(inspected["Ready to clean up"] == nil)
            #expect(outlineScroll.frame == before)

            store.selectedFindings = [build.id]
            store.findingsState.inspectorPage = .locations
            store.findingsState.inspect(nil)
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            #expect(outline.selectedRow == -1)
            #expect(store.findingsState.inspectorPage == .overview)
            #expect(store.selectedFindings == [build.id])
            #expect(outlineScroll.frame == before)
            let footer = CGRect(x: 24, y: host.bounds.height - 93, width: 420, height: 80)
            let after = try RenderedViewText.frames(in: host, labels: ["Includes permanent deletion", "Review selected"], region: footer)
            let warning = try #require(after["Includes permanent deletion"])
            let review = try #require(after["Review selected"])
            #expect(footer.contains(warning))
            #expect(warning.maxX < review.minX)

            store.selectedFindings.insert("cache-previews")
            store.findingsState.outcome = .permanent
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            #expect(outline.numberOfRows == 1)
            #expect((outline.item(atRow: 0) as? CleanupOutlineNode)?.key == "finding:" + build.id)
            #expect(outlineScroll.frame == before)
            let row = outline.convert(outline.rect(ofRow: 0), to: host)
            let inRow = try RenderedViewText.frames(in: host, labels: ["Delete permanently", "App-generated", "Old build output"], region: row)
            for label in ["Delete permanently", "App-generated", "Old build output"] {
                #expect(inRow[label] != nil, "Complete \(label) must fit within the \(appearance) outline row")
            }
            let filteredLabels = ["All actions", "Review all 2", "1 outside filter", "Includes permanent deletion"]
            let filtered = try RenderedViewText.frames(in: host, labels: filteredLabels)
            for label in filteredLabels { #expect(filtered[label] != nil, "\(label) · \(appearance)") }
            #expect(store.selectedFindings == [build.id, "cache-previews"])
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-action-filter-\(appearance.rawValue).png"))
            }

            store.section = .findings
            store.selectedFindings = [build.id, mixed.id, tool.id]
            store.findingsState.showsSelection = true
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let actionSizes = [build.reviewBytes, tool.reviewBytes, mixed.reviewBytes].map { DiskFormat.bytes($0) }
            let sizeFrames = try RenderedViewText.frames(in: host, labels: actionSizes, region: actionArea, retryMissing: true)
            for size in actionSizes { #expect(sizeFrames[size] != nil, "\(size) · \(appearance)") }
            let cards = try RenderedViewText.frames(in: host, labels: ["Estimated total", "1 protected location"], region: area)
            #expect(cards.count == 2)
            #expect(outline.numberOfRows == 3)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-checked-actions-\(appearance.rawValue).png"))
            }

            let client = try #require(store.client)
            let draft = CleanupReviewDraft(store: store, client: client, scope: store.cleanupReviewScope,
                                           checkedIDs: store.selectedFindings, inspectionKey: nil)
            store.cleanupReviewPreparation = .init(draft: draft, itemCount: 3,
                itemTitle: String(repeating: "Arşiv 東京 — ", count: 60))
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let header = try RenderedViewText.frames(in: host, labels: ["Checking 3 cleanup items", "Cancel", "Checked for review"])
            #expect(header["Checking 3 cleanup items"] != nil)
            #expect(header["Cancel"] != nil)
            #expect(header["Checked for review"] == nil)
            #expect(outlineScroll.frame == before)
            #expect(store.selectedFindings == [build.id, mixed.id, tool.id])
        }
    }

    @Test func cleanupStatesRenderAtTheDeclaredWorkspaceMinimum() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for fixture in ["normal", "expanded", "long", "locations", "ignored", "empty", "personal", "manual", "selected", "checked", "busy", "disconnected"] {
                let store = CleanupWorkspaceFixture.store(long: fixture == "long", ignored: fixture == "ignored")
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [ReviewURLProtocol.self]
                let session = URLSession(configuration: configuration)
                defer { session.invalidateAndCancel() }
                if fixture != "disconnected" {
                    store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "cleanup-layout", session: session))
                }
                if fixture == "empty" { store.findingsState.filter = "No matching item" }
                if fixture == "personal" { store.findingsState.safety = "user-data" }
                if fixture == "expanded" || fixture == "long" {
                    store.findingsState.expandedGroups = ["app-cache"]
                    store.findingsState.inspectedKey = fixture == "expanded" ? "category:app-cache" : "finding:cache-previews"
                }
                if fixture == "locations" || fixture == "selected" {
                    store.findingsState.expandedGroups = ["app-cache"]
                    store.findingsState.inspectedKey = "finding:cache-previews"
                    store.findingsState.inspectorPage = .locations
                }
                if fixture == "selected" || fixture == "checked" {
                    store.selectedFindings = ["cache-previews", "installers"]
                    store.findingsState.filter = "Archive"
                    store.findingsState.showsSelection = fixture == "checked"
                }
                if fixture == "locations" || fixture == "selected" {
                    let finding = try #require(store.findings.first { $0.id == "cache-previews" })
                    await store.findingsState.locations.load(.init(findingID: finding.id, targets: finding.targets, query: "", byName: false))
                }
                if fixture == "ignored" { store.findingsState.expandedGroups = ["app-cache"]; store.findingsState.inspectedKey = "finding:cache-ignored" }
                if fixture == "manual" { store.findingsState.expandedGroups = ["snapshot"]; store.findingsState.inspectedKey = "finding:system" }
                if fixture == "busy" { store.busyAction = "Preparing cleanup…" }
                let host = NSHostingView(rootView: FindingsView(store: store).frame(width: 1112, height: 704).font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = NSRect(x: 0, y: 0, width: 1112, height: 704)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let master = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
                #expect((master.enclosingScrollView?.contentView.bounds.height ?? 0) >= 400)
                if ["normal", "expanded", "long", "ignored", "personal", "manual", "busy", "disconnected"].contains(fixture) {
                    let masterScroll = try #require(master.enclosingScrollView)
                    let detailScroll = try #require(nativeViews(in: host).compactMap { $0 as? NSScrollView }.first { $0 !== masterScroll })
                    let listBottom = masterScroll.convert(masterScroll.bounds, to: host).maxY
                    let detailBottom = detailScroll.convert(detailScroll.bounds, to: host).maxY
                    #expect(abs(listBottom - detailBottom) <= 1, "Both panes must end at the same action-footer boundary")
                }
                if fixture == "locations" || fixture == "selected" {
                    let targets = try #require(nativeViews(in: host).compactMap { $0 as? NativeFileTableView }.first)
                    #expect(targets.numberOfRows == 80)
                    #expect((targets.enclosingScrollView?.contentView.bounds.height ?? 0) >= 200)
                    print("CLEANUP_LAYOUT \(fixture) \(appearance) master=\(master.visibleRect.height) locations=\(targets.visibleRect.height) rows=\(targets.numberOfRows)")
                }
                if fixture == "selected" {
                    let labels = try RenderedViewText.frames(in: host, labels: ["Review all 2", "Review whole item", "outside filter", "Show selected", "Clear"])
                    #expect(labels["Review all 2"] != nil)
                    #expect(labels["Review whole item"] == nil, "Only one remove action shows while items are selected")
                    #expect(labels["outside filter"] != nil)
                    #expect(labels["Show selected"] != nil)
                    #expect(labels["Clear"] != nil)
                }
                if fixture == "checked" {
                    #expect(master.numberOfRows == 2)
                    let labels = ["Your selection", "Archive Studio previews", "Downloaded installers", "Back to filters", "Review selected", "What happens"]
                    let frames = try RenderedViewText.frames(in: host, labels: labels + ["Guidance only"])
                    for label in labels { #expect(frames[label] != nil, "\(label) · \(appearance)") }
                    #expect(frames["Guidance only"] == nil)
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let data = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-\(fixture)-\(appearance).png"))
                }
            }
        }
    }

    private func nativeViews(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap { nativeViews(in: $0) } }

    @Test func locationLoadingFailureAndEmptyStatesKeepTheNativeListArea() throws {
        let targets = CleanupWorkspaceFixture.findings()[0].targets
        let phases: [(String, FindingLocationsPhase)] = [
            ("loading", .loading(targets)), ("failed", .failed(targets, "The locations couldn’t be prepared. Try again.")),
            ("no-matches", .ready([])), ("empty-locations", .ready([]))
        ]
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (name, phase) in phases {
                let panel = FindingLocationsPanel(phase: phase, total: name == "empty-locations" ? 0 : targets.count, contextKey: "fixture",
                    scopes: [.all], scope: .constant(.all),
                    query: .constant(name == "no-matches" ? "missing" : ""), byName: .constant(false), reveal: { _ in }, retry: {})
                let host = NSHostingView(rootView: panel.frame(width: 690, height: 360).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = NSRect(x: 0, y: 0, width: 690, height: 360)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let table = try #require(nativeViews(in: host).compactMap { $0 as? NativeFileTableView }.first)
                #expect(table.numberOfRows == phase.rows.count)
                #expect(table.isEnabled == phase.isReady)
                #expect((table.enclosingScrollView?.contentView.bounds.height ?? 0) >= 240)
                print("CLEANUP_LOCATION_STATE \(name) \(appearance) listHeight=\(table.visibleRect.height) rows=\(table.numberOfRows) interactive=\(table.isEnabled)")
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let data = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-locations-\(name)-\(appearance).png"))
                }
            }
        }
    }
}
