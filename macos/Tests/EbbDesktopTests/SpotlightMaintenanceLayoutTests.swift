import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct SpotlightMaintenanceLayoutTests {
    @Test func taskResultsAndLongErrorsKeepThePageAndScrollGeometryStationary() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("ebb-maintenance-layout-"+UUID().uuidString).resolvingSymlinksInPath()
        let folderURL=root.appendingPathComponent("Project Ω (2026)",isDirectory:true);try FileManager.default.createDirectory(at:folderURL,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let reader=MaintenanceService(environment:[:]),folder=try await reader.reviewSpotlightFolder(folderURL)
        for width in [1112.0,900.0] {
            for (name,scheme) in [("light",ColorScheme.light),("dark",ColorScheme.dark)] {
                var documentHeight:CGFloat?,scrollFrame:CGRect?
                for variant in ["idle","finder-complete","spotlight-complete","running","stopping","failed","long","preparing","read-failed"] {
                    let gate=ReviewResponseGate(endpoint:"request")
                    let message=String(repeating:"The selected folder could not be processed. ",count:100)
                    let state=MaintenanceState(operation:{task in
                        if task.kind == .spotlightSearch {
                            if variant=="running" || variant=="stopping" {await gate.pause("request")}
                            if variant=="failed" || variant=="long" {throw NSError(domain:"owned-layout",code:1,userInfo:[NSLocalizedDescriptionKey:message])}
                        }
                    },reviewFolder:{_ in
                        if variant=="preparing" {await gate.pause("request")}
                        if variant=="read-failed" {throw NSError(domain:"owned-layout",code:1,userInfo:[NSLocalizedDescriptionKey:message])}
                        return folder
                    })
                    let store=EbbStore(maintenanceState:state);store.section = .maintenance
                    store.status=Status(version:"0.8.29",scan:ScanState(running:false),defaultRoot:"/SampleDisk",fullDiskAccess:true,access:Access(kind:"app"),askAvailable:false,sandboxed:false)
                    var work:Task<Void,Never>?
                    if variant != "idle" {await state.run()}
                    if variant=="running" || variant=="stopping" {
                        work=Task{await state.run(.spotlightFolder(folder))};await gate.waitUntilHeld()
                        if variant=="stopping" {state.requestStop()}
                    } else if variant=="preparing" {work=Task{await state.prepareFolder(folderURL)};await gate.waitUntilHeld()}
                    else if variant=="read-failed" {await state.prepareFolder(folderURL)}
                    else if variant != "idle" && variant != "finder-complete" {await state.run(.spotlightFolder(folder))}
                    let host=NSHostingView(rootView:MaintenanceView(store:store).frame(width:width,height:704).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme,scheme).background(EbbTheme.paper))
                    host.frame=CGRect(x:0,y:0,width:width,height:704)
                    let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false);window.appearance=NSAppearance(named:name=="dark" ? .darkAqua:.aqua);window.contentView=host
                    do {
                        window.layoutIfNeeded();host.layoutSubtreeIfNeeded()
                        let scroll=try #require(SourcesFixture.views(host).compactMap{$0 as? NSScrollView}.first),document=try #require(scroll.documentView)
                        let frame=host.convert(scroll.bounds,from:scroll)
                        if let documentHeight {#expect(abs(document.bounds.height-documentHeight)<1)}else{documentHeight=document.bounds.height}
                        if let scrollFrame {#expect(frame==scrollFrame)}else{scrollFrame=frame}
                        #expect(frame.height>=550 && document.bounds.width<=scroll.contentSize.width+1)
                        print("MAINTENANCE_LAYOUT \(variant) \(name) \(width) scroll=\(frame) documentHeight=\(document.bounds.height)")
                        try render(host,name:"maintenance-\(variant)-\(name)-\(Int(width))")
                    } catch {window.contentView=nil;await finish(state:state,gate:gate,work:work);throw error}
                    window.contentView=nil;await finish(state:state,gate:gate,work:work)
                }
            }
        }
    }
    @Test func folderReviewKeepsTheFullLongPathInABoundedNativeScroller() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("ebb-spotlight-review-layout-"+UUID().uuidString).resolvingSymlinksInPath()
        var url=root
        for index in 0..<5 {url=url.appendingPathComponent("Client archive \(index) — İstanbul 東京",isDirectory:true)}
        url=url.appendingPathComponent(String(repeating:"Müşteri arşivi 東京 ",count:5),isDirectory:true)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
        let service=MaintenanceService(environment:[:]),folder=try await service.reviewSpotlightFolder(url)
        for (name,scheme) in [("light",ColorScheme.light),("dark",ColorScheme.dark)] {
            for variant in ["live","demo","busy"] {
                let host=NSHostingView(rootView:SpotlightFolderReviewView(folder:folder,demo:variant=="demo",busy:variant=="busy",run:{}).font(EbbTheme.body()).environment(\.colorScheme,scheme))
                host.frame.size=host.fittingSize
                let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false);window.appearance=NSAppearance(named:name=="dark" ? .darkAqua:.aqua);window.contentView=host
                defer{window.contentView=nil};window.layoutIfNeeded();host.layoutSubtreeIfNeeded()
                let scroll=try #require(SourcesFixture.views(host).compactMap{$0 as? NSScrollView}.first)
                #expect(host.bounds.width==530 && host.bounds.height<=680)
                #expect(scroll.bounds.height<=100 && (scroll.documentView?.bounds.height ?? 0)>scroll.contentSize.height)
                print("SPOTLIGHT_REVIEW_LAYOUT \(variant) \(name) size=\(host.bounds.size) pathViewport=\(scroll.bounds.size)")
                try render(host,name:"spotlight-review-\(variant)-\(name)")
            }
        }
    }
    @Test func longFailureDetailsRemainSelectableAndScrollable() throws {
        for (name,scheme) in [("light",ColorScheme.light),("dark",ColorScheme.dark)] {
            let host=NSHostingView(rootView:MaintenanceFailureDetails(message:String(repeating:"Owned diagnostic: request unavailable. ",count:200)).environment(\.colorScheme,scheme))
            host.frame=CGRect(x:0,y:0,width:390,height:240)
            let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false);window.appearance=NSAppearance(named:name=="dark" ? .darkAqua:.aqua);window.contentView=host
            defer{window.contentView=nil};window.layoutIfNeeded();host.layoutSubtreeIfNeeded()
            let scroll=try #require(SourcesFixture.views(host).compactMap{$0 as? NSScrollView}.first)
            #expect((scroll.documentView?.bounds.height ?? 0)>scroll.contentSize.height)
            try render(host,name:"maintenance-error-details-\(name)")
        }
    }
    private func finish(state:MaintenanceState,gate:ReviewResponseGate,work:Task<Void,Never>?) async {
        state.cancelFolderReview();state.requestStop();await gate.release();await work?.value
    }
    private func render(_ host:NSView,name:String) throws {
        guard let directory=ProcessInfo.processInfo.environment["EBB_MAINTENANCE_QA_RENDER_DIR"] else{return}
        let bitmap=try #require(host.bitmapImageRepForCachingDisplay(in:host.bounds));host.cacheDisplay(in:host.bounds,to:bitmap)
        let png=try #require(bitmap.representation(using:.png,properties:[:]));try FileManager.default.createDirectory(atPath:directory,withIntermediateDirectories:true)
        try png.write(to:URL(fileURLWithPath:directory).appendingPathComponent(name+".png"))
    }
}
