import { expect, test } from "bun:test";
import { renderToStaticMarkup } from "react-dom/server";
import type { Breakdown, Meta } from "#/api/types.gen.ts";
import { term } from "#/lib/glossary.ts";
import { Kpis } from "./Kpis.tsx";

const baseVolume: Breakdown = {
  capacity: 500e9,
  used: 460e9,
  free: 40e9,
  systemUsed: 20e9,
  dataUsed: 440e9,
  purgeable: 0,
  snapshots: null,
  scanned: 400e9,
  notVisible: 0,
  fullDiskAccess: false,
};

const last: Meta = {
  id: "s1",
  root: "/",
  time: "2026-11-21T00:00:00Z",
  files: 1200,
  dirs: 100,
  bytes: 400e9,
  alloc: 400e9,
  used: 460e9,
  free: 40e9,
  elapsed: 2e9,
  incremental: false,
};

test("hides Not visible KPI when 0 B and renders Used and Files read tooltips", () => {
  const html = renderToStaticMarkup(<Kpis volume={baseVolume} reclaimable={10e9} last={last} />);
  expect(html).not.toContain("Not visible");
  expect(html).not.toContain("Full Disk Access shows more");
  expect(html).toContain('data-term="used"');
  expect(html).toContain('data-term="filesRead"');
  expect(term("used")).toBeDefined();
  expect(term("filesRead")).toBeDefined();
});

test("shows Not visible KPI when hidden space is positive", () => {
  const html = renderToStaticMarkup(<Kpis volume={{ ...baseVolume, notVisible: 30e9 }} reclaimable={10e9} last={last} />);
  expect(html).toContain("Not visible");
  expect(html).toContain("Full Disk Access shows more");
});
