import { keepPreviousData, queryOptions, useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api, apiBase } from "./client.ts";
import { useState } from "react";
import { restoreOperation } from "./restore.ts";
import type {
  AgesResponse,
  AppsResponse,
  Breakdown,
  ChildrenResponse,
  Disk,
  Daemon,
  DuplicatesRequest,
  DuplicatesState,
  DiffResponse,
  FilesResponse,
  Flows,
  FindingsResponse,
  HistoryResponse,
  OpsResponse,
  Packages,
  PendingPlans,
  Plan,
  PlanRequest,
  PlanResult,
  PresetView,
  ScanRequest,
  ScanState,
  SearchResponse,
  Settings,
  SliceResponse,
  Status,
  WebAccess,
} from "./types.gen.ts";

const q = encodeURIComponent;

// Polled gently so "N folders changed" stays current while ebb watches the disk.
export const statusQuery = queryOptions({ queryKey: ["status"], queryFn: () => api.get<Status>("/status"), refetchInterval: 15_000 });
export const useStatus = () => useQuery(statusQuery);
export const volumeQuery = queryOptions({ queryKey: ["volume"], queryFn: () => api.get<Breakdown>("/volume"), retry: false });
export const useVolume = () => useQuery(volumeQuery);

export const findingsQuery = (ignored = false) =>
  queryOptions({ queryKey: ["findings", ignored], queryFn: () => api.get<FindingsResponse>(`/findings${ignored ? "?ignored=1" : ""}`), retry: false });
export const useFindings = (ignored = false) => useQuery(findingsQuery(ignored));

export const sliceQuery = (path: string | undefined, depth: number, maxNodes: number) =>
  queryOptions({
    queryKey: ["tree", path ?? "", depth, maxNodes],
    queryFn: () => api.get<SliceResponse>(`/tree?depth=${depth}&maxNodes=${maxNodes}&minShare=0.003${path ? `&path=${q(path)}` : ""}`),
    staleTime: 30_000,
    // Slices are large (thousands of nodes); hovering prefetches many, so unused ones go quickly.
    gcTime: 60_000,
    retry: false,
  });

export const useSlice = (path: string | undefined, depth: number, maxNodes: number) =>
  useQuery({ ...sliceQuery(path, depth, maxNodes), placeholderData: keepPreviousData });

export const agesQuery = (path?: string) =>
  queryOptions({
    queryKey: ["ages", path ?? ""],
    queryFn: () => api.get<AgesResponse>(`/ages${path ? `?path=${q(path)}` : ""}`),
    retry: false,
  });
export const useAges = (path?: string) =>
  useQuery({ ...agesQuery(path), placeholderData: keepPreviousData });

export const childrenQuery = (path: string | undefined, small = false) =>
  queryOptions({
    queryKey: ["children", path ?? "", small],
    queryFn: () => api.get<ChildrenResponse>(`/children?limit=2000${small ? "&small=1" : ""}${path ? `&path=${q(path)}` : ""}`),
    retry: false,
  });
export const useChildren = (path: string | undefined, small = false) =>
  useQuery({ ...childrenQuery(path, small), placeholderData: keepPreviousData });

export const sourcesQuery = queryOptions({ queryKey: ["sources"], queryFn: () => api.get<Flows>("/sources"), retry: false });
export const useSources = () => useQuery(sourcesQuery);
export const packagesQuery = queryOptions({ queryKey: ["packages"], queryFn: () => api.get<Packages>("/packages"), retry: false });
export const usePackages = (enabled = true) => useQuery({ ...packagesQuery, enabled });

export const filesQuery = (path: string | undefined, minSize = 100 << 20, olderThanDays = 0) =>
  queryOptions({
    queryKey: ["files", path ?? "", minSize, olderThanDays],
    queryFn: () => api.get<FilesResponse>(`/files?limit=2000&minSize=${minSize}&olderThanDays=${olderThanDays}${path ? `&path=${q(path)}` : ""}`),
    retry: false,
  });
export const useFiles = (path: string | undefined, minSize: number, olderThanDays: number) =>
  useQuery({ ...filesQuery(path, minSize, olderThanDays), placeholderData: keepPreviousData });

export const useSearch = (term: string) =>
  useQuery({ queryKey: ["search", term], queryFn: () => api.get<SearchResponse>(`/search?limit=30&q=${q(term)}`), enabled: term.length > 1 });

export const presetsQuery = queryOptions({ queryKey: ["presets"], queryFn: () => api.get<PresetView[]>("/presets"), retry: false });
export const usePresets = () => useQuery(presetsQuery);
export const opsQuery = queryOptions({ queryKey: ["ops"], queryFn: () => api.get<OpsResponse>("/ops?limit=500") });
export const useOps = () => useQuery(opsQuery);
export const settingsQuery = queryOptions({ queryKey: ["settings"], queryFn: () => api.get<Settings>("/settings") });
export const useSettings = () => useQuery(settingsQuery);
/** Plans an assistant or the CLI made that wait for the person here. */
export const usePendingPlans = () => useQuery({ queryKey: ["plans", "pending"], queryFn: () => api.get<PendingPlans>("/plans"), refetchInterval: 30_000 });
export const appsQuery = queryOptions({ queryKey: ["apps"], queryFn: () => api.get<AppsResponse>("/apps"), retry: false });
export const useApps = () => useQuery(appsQuery);
/** The duplicate search: polled while it runs, so progress shows even without the event stream. */
export const duplicatesQuery = queryOptions({
  queryKey: ["duplicates"],
  queryFn: () => api.get<DuplicatesState>("/duplicates"),
  refetchInterval: (q) => (q.state.data?.running ? 700 : false),
});
export const useDuplicates = () => useQuery(duplicatesQuery);

export function useFindDuplicates() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (req: DuplicatesRequest) => api.post<DuplicatesState>("/duplicates", req),
    onSuccess: (st) => qc.setQueryData(["duplicates"], st),
  });
}

export function useStopDuplicates() {
  const qc = useQueryClient();
  return useMutation({ mutationFn: () => api.del<DuplicatesState>("/duplicates/current"), onSettled: () => qc.invalidateQueries({ queryKey: ["duplicates"] }) });
}
export const useDisks = (enabled = true) => useQuery({ queryKey: ["disks"], queryFn: () => api.get<Disk[]>("/volumes"), staleTime: 10_000, enabled });
export const useWebAccess = () => useQuery({ queryKey: ["web"], queryFn: () => api.get<WebAccess>("/web"), retry: false });
export const useDaemon = () => useQuery({ queryKey: ["daemon"], queryFn: () => api.get<Daemon>("/daemon"), refetchInterval: 15_000 });
export const historyQuery = queryOptions({ queryKey: ["history"], queryFn: () => api.get<HistoryResponse>("/history") });
export const useHistory = () => useQuery(historyQuery);
/** The newest scan against the one before it of the same folder; fails while there is only one. */
export const latestDiffQuery = queryOptions({ queryKey: ["diff", "latest"], queryFn: () => api.get<DiffResponse>("/history/diff"), retry: false });
export const useLatestDiff = () => useQuery(latestDiffQuery);
export const diffQuery = (from: string, to: string) =>
  queryOptions({ queryKey: ["diff", from, to], queryFn: () => api.get<DiffResponse>(`/history/diff?from=${q(from)}&to=${q(to)}`), enabled: !!from && !!to, retry: false });
export const useDiff = (from: string, to: string) => useQuery(diffQuery(from, to));

/** Everything that shows scan results; refreshed after a scan or a cleanup. */
export const resultKeys = [["status"], ["volume"], ["findings"], ["tree"], ["ages"], ["children"], ["search"], ["presets"], ["history"], ["diff"], ["apps"], ["duplicates"], ["files"], ["sources"], ["packages"]];

export function useRefreshResults() {
  const qc = useQueryClient();
  return () => resultKeys.forEach((k) => qc.invalidateQueries({ queryKey: k }));
}

export function useStartScan() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (req: ScanRequest) => api.post<ScanState>("/scans", req),
    onSuccess: () => qc.invalidateQueries({ queryKey: ["status"] }),
  });
}

export function useStopScan() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: () => api.del<ScanState>("/scans/current"),
    onSettled: () => qc.invalidateQueries({ queryKey: ["status"] }),
  });
}

export const useMakePlan = () => useMutation({ mutationFn: (req: PlanRequest) => api.post<Plan>("/plans", req) });

export function useRunPlan() {
  const refresh = useRefreshResults();
  const qc = useQueryClient();
  return useMutation({
    mutationFn: async (id: string) => {
      await api.post<Plan>(`/plans/${id}/approve`);
      return api.post<PlanResult>(`/plans/${id}/execute`);
    },
    onSettled: () => {
      refresh();
      qc.invalidateQueries({ queryKey: ["ops"] });
    },
  });
}

export function useUndo() {
  const refresh = useRefreshResults();
  const qc = useQueryClient();
  const [restored, setRestored] = useState(() => ({ endpoint: apiBase(), ids: new Set<string>() }));
  const mutation = useMutation({
    mutationFn: restoreOperation,
    onSuccess: (outcome) => setRestored((previous) => ({ endpoint: outcome.endpoint, ids: new Set([...(previous.endpoint === outcome.endpoint ? previous.ids : []), outcome.id]) })),
    onSettled: () => {
      refresh();
      qc.invalidateQueries({ queryKey: ["ops"] });
    },
  });
  return { ...mutation, data: mutation.data?.endpoint === apiBase() ? mutation.data : undefined, restoredIds: restored.endpoint === apiBase() ? restored.ids : new Set<string>() };
}

export function useSetNote() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (n: { key: string; text: string }) => api.post("/notes", n),
    onSuccess: () => ["findings", "children", "notes"].forEach((k) => qc.invalidateQueries({ queryKey: [k] })),
  });
}

export function useIgnore() {
  const refresh = useRefreshResults();
  return useMutation({
    mutationFn: ({ id, undo }: { id: string; undo?: boolean }) => (undo ? api.del(`/ignores/${q(id)}`) : api.post("/ignores", { findingId: id })),
    onSuccess: refresh,
  });
}

/** Install, restart or uninstall the background service; when it is the one serving, it answers before it goes. */
export function useDaemonAction() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (act: "install" | "restart" | "uninstall") => api.post<Daemon>(`/daemon/${act}`, {}),
    onSuccess: (d) => qc.setQueryData(["daemon"], d),
  });
}

export function useSaveSettings() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (s: Partial<Settings>) => api.post<Settings>("/settings", s),
    onSuccess: (s) => qc.setQueryData(["settings"], s),
  });
}

export const useReveal = () => useMutation({ mutationFn: (path: string) => api.post("/reveal", { path }) });

export const useNotes = () => useQuery({ queryKey: ["notes"], queryFn: () => api.get<Record<string, string>>("/notes") });
