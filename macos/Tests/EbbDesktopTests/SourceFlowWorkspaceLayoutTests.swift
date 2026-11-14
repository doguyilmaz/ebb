import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct SourceFlowWorkspaceLayoutTests {
    @Test func graphAndConnectionsKeepTheirFramesAcrossSelectionAndLongData() throws {
        for width in [1112.0,900.0] {
            for (name,scheme) in [("light",ColorScheme.light),("dark",ColorScheme.dark)] {
                var stable:CGRect?
                for variant in ["all","place","owner","kind","long","dense"] {
                    let graph=try SourceFlowFixture.graph(long:variant=="long",dense:variant=="dense"),store=EbbStore();store.sources=graph
                    store.sourceFlowState.select(variant=="place" ? "p:docs" : variant=="owner" || variant=="long" ? "o:dev" : variant=="kind" ? "k:yours" : nil)
                    let host=NSHostingView(rootView:SourceGraphPanel(store:store,graph:graph).frame(width:width,height:612).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme,scheme).background(EbbTheme.paper))
                    host.frame=CGRect(x:0,y:0,width:width,height:612)
                    let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false);window.appearance=NSAppearance(named:name=="dark" ? .darkAqua:.aqua);window.contentView=host
                    defer{window.contentView=nil};window.layoutIfNeeded();host.layoutSubtreeIfNeeded()
                    let canvas=try #require(SourcesFixture.views(host).compactMap{$0 as? SourceFlowNSView}.first),frame=host.convert(canvas.enclosingScrollView!.bounds,from:canvas.enclosingScrollView!)
                    #expect(frame.width>=500 && frame.height>=450)
                    if let stable {#expect(stable==frame)}else{stable=frame}
                    let table=try #require(SourcesFixture.views(host).compactMap{$0 as? NativeFileTableView}.first{$0.accessibilityLabel()=="Storage flow connections"})
                    #expect(table.numberOfRows==store.sourceFlowState.connections.count)
                    #expect(table.enclosingScrollView!.bounds.height>=220)
                    print("SOURCE_FLOW_LAYOUT \(variant) \(name) \(width) chart=\(frame) links=\(table.numberOfRows)")
                    try render(host,name:"flows-\(variant)-\(name)-\(Int(width))")
                }
            }
        }
    }
    @Test func expandedChartUsesThePaneAndRetainsItsChosenGroup() throws {
        for (name,scheme) in [("light",ColorScheme.light),("dark",ColorScheme.dark)] {
            let graph=try SourceFlowFixture.graph(),store=EbbStore();store.sources=graph;store.sourceFlowState.select("o:dev")
            let host=NSHostingView(rootView:ExpandedChartPane(store:store,chart:.sources).frame(width:1112,height:704).font(EbbTheme.body()).buttonStyle(EbbButtonStyle()).environment(\.colorScheme,scheme).background(EbbTheme.paper))
            host.frame=CGRect(x:0,y:0,width:1112,height:704)
            let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false);window.appearance=NSAppearance(named:name=="dark" ? .darkAqua:.aqua);window.contentView=host
            defer{window.contentView=nil};window.layoutIfNeeded();host.layoutSubtreeIfNeeded()
            let canvas=try #require(SourcesFixture.views(host).compactMap{$0 as? SourceFlowNSView}.first)
            #expect(canvas.bounds.width>=1000 && canvas.selectedID=="o:dev")
            try render(host,name:"flows-expanded-\(name)")
        }
    }

    @Test func originalTwoGroupFixtureKeepsTheWholeInsightScreenReadable() throws {
        let defaults=UserDefaults.standard,saved=UserDefaults.standard.object(forKey:"sources.packages");defaults.set(false,forKey:"sources.packages")
        defer{if let saved{defaults.set(saved,forKey:"sources.packages")}else{defaults.removeObject(forKey:"sources.packages")}}
        for (name,scheme) in [("light",ColorScheme.light),("dark",ColorScheme.dark)] {
            let store=EbbStore();store.sources=try SourcesFixture.graph();store.sourcePhase = .ready
            let host=NSHostingView(rootView:SourcesView(store:store).frame(width:1112,height:704).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme,scheme).background(EbbTheme.paper))
            host.frame=CGRect(x:0,y:0,width:1112,height:704)
            let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false);window.appearance=NSAppearance(named:name=="dark" ? .darkAqua:.aqua);window.contentView=host
            defer{window.contentView=nil};window.layoutIfNeeded();host.layoutSubtreeIfNeeded()
            let canvas=try #require(SourcesFixture.views(host).compactMap{$0 as? SourceFlowNSView}.first)
            #expect(canvas.bounds.width>=700 && canvas.geometry?.nodes.count==6)
            #expect(canvas.enclosingScrollView!.documentVisibleRect.height>=500)
            try render(host,name:"flows-original-fixture-\(name)")
        }
    }
    private func render(_ host:NSView,name:String) throws {
        guard let directory=(ProcessInfo.processInfo.environment["EBB_FLOW_QA_RENDER_DIR"] ?? ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"]) else{return}
        let bitmap=try #require(host.bitmapImageRepForCachingDisplay(in:host.bounds));host.cacheDisplay(in:host.bounds,to:bitmap)
        let png=try #require(bitmap.representation(using:.png,properties:[:]));try FileManager.default.createDirectory(atPath:directory,withIntermediateDirectories:true)
        try png.write(to:URL(fileURLWithPath:directory).appendingPathComponent(name+".png"))
    }
}
