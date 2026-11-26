import EbbCore
import Foundation
import SwiftUI

@MainActor
final class AppInspectionState: ObservableObject {
    private struct Draft {
        let application: ApplicationMetadata
        let locations: [String: ApplicationInspectionLocation]

        init(checked: AppInspectionReady, selected: Set<String>) {
            application = checked.report.application
            locations = checked.report.locations.reduce(into: [:]) { result, location in
                if selected.contains(location.path), checked.inventory.removablePaths.contains(location.path) {
                    result[location.path] = location
                }
            }
        }

        func restored(in checked: AppInspectionReady) -> Set<String> {
            guard checked.report.application == application else { return [] }
            return Set(checked.report.locations.lazy.filter { location in
                location.observationRevision?.isEmpty == false &&
                    locations[location.path] == location &&
                    checked.inventory.removablePaths.contains(location.path)
            }.map(\.path))
        }

        func cleared(in checked: AppInspectionReady, keeping retained: Set<String>) -> [AppReviewLocation] {
            guard retained.count < locations.count else { return [] }
            let current = Dictionary(checked.report.locations.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
            return locations.values.filter { !retained.contains($0.path) }.sorted { $0.path < $1.path }.map { earlier in
                let reason: String
                if let observed = current[earlier.path] {
                    if !checked.inventory.removablePaths.contains(earlier.path) {
                        reason = [observed.keptBecause, observed.reason].compactMap { $0 }.first { !$0.isEmpty }
                            ?? "This location is no longer available for removal."
                    } else if checked.report.application != application {
                        reason = "The app’s recorded details changed. Choose this file again if you want to include it."
                    } else if earlier.observationRevision?.isEmpty != false || observed.observationRevision?.isEmpty != false {
                        reason = "The two checks could not verify that this is the same file."
                    } else {
                        reason = "The file or its recorded relationship to the app changed."
                    }
                } else {
                    reason = "The latest check did not list this location."
                }
                return AppReviewLocation(path: earlier.path, reason: reason, disposition: "unselected")
            }
        }
    }

    @Published private(set) var phase: AppInspectionPhase = .idle
    @Published var selected: Set<String> = []
    private var job: AppInspectionJob?
    private var pendingRetirement: AppInspectionJob?
    private var worker: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var revision = UUID()
    private var choices: [String: Draft] = [:]
    private var choiceOrder: [String] = []
    private var choiceKey: String?
    private(set) var presenceSelection: ApplicationPresenceSelection?

    var isBusy: Bool { phase.isBusy }

    func inspect(_ app: ApplicationMetadata, client: any AppInspectionClient, paths: [String]) {
        inspect(app, client: client, request: ApplicationInspectionRequest(path: app.path, paths: paths))
    }

    func inspect(_ app: ApplicationMetadata, presence: ApplicationPresenceSelection, client: any AppInspectionClient, beforeStart: (@MainActor () async throws -> Void)? = nil) {
        inspect(app, client: client, request: ApplicationInspectionRequest(presence: presence), beforeStart: beforeStart)
    }

    private func inspect(_ app: ApplicationMetadata, client: any AppInspectionClient, request: ApplicationInspectionRequest, beforeStart: (@MainActor () async throws -> Void)? = nil) {
        rememberChoice()
        let previous = pendingRetirement ?? job
        let previousWork = worker
        previousWork?.cancel(); expiry?.cancel()
        let nextKey = request.presence.map { "observed:" + $0.session + ":" + $0.candidate } ?? "installed:" + app.path
        let request = AppInspectionJob(client: client, request: request)
        let token = UUID(); revision = token
        // Presentation follows the latest selection immediately. The active
        // server owner stays retained until its retirement has been confirmed.
        presenceSelection = request.request.presence
        if let displayed = phase.displayed, displayed.report.application.path == app.path, choiceKey == nextKey { phase = .refreshing(displayed) }
        else { phase = .checking(app); selected = [] }
        choiceKey = nextKey
        worker = Task { [weak self] in
            let released = await previous?.release() ?? true
            await previousWork?.value
            if let previous, !released, previous.client === client {
                guard self?.revision == token else { return }
                self?.pendingRetirement = previous
                self?.fail(app, message: "The previous check couldn’t be stopped. Try again or reconnect.")
                return
            }
            guard !Task.isCancelled, self?.revision == token else { return }
            self?.pendingRetirement = nil
            do {
                try await beforeStart?()
                try Task.checkCancellation()
                guard self?.revision == token else { return }
                self?.job = request
                request.started = true
                let started = try await client.startApplicationInspection(request.request)
                let result = started.isTerminal ? started : try await client.waitForApplicationInspection(id: request.request.id)
                try Task.checkCancellation()
                guard self?.revision == token else { _ = await request.release(); return }
                guard result.id == request.request.id, result.path == app.path, let ready = AppInspectionReady(result), ready.expires > Date() else {
                    self?.fail(app, message: result.error ?? "This check is no longer available. Check the app again.")
                    _ = await request.release()
                    return
                }
                guard ready.report.applicationMissing == (request.request.presence != nil) else {
                    self?.fail(app, message: "This check doesn’t match the selected app observation. Check again.")
                    _ = await request.release()
                    return
                }
                self?.accept(ready, token: token, choiceKey: nextKey)
            } catch {
                let cancelled = Task.isCancelled
                let released = await request.release()
                guard self?.revision == token else { return }
                if !released { self?.pendingRetirement = request }
                if cancelled { self?.phase = .idle }
                else { self?.fail(app, message: error.localizedDescription) }
            }
        }
    }

    @discardableResult
    func cancel() -> Task<Void, Never> {
        cancel(keepingEarlierCheck: false)
    }

    @discardableResult
    func stopCheck() -> Task<Void, Never>? {
        guard phase.canStop else { return nil }
        return cancel(keepingEarlierCheck: true)
    }

    private func cancel(keepingEarlierCheck: Bool) -> Task<Void, Never> {
        rememberChoice()
        let app = phase.application
        let displayed = keepingEarlierCheck ? phase.displayed : nil
        let request = pendingRetirement ?? job
        let previousWork = worker
        previousWork?.cancel(); expiry?.cancel()
        let token = UUID(); revision = token
        if let app { phase = .cancelling(app, previous: displayed) }
        let task = Task { [weak self] in
            let released = await request?.release() ?? true
            await previousWork?.value
            guard let self, revision == token else { return }
            pendingRetirement = released ? nil : request
            job = nil
            if keepingEarlierCheck, let app {
                phase = .stopped(app, previous: displayed, released ? .confirmed : .unconfirmed)
            } else {
                presenceSelection = nil
                if !released, let app {
                    phase = .failed(app, "The check couldn’t be stopped. Reconnect to check its status.")
                } else { phase = .idle }
            }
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
        else if phase.canStop { cancel() }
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

    private func fail(_ app: ApplicationMetadata, message: String) {
        if case .refreshing(let previous) = phase {
            phase = .refreshFailed(previous, message)
        } else {
            phase = .failed(app, message)
        }
    }

    private func accept(_ ready: AppInspectionReady, token: UUID, choiceKey: String) {
        var ready = ready
        if let draft = choices[choiceKey] {
            let retained = draft.restored(in: ready)
            ready.clearedSelections = draft.cleared(in: ready, keeping: retained)
            selected = retained
        } else {
            selected = ready.inventory.initialSelection
        }
        phase = .ready(ready)
        expiry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(min(86_400, max(0, ready.expires.timeIntervalSinceNow)) * 1_000_000_000)) }
            catch { return }
            guard self?.revision == token else { return }
            self?.rememberChoice(); self?.phase = .expired(ready)
        }
    }

    private func rememberChoice() {
        guard let ready = phase.displayed, let choiceKey else { return }
        choices[choiceKey] = Draft(checked: ready, selected: selected)
        choiceOrder.removeAll { $0 == choiceKey }; choiceOrder.append(choiceKey)
        while choiceOrder.count > 32 { choices.removeValue(forKey: choiceOrder.removeFirst()) }
    }

    deinit { worker?.cancel(); expiry?.cancel() }
}
