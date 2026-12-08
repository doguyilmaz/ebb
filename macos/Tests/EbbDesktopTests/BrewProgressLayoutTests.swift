import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BrewProgressLayoutTests: XCTestCase {
    func testPartialRemovalShowsTheFreshInventoryAndExactPackage() async throws {
        let initial = try BrewFixture.inventoryData(count: 60, firstVersions: ["0.9.0", "1.0.0"])
        let observed = try BrewFixture.inventoryData(count: 60, firstVersions: ["1.0.0"])
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let executor = PartialRemovalExecutor(initial: initial, observed: observed)
            let service = BrewService(executable: BrewInstallation.appleSilicon.executable, home: "/owned/home",
                                      execute: executor.run, installations: { [.appleSilicon] })
            let suite = "ebb.brew.partial-removal." + UUID().uuidString
            let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { preferences.removePersistentDomain(forName: suite) }
            let state = BrewState(service: service, preferences: preferences)
            let store = BrewFixture.store(state)
            await state.read()
            let target = try XCTUnwrap(state.inventory?.packages.first { $0.token == "studio/tools/tool-0" })
            XCTAssertEqual(target.installed, ["0.9.0", "1.0.0"])
            state.selectedID = target.id
            let (host, window) = AppLibraryFixture.mount(
                BrewView(store: store).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme)
                    .background(EbbTheme.paper), size: CGSize(width: 900, height: 704),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileScrollView }.first)
            let frame = scroll.convert(scroll.bounds, to: host)

            await state.prepare(.remove, for: target)
            await state.perform(try XCTUnwrap(state.review))
            host.layoutSubtreeIfNeeded()
            try capture(host, name: "brew-partial-removal-\(appearance)")
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === scroll })
            XCTAssertEqual(state.selected?.id, target.id)
            XCTAssertEqual(state.selected?.installed, ["1.0.0"])
            XCTAssertEqual(state.packageActivity?.title, "Some versions remain")
            XCTAssertEqual(state.resultConfirmed, false)
            XCTAssertNil(state.error)
            XCTAssertFalse(state.needsResultVerification)
            XCTAssertEqual(state.lastPackageChange?.package.id, target.id)
            XCTAssertEqual(state.lastPackageChange?.needsAttention, true)
            let calls = await executor.calls
            XCTAssertEqual(calls.filter { $0 == ["info", "--json=v2", "--installed"] }.count, 2)
            XCTAssertEqual(calls.filter { $0.first == "uninstall" && !$0.contains("--dry-run") }.count, 1)
            let y = host.isFlipped ? 78.0 : host.bounds.height - 140
            let labels = ["Some versions remain", "Still installed", "1.0.0", target.name]
            let frames = try RenderedViewText.frames(in: host, labels: labels,
                region: CGRect(x: 0, y: y, width: 900, height: 62))
            for label in labels { XCTAssertNotNil(frames[label], "\(appearance) · \(label)") }
            state.selectedID = try XCTUnwrap(state.listing.first { $0.id != target.id }).id
            host.layoutSubtreeIfNeeded()
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["View package"],
                region: CGRect(x: 0, y: y, width: 900, height: 62))["View package"])
            state.showOperationPackage(target.id)
            let remaining = try XCTUnwrap(state.selected)
            XCTAssertEqual(remaining.installed, ["1.0.0"])
            await state.prepare(.remove, for: remaining)
            XCTAssertEqual(state.review?.package?.installed, ["1.0.0"])
            state.cancelReview()
        }
    }

    private actor PartialRemovalExecutor {
        let initial: Data
        let observed: Data
        private(set) var calls: [[String]] = []
        private var finished = false

        init(initial: Data, observed: Data) { self.initial = initial; self.observed = observed }

        func run(_ executable: String, _ arguments: [String], _ environment: [String: String], _ timeout: Double) async throws -> OwnedProcessOutput {
            calls.append(arguments)
            let output: Data
            switch arguments.first {
            case "info": output = finished ? observed : initial
            case "uses": output = Data()
            case "uninstall" where arguments.contains("--dry-run"):
                output = Data("Would uninstall tool-0000 0.9.0 and 1.0.0".utf8)
            case "uninstall": finished = true; output = Data()
            default: throw BrewError.invalidInventory
            }
            return OwnedProcessOutput(status: 0, output: output, diagnostic: "")
        }
    }

    func testSameWorkspaceKeepsItsListDuringRealPhaseChangesAndFollowUpFailure() async throws {
        for (width, long) in [(900.0, false), (900.0, true), (1112.0, false)] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let inventory = try BrewFixture.inventory(count: 60, long: long)
                let updated = try BrewFixture.inventory(count: 60, long: long, firstVersions: ["2.0.0"])
                let fixture = "\(name)-\(Int(width))" + (long ? "-long" : "")
                let gates = (0..<3).map { _ in ReviewResponseGate(endpoint: "phase") }
                var reads = 0
                let state = BrewState(read: {
                    reads += 1
                    return reads == 1 ? inventory : updated
                }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, performWithProgress: { _, progress in
                    for (index, phase) in [BrewExecutionPhase.validating, .applying, .checkingInventory].enumerated() {
                        await progress(phase); await gates[index].pause("phase")
                    }
                    throw BrewError.followUpFailed("Owned inventory read failed.")
                })
                let store = BrewFixture.store(state); await state.read()
                let package = try XCTUnwrap(state.listing.first { $0.canUpgrade && (!long || $0.name.count > 100) })
                state.selectedID = package.id
                let (host, window) = AppLibraryFixture.mount(BrewView(store: store).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper), size: CGSize(width: width, height: 704))
                window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
                let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileScrollView }.first)
                let table = try XCTUnwrap(scroll.documentView as? NSTableView)
                let frame = host.convert(scroll.bounds, from: scroll)
                let row = try XCTUnwrap(state.listing.firstIndex { $0.id == package.id })
                let neighbor = try XCTUnwrap(state.listing.firstIndex { $0.id != package.id })
                let targetCell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: false) as? BrewPackageCell)
                let neighborCell = try XCTUnwrap(table.view(atColumn: 0, row: neighbor, makeIfNecessary: false) as? BrewPackageCell)
                let neighborStatus = neighborCell.status.stringValue
                let position = scroll.documentVisibleRect
                try capture(host, name: "brew-progress-idle-\(fixture)")
                await state.prepare(package); let review = try XCTUnwrap(state.review)
                let task = Task { await state.perform(review) }
                do {
                    let steps = ["Check setup", "Run command", "Verify result", "Stop"]
                    let captions = ["Checking the package and setup", "Updating to 2.0.0", "Showing the previous inventory"]
                    for (index, label) in ["Checking setup", "Updating", "Verifying result"].enumerated() {
                        await gates[index].waitUntilHeld(); host.layoutSubtreeIfNeeded()
                        XCTAssertEqual(host.convert(scroll.bounds, from: scroll), frame)
                        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
                        XCTAssertEqual(table.numberOfRows, state.listing.count)
                        XCTAssertTrue(table.view(atColumn: 0, row: row, makeIfNecessary: false) === targetCell)
                        XCTAssertTrue(table.view(atColumn: 0, row: neighbor, makeIfNecessary: false) === neighborCell)
                        XCTAssertEqual(targetCell.status.stringValue, label)
                        XCTAssertTrue(targetCell.toolTip?.hasSuffix(" · " + label) == true)
                        XCTAssertEqual(neighborCell.status.stringValue, neighborStatus)
                        XCTAssertEqual(scroll.documentVisibleRect, position)
                        XCTAssertEqual(state.inventoryShowsEarlierRead, index > 0)
                        if index == 1 {
                            XCTAssertEqual(state.statusDetail, "Updating to 2.0.0 · Installed " + package.installed.joined(separator: ", "))
                        }
                        let caption = captions[index]
                        let identity = long ? "archive" : package.name
                        XCTAssertTrue(state.statusTitle.contains(package.name), "The help and accessibility label include the full name")
                        let statusY = host.isFlipped ? 78.0 : host.bounds.height - 140
                        let message = CGRect(x: 0, y: statusY, width: width - 475, height: 62)
                        let track = CGRect(x: width - 480, y: statusY, width: 480, height: 62)
                        let painted = try RenderedViewText.frames(in: host, labels: [label, caption, identity], region: message)
                        XCTAssertNotNil(painted[label], "Visible phase: \(label), \(name), \(width)")
                        XCTAssertNotNil(painted[caption], "Visible status detail: \(caption), \(name), \(width)")
                        XCTAssertNotNil(painted[identity], "Visible package identity, \(fixture)")
                        let trackText = try RenderedViewText.frames(in: host, labels: steps, region: track)
                        let frames = try steps.map { try XCTUnwrap(trackText[$0], "\($0), \(name), \(width)") }
                        for (left, right) in zip(frames, frames.dropFirst()) { XCTAssertLessThan(left.maxX, right.minX) }
                        let target = try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["opt/homebrew"], region: track)["opt/homebrew"])
                        XCTAssertLessThan(target.maxX, frames[3].minX)
                        if index == 1 {
                            let other = try XCTUnwrap(state.listing.first { $0.id != package.id })
                            let progressBounds = frames.dropFirst().reduce(frames[0]) { $0.union($1) }.insetBy(dx: -2, dy: -3)
                            let topRect = host.isFlipped ? progressBounds :
                                CGRect(x: progressBounds.minX, y: host.bounds.height - progressBounds.maxY,
                                       width: progressBounds.width, height: progressBounds.height)
                            let before = try pixels(in: host, topRect: topRect)
                            state.selectedID = other.id
                            host.layoutSubtreeIfNeeded()
                            XCTAssertEqual(targetCell.status.stringValue, "Updating")
                            XCTAssertEqual(neighborCell.status.stringValue, neighborStatus)
                            let whileBrowsing = try RenderedViewText.frames(in: host, labels: [label, caption, identity, "View package"], region: message)
                            XCTAssertNotNil(whileBrowsing[label])
                            XCTAssertNotNil(whileBrowsing[caption])
                            XCTAssertNotNil(whileBrowsing[identity], "Package stays identifiable when the link appears, \(fixture)")
                            let link = try XCTUnwrap(whileBrowsing["View package"], fixture)
                            XCTAssertLessThan(link.maxX, frames[0].minX)
                            XCTAssertTrue(try pixels(in: host, topRect: topRect) == before,
                                          "The steps and Stop stay anchored when the package link appears")
                            try capture(host, name: "brew-progress-other-package-\(fixture)")
                            state.selectedID = package.id
                            host.layoutSubtreeIfNeeded()
                        }
                        try capture(host, name: "brew-progress-\(index)-\(fixture)")
                        await gates[index].release()
                    }
                    await task.value; host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(host.convert(scroll.bounds, from: scroll), frame)
                    XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
                    XCTAssertTrue(state.statusTitle.hasPrefix(package.name))
                    XCTAssertEqual(targetCell.status.stringValue, "Result needs verification")
                    let labels = ["Result needs verification", "Recheck installed packages", "Verify result", "Details"]
                    let visible = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertNotNil(visible[label], "Failure feedback: \(label)") }
                    XCTAssertNil(try RenderedViewText.frames(in: host, labels: ["Run command"])["Run command"])
                    try capture(host, name: "brew-progress-follow-up-\(fixture)")

                    let other = try XCTUnwrap(state.listing.first { $0.id != package.id })
                    state.selectedID = other.id
                    await state.read(); host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(host.convert(scroll.bounds, from: scroll), frame)
                    XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
                    XCTAssertEqual(state.selected?.id, other.id)
                    XCTAssertEqual(state.operationPackage?.id, package.id)
                    let statusY = host.isFlipped ? 78.0 : host.bounds.height - 140
                    let status = CGRect(x: 0, y: statusY, width: width, height: 62)
                    let successLabels = ["Updated", long ? "archive" : package.name, "Installed version verified", "2.0.0", "View package"]
                    let success = try RenderedViewText.frames(in: host, labels: successLabels, region: status)
                    for label in successLabels { XCTAssertNotNil(success[label], "Verified result: \(label), \(fixture)") }
                    try capture(host, name: "brew-progress-verified-\(fixture)")
                } catch {
                    state.requestStop(); for gate in gates { await gate.release() }; await task.value
                    window.contentView = nil; throw error
                }
                window.contentView = nil
            }
        }
    }
    func testResultRemainsVisibleAwayFromHomebrewAndReturningAcknowledgesIt() async throws {
        let inventory = try BrewFixture.inventory()
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in throw BrewError.followUpFailed("Owned read failure") })
        let store = BrewFixture.store(state); store.section = .settings
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store), size: CGSize(width: 1280, height: 740))
        defer { window.contentView = nil }
        await state.read(); await state.prepare(nil); let review = try XCTUnwrap(state.review)
        await state.perform(review); host.layoutSubtreeIfNeeded()
        XCTAssertTrue(state.hasUnreadResult)
        let footer = CGRect(x: 0, y: host.isFlipped ? 704 : 0, width: 1280, height: 36)
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Homebrew finished"], region: footer)["Homebrew finished"])
        try capture(host, name: "brew-progress-away-result")
        store.section = .homebrew; host.layoutSubtreeIfNeeded()
        _ = try RenderedViewText.frames(in: host, labels: ["Homebrew finished"])
        XCTAssertFalse(state.hasUnreadResult)
        store.section = .settings; host.layoutSubtreeIfNeeded()
        XCTAssertNil(try RenderedViewText.frames(in: host, labels: ["Homebrew finished"], region: footer)["Homebrew finished"])
    }

    func testCompletedPackageRemainsTheStatusTargetAfterClosingAnotherReview() async throws {
        let initial = try BrewFixture.inventory(count: 12)
        let updated = try BrewFixture.inventory(count: 12, firstVersions: ["2.0.0"])
        let packages = initial.packages.filter { $0.kind == .formula && $0.canUpgrade }
        let first = try XCTUnwrap(packages.first)
        let second = try XCTUnwrap(packages.first { $0.id != first.id })
        for scheme in [ColorScheme.light, .dark] {
            var performed: [String] = []
            let state = BrewState(read: { performed.isEmpty ? initial : updated },
                                  prepare: { BrewReview(executable: initial.executable, package: $0) },
                                  perform: { value in
                if let id = value.package?.id { performed.append(id) }
                return updated
            })
            let store = BrewFixture.store(state)
            await state.read()
            await state.prepare(first)
            await state.perform(try XCTUnwrap(state.review))
            let initialOutcome = try XCTUnwrap(state.lastPackageChange)
            state.selectedID = second.id
            let (host, window) = AppLibraryFixture.mount(
                BrewView(store: store).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper),
                size: CGSize(width: 900, height: 704), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileScrollView }.first)
            let viewport = host.convert(scroll.bounds, from: scroll)

            await state.prepare(second)
            XCTAssertEqual(state.review?.package?.id, second.id)
            state.cancelReview()
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(state.selected?.id, second.id)
            XCTAssertEqual(state.operationPackage?.id, first.id)
            XCTAssertEqual(state.lastPackageChange, initialOutcome)
            XCTAssertEqual(state.packageActivity?.title, "Updated")
            XCTAssertEqual(performed, [first.id])
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), viewport)
            let y = host.isFlipped ? 78.0 : host.bounds.height - 140
            let status = CGRect(x: 0, y: y, width: 900, height: 62)
            let labels = ["Updated", first.name, "View package"]
            let rendered = try RenderedViewText.frames(in: host, labels: labels, region: status)
            for label in labels { XCTAssertNotNil(rendered[label], label) }
            try capture(host, name: "brew-result-after-dismissing-review-\(scheme == .dark ? "dark" : "light")")
            if let package = state.operationPackage { state.showOperationPackage(package.id) }
            XCTAssertEqual(state.selected?.id, first.id)
            XCTAssertEqual(state.selected?.installed, ["2.0.0"])
            XCTAssertTrue(state.selectedOutsideResults)
            await state.read()
            host.layoutSubtreeIfNeeded()
            XCTAssertNil(state.operationPackage)
            XCTAssertEqual(state.selected?.id, first.id)
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), viewport)
            let footer = CGRect(x: 365, y: host.isFlipped ? host.bounds.height - 108 : 46, width: 515, height: 62)
            let receipt = try RenderedViewText.frames(in: host, labels: ["Last result", "Updated", "Manage"], region: footer)
            for label in ["Last result", "Updated", "Manage"] { XCTAssertNotNil(receipt[label], label) }
            try capture(host, name: "brew-package-result-after-read-\(scheme == .dark ? "dark" : "light")")
        }
    }

    func testStoppingAnUpdateKeepsItsTargetAndExplainsWhatStopped() async throws {
        let inventory = try BrewFixture.inventory(count: 60)
        let updated = try BrewFixture.inventory(count: 60, firstVersions: ["2.0.0"])
        let target = try XCTUnwrap(inventory.packages.first { $0.kind == .formula && $0.canUpgrade })
        for (phase, appearance, scheme) in [(BrewExecutionPhase.applying, "light", ColorScheme.light),
                                           (.checkingInventory, "dark", .dark)] {
            let gate = ReviewResponseGate(endpoint: "operation")
            let readGate = ReviewResponseGate(endpoint: "verification")
            var reads = 0, runs = 0
            let state = BrewState(read: {
                reads += 1
                if reads == 2 {
                    await readGate.pause("verification")
                    try Task.checkCancellation()
                }
                return reads == 1 ? inventory : updated
            }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, performWithProgress: { _, report in
                runs += 1
                await report(phase)
                await gate.pause("operation")
                try Task.checkCancellation()
                return updated
            })
            let store = BrewFixture.store(state)
            await state.read()
            state.selectedID = target.id
            await state.prepare(target)
            let review = try XCTUnwrap(state.review)
            let width = 900.0, height = 704.0
            let (host, window) = AppLibraryFixture.mount(BrewView(store: store)
                .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper),
                size: CGSize(width: width, height: height), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
            let scroll = try XCTUnwrap(table.enclosingScrollView)
            let frame = host.convert(scroll.bounds, from: scroll)
            let row = try XCTUnwrap(state.listing.firstIndex { $0.id == target.id })
            let header = CGRect(x: 0, y: host.isFlipped ? 78 : height - 140, width: width, height: 62)
            let work = Task { await state.perform(review) }
            await gate.waitUntilHeld()
            if phase == .checkingInventory {
                host.layoutSubtreeIfNeeded()
                let available = try? RenderedViewText.frames(in: host, labels: ["Stop check"], region: header)
                XCTAssertNotNil(available?["Stop check"])
            }
            state.requestStop()
            host.layoutSubtreeIfNeeded()
            let stopping = phase == .checkingInventory ? "Stopping verification" : "Stopping Homebrew"
            let visible = try? RenderedViewText.frames(in: host, labels: [stopping, "The command finished"], region: header)
            XCTAssertNotNil(visible?[stopping], appearance)
            XCTAssertEqual(visible?["The command finished"] != nil, phase == .checkingInventory)
            do { try capture(host, name: "brew-stop-active-\(appearance)") }
            catch { XCTFail("\(error)") }
            await gate.release()
            await work.value

            host.layoutSubtreeIfNeeded()
            XCTAssertTrue(state.needsResultVerification)
            XCTAssertEqual(state.inventory, inventory)
            XCTAssertEqual(state.operationPackage?.id, target.id)
            XCTAssertTrue(state.notice.contains(target.name))
            XCTAssertEqual(state.packageActivity?.packageID, target.id)
            XCTAssertTrue(state.packageActivity?.needsAttention == true)
            let expected = phase == .checkingInventory ? "Verification stopped" : "Result needs verification"
            let cell = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: false) as? BrewPackageCell)
            XCTAssertEqual(cell.status.stringValue, expected)
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), frame)
            try capture(host, name: "brew-stop-result-\(appearance)")

            let verification = Task { await state.read() }
            await readGate.waitUntilHeld()
            state.requestStop()
            XCTAssertEqual(state.statusTitle, "Stopping verification · \(target.name)…")
            XCTAssertEqual(state.statusDetail, "Stopping the inventory read. The package result is still unverified.")
            await readGate.release()
            await verification.value
            XCTAssertTrue(state.needsResultVerification)
            XCTAssertEqual(state.operationPackage?.id, target.id)
            XCTAssertEqual(state.packageActivity?.title, "Verification stopped")

            await state.read()
            XCTAssertEqual(runs, 1, "Verification must only read the inventory")
            XCTAssertEqual(state.inventory, updated)
            XCTAssertEqual(state.resultConfirmed, true)
            XCTAssertEqual(state.packageActivity?.title, phase == .checkingInventory ? "Updated" : "Reviewed version found")
        }
    }

    private func pixels(in host: NSView, topRect: CGRect) throws -> Data {
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: topRect)
    }
    private func capture(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_BREW_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
