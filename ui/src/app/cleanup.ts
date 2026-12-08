import type { Plan, PlanItem, PlanResult } from "#/api/types.gen.ts";
import { ApiError } from "#/api/client.ts";

export interface SheetState {
  phase: "planning" | "review" | "running" | "done" | "approved";
  plan: Plan | null;
  confirmed: boolean;
  result: PlanResult | null;
  error: string | null;
}

export type SheetAction =
  | { type: "planned"; plan: Plan }
  | { type: "confirm"; value: boolean }
  | { type: "run" }
  | { type: "done"; result: PlanResult; error?: string }
  | { type: "approved" }
  | { type: "error"; message: string };

export const initial: SheetState = { phase: "planning", plan: null, confirmed: false, result: null, error: null };

export function reduce(s: SheetState, a: SheetAction): SheetState {
  switch (a.type) {
    case "planned":
      return { ...initial, phase: "review", plan: a.plan };
    case "confirm":
      return { ...s, confirmed: a.value };
    case "run":
      return { ...s, phase: "running", error: null };
    case "done":
      return { ...s, phase: "done", result: a.result, error: a.error ?? null };
    case "approved":
      return { ...s, phase: "approved", error: null };
    case "error":
      return { ...s, phase: s.plan ? "review" : "planning", error: a.message };
  }
}

export function reviewedBytes(item: PlanItem): number | null {
  if (item.action.kind === "empty-trash" && !item.blocked && !item.trashSizeScoped &&
      item.trashContents?.some((entry) => entry.keptReason)) return null;
  return item.bytes;
}

export function summary(p: Plan) {
  const items = p.items ?? [];
  const runnable = items.filter((i) => !i.blocked && i.action.kind !== "manual");
  return {
    runnable: runnable.length,
    blocked: items.filter((i) => i.blocked).length,
    manual: items.filter((i) => !i.blocked && i.action.kind === "manual").length,
    trash: runnable.filter((i) => i.action.kind === "trash").length,
    bytes: runnable.every((item) => reviewedBytes(item) !== null) ? p.bytes : null,
  };
}

/** Risky plans need the person to tick that they checked the list. */
export function canRun(s: SheetState): boolean {
  if (s.phase !== "review" || !s.plan || summary(s.plan).runnable === 0) return false;
  return !s.plan.needsApproval || s.confirmed;
}

/** Only the explicit, matching execution receipt can finish a failed request. */
export function cleanupFailureResult(error: unknown, planId: string): PlanResult | null {
  if (!(error instanceof ApiError) || error.status !== 500 || error.code !== "cleanup-incomplete") return null;
  const result = error.result as Partial<PlanResult> | null;
  if (!result || result.planId !== planId || ![result.freed, result.done, result.refused, result.failed, result.manual, result.unprocessed ?? 0].every((n) => typeof n === "number" && Number.isSafeInteger(n) && n >= 0)) return null;
  if (!Array.isArray(result.ops) || !result.ops.every((op) => op && typeof op.id === "string" && op.planId === planId && typeof op.path === "string" && typeof op.result === "string")) return null;
  return result as PlanResult;
}
