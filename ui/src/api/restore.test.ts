import { afterEach, expect, test } from "bun:test";
import { ApiError, setTokenForTests } from "./client.ts";
import { restoreAttentionMessage, restoreFailureResult, restoreOperation } from "./restore.ts";

const fetchBefore = globalThis.fetch;
afterEach(() => { globalThis.fetch = fetchBefore; setTokenForTests(""); });
const result = () => ({ operation: { id: "undo-file", planId: "plan", path: "/SampleDisk/File", action: "undo", time: "2026-11-14T12:00:00Z", bytes: 42, result: "done", logError: "fixture log permission denied" }, receiptSaved: false });

test("a matching receipt failure is a completed restore needing attention", async () => {
  globalThis.fetch = (async () => new Response(JSON.stringify({ code: "restore-incomplete", error: "restored file, receipt failed", result: result() }), { status: 500 })) as typeof fetch;
  const outcome = await restoreOperation("file");
  expect(outcome.status).toBe("attention");
  expect(outcome.id).toBe("file");
});

test("normal legacy empty success still completes", async () => {
  globalThis.fetch = (async () => new Response(null, { status: 204 })) as typeof fetch;
  expect((await restoreOperation("file")).status).toBe("completed");
});

test("malformed or unrelated error payloads cannot claim a restore", () => {
  for (const candidate of [null, {}, { ...result(), operation: { ...result().operation, id: "undo-other" } }, { ...result(), operation: { ...result().operation, result: "failed" } }, { ...result(), operation: { ...result().operation, action: "trash" } }, { ...result(), receiptSaved: true }, { ...result(), receiptSaved: "false" }, { ...result(), scanError: 7 }]) {
    expect(restoreFailureResult(new ApiError(500, "fixture", "restore-incomplete", candidate), "file")).toBeNull();
  }
  expect(restoreFailureResult(new ApiError(400, "fixture", "restore-incomplete", result()), "file")).toBeNull();
  expect(restoreFailureResult(new ApiError(500, "fixture", "different-code", result()), "file")).toBeNull();
});

test("a saved receipt with a scan error describes the actual followup", () => {
  const value = { ...result(), operation: { ...result().operation, logError: undefined }, receiptSaved: true, scanError: "fixture save error" };
  expect(restoreFailureResult(new ApiError(500, "restored", "restore-incomplete", value), "file")).toEqual(value);
  expect(restoreAttentionMessage(value)).toContain("Scan again");
  expect(restoreAttentionMessage(value)).not.toContain("temporary receipt");
});

test("a late reply from an older credential cannot enter current restore state", async () => {
  let reply!: (response: Response) => void;
  globalThis.fetch = (() => new Promise<Response>((resolve) => { reply = resolve; })) as typeof fetch;
  setTokenForTests("old-fixture");
  const pending = restoreOperation("file");
  setTokenForTests("new-fixture"); reply(new Response(null, { status: 204 }));
  await expect(pending).rejects.toThrow("Connection changed");
});
