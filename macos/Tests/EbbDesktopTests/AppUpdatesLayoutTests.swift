import AppKit
import EbbCore
@testable import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct AppUpdatesLayoutTests {
    @Test func appUpdateWorkspaceKeepsListGeometryAcrossItsNativeStates() async throws {
        for width in [900.0, 1112.0] {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                var frame: CGRect?
                for variant in ["initial", "cancelledRead", "updates", "long", "empty", "preparing", "running", "failed", "verification", "demo", "managed"] {
                    let inventory = try AppUpdateFixture.inventory(count: variant == "empty" ? 0 : 30, long: variant == "long"), gate = ReviewResponseGate(endpoint: "held")
                    let catalog = BrewState(read: {
                        if variant == "cancelledRead" { throw CancellationError() }
                        return inventory
                    }, prepare: { package in if variant == "preparing" { await gate.pause("held") }; return BrewReview(executable: inventory.executable, package: package) }, perform: { _ in
                        if variant == "running" { await gate.pause("held") }
                        if variant == "failed" { throw BrewError.commandFailed(7, "Owned package failure") }
                        if variant == "verification" { throw BrewError.followUpFailed("Owned inventory read failed.") }
                        return inventory
                    })
                    let store = BrewFixture.store(catalog, demo: variant == "demo"); store.showAppsPage(.updates)
                    if variant != "initial" { await catalog.read() }
                    if variant == "managed" { store.appUpdates.filter = .managed }
                    var work: Task<Void, Never>?
                    if variant == "preparing" { work = Task { await catalog.prepare(nil) }; await gate.waitUntilHeld() }
                    if variant == "running" || variant == "failed" {
                        await catalog.prepare(nil); let review = try #require(catalog.review)
                        if variant == "running" { work = Task { await catalog.perform(review) }; await gate.waitUntilHeld() } else { await catalog.perform(review) }
                    }
                    if variant == "verification" {
                        let package = try #require(inventory.packages.first { $0.canUpgrade })
                        await catalog.prepare(package)
                        await catalog.perform(try #require(catalog.review))
                    }
                    let host = NSHostingView(rootView: InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])).frame(width: width, height: 704).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame = CGRect(x: 0, y: 0, width: width, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                    do {
                        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                        let table = SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "brew" }
                        if !store.appUpdates.hasInventory {
                            #expect(table == nil)
                            let labels = ["Installed on this Mac", "Available updates", "Read installed versions", "Check for updates"]
                            let content = host.bounds.insetBy(dx: 22, dy: 160)
                            let painted = try RenderedViewText.frames(in: host, labels: labels, region: content)
                            for label in labels { #expect(painted[label] != nil, "Missing ‘\(label)’ in \(variant) at \(width) pt (\(appearance))") }
                            let left = try #require(painted["Read installed versions"])
                            let right = try #require(painted["Check for updates"])
                            #expect(left.maxX < right.minX && abs(left.midY - right.midY) <= 2)
                        } else {
                            let table = try #require(table), scroll = try #require(table.enclosingScrollView)
                            let next = host.convert(scroll.bounds, from: scroll)
                            if let frame { #expect(frame == next) } else { frame = next }
                            #expect(next.height >= 340 && table.numberOfRows == store.appUpdates.listing.count)
                        }
                        if variant == "verification" {
                            let labels = ["Result needs verification", "Command finished. Recheck installed packages.", "Verify result"]
                            let painted = try RenderedViewText.frames(in: host, labels: labels)
                            for label in labels { #expect(painted[label] != nil) }
                        }
                        if variant == "cancelledRead" {
                            let label = "Stopped reading Homebrew"
                            #expect(try RenderedViewText.frames(in: host, labels: [label])[label] != nil)
                        }
                        if let directory = ProcessInfo.processInfo.environment["EBB_APP_UPDATES_QA_RENDER_DIR"] {
                            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                            let png = try #require(bitmap.representation(using: .png, properties: [:])); try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                            try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-updates-\(variant)-\(appearance)-\(Int(width)).png"))
                        }
                    } catch { window.contentView = nil; catalog.requestStop(); await gate.release(); await work?.value; throw error }
                    window.contentView = nil; catalog.requestStop(); await gate.release(); await work?.value
                }
            }
        }
    }

    @Test func appUpdateScopesShowTheExactReasonAndRetainTheInspectedApp() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let inventory = try AppUpdateFixture.inventory(count: 12, metadata: [
                3: ["pinned": true], 6: ["sha256": "no_check"], 9: ["version": "latest"],
            ])
            let catalog = AppUpdateFixture.catalog(inventory), store = BrewFixture.store(catalog)
            store.showAppsPage(.updates)
            await catalog.read()
            let updates = store.appUpdates
            #expect(updates.reportedCount == 3 && updates.updateCounts?[.reviewable] == 1 && updates.updateCounts?[.needsAttention] == 2)
            updates.showUpdates(.needsAttention)
            #expect(updates.listing.map(\.token) == ["studio-3", "studio-6"])
            let target = try #require(updates.listing.last)
            updates.selectedID = target.id
            let view = InstalledAppsView(store: store, activity: AppActivity(runningPaths: []))
                .font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 900, height: 704))
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
            let table = try #require(SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "brew" })
            let scroll = try #require(table.enclosingScrollView)
            let frame = host.convert(scroll.bounds, from: scroll)
            let blocked = try #require(table.view(atColumn: 0, row: 1, makeIfNecessary: false) as? BrewPackageCell)
            #expect(blocked.status.stringValue == "Checksum missing" && blocked.status.textColor == EbbTheme.nativeWarning)
            let scopeArea = CGRect(x: frame.minX, y: host.isFlipped ? frame.minY - 54 : frame.maxY, width: frame.width, height: 54)
            let scopes = ["Reported", "Reviewable", "Needs attention"]
            let scopeLabels = try RenderedViewText.frames(in: host, labels: scopes, region: scopeArea)
            for scope in scopes { #expect(scopeLabels[scope] != nil) }
            let inspector = CGRect(x: frame.maxX, y: 82, width: host.bounds.width - frame.maxX, height: host.bounds.height - 164)
            let reasons = ["Checksum missing", "published SHA-256 checksum", "Full versions", "Studio-6.app"]
            let decision = try RenderedViewText.frames(in: host, labels: reasons + ["Review update"], region: inspector)
            for reason in reasons { #expect(decision[reason] != nil) }
            #expect(decision["Review update"] == nil)
            #expect(try RenderedViewText.frames(in: host, labels: ["Find an app"])["Find an app"] != nil)
            try render(host, name: "app-updates-needs-attention-\(appearance)")

            updates.showUpdates(.reviewable)
            host.layoutSubtreeIfNeeded()
            #expect(host.convert(scroll.bounds, from: scroll) == frame)
            #expect(updates.selected?.id == target.id && updates.selectedOutsideResults)
            let ownUpdater = try #require(updates.listing.first)
            updates.selectedID = ownUpdater.id
            host.layoutSubtreeIfNeeded()
            #expect(ownUpdater.selfUpdating && ownUpdater.canUpgrade)
            let ownUpdaterStatus = BrewPackageStatus(ownUpdater, activity: nil)
            #expect(ownUpdaterStatus.title == "Update reported · own updater" && ownUpdaterStatus.color == EbbTheme.nativeTide)
        }
    }

    @Test func updateProgressKeepsItsTargetAndStopsOnlyTheResultCheck() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let executable = BrewInstallation.appleSilicon.executable
            let inventory = try AppUpdateFixture.inventory(count: 12, long: true, executable: executable)
            let updated = try AppUpdateFixture.inventory(count: 12, long: true, updated: [0], executable: executable)
            let phases: [BrewExecutionPhase] = [.validating, .applying, .checkingInventory]
            let gates = phases.map { _ in ReviewResponseGate(endpoint: "phase") }
            var reads = 0
            var runs = 0
            let catalog = BrewState(read: {
                reads += 1
                return reads == 1 ? inventory : updated
            }, prepare: { BrewReview(executable: executable, package: $0) }, performWithProgress: { _, report in
                runs += 1
                for (phase, gate) in zip(phases, gates) {
                    await report(phase)
                    await gate.pause("phase")
                    try Task.checkCancellation()
                }
                return updated
            })
            let store = BrewFixture.store(catalog)
            store.showAppsPage(.updates)
            await catalog.read()
            let target = try #require(store.appUpdates.listing.first { $0.token == "studio-0" })
            store.appUpdates.selectedID = target.id
            let view = InstalledAppsView(store: store, activity: AppActivity(runningPaths: []))
                .font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 900, height: 704),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let table = try #require(SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "brew" })
            let scroll = try #require(table.enclosingScrollView)
            let frame = host.convert(scroll.bounds, from: scroll)
            await catalog.prepare(target)
            let review = try #require(catalog.review)
            let work = Task { await catalog.perform(review) }
            let steps = ["Check setup", "Run command", "Verify result"]
            let headings = ["Checking setup", "Updating", "Verifying result"]
            var stopMidY: CGFloat?
            do {
                for index in phases.indices {
                    await gates[index].waitUntilHeld()
                    host.layoutSubtreeIfNeeded()
                    let stop = phases[index] == .checkingInventory ? "Stop check" : "Stop"
                    let painted = try RenderedViewText.frames(in: host, labels: steps + [headings[index], stop])
                    for label in steps + [headings[index], stop] { #expect(painted[label] != nil) }
                    if let stopFrame = painted[stop] {
                        if let stopMidY { #expect(abs(stopFrame.midY - stopMidY) <= 3) }
                        else { stopMidY = stopFrame.midY }
                    }
                    #expect(catalog.phase == phases[index] && catalog.inventory == inventory)
                    #expect(host.convert(scroll.bounds, from: scroll) == frame)
                    try render(host, name: "app-updates-phase-\(index)-\(appearance)")
                    if phases[index] == .checkingInventory {
                        catalog.requestStop()
                        host.layoutSubtreeIfNeeded()
                        let stopping = try RenderedViewText.frames(in: host, labels: ["Stopping verification", "The command finished"])
                        #expect(stopping.count == 2)
                    }
                    await gates[index].release()
                }
            } catch {
                catalog.requestStop()
                for gate in gates { await gate.release() }
                await work.value
                throw error
            }
            await work.value
            #expect(catalog.needsResultVerification && catalog.packageActivity?.title == "Verification stopped")
            #expect(catalog.operationPackage?.id == target.id && catalog.inventory == inventory)
            #expect(host.convert(scroll.bounds, from: scroll) == frame)
            await catalog.read()
            #expect(reads == 2 && runs == 1 && catalog.resultConfirmed == true)
            #expect(catalog.inventory == updated && store.appUpdates.selected?.id == target.id)
            #expect(SourcesFixture.views(host).contains { $0 === table } && host.convert(scroll.bounds, from: scroll) == frame)
        }
    }

    @Test func returningToAnEarlierAppShowsItsOwnResultAfterAnotherUpdate() async throws {
        let executable = BrewInstallation.appleSilicon.executable
        var inventory = try AppUpdateFixture.inventory(count: 12, executable: executable)
        var updated: Set<Int> = []
        let catalog = BrewState(read: { inventory }, prepare: { BrewReview(executable: executable, package: $0) }, perform: { review in
            let target = try #require(review.package)
            if target.token == "studio-3" { updated.insert(3) }
            inventory = try AppUpdateFixture.inventory(count: 12, updated: updated, executable: executable)
            return inventory
        })
        let store = BrewFixture.store(catalog)
        await catalog.read()
        for token in ["studio-3", "studio-6"] {
            let app = try #require(store.appUpdates.listing.first { $0.token == token })
            await catalog.prepare(app)
            await catalog.perform(try #require(catalog.review))
        }
        await catalog.read()
        let first = try #require(store.appUpdates.installedPackage("cask:studio-3"))
        #expect(catalog.lastAppPackageChange?.package.token == "studio-6" && catalog.lastAppPackageChange?.heading == "Version unchanged")
        #expect(catalog.recentChange(for: first.id)?.heading == "Updated")
        store.showAppsPage(.library)
        store.showAppsPage(.updates)
        store.appUpdates.show(first.id)
        let (host, window) = AppLibraryFixture.mount(AppUpdatesView(store: store).environment(\.colorScheme, .light),
            size: CGSize(width: 900, height: 600), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = [first.name, "Last result", "Updated", "Latest app change", "Studio 0006"]
        let painted = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        for label in labels { #expect(painted[label] != nil, "Missing \(label)") }
        try render(host, name: "app-updates-return-to-earlier-app")
    }

    @Test func unmatchedAppSearchOffersRecoveryWithinItsCurrentScope() async throws {
        let catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory(count: 12))
        let store = BrewFixture.store(catalog)
        store.showAppsPage(.updates)
        await catalog.read()
        let state = store.appUpdates
        state.query = "studio-4" // Installed, but already current.
        let (host, window) = AppLibraryFixture.mount(AppUpdatesView(store: store).environment(\.colorScheme, .light),
            size: CGSize(width: 900, height: 600), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["No matching updates", "Search all managed apps", "Clear search"]
        let filtered = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        for label in labels { #expect(filtered[label] != nil, "Missing \(label)") }
        try render(host, name: "app-updates-search-outside-scope")
        state.filter = .managed
        #expect(state.query == "studio-4" && state.selected?.token == "studio-4")
        state.query = "no-such-package"
        host.layoutSubtreeIfNeeded()
        let managed = try RenderedViewText.frames(in: host, labels: ["Clear search", "No matching managed apps"])
        #expect(managed.count == 2)
        state.query = ""
        #expect(state.filter == .managed && state.listing.count == 12)
    }

    @Test func verifiedAppStaysReadableWhenItLeavesTheFilteredNativeList() async throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let executable = BrewInstallation.appleSilicon.executable
            let initial = try AppUpdateFixture.inventory(count: 12, executable: executable)
            let updated = try AppUpdateFixture.inventory(count: 12, updated: [3], executable: executable)
            var inventory = initial
            let catalog = BrewState(read: { inventory }, prepare: { BrewReview(executable: executable, package: $0) }, perform: { _ in
                inventory = updated
                return updated
            })
            let store = BrewFixture.store(catalog); store.showAppsPage(.updates)
            await catalog.read()
            let target = try #require(store.appUpdates.listing.first { $0.token == "studio-3" })
            store.appUpdates.query = "studio-3"
            store.appUpdates.selectedID = target.id
            let view = InstalledAppsView(store: store, activity: AppActivity(runningPaths: []))
                .font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 900, height: 704))
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
            let table = try #require(SourcesFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.tableColumns.first?.identifier.rawValue == "brew" })
            let scroll = try #require(table.enclosingScrollView)
            let frame = host.convert(scroll.bounds, from: scroll)
            #expect(table.numberOfRows == 1)

            await catalog.prepare(target)
            await catalog.perform(try #require(catalog.review))
            host.layoutSubtreeIfNeeded()
            #expect(SourcesFixture.views(host).contains { $0 === table })
            #expect(host.convert(scroll.bounds, from: scroll) == frame)
            #expect(table.numberOfRows == 0 && store.appUpdates.selected?.id == target.id)
            let labels = ["Open app is outside this list", "Show in list", "Installed version verified", "2.0.0", target.name]
            let painted = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { #expect(painted[label] != nil) }
            try render(host, name: "app-updates-retained-result-\(appearance)")

            let result = try #require(catalog.lastAppPackageChange)
            await catalog.read()
            store.appUpdates.query = "studio-6"
            host.layoutSubtreeIfNeeded()
            let footerLabels = ["Latest app change", target.name, "Other packages", "Open App Store"]
            let footer = try RenderedViewText.frames(in: host, labels: footerLabels)
            for label in footerLabels { #expect(footer[label] != nil) }
            let currentCell = try #require(table.view(atColumn: 0, row: 0, makeIfNecessary: false) as? BrewPackageCell)
            #expect(currentCell.installedVersion.stringValue == "1.0.0" && currentCell.catalogVersion.stringValue == "2.0.0")
            #expect(currentCell.toolTip?.contains("App version reported by Homebrew: 1.1.0") == true)
            let versionLabels = ["Installed through Homebrew", "Version in catalog", "App version reported by Homebrew", "1.0.0", "1.1.0", "2.0.0"]
            let inspector = CGRect(x: frame.maxX, y: 0, width: host.bounds.width - frame.maxX, height: host.bounds.height)
            let renderedVersions = try RenderedViewText.frames(in: host, labels: versionLabels, region: inspector)
            for label in versionLabels { #expect(renderedVersions[label] != nil) }
            let rowVersions = ["1.0.0", "2.0.0"]
            let renderedRow = try RenderedViewText.frames(in: host, labels: rowVersions, region: frame)
            for label in rowVersions { #expect(renderedRow[label] != nil) }
            try render(host, name: "app-updates-last-result-\(appearance)")
            let context = store.appUpdates.listContext
            store.showAppPackageChange(result)
            host.layoutSubtreeIfNeeded()
            #expect(store.appUpdates.selected?.id == target.id && store.appUpdates.selected?.installed == ["2.0.0"])
            #expect(store.appUpdates.query == "studio-6" && store.appUpdates.listContext == context)
            #expect(host.convert(scroll.bounds, from: scroll) == frame && SourcesFixture.views(host).contains { $0 === table })
        }
    }

    @Test func packageVersionRowKeepsBothSidesAndRetiresMissingTargetsOnReuse() throws {
        let installed = "2026.10.23,arm64-beta.enterprise.stable.231119.124233.4-fc7ec7e6de7c42eb"
        let available = "2026.11.27,arm64-beta.enterprise.stable.271145.130021.8-23d532b478f07111"
        let cask: [String: Any] = ["token": "owned", "name": ["Đặng Studio 東京"], "installed": installed, "version": available,
            "outdated": true, "bundle_short_version": "11.2.0", "pinned": false, "disabled": false,
            "sha256": String(repeating: "a", count: 64), "artifacts": [["app": ["Owned.app"], "target": "/owned/Owned.app"]]]
        func package(overriding overrides: [String: Any]) throws -> BrewPackage {
            let body = try JSONSerialization.data(withJSONObject: ["formulae": [], "casks": [cask.merging(overrides) { _, added in added }]])
            return try #require(BrewInventory.decode(body, executable: "/owned/brew").packages.first)
        }
        let cell = BrewPackageCell(frame: CGRect(x: 0, y: 0, width: 245, height: 76))
        defer { cell.appIcon.detach() }
        let update = try package(overriding: [:])
        cell.configure(update)
        cell.layoutSubtreeIfNeeded()
        #expect(cell.installedVersion.stringValue == installed && cell.catalogVersion.stringValue == available)
        #expect(!cell.versionDirection.isHidden && cell.versionDirection.frame.width == 20)
        #expect(cell.installedVersion.frame.width >= 75 && cell.catalogVersion.frame.width >= 75)
        #expect(cell.installedVersion.frame.maxX == cell.versionDirection.frame.minX)
        #expect(cell.versionDirection.frame.maxX == cell.catalogVersion.frame.minX && cell.catalogVersion.frame.maxX <= cell.bounds.maxX)
        #expect(cell.toolTip?.contains(installed) == true && cell.toolTip?.contains(available) == true)
        #expect(cell.toolTip?.contains("App version reported by Homebrew: 11.2.0") == true)
        cell.updateStatus(for: update, activity: BrewPackageActivity(packageID: update.id, title: "Updating", needsAttention: false))
        #expect(cell.toolTip?.hasSuffix(" · Updating") == true && cell.toolTip?.contains(available) == true)

        for unknown in ["", "latest"] {
            let package = try package(overriding: ["version": unknown, "bundle_short_version": ""])
            cell.configure(package)
            cell.layoutSubtreeIfNeeded()
            #expect(!package.canUpgrade && cell.catalogVersion.isHidden && cell.versionDirection.isHidden)
            #expect(cell.installedVersion.stringValue == installed && cell.installedVersion.frame.width == cell.bounds.width - 64)
            #expect(cell.toolTip?.contains("Version in catalog: " + (unknown.isEmpty ? "Not reported" : unknown)) == true)
            #expect(cell.toolTip?.contains("App version reported by Homebrew") == false)
        }
    }

    @Test func matchedLibraryActionsAndAppCheckReviewRemainReadable() async throws {
        let inventory = try AppUpdateFixture.inventory(), catalog = AppUpdateFixture.catalog(try AppUpdateFixture.inventory())
        await catalog.read()
        let store = BrewFixture.store(catalog); store.showAppsPage(.library)
        store.apps = [InstalledApp(name: "Studio workspace", bundleId: "com.example.owned-studio", version: "1.0.0", path: "/owned/Apps/Studio-0.app", bytes: 100_000_000, alloc: 100_000_000, apple: false, rootOwned: false, executable: "Studio", leftovers: [Target(path: "/owned/Library/Caches/studio", bytes: 4096, alloc: 4096)], leftoverBytes: 4096)]
        store.supportsAppRemovalSelection = true
        #expect(store.appUpdates.package(at: store.apps[0].path)?.canUpgrade == true)
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for width in [900.0, 1112.0] {
                let host = NSHostingView(rootView: InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])).frame(width: width, height: 704).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = CGRect(x: 0, y: 0, width: width, height: 704)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                try render(host, name: "app-updates-library-link-\(name)-\(Int(width))")
            }
            let review = BrewReview(executable: inventory.executable, package: nil)
            let host = NSHostingView(rootView: BrewReviewView(review: review, allowed: true, context: .applications, run: {}).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
            host.frame.size = host.fittingSize
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
            #expect(host.bounds.width == 550 && host.bounds.height < 400)
            try render(host, name: "app-updates-check-review-\(name)")
        }
    }

    @Test func libraryLinkChangesToDetailsWhileAResultNeedsVerification() async throws {
        let inventory = try AppUpdateFixture.inventory(count: 12, executable: BrewInstallation.appleSilicon.executable)
        let catalog = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in
            throw BrewError.followUpFailed("Owned inventory read failed")
        })
        let store = BrewFixture.store(catalog)
        store.showAppsPage(.library)
        await catalog.read()
        let target = try #require(store.appUpdates.package(at: "/owned/Apps/Studio-3.app"))
        let (host, window) = AppLibraryFixture.mount(AppUpdateLink(store: store, path: "/owned/Apps/Studio-3.app"), size: CGSize(width: 360, height: 100))
        defer { window.contentView = nil }
        let labels = ["Review update", "Homebrew details"]
        let ready = try RenderedViewText.frames(in: host, labels: labels)
        #expect(ready["Review update"] != nil && ready["Homebrew details"] == nil)
        await catalog.prepare(target)
        await catalog.perform(try #require(catalog.review))
        #expect(catalog.needsResultVerification && store.appUpdates.installedPackage(target.id) == target)
        let needsRead = try RenderedViewText.frames(in: host, labels: labels)
        #expect(needsRead["Homebrew details"] != nil && needsRead["Review update"] == nil)
    }

    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_APP_UPDATES_QA_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:])); try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
