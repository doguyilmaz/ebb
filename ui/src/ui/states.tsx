import { CircleAlert, RotateCw, type LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { ApiError } from "#/api/client.ts";
import { Welcome } from "#/app/Welcome.tsx";
import { Command } from "./Command.tsx";

export function Loading({ label = "Loading…" }: { label?: string }) {
  return (
    <p className="loading muted" role="status">
      <span className="pulse" aria-hidden /> {label}
    </p>
  );
}

export function Empty({
  icon: Icon,
  title,
  children,
  action,
  card = true,
}: {
  icon?: LucideIcon;
  title: ReactNode;
  children?: ReactNode;
  action?: ReactNode;
  card?: boolean;
}) {
  return (
    <section className={card ? "empty card" : "empty"}>
      {Icon && (
        <span className="empty-icon" aria-hidden>
          <Icon size={20} />
        </span>
      )}
      <h3>{title}</h3>
      {children && <p className="empty-text muted">{children}</p>}
      {action && <div className="empty-action">{action}</div>}
    </section>
  );
}

/** Turns an API error into a sentence with a way forward. */
export function Problem({ error, onRetry, card = true }: { error: unknown; onRetry?: () => void; card?: boolean }) {
  if (error instanceof ApiError && error.code === "never-scanned") return <NeverScanned />;
  if (error instanceof ApiError && error.status === 404 && error.message === "no such endpoint")
    return (
      <section className={card ? "empty card" : "empty"} role="alert">
        <span className="empty-icon" data-tone="error" aria-hidden>
          <CircleAlert size={20} />
        </span>
        <h3>Update ebb on this Mac</h3>
        <p className="empty-text muted">This needs a newer ebb than the one on this Mac. Update it and start ebb again.</p>
        <div className="empty-action">
          <Command value="brew upgrade ebb && ebb open" />
        </div>
      </section>
    );
  const msg = error instanceof Error ? error.message : String(error);
  return (
    <section className={card ? "empty card" : "empty"} role="alert">
      <span className="empty-icon" data-tone="error" aria-hidden>
        <CircleAlert size={20} />
      </span>
      <h3>Could not load this view</h3>
      <p className="empty-text error">{msg}</p>
      {onRetry && (
        <div className="empty-action">
          <button type="button" className="btn" onClick={onRetry}>
            <RotateCw size={14} aria-hidden /> Try again
          </button>
        </div>
      )}
    </section>
  );
}

export function NeverScanned() {
  return <Welcome />;
}
