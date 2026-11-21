import { useLayoutEffect, useState } from "react";
import type { Flows } from "#/api/types.gen.ts";
import { usePackages, useSources } from "#/api/hooks.ts";
import { bytes } from "#/lib/format.ts";
import { readPrefs, savePrefs } from "#/lib/prefs.ts";
import { useTouring } from "#/app/tour.ts";
import { PageHead } from "#/ui/PageHead.tsx";
import { Loading, Problem } from "#/ui/states.tsx";
import { FlowChart, kindLabel, MIN_CHART_WIDTH } from "./FlowChart.tsx";
import { Packages } from "./Packages.tsx";

type Tab = "flows" | "packages";

function FlowsTab({ flows }: { flows: Flows }) {
  const [table, setTable] = useState<HTMLDetailsElement | null>(null);
  const [width, setWidth] = useState(MIN_CHART_WIDTH);
  useLayoutEffect(() => {
    if (!table) return;
    const ro = new ResizeObserver(([e]) => setWidth(Math.round(e.contentRect.width)));
    ro.observe(table);
    return () => ro.disconnect();
  }, [table]);
  const narrow = width < MIN_CHART_WIDTH;
  return (
    <>
      {!narrow && (
        <section className="card flows-card" data-tour="flows">
          <FlowChart flows={flows} width={width} />
        </section>
      )}
      <details className="card flows-table" ref={setTable} open={narrow} data-tour={narrow ? "flows" : undefined}>
        <summary>As a table</summary>
        <table>
          <thead>
            <tr>
              <th>Owner</th>
              <th>Kind</th>
              <th className="num">Size</th>
            </tr>
          </thead>
          <tbody>
            {(flows.links ?? [])
              .filter((l) => l.to.startsWith("k:"))
              .map((l) => (
                <tr key={l.from + l.to}>
                  <td>{l.from.slice(2)}</td>
                  <td>{kindLabel(l.to.slice(2))}</td>
                  <td className="num">{bytes(l.bytes)}</td>
                </tr>
              ))}
          </tbody>
        </table>
      </details>
    </>
  );
}

export default function Sources() {
  const [chosen, setTab] = useState<Tab>(() => readPrefs().sourcesTab ?? "flows");
  const tab = useTouring("flows") ? "flows" : chosen;
  const flows = useSources();
  const pkgs = usePackages();
  const pick = (t: Tab) => (setTab(t), savePrefs({ sourcesTab: t }));
  return (
    <>
      <PageHead title="Sources" sub="Where the space comes from: which folders hold it, which tool or app put it there and what kind it is.">
        <div className="seg" role="tablist" aria-label="Show">
          <button role="tab" aria-selected={tab === "flows"} aria-pressed={tab === "flows"} onClick={() => pick("flows")} data-term="sources.flows">Flows</button>
          <button role="tab" aria-selected={tab === "packages"} aria-pressed={tab === "packages"} onClick={() => pick("packages")} data-term="sources.packages">Packages</button>
        </div>
      </PageHead>
      {tab === "flows" ? (
        flows.error ? (
          <Problem error={flows.error} />
        ) : !flows.data ? (
          <Loading />
        ) : (
          <FlowsTab flows={flows.data} />
        )
      ) : pkgs.error ? (
        <Problem error={pkgs.error} />
      ) : !pkgs.data ? (
        <Loading label="Reading the projects' packages…" />
      ) : (
        <Packages data={pkgs.data} />
      )}
    </>
  );
}
