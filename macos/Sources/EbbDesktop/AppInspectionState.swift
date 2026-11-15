import EbbCore
import Foundation
import SwiftUI

@MainActor
final class AppInspectionState: ObservableObject {
    @Published private(set) var phase: AppInspectionPhase = .idle
    @Published var selected: Set<String> = []
    private var job: AppInspectionJob?
    private var pendingRetirement: AppInspectionJob?
    private var worker: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var revision = UUID()
    private var choices: [String: Set<String>] = [:]
    private var choiceOrder: [String] = []

    var isBusy: Bool { phase.isBusy }

    func inspect(_ app: ApplicationMetadata, client: any AppInspectionClient, paths: [String]) {
        rememberChoice()
        let previous = pendingRetirement ?? job
        let previousWork = worker
        previousWork?.cancel(); expiry?.cancel()
        let request = AppInspectionJob(client: client, app: app, paths: paths)
        let token = UUID(); revision = token; job = request
        if let displayed = phase.displayed, displayed.report.application.path == app.path { phase = .refreshing(displayed) }
        else { phase = .checking(app); selected = [] }
        worker = Task { [weak self] in
            let released = await previous?.release() ?? true
            await previousWork?.value
            if let previous, !released, previous.client === client {
                guard self?.revision == token else { return }
                self?.pendingRetirement = previous
                self?.phase = .failed(app, "The previous check couldn’t be stopped. Try again or reconnect.")
                return
            }
            guard !Task.isCancelled, self?.revision == token else { return }
            self?.pendingRetirement = nil
            request.started = true
            do {
                let started = try await client.startApplicationInspection(request.request)
                let result = started.isTerminal ? started : try await client.waitForApplicationInspection(id: request.request.id)
                try Task.checkCancellation()
                guard self?.revision == token else { _ = await request.release(); return }
                guard result.id == request.request.id, result.path == app.path, let ready = AppInspectionReady(result), ready.expires > Date() else {
                    self?.phase = .failed(app, result.error ?? "This check is no longer available. Check the app again.")
                    _ = await request.release()
                    return
                }
                self?.accept(ready, token: token)
            } catch {
                let cancelled = Task.isCancelled
                let released = await request.release()
                guard self?.revision == token else { return }
                if !released { self?.pendingRetirement = request }
                if cancelled { self?.phase = .idle }
                else { self?.phase = .failed(app, error.localizedDescription) }
            }
        }
    }

    @discardableResult
    func cancel() -> Task<Void, Never> {
        rememberChoice()
        let request = pendingRetirement ?? job
        let previousWork = worker
        previousWork?.cancel(); expiry?.cancel()
        let token = UUID(); revision = token
        if let app = metadata { phase = .cancelling(app) }
        let task = Task { [weak self] in
            let released = await request?.release() ?? true
            await previousWork?.value
            guard self?.revision == token else { return }
            self?.pendingRetirement = released ? nil : request
            self?.job = nil
            if !released, let app = self?.metadata {
                self?.phase = .failed(app, "The check couldn’t be stopped. Reconnect to check its status.")
            } else { self?.phase = .idle }
        }
        worker = task
        return task
    }

    func stop() async { await cancel().value }

    func needsRecheck(id: String) {
        guard let ready = phase.ready, ready.id == id else { return }
        rememberChoice(); expiry?.cancel(); phase = .expired(ready)
    }

    func libraryChanged(path: String) {
        guard phase.path == path else { return }
        if let ready = phase.ready { needsRecheck(id: ready.id) }
        else if phase.isBusy { cancel() }
    }

    func reconcileCatalogue(_ catalogue: ApplicationCatalogue, previous: ApplicationMetadata?) {
        guard let displayed = phase.displayed else { return }
        if let current = catalogue.revision, let captured = displayed.report.catalogueRevision {
            if current != captured { libraryChanged(path: displayed.report.application.path) }
            return
        }
        // Older helpers have no observation tags; retain their metadata-based
        // behavior without treating a UI-supplied token as execution proof.
        if let previous, previous.path == displayed.report.application.path,
           catalogue.apps.first(where: { $0.path == previous.path }) != previous { libraryChanged(path: previous.path) }
    }

    private var metadata: ApplicationMetadata? {
        switch phase {
        case .idle: nil
        case .checking(let app), .cancelling(let app), .failed(let app, _): app
        case .ready(let ready), .refreshing(let ready), .expired(let ready): ready.report.application
        }
    }

    private func accept(_ ready: AppInspectionReady, token: UUID) {
        phase = .ready(ready)
        selected = (choices[ready.report.application.path] ?? ready.inventory.removablePaths).intersection(ready.inventory.removablePaths)
        expiry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(min(86_400, max(0, ready.expires.timeIntervalSinceNow)) * 1_000_000_000)) }
            catch { return }
            guard self?.revision == token else { return }
            self?.rememberChoice(); self?.phase = .expired(ready)
        }
    }

    private func rememberChoice() {
        guard let ready = phase.displayed else { return }
        let path = ready.report.application.path
        choices[path] = selected.intersection(ready.inventory.removablePaths)
        choiceOrder.removeAll { $0 == path }; choiceOrder.append(path)
        while choiceOrder.count > 32 { choices.removeValue(forKey: choiceOrder.removeFirst()) }
    }

    deinit { worker?.cancel(); expiry?.cancel() }
}
