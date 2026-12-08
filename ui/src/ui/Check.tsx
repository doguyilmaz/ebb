import { Check as Tick, Minus } from "lucide-react";

/** A three-state checkbox: none, some (of a group) or all. */
export function Check({ state, label, onClick, tour }: { state: "none" | "some" | "all"; label: string; onClick: () => void; tour?: string }) {
  return (
    <span className="check" data-state={state} data-tour={tour}>
      {state === "all" ? <Tick size={13} strokeWidth={3} aria-hidden /> : state === "some" ? <Minus size={13} strokeWidth={3} aria-hidden /> : null}
      <input
        type="checkbox"
        className="check-input"
        checked={state === "all"}
        aria-checked={state === "some" ? "mixed" : undefined}
        aria-label={label}
        onChange={onClick}
        ref={(el) => {
          if (el) el.indeterminate = state === "some";
        }}
      />
    </span>
  );
}
