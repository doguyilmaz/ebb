import { expect, test } from "bun:test";
import { QueryClient } from "@tanstack/react-query";
import { listen } from "./events.ts";
import { resultKeys } from "./hooks.ts";
import { useLive } from "#/lib/live.ts";

class EventSourceFixture {
  handlers = new Map<string, (event: { data: string }) => void>();
  onerror: (() => void) | null = null;
  closed = false;
  constructor(readonly url: string) {}
  addEventListener(name: string, handler: (event: { data: string }) => void) { this.handlers.set(name, handler); }
  close() { this.closed = true; }
  emit(name: string, data = "{}") { this.handlers.get(name)?.({ data }); }
}

async function withEvents(body: (fixture: { qc: QueryClient; sources: EventSourceFixture[]; retries: { run: () => unknown; timer: ReturnType<typeof setTimeout> }[]; off: () => void }) => Promise<void> | void) {
  const fetchBefore = globalThis.fetch;
  const sourceBefore = Object.getOwnPropertyDescriptor(globalThis, "EventSource");
  const timerBefore = globalThis.setTimeout;
  const sources: EventSourceFixture[] = [];
  const retries: { run: () => unknown; timer: ReturnType<typeof setTimeout> }[] = [];
  let opened!: () => void;
  const ready = new Promise<void>((resolve) => (opened = resolve));
  Object.defineProperty(globalThis, "EventSource", { configurable: true, value: class extends EventSourceFixture {
    constructor(url: string) { super(url); sources.push(this); opened(); }
  } });
  globalThis.setTimeout = ((callback: TimerHandler, delay?: number, ...args: unknown[]) => {
    const timer = timerBefore(callback as (...args: unknown[]) => void, delay, ...args);
    if (delay === 2000 && typeof callback === "function") retries.push({ run: () => callback(...args), timer });
    return timer;
  }) as typeof setTimeout;
  globalThis.fetch = (async () => new Response(JSON.stringify({ ticket: "owned-test-ticket" }))) as typeof fetch;
  const qc = new QueryClient();
  for (const key of [...resultKeys.map((key) => key[0]), "ops", "plans", "settings"]) qc.setQueryData([key], {});
  const off = listen(qc);
  try { await ready; await body({ qc, sources, retries, off }); }
  finally {
    off(); retries.forEach(({ timer }) => clearTimeout(timer)); qc.clear(); useLive.getState().setScan(null);
    globalThis.fetch = fetchBefore; globalThis.setTimeout = timerBefore;
    if (sourceBefore) Object.defineProperty(globalThis, "EventSource", sourceBefore);
    else Reflect.deleteProperty(globalThis, "EventSource");
  }
}

test("a cleanup from another client refreshes every affected view and the operation log", async () => {
  await withEvents(({ qc, sources }) => {
    sources[0].emit("plan.done");
    for (const key of ["files", "packages", "sources", "apps", "duplicates", "status", "ops"]) expect(qc.getQueryState([key])?.isInvalidated).toBe(true);
  });
});

test("an explicit missed-event marker clears stale scan progress and invalidates results, receipts and reviews", async () => {
  await withEvents(({ qc, sources }) => {
    const source = sources[0];
    expect(source.url).toContain("resync=1");
    source.emit("scan.progress", JSON.stringify({ dirs: 1, files: 2, bytes: 0, problems: 0, path: "/owned", elapsedMs: 1 }));
    expect(useLive.getState().scan?.files).toBe(2);
    source.emit("sync.required");
    expect(useLive.getState().scan).toBe(null);
    for (const key of [...resultKeys.map((key) => key[0]), "ops", "plans"]) expect(qc.getQueryState([key])?.isInvalidated).toBe(true);
    expect(qc.getQueryState(["settings"])?.isInvalidated).toBe(false);
  });
});

test("a replacement hello refreshes state once and callbacks from retired sources stay inactive", async () => {
  await withEvents(async ({ qc, sources, retries, off }) => {
    const first = sources[0];
    first.emit("hello"); expect(qc.getQueryState(["status"])?.isInvalidated).toBe(false);
    first.onerror?.(); first.onerror?.(); expect(retries.length).toBe(1);
    first.emit("plan.done"); expect(qc.getQueryState(["status"])?.isInvalidated).toBe(false);
    clearTimeout(retries[0].timer); await retries[0].run();
    const second = sources[1]; expect(second).toBeDefined();
    first.onerror?.(); expect(second.closed).toBe(false); expect(retries.length).toBe(1);
    second.emit("hello");
    for (const key of ["status", "apps", "ops", "plans"]) expect(qc.getQueryState([key])?.isInvalidated).toBe(true);
    for (const key of ["status", "ops"]) qc.setQueryData([key], {});
    off(); second.emit("plan.done"); first.emit("plan.done");
    expect(qc.getQueryState(["status"])?.isInvalidated).toBe(false);
    expect(qc.getQueryState(["ops"])?.isInvalidated).toBe(false);
  });
});
