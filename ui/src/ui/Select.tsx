import { Check, ChevronDown } from "lucide-react";
import { useEffect, useId, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";

export interface SelectOption {
  value: string;
  label: string;
  disabled?: boolean;
}

export function Select({
  value,
  onChange,
  options,
  placeholder = "Choose…",
  disabled,
  className,
  "aria-label": ariaLabel,
  "aria-labelledby": ariaLabelledBy,
}: {
  value?: string;
  onChange: (value: string) => void;
  options: SelectOption[];
  placeholder?: string;
  disabled?: boolean;
  className?: string;
  "aria-label"?: string;
  "aria-labelledby"?: string;
}) {
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(-1);
  const [pos, setPos] = useState<{ top: number; left: number; minWidth: number }>({ top: 0, left: 0, minWidth: 0 });
  const triggerRef = useRef<HTMLButtonElement>(null);
  const menuRef = useRef<HTMLDivElement>(null);
  const listId = useId();

  const current = options.find((o) => o.value === value);

  const step = (from: number, dir: 1 | -1) => {
    const n = options.length;
    for (let i = 1; i <= n; i++) {
      const idx = (from + dir * i + n) % n;
      if (!options[idx].disabled) return idx;
    }
    return -1;
  };

  const openMenu = (initial?: number) => {
    const sel = options.findIndex((o) => o.value === value && !o.disabled);
    const fallback = options.findIndex((o) => !o.disabled);
    setActive(initial ?? (sel >= 0 ? sel : fallback));
    setOpen(true);
  };

  const pick = (opt: SelectOption) => {
    if (opt.disabled) return;
    onChange(opt.value);
    setOpen(false);
    triggerRef.current?.focus();
  };

  useLayoutEffect(() => {
    if (!open || !triggerRef.current || !menuRef.current) return;
    const r = triggerRef.current.getBoundingClientRect();
    const mw = menuRef.current.offsetWidth;
    const mh = menuRef.current.offsetHeight;
    const w = Math.max(r.width, mw);
    const left = Math.max(8, Math.min(innerWidth - w - 8, r.left));
    const below = r.bottom + 6 + mh <= innerHeight - 8 || r.top - 6 - mh < 8;
    const top = below ? r.bottom + 6 : Math.max(8, r.top - 6 - mh);
    setPos({ top, left, minWidth: r.width });
  }, [open, options.length]);

  useEffect(() => {
    if (!open) return;
    const onPointer = (e: PointerEvent) => {
      const t = e.target as Node | null;
      if (triggerRef.current?.contains(t) || menuRef.current?.contains(t)) return;
      setOpen(false);
    };
    const onScroll = (e: Event) => {
      if (e.target instanceof Node && menuRef.current?.contains(e.target)) return;
      setOpen(false);
    };
    const onResize = () => setOpen(false);
    addEventListener("pointerdown", onPointer, true);
    addEventListener("scroll", onScroll, true);
    addEventListener("resize", onResize);
    return () => {
      removeEventListener("pointerdown", onPointer, true);
      removeEventListener("scroll", onScroll, true);
      removeEventListener("resize", onResize);
    };
  }, [open]);

  const onKeyDown = (e: React.KeyboardEvent) => {
    if (!open) {
      if (e.key === "ArrowDown") {
        e.preventDefault();
        openMenu(step(-1, 1));
      } else if (e.key === "ArrowUp") {
        e.preventDefault();
        openMenu(step(0, -1));
      } else if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        openMenu();
      }
      return;
    }
    if (e.key === "Escape") {
      e.preventDefault();
      setOpen(false);
      triggerRef.current?.focus();
    } else if (e.key === "ArrowDown") {
      e.preventDefault();
      setActive((i) => step(i < 0 ? -1 : i, 1));
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      setActive((i) => step(i < 0 ? 0 : i, -1));
    } else if (e.key === "Home") {
      e.preventDefault();
      setActive(options.findIndex((o) => !o.disabled));
    } else if (e.key === "End") {
      e.preventDefault();
      for (let i = options.length - 1; i >= 0; i--) {
        if (!options[i].disabled) {
          setActive(i);
          break;
        }
      }
    } else if (e.key === "Enter" || e.key === " ") {
      e.preventDefault();
      if (active >= 0 && options[active]) pick(options[active]);
    }
  };

  return (
    <>
      <button
        ref={triggerRef}
        type="button"
        className={`select ${className ?? ""}`}
        disabled={disabled}
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={open ? listId : undefined}
        aria-label={ariaLabel}
        aria-labelledby={ariaLabelledBy}
        onClick={() => (open ? setOpen(false) : openMenu())}
        onKeyDown={onKeyDown}
      >
        <span className="ellipsis">{current ? current.label : <span className="faint">{placeholder}</span>}</span>
        <ChevronDown size={14} className="select-icon" aria-hidden />
      </button>
      {open &&
        typeof document !== "undefined" &&
        createPortal(
          <div
            ref={menuRef}
            id={listId}
            role="listbox"
            className="select-menu"
            style={{ top: pos.top, left: pos.left, minWidth: pos.minWidth }}
            aria-label={ariaLabel}
            aria-labelledby={ariaLabelledBy}
          >
            {options.map((o, i) => (
              <button
                key={o.value}
                type="button"
                role="option"
                className="select-option"
                aria-selected={o.value === value}
                data-active={i === active || undefined}
                disabled={o.disabled}
                onMouseEnter={() => !o.disabled && setActive(i)}
                onClick={() => pick(o)}
              >
                <span className="ellipsis">{o.label}</span>
                {o.value === value && <Check size={14} className="select-check" aria-hidden />}
              </button>
            ))}
          </div>,
          document.body,
        )}
    </>
  );
}
