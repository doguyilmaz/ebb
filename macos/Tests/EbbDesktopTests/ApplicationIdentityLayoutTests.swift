import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct ApplicationIdentityLayoutTests {
    @Test func keptLocationsUseTheSameSmallNativeScrollerAsAppDetails() throws {
        let app = ApplicationMetadata(name: "Owned", bundleId: "org.example.Owned", path: "/Applications/Owned.app")
        let locations = (0..<200).map { index in ApplicationInspectionLocation(path: "/Users/sample/Library/Group Containers/group.org.example.\(index)", relation: "entitlement", shared: true, keptBecause: "This group can be used by several apps.", role: "data", state: "kept") }
        let host = NSHostingView(rootView: AppInspectionKeptFiles(report: ApplicationInspectionReport(application: app, locations: locations, complete: true)))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host
        defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        let scroll = try #require(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        #expect(scroll.scrollerStyle == .overlay && scroll.verticalScroller?.controlSize == .small)
        #expect(scroll.bounds.height <= 300 && (scroll.documentView?.bounds.height ?? 0) > scroll.contentSize.height)
    }
    @Test func detailsKeepOneBoundedNativeScrollerAcrossAllSigningStates() throws {
        let app = ApplicationMetadata(name: "Archive Studio", bundleId: "org.example.Owned", path: "/Applications/Customer workspace/Archive Studio.app")
        let variants: [(String, ApplicationSignature?, ApplicationIdentitySection)] = [
            ("unchecked", nil, .details), ("unsigned", ApplicationSignature(state: "unsigned"), .details),
            ("unavailable", ApplicationSignature(state: "unavailable", complete: false), .details),
            ("local", ApplicationSignature(state: "recorded", adHoc: true, metadataChecked: true, identifier: app.bundleId, groups: ["group.org.example.suite"]), .details),
            ("certificate", ApplicationSignature(state: "recorded", metadataChecked: true, identifier: app.bundleId, team: "ABCDE12345", signer: "Developer ID Application: Example Studio (ABCDE12345)", groups: ["ABCDE12345.shared.workspace"]), .details),
            ("long", ApplicationSignature(state: "recorded", signer: String(repeating: "Example studio 東京 İstanbul ", count: 60), groups: (0..<64).map { "group.org.example.workspace.archive-\($0)" }, complete: false), .details),
            ("groups", ApplicationSignature(state: "recorded", groups: (0..<64).map { "group.org.example.workspace.archive-\($0)" }), .groups)
        ]
        let prior = ApplicationMetadata(name: "Archive Studio — before update 東京", bundleId: app.bundleId, version: "1.0.0", path: app.path, metadataRevision: "prior-observation")
        let signature = ApplicationSignature(state: "recorded", metadataChecked: true, identifier: app.bundleId, team: "OLDTEAM", signer: "Earlier Developer ID — Example Studio", groups: (0..<64).map { "group.org.example.previous-\($0)" })
        let previous = ApplicationInspectionReport(application: prior, locations: [], complete: true, signature: signature, catalogueRevision: "prior-catalogue")
        let observations: [(String, ApplicationIdentityObservation, ApplicationIdentitySection)] = variants.map { variant, signature, section in
            (variant, signature.map { .checked(ApplicationInspectionReport(application: app, locations: [], complete: true, signature: $0)) } ?? .notChecked(app), section)
        } + [("previous", .previous(previous), .details), ("previous-groups", .previous(previous), .groups), ("checked-missing", .checked(ApplicationInspectionReport(application: app, locations: [], complete: true)), .details)]
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (variant, observation, section) in observations {
                let host = NSHostingView(rootView: ApplicationIdentityDetails(observation: observation, section: section).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                #expect(host.bounds.size == CGSize(width: 450, height: 390))
                let scrollers = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                #expect(scrollers.count == 1)
                #expect(scrollers.allSatisfy { $0.scrollerStyle == .overlay && $0.verticalScroller?.controlSize == .small })
                if ["long", "groups", "previous-groups"].contains(variant) { #expect((scrollers[0].documentView?.bounds.height ?? 0) > scrollers[0].contentSize.height) }
                if let directory = ProcessInfo.processInfo.environment["EBB_IDENTITY_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    let png = try #require(bitmap.representation(using: .png, properties: [:]))
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-identity-\(variant)-\(name).png"))
                }
            }
        }
    }
}
