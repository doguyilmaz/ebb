import AppKit
import EbbRuntime
import Foundation
import SwiftUI

@MainActor
final class MaintenanceState: ObservableObject {
    @Published private(set) var phases: [MaintenanceKind:MaintenancePhase]=[:]
    @Published var proposedFolder: SpotlightFolder?
    @Published private(set) var lastSpotlightFolder: SpotlightFolder?
    @Published private(set) var preparingFolder=false
    @Published private(set) var folderReviewError: String?
    @Published var choosingFolder=false
    weak var folderPicker: NSOpenPanel?
    private var active: Task<MaintenancePhase,Never>?
    private var activeID: UUID?
    private var activeKind: MaintenanceKind?
    private var folderTask: Task<SpotlightFolder,Error>?
    private var folderRequest=UUID()
    private let operation: @Sendable (MaintenanceTask) async throws -> Void
    private let readFolder: @Sendable (URL) async throws -> SpotlightFolder
    var isRunning: Bool {active != nil}
    var phase: MaintenancePhase { phase(for:.finderPreviews) }
    func phase(for kind: MaintenanceKind) -> MaintenancePhase {phases[kind] ?? .idle}

    init(service: MaintenanceService=MaintenanceService()) {
        operation={try await service.run($0)}
        readFolder={try await service.reviewSpotlightFolder($0)}
    }
    init(operation: @escaping @Sendable (MaintenanceTask) async throws -> Void) {
        let service=MaintenanceService()
        self.operation=operation;readFolder={try await service.reviewSpotlightFolder($0)}
    }
    init(operation: @escaping @Sendable (MaintenanceTask) async throws -> Void,
         reviewFolder: @escaping @Sendable (URL) async throws -> SpotlightFolder) {
        self.operation=operation;readFolder=reviewFolder
    }
    deinit {active?.cancel();folderTask?.cancel()}
    func run(_ task: MaintenanceTask = .finderPreviews) async {
        guard active==nil else{return}
        let id=UUID(),kind=task.kind;activeID=id;activeKind=kind;phases[kind] = .running
        if case .spotlightFolder(let folder)=task {lastSpotlightFolder=folder;folderReviewError=nil}
        let operation=operation
        let work=Task<MaintenancePhase,Never> {
            do {try Task.checkCancellation();try await operation(task);try Task.checkCancellation();return .completed(Date())}
            catch is CancellationError {return .stopped}
            catch {return .failed(error.localizedDescription)}
        }
        active=work
        finish(id:id,kind:kind,result:await work.value)
    }
    private func finish(id: UUID,kind: MaintenanceKind,result: MaintenancePhase) {
        guard activeID==id else{return}
        phases[kind]=result;active=nil;activeID=nil;activeKind=nil
    }
    func requestStop() {
        guard let active,let activeKind else{return}
        phases[activeKind] = .stopping;active.cancel()
    }
    func stop() async {
        cancelFolderReview()
        guard let work=active,let id=activeID,let kind=activeKind else{return}
        requestStop();finish(id:id,kind:kind,result:await work.value)
    }
    func prepareFolder(_ url: URL) async {
        cancelFolderReview()
        let id=UUID();folderRequest=id;preparingFolder=true;folderReviewError=nil
        let read=readFolder,work=Task {try await read(url)};folderTask=work
        defer {if folderRequest==id {preparingFolder=false;folderTask=nil}}
        do {
            let folder=try await withTaskCancellationHandler {try await work.value} onCancel:{work.cancel()}
            guard folderRequest==id,!Task.isCancelled,!work.isCancelled else{return}
            proposedFolder=folder
        } catch {if folderRequest==id,!Task.isCancelled,!work.isCancelled {folderReviewError=error.localizedDescription}}
    }
    func cancelFolderReview() {
        folderRequest=UUID();folderTask?.cancel();folderTask=nil;preparingFolder=false
        proposedFolder=nil;folderReviewError=nil;folderPicker?.cancel(nil)
    }
}
