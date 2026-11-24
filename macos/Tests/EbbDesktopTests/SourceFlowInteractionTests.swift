import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct SourceFlowInteractionTests {
    @Test func bottomFadeUsesTheNewGraphBeforeTheUserScrolls() throws {
        let view = SourceFlowContainer(frame: CGRect(x: 0, y: 0, width: 760, height: 500))
        let fade = try #require(view.scroll.subviews.compactMap { $0 as? ScrollBottomFadeView }.first)
        for dense in [false, true, false] {
            view.canvas.configure(graph: try SourceFlowFixture.graph(dense: dense), selected: nil, interactive: true)
            view.needsLayout = true
            view.layoutSubtreeIfNeeded()
            let layout = try #require(view.canvas.geometry)
            let bottom = try #require(layout.nodes.map(\.rect.maxY).max())
            #expect((bottom - view.scroll.documentVisibleRect.maxY > 1) == dense)
            #expect(view.scroll.contentView.bounds.minY == 0)
            #expect(fade.isHidden == !dense)
        }
    }

    @Test func allConnectionsAndDirectSelectionPreserveEverySuppliedLink() throws {
        let graph=try SourceFlowFixture.graph(),state=SourceFlowState();state.replace(graph)
        #expect(state.connections.count==graph.links.count)
        state.select("o:dev");#expect(state.connections.count==4)
        #expect(state.connections.allSatisfy{$0.from.id=="o:dev" || $0.to.id=="o:dev"})
        state.select("p:docs");#expect(state.connections.count==1 && state.selected?.path=="/SampleDisk/Documents")
        state.replace(graph);#expect(state.selectedID=="p:docs")
        state.replace(nil);#expect(state.selectedID==nil && state.connections.isEmpty)
    }
    @Test func hoverSelectionAndAppearanceDoNotRebuildGeometry() throws {
        let graph=try SourceFlowFixture.graph(),view=SourceFlowNSView(frame:CGRect(x:0,y:0,width:760,height:SourceFlowLayout.minimumHeight(try SourceFlowFixture.graph())))
        view.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        let builds=view.geometryBuilds,bounds=view.geometry?.nodes.map(\.rect)
        for id in graph.nodes.map(\.id) {view.highlight(id);view.configure(graph:graph,selected:id,interactive:true);view.layoutSubtreeIfNeeded()}
        view.appearance=NSAppearance(named:.darkAqua);view.layoutSubtreeIfNeeded()
        #expect(view.geometryBuilds==builds && view.geometry?.nodes.map(\.rect)==bounds)
        view.frame.size.width=880;view.layoutSubtreeIfNeeded();#expect(view.geometryBuilds==builds+1)
        view.detach()
    }
    @Test func ribbonsUseTheirOwnersColorAcrossSeveralInputsAndOutputs() throws {
        let graph=try SourceFlowFixture.graph(),layout=SourceFlowLayout(graph:graph,size:CGSize(width:900,height:SourceFlowLayout.minimumHeight(try SourceFlowFixture.graph())))
        let owner=try #require(layout.nodes.first{$0.id=="o:dev"})
        let links=layout.ribbons.filter{$0.from==owner.id || $0.to==owner.id}
        #expect(links.count==4 && links.allSatisfy{$0.colorIndex==owner.colorIndex})
    }
    @Test func labelsBarsAndAllGeometryFitTheScrollableDocument() throws {
        let graph=try SourceFlowFixture.graph(dense:true),view=SourceFlowContainer(frame:CGRect(x:0,y:0,width:760,height:480))
        view.canvas.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        let layout=try #require(view.canvas.geometry)
        #expect(layout.nodes.count==graph.nodes.count && view.canvas.bounds.height>view.scroll.contentSize.height)
        for node in layout.nodes {
            #expect(node.rect.maxY<=view.canvas.bounds.height && node.labelRect.width>=180)
            #expect(view.canvas.node(at:CGPoint(x:node.labelRect.midX,y:node.labelRect.midY))?.id==node.id)
        }
        #expect(view.canvas.node(at:CGPoint(x:1,y:1))==nil)
        view.canvas.detach()
    }
    @Test func selectionKeepsTheChartScrollAndFrameStationary() throws {
        let graph=try SourceFlowFixture.graph(dense:true),view=SourceFlowContainer(frame:CGRect(x:0,y:0,width:760,height:480))
        view.canvas.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        view.scroll.restore(to:500);view.scroll.layoutSubtreeIfNeeded()
        let position=view.scroll.retainedPosition,frame=view.canvas.frame
        view.canvas.configure(graph:graph,selected:"o:10",interactive:true);view.needsLayout=true;view.layoutSubtreeIfNeeded()
        #expect(view.scroll.retainedPosition==position && view.canvas.frame==frame)
        view.canvas.detach()
    }
    @Test func keyboardMovesBetweenColumnsAndOpensOnlyWithAnExplicitCommand() throws {
        let graph=try SourceFlowFixture.graph(),view=SourceFlowNSView(frame:CGRect(x:0,y:0,width:900,height:SourceFlowLayout.minimumHeight(try SourceFlowFixture.graph())))
        var selected:String?,opened:String?
        view.select={selected=$0;view.configure(graph:graph,selected:$0,interactive:true)};view.open={opened=$0}
        view.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        view.keyDown(with:try key(125));#expect(selected=="p:library" && opened==nil)
        view.keyDown(with:try key(124));#expect(view.graph?.nodes.first{$0.id==selected}?.column==1 && opened==nil)
        view.keyDown(with:try key(123));view.keyDown(with:try key(36,flags:.command));#expect(opened != nil)
        view.keyDown(with:try key(53));#expect(selected==nil)
        view.detach()
    }
    @Test func retiredAccessibilityActionsCannotSelectAReplacementGraph() async throws {
        let graph=try SourceFlowFixture.graph(),view=SourceFlowNSView(frame:CGRect(x:0,y:0,width:900,height:800))
        view.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        let old=try #require((view.accessibilityChildren() ?? []).compactMap{$0 as? DiskMapAccessibilityElement}.first)
        view.configure(graph:try SourceFlowFixture.graph(dense:true),selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        var selected:String?;view.select={selected=$0}
        #expect(old.accessibilityPerformPress())
        await withCheckedContinuation{continuation in DispatchQueue.main.async{continuation.resume()}}
        #expect(selected==nil)
        let current=try #require((view.accessibilityChildren() ?? []).compactMap{$0 as? DiskMapAccessibilityElement}.first)
        #expect(current.accessibilityPerformPress());await withCheckedContinuation{continuation in DispatchQueue.main.async{continuation.resume()}}
        #expect(selected != nil);view.detach()
    }
    @Test func disabledAndDetachedCanvasesRejectHeldActionsAndReleaseCallbackOwners() throws {
        var owner:NSObject?=NSObject();weak let released=owner
        let graph=try SourceFlowFixture.graph(),view=SourceFlowNSView(frame:CGRect(x:0,y:0,width:900,height:800))
        view.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded()
        let action=SourceFlowNodeAction(generation:view.generation,id:"p:library")
        var selected:String?;view.select={selected=$0};view.configure(graph:graph,selected:nil,interactive:false);view.activate(action);#expect(selected==nil)
        view.open={ [captured=owner!] _ in _=captured };owner=nil;#expect(released != nil)
        view.detach();#expect(released==nil && view.accessibilityChildren()?.isEmpty==true)
    }

    @Test func connectionMenusRejectChangedRowsAndDisabledActions() throws {
        let state=SourceFlowState();state.replace(try SourceFlowFixture.graph())
        let coordinator=SourceConnectionsCoordinator(),table=NativeFileTableView()
        coordinator.table=table;table.dataSource=coordinator;table.delegate=coordinator
        var copied:String?,opened:String?;coordinator.copy={copied=$0};coordinator.open={opened=$0};coordinator.update(state.connections)
        let row=try #require(state.connections.firstIndex{$0.from.id=="p:docs"}),menu=try #require(coordinator.menu(row:row))
        for item in menu.items {_ = item.target?.perform(item.action,with:item)}
        #expect(copied?.contains("Documents") == true && opened=="/SampleDisk/Documents")
        copied=nil;opened=nil;coordinator.setInteractive(false)
        for item in menu.items {_ = item.target?.perform(item.action,with:item)}
        #expect(copied==nil && opened==nil)
        coordinator.setInteractive(true);state.select("k:logs");coordinator.update(state.connections)
        for item in menu.items {_ = item.target?.perform(item.action,with:item)}
        #expect(copied==nil && opened==nil)
        coordinator.detach();#expect(table.delegate==nil && table.dataSource==nil && table.target==nil)
    }
    @Test func denseGraphRefreshPreservesTheScrolledNodeInsteadOfResettingThePane() throws {
        let graph=try SourceFlowFixture.graph(dense:true),view=SourceFlowContainer(frame:CGRect(x:0,y:0,width:760,height:480))
        view.canvas.configure(graph:graph,selected:nil,interactive:true);view.layoutSubtreeIfNeeded();view.scroll.restore(to:500);view.scroll.layoutSubtreeIfNeeded()
        let position=view.scroll.retainedPosition
        view.frame.size.width=800;view.needsLayout=true;view.layoutSubtreeIfNeeded()
        #expect(abs(view.scroll.retainedPosition-position)<1)
        view.canvas.detach()
    }
    private func key(_ code:UInt16,flags:NSEvent.ModifierFlags=[]) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,windowNumber:0,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:code))
    }
}
