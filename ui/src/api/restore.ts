import { ApiError, api, apiBase, token } from "./client.ts";
import type { RestoreResult } from "./types.gen.ts";

export type RestoreOutcome = { id: string; endpoint: string; status: "completed" } | { id: string; endpoint: string; status: "attention"; result: RestoreResult };

export function restoreFailureResult(error: unknown, id: string): RestoreResult | null {
  if (!(error instanceof ApiError) || error.status !== 500 || error.code !== "restore-incomplete") return null;
  const result = error.result as Partial<RestoreResult> | null;
  if (!result || typeof result !== "object" || typeof result.receiptSaved !== "boolean") return null;
  const op = result.operation;
  if (!op || op.id !== `undo-${id}` || op.action !== "undo" || op.result !== "done" || typeof op.path !== "string" || !op.path || typeof op.planId !== "string" || typeof op.time !== "string" || typeof op.bytes !== "number" || !Number.isFinite(op.bytes) || op.bytes < 0) return null;
  if (op.logError != null && typeof op.logError !== "string") return null;
  if (result.scanError != null && typeof result.scanError !== "string") return null;
  const logFailed = !!op.logError;
  if (result.receiptSaved === logFailed || (!logFailed && !result.scanError)) return null;
  return result as RestoreResult;
}

export async function restoreOperation(id: string): Promise<RestoreOutcome> {
  const endpoint = apiBase(), credential = token();
  let result: RestoreResult | null = null;
  try { await api.post(`/ops/${encodeURIComponent(id)}/undo`); }
  catch (error) { result = restoreFailureResult(error, id); if (!result) throw error; }
  if (endpoint !== apiBase() || credential !== token()) throw new Error("Connection changed before confirmation. Refresh history to see the restore result.");
  return result ? { id, endpoint, status: "attention", result } : { id, endpoint, status: "completed" };
}

export function restoreAttentionMessage(result: RestoreResult): string {
  return "Your file is back in its original location." +
    (!result.receiptSaved ? " History couldn’t be saved; this session keeps a temporary receipt." : "") +
    (result.scanError ? " Scan again to refresh space totals." : "");
}
