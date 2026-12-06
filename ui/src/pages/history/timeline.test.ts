import { expect, test } from "bun:test";
import { bytes } from "#/lib/format.ts";
import { niceTicks, scale, tellApart } from "./timeline.ts";

test("ticks are round byte steps covering the data", () => {
  const t = niceTicks(463e9, 478e9, 4);
  expect(t[0]).toBeLessThanOrEqual(463e9);
  expect(t.at(-1)!).toBeGreaterThanOrEqual(478e9);
  const step = t[1] - t[0];
  expect([1e9, 2e9, 2.5e9, 5e9, 10e9]).toContain(step);
});

test("a flat series still gets a range", () => {
  const t = niceTicks(470e9, 470e9, 4);
  expect(t.length).toBeGreaterThanOrEqual(2);
  expect(t[0]).toBeLessThan(470e9);
});

test("a tiny delta on a large disk spans enough for distinct gigabyte labels", () => {
  const t = niceTicks(470.68e9, 470.72e9, 4);
  const labels = t.map(bytes);
  expect(new Set(labels).size).toBe(labels.length);
  expect(t.at(-1)! - t[0]).toBeGreaterThanOrEqual(5e9);
});

test("scale maps the domain onto the range, inverted for y", () => {
  const y = scale([0, 100], [200, 0]);
  expect(y(0)).toBe(200);
  expect(y(100)).toBe(0);
  expect(y(50)).toBe(100);
});

test("seconds appear only for scans that share a minute", () => {
  const label = (iso: string, seconds: boolean) => iso.slice(11, seconds ? 19 : 16);
  const times = ["2026-01-01T10:00:05Z", "2026-01-01T10:00:40Z", "2026-01-01T10:05:00Z"];
  expect(tellApart(times, label)).toEqual(["10:00:05", "10:00:40", "10:05"]);
  expect(tellApart(times.slice(2), label)).toEqual(["10:05"]);
});
