import AppKit
import EbbCore
import Foundation
@testable import EbbDesktop

@MainActor
enum SourceFlowFixture {
    static func graph(long: Bool=false,dense: Bool=false) throws -> SourceGraph {
        var nodes:[[String:Any]]=[],links:[[String:Any]]=[]
        func node(_ id:String,_ label:String,_ column:Int,_ bytes:Int,_ path:String?=nil) {
            var n:[String:Any] = ["id":id,"label":long ? label+String(repeating:" — Müşteri arşivi 東京",count:12):label,"column":column,"bytes":bytes*1_000_000]
            if let path {n["path"]=path};nodes.append(n)
        }
        func link(_ from:String,_ to:String,_ bytes:Int){links.append(["from":from,"to":to,"bytes":bytes*1_000_000])}
        if dense {
            for i in 0..<16 {
                node("p:\(i)","Folder \(i)",0,100,"/SampleDisk/Folder-\(i)");node("o:\(i)","Owner \(i)",1,100)
                link("p:\(i)","o:\(i)",100);link("o:\(i)","k:yours",100)
            }
            node("k:yours","yours",2,1600)
        } else {
            node("p:docs","Documents",0,300,"/SampleDisk/Documents");node("p:projects","Projects",0,200,"/SampleDisk/Projects");node("p:library","Library",0,500,"/SampleDisk/Library")
            node("o:you","You",1,350);node("o:dev","Developer tools",1,400);node("o:apps","Apps",1,250)
            node("k:yours","yours",2,350);node("k:package-cache","package-cache",2,250);node("k:build-artifact","build-artifact",2,150);node("k:app-cache","app-cache",2,150);node("k:logs","logs",2,100)
            link("p:docs","o:you",300);link("p:projects","o:dev",200);link("p:library","o:dev",200);link("p:library","o:apps",250);link("p:library","o:you",50)
            link("o:you","k:yours",350);link("o:dev","k:package-cache",250);link("o:dev","k:build-artifact",150);link("o:apps","k:app-cache",150);link("o:apps","k:logs",100)
        }
        return try JSONDecoder().decode(SourceGraph.self,from:JSONSerialization.data(withJSONObject:["nodes":nodes,"links":links,"total":(dense ? 1600:1000)*1_000_000]))
    }
}
