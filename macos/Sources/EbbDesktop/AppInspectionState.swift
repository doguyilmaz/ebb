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
            locations = selected.reduce(into: [:]) { result, path in
                guard let location = checked.location(at: path), location.canSelectForRemoval,
                      checked.inventory.removablePaths.containsExactPath(path) else { return }
                result[path] = location
            }
        }

        func restored(in checked: AppInspectionReady) -> Set<String> {
            guard checked.report.application == application else { return [] }
            return Set(locations.values.lazy.compactMap { earlier in
                guard earlier.observationRevision?.isEmpty == false,
                      checked.location(at: earlier.path) == earlier,
                      checked.inventory.removablePaths.containsExactPath(earlier.path) else { return nil }
                return earlier.path
            })
        }

        func cleared(in checked: AppInspectionReady, keeping retained: Set<String>) -> [AppReviewLocation] {
            guard retained.count < locations.count else { return [] }
            return locations.values.filter { !retained.contains($0.path) }.sorted { $0.path < $1.path }.map { earlier in
                let reason: String
                if let observed = checked.location(at: earlier.path) {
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

    private struct LiveCheckScope: Equatable {
        let app: ApplicationMetadata
        let paths: [FilePathKey]
    }

    private struct EarlierCheck {
        let scope: LiveCheckScope
        let result: AppInspectionReady
        let entries: Int
    }

    @Published private(set) var phase: AppInspectionPhase = .idle
    @Published var selected: Set<String> = []
    private static let idleTask = Task<Void, Never> {}
    private var job: AppInspectionJob?
    private var pendingRetirement: AppInspectionJob?
    private var worker: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var revision = UUID()
    private var choices: [FilePathKey: Draft] = [:]
    private var choiceOrder: [FilePathKey] = []
    private var choiceKey: FilePathKey?
    private weak var presentationOwner: (any AppInspectionClient)?
    private var liveScope: LiveCheckScope?
    // These reports are for reading while a fresh job runs. Only .ready can
    // supply a removal review, and completed reports never keep jobs alive.
    private var earlierChecks: [EarlierCheck] = []
    private let earlierEntryLimit = 256
    private(set) var presenceSelection: ApplicationPresenceSelection?

    var isBusy: Bool { phase.isBusy }

    func inspect(_ app: ApplicationMetadata, client: any AppInspectionClient, paths: [String]) {
        inspect(app, client: client, request: ApplicationInspectionRequest(path: app.path, paths: paths, expectedMetadataRevision: app.metadataRevision))
    }

    func inspect(_ app: ApplicationMetadata, presence: ApplicationPresenceSelection, client: any AppInspectionClient, beforeStart: (@MainActor () async throws -> Void)? = nil) {
        inspect(app, client: client, request: ApplicationInspectionRequest(presence: presence), beforeStart: beforeStart)
    }

    private func inspect(_ app: ApplicationMetadata, client: any AppInspectionClient, request: ApplicationInspectionRequest, beforeStart: (@MainActor () async throws -> Void)? = nil) {
        rememberChoice()
        let previous = pendingRetirement ?? job
        let previousWork = worker
        previousWork?.cancel(); expiry?.cancel()
        let nextKey = FilePathKey(path: request.presence.map { "observed:" + $0.session + ":" + $0.candidate } ?? "installed:" + app.path)
        let scope = request.presence == nil ? LiveCheckScope(app: app, paths: request.paths.map(FilePathKey.init)) : nil
        let sameOwner = presentationOwner === client
        if !sameOwner { earlierChecks.removeAll(); presentationOwner = client }
        let continuing = sameOwner && choiceKey == nextKey && liveScope == scope ? phase.displayed : nil
        let request = AppInspectionJob(client: client, request: request)
        let token = UUID(); revision = token
        // Presentation follows the latest selection immediately. The active
        // server owner stays retained until its retirement has been confirmed.
        presenceSelection = request.request.presence
        liveScope = scope
        if let continuing, FilePathKey.matches(continuing.report.application.path, app.path) {
            phase = .refreshing(continuing)
        } else if let scope, let earlier = earlierCheck(for: scope) {
            let draft = choices[nextKey]
            selected = draft.map { Set($0.locations.keys).intersection(earlier.inventory.removablePaths) } ?? []
            phase = .refreshing(earlier)
        } else {
            selected = []
            phase = .checking(app)
        }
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
                guard result.id == request.request.id, FilePathKey.matches(result.path, app.path) else { throw EbbClientError.invalidResponse }
                if scope != nil, result.errorCode == "app-inspection-catalogue-changed" ||
                    result.report.map({ !app.matchesInspection(of: $0.application) }) == true {
                    self?.selected.removeAll()
                    self?.earlierChecks.removeAll { FilePathKey.matches($0.scope.app.path, app.path) }
                    self?.phase = .catalogueChanged(app)
                    let released = await request.release()
                    if !released, self?.revision == token { self?.pendingRetirement = request }
                    return
                }
                let prepared = await AppInspectionReady.prepare(result)
                try Task.checkCancellation()
                guard self?.revision == token else { _ = await request.release(); return }
                guard let ready = prepared, ready.expires > Date() else {
                    self?.fail(app, message: result.error ?? "This check is no longer available. Check the app again.")
                    _ = await request.release()
                    return
                }
                guard ready.report.applicationMissing == (request.request.presence != nil) else {
                    self?.fail(app, message: "This check doesn’t match the selected app observation. Check again.")
                    _ = await request.release()
                    return
                }
                self?.accept(ready, token: token, choiceKey: nextKey, scope: scope)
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
        if case .idle = phase, pendingRetirement == nil, job == nil {
            return worker ?? Self.idleTask
        }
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

    func stop(discardingHistory: Bool = false) async {
        if discardingHistory { earlierChecks.removeAll() }
        await cancel().value
    }

    func invalidateFileReports() async {
        earlierChecks.removeAll()
        if phase.canStop || phase.displayed != nil { await cancel().value }
    }

    func selectionBinding(for checkID: String, canEdit: @escaping () -> Bool) -> Binding<Set<String>> {
        Binding(get: { self.selected }, set: { paths in
            guard canEdit(), let current = self.phase.ready, current.id == checkID,
                  paths.allSatisfy(current.inventory.removablePaths.containsExactPath) else { return }
            self.selected = paths
        })
    }

    func needsRecheck(id: String) {
        guard let ready = phase.ready, ready.id == id else { return }
        earlierChecks.removeAll { $0.result.id == id }
        rememberChoice(); expiry?.cancel(); phase = .expired(ready)
    }

    func libraryChanged(path: String) {
        earlierChecks.removeAll { FilePathKey.matches($0.scope.app.path, path) }
        guard FilePathKey.matches(phase.path, path) else { return }
        if let ready = phase.ready { needsRecheck(id: ready.id) }
        else if phase.canStop { cancel() }
    }

    @discardableResult
    func reconcileCatalogue(_ catalogue: ApplicationCatalogue, previous: ApplicationMetadata?) -> ApplicationMetadata? {
        earlierChecks.removeAll { check in
            guard let row = catalogue.apps.first(where: { FilePathKey.matches($0.path, check.scope.app.path) }) else { return catalogue.complete }
            if catalogue.complete, let current = catalogue.revision, let captured = check.result.report.catalogueRevision, current != captured {
                return true
            }
            return row != check.scope.app
        }
        guard presenceSelection == nil, let scope = liveScope, FilePathKey.matches(phase.path, scope.app.path) else { return nil }
        let row = catalogue.apps.first { FilePathKey.matches($0.path, scope.app.path) }
        if let row {
            let checked = phase.displayed?.report.application ?? scope.app
            let earlier = FilePathKey.matches(previous?.path, scope.app.path) ? (previous ?? scope.app) : scope.app
            let sameBundle = row.bundleId == checked.bundleId
            let matchesObservation: Bool
            if let observed = checked.metadataRevision, let current = row.metadataRevision {
                matchesObservation = observed == current
            } else {
                matchesObservation = row == earlier || row == checked
            }
            if sameBundle && matchesObservation {
                if catalogue.complete, let current = catalogue.revision,
                   let captured = phase.displayed?.report.catalogueRevision, current != captured {
                    libraryChanged(path: row.path)
                }
                return nil
            }
        } else if !catalogue.complete {
            return nil
        }
        // A different bundle or metadata observation cannot inherit file rows.
        cancel()
        selected.removeAll()
        return row
    }

    private func fail(_ app: ApplicationMetadata, message: String) {
        if case .refreshing(let previous) = phase {
            phase = .refreshFailed(previous, message)
        } else {
            phase = .failed(app, message)
        }
    }

    private func accept(_ ready: AppInspectionReady, token: UUID, choiceKey: FilePathKey, scope: LiveCheckScope?) {
        var ready = ready
        if let draft = choices[choiceKey] {
            let retained = draft.restored(in: ready)
            ready.clearedSelections = draft.cleared(in: ready, keeping: retained)
            selected = retained
        } else {
            selected = ready.inventory.initialSelection
        }
        if let scope { rememberEarlierCheck(ready, for: scope) }
        phase = .ready(ready)
        expiry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(min(86_400, max(0, ready.expires.timeIntervalSinceNow)) * 1_000_000_000)) }
            catch { return }
            guard self?.revision == token else { return }
            self?.rememberChoice(); self?.phase = .expired(ready)
        }
    }

    private func rememberChoice() {
        guard case .ready(let ready) = phase, let choiceKey else { return }
        choices[choiceKey] = Draft(checked: ready, selected: selected)
        choiceOrder.removeAll { $0 == choiceKey }; choiceOrder.append(choiceKey)
        while choiceOrder.count > 32 { choices.removeValue(forKey: choiceOrder.removeFirst()) }
    }

    private func earlierCheck(for scope: LiveCheckScope) -> AppInspectionReady? {
        guard let index = earlierChecks.firstIndex(where: { $0.scope == scope }) else { return nil }
        let earlier = earlierChecks.remove(at: index)
        earlierChecks.append(earlier)
        return earlier.result
    }

    private func rememberEarlierCheck(_ result: AppInspectionReady, for scope: LiveCheckScope) {
        earlierChecks.removeAll { FilePathKey.matches($0.scope.app.path, scope.app.path) }
        let report = result.report
        guard let revision = scope.app.metadataRevision, !revision.isEmpty,
              report.application.metadataRevision == revision, report.application.bundleId == scope.app.bundleId else { return }
        let entries = report.locations.count + report.issues.count + result.clearedSelections.count +
            (report.components?.items.count ?? 0) + (report.components?.issues.count ?? 0)
        guard entries <= earlierEntryLimit else { return }
        earlierChecks.append(EarlierCheck(scope: scope, result: result, entries: entries))
        while earlierChecks.count > 3 || earlierChecks.reduce(0, { $0 + $1.entries }) > earlierEntryLimit {
            earlierChecks.removeFirst()
        }
    }

    deinit { worker?.cancel(); expiry?.cancel() }
}
