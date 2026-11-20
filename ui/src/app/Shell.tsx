import { Link, useRouterState } from "@tanstack/react-router";
import { Activity, AppWindow, Bot, ChartLine, CircleArrowUp, Copy, Waypoints, CircleHelp, Compass, Gauge, ListChecks, RefreshCw, Search, Settings, Square } from "lucide-react";
import { useEffect, useLayoutEffect, useRef, type ReactNode } from "react";
import { usePendingPlans, useStatus, useStopScan } from "#/api/hooks.ts";
import { useScan } from "#/lib/fda.ts";
import { ago, bytes, count, diskName, percent } from "#/lib/format.ts";
import { useLive } from "#/lib/live.ts";
import { usePalette } from "#/lib/palette.ts";
import { useSheet } from "#/lib/sheet.ts";
import { isBehind, pageVersion, shortVersion, versionLabel } from "#/lib/version.ts";
import { Command } from "#/ui/Command.tsx";
import { SelectionTray } from "./SelectionTray.tsx";
import { tourSeen, useTour } from "./tour.ts";

let offered = false;

const nav = [
  { to: "/", label: "Overview", icon: Gauge },
  { to: "/explore", label: "Explore", icon: Compass },
  { to: "/findings", label: "Findings", icon: ListChecks },
  { to: "/apps", label: "Apps", icon: AppWindow },
  { to: "/duplicates", label: "Duplicates", icon: Copy },
  { to: "/sources", label: "Sources", icon: Waypoints },
  { to: "/history", label: "History", icon: ChartLine },
  { to: "/activity", label: "Activity", icon: Activity },
  { to: "/settings", label: "Settings", icon: Settings },
] as const;

export function Shell({ children }: { children: ReactNode }) {
  // The page on screen, not the one being loaded: title, width and scroll change together with the content.
  const { pathname, hash } = useRouterState({ select: (r) => r.resolvedLocation ?? r.location });
  const wide = pathname.startsWith("/explore");
  const content = useRef<HTMLDivElement>(null);
  const side = useRef<HTMLElement>(null);
  // A new page starts at its top, set before it is painted; one opened at an anchor scrolls there itself.
  useLayoutEffect(() => {
    if (!hash && content.current) content.current.scrollTop = 0;
    if (typeof matchMedia === "function" && matchMedia("(max-width: 760px)").matches) {
      side.current?.querySelector<HTMLElement>('.nav[data-status="active"]')?.scrollIntoView({ inline: "center", block: "nearest" });
    }
  }, [pathname]);
  const status = useStatus();
  const hasScan = !!status.data?.last;
  const version = status.data?.version;
  const startTour = useTour((s) => s.start);
  // The tour starts by itself once, on the overview, as soon as there is a scan to show; it never pulls
  // someone away from the page they opened.
  useEffect(() => {
    if (hasScan && pathname === "/" && !offered && !tourSeen()) {
      offered = true;
      startTour();
    }
  }, [hasScan, pathname, startTour]);
  return (
    <div className="shell">
      <aside className="side" ref={side}>
        <Link to="/" className="brand" aria-label="ebb, go to the overview">
          <img src="/favicon.svg" width={26} height={26} alt="" />
          ebb
          {version && <span className="brand-version num" data-tip="The version of ebb running on this Mac">{versionLabel(version)}</span>}
        </Link>
        <nav className="stack" style={{ gap: 2 }} aria-label="Pages">
          {nav.map(({ to, label, icon: Icon }) => (
            <Link key={to} to={to} className="nav" activeOptions={{ exact: to === "/" }}>
              <Icon size={16} aria-hidden />
              {label}
            </Link>
          ))}
        </nav>
        <DiskMeter />
      </aside>
      <div className="main">
        <TopBar title={nav.find((n) => (n.to === "/" ? pathname === "/" : pathname.startsWith(n.to)))?.label ?? ""} />
        <div className="content" ref={content}>
          <UpdateNotice />
          <Pending />
          <div className={wide ? "page wide" : "page"}>{children}</div>
        </div>
        <SelectionTray />
      </div>
    </div>
  );
}

/** The hosted window follows the latest release while ebb on the Mac waits for Homebrew, so it asks for the update. */
function UpdateNotice() {
  const local = useStatus().data?.version;
  if (!isBehind(local)) return null;
  return (
    <div className="pending" role="status">
      <CircleArrowUp size={16} aria-hidden />
      <span>
        This page is from ebb {shortVersion(pageVersion)} and this Mac runs {shortVersion(local ?? "")}. Some parts may not work until you update and start ebb again.
      </span>
      <Command value="brew upgrade ebb && ebb open" />
    </div>
  );
}

/** A plan an assistant or the terminal made waits for the person: the window is where they see it. */
function Pending() {
  const pending = usePendingPlans();
  const open = useSheet((s) => s.open);
  const plan = pending.data?.plans?.[0];
  if (!plan) return null;
  const items = (plan.items ?? []).filter((i) => !i.blocked && i.action.kind !== "manual").length;
  const who = plan.source === "mcp" ? "An assistant" : "The terminal";
  return (
    <div className="pending" role="status">
      <Bot size={16} aria-hidden />
      <span>
        {who} asks to clean {items} {items === 1 ? "item" : "items"}, about <strong>{bytes(plan.bytes)}</strong>. Nothing happens until you approve it.
      </span>
      <button className="btn small primary" onClick={() => open({ planId: plan.id })}>Review</button>
    </div>
  );
}

/** How full the disk is, always in view. The status colour appears only when space is actually low. */
function DiskMeter() {
  const status = useStatus();
  const last = status.data?.last;
  if (!last) return null;
  const total = Math.max(1, last.used + last.free);
  const used = last.used / total;
  const low = last.free / total < 0.1;
  return (
    <div className="disk-meter" data-low={low || undefined}>
      <div className="row between small-text">
        <span className="medium ellipsis">{diskName(last.root)}</span>
        <span className="num faint">{percent(used)} full</span>
      </div>
      <div className="meter" role="img" aria-label={`${percent(used)} of the disk used, ${bytes(last.free)} free`}>
        <i style={{ transform: `scaleX(${used})` }} />
      </div>
      <span className="faint small-text num">
        {low ? <span className="low">Low on space · </span> : null}
        {bytes(last.free)} free
      </span>
    </div>
  );
}

function TopBar({ title }: { title: string }) {
  const status = useStatus();
  const { run: scan, start } = useScan();
  const stop = useStopScan();
  const live = useLive((s) => s.scan);
  const openPalette = usePalette((s) => s.setOpen);
  const startTour = useTour((s) => s.start);
  const running = status.data?.scan.running || start.isPending || !!live;
  const last = status.data?.last;
  // A rescan reads about as many files as the last one did; that is the best estimate there is.
  const share = live && last?.files && !(status.data?.changes?.ready && !status.data.changes.lost) ? Math.min(0.99, live.files / last.files) : null;
  const ch = status.data?.changes;
  const changed = ch && ch.ready && !ch.lost ? ch.folders : 0;
  const quick = !!ch && ch.ready && !ch.lost;
  return (
    <header className="topbar">
      <span className="topbar-title">{title}</span>
      {running ? (
        <span className="scan-pill" data-state="running" role="status" aria-label={live ? `Scanning, ${count(live.files)} files read` : "Scanning"}>
          <span className="pulse" aria-hidden />
          <span>Scanning</span>
          <span className="pill-count num">{count(live?.files ?? 0)}</span>
          <span className="faint">files</span>
          <span className={`pill-track${share === null ? "" : " known"}`} aria-hidden>
            <i style={share === null ? undefined : { transform: `scaleX(${share})` }} />
          </span>
          <span className="pill-pct num faint">{share === null ? "" : `${Math.round(share * 100)}%`}</span>
          <button className="btn small ghost" disabled={stop.isPending} onClick={() => stop.mutate()} data-tip="Stops reading. Your last scan stays as it was.">
            <Square size={10} aria-hidden fill="currentColor" /> Stop
          </button>
        </span>
      ) : last ? (
        <span className="scan-pill" data-tip={`${last.root} · ${count(last.files)} files${last.incremental ? `, updated in ${(last.elapsed / 1e9).toFixed(1)} s` : ` in ${Math.round(last.elapsed / 1e9)} s`}`}>
          {last.incremental ? "Updated" : "Scanned"} {ago(last.time)}
          {changed > 0 && <span className="faint num"> · {count(changed)} {changed === 1 ? "folder" : "folders"} changed</span>}
        </span>
      ) : null}
      <span className="grow" />
      <button className="btn topbar-search" onClick={() => openPalette(true)}>
        <Search size={14} aria-hidden />
        <span>Go to, find a folder, clean…</span>
        <kbd>⌘K</kbd>
      </button>
      <button className="icon-btn" onClick={startTour} aria-label="Take the tour" data-tip="Take the tour" data-tour="help">
        <CircleHelp size={17} />
      </button>
      {!running && (
        <button
          className="btn primary"
          onClick={() => scan({ root: status.data?.last?.root })}
          data-tip={last ? (quick ? "Reads again only the folders that changed since the last scan, usually in seconds. ⌘K has “Scan everything again”." : "Reads every folder; ebb does not know yet what changed.") : undefined}
        >
          <RefreshCw size={14} aria-hidden />
          {last ? "Scan again" : "Scan this Mac"}
        </button>
      )}
    </header>
  );
}
