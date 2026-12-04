"use client";

import { useLayoutEffect, useRef, useState, type KeyboardEvent, type ReactNode } from "react";
import { RichText, richTextToPlain } from "@/components/ui/RichText";
import { useT } from "@/i18n/client";
import { fmt, plural } from "@/i18n/format";
import { cn } from "@/lib/format";

type Selection = { start: number; end: number };
type Action = "h" | "b" | "i" | "ul";

/** Words in the rendered text (markup stripped). */
export function countWords(text: string): number {
  const plain = richTextToPlain(text);
  return plain ? plain.split(/\s+/).length : 0;
}

const ADSENSE_WORDS = 300;

/**
 * Textarea for the RichText Markdown subset (## heading, **bold**, *italic*,
 * - bullets) with a small toolbar, Write/Preview toggle and a live word count.
 */
export function RichTextEditor({
  id,
  value,
  onChange,
  maxLength,
  placeholder,
  minRows = 10,
  adsenseHint = true,
  disabled,
  invalid,
}: {
  id?: string;
  value: string;
  onChange: (v: string) => void;
  maxLength?: number;
  placeholder?: string;
  minRows?: number;
  /** Show the "300+ words helps AdSense" nudge (drama descriptions). */
  adsenseHint?: boolean;
  disabled?: boolean;
  invalid?: boolean;
}) {
  const t = useT().portal.richText;
  const ref = useRef<HTMLTextAreaElement>(null);
  const pendingSel = useRef<Selection | null>(null);
  const [mode, setMode] = useState<"write" | "preview">("write");

  // Auto-grow, and restore the selection after a toolbar edit.
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el || mode !== "write") return;
    el.style.height = "auto";
    el.style.height = `${el.scrollHeight + 2}px`;
    const sel = pendingSel.current;
    if (sel) {
      pendingSel.current = null;
      el.focus();
      el.setSelectionRange(sel.start, sel.end);
    }
  }, [value, mode]);

  const apply = (next: string, sel: Selection) => {
    if (maxLength && next.length > maxLength) return;
    pendingSel.current = sel;
    onChange(next);
  };

  /** Wraps the selection in `mark` (or inserts a sample, selected, when nothing is selected). */
  const wrap = (mark: string, sample: string) => {
    const el = ref.current;
    if (!el) return;
    const { selectionStart: s, selectionEnd: e } = el;
    const selected = value.slice(s, e);
    // Toggle off when the selection is already wrapped.
    if (value.slice(s - mark.length, s) === mark && value.slice(e, e + mark.length) === mark && selected) {
      apply(value.slice(0, s - mark.length) + selected + value.slice(e + mark.length), {
        start: s - mark.length,
        end: e - mark.length,
      });
      return;
    }
    // Keep surrounding spaces outside the markers (`** bold **` would not render).
    const lead = selected.match(/^\s*/)?.[0] ?? "";
    const trail = selected.match(/\s*$/)?.[0] ?? "";
    const core = selected.trim() || sample;
    const inserted = `${lead}${mark}${core}${mark}${trail}`;
    const start = s + lead.length + mark.length;
    apply(value.slice(0, s) + inserted + value.slice(e), { start, end: start + core.length });
  };

  /** Adds (or removes, when every line has it) `prefix` on each selected line. */
  const prefixLines = (prefix: string, sample: string, strip: RegExp) => {
    const el = ref.current;
    if (!el) return;
    const { selectionStart: s, selectionEnd: e } = el;
    const lineStart = value.lastIndexOf("\n", s - 1) + 1;
    const nextBreak = value.indexOf("\n", e);
    const lineEnd = nextBreak === -1 ? value.length : nextBreak;
    const lines = value.slice(lineStart, lineEnd).split("\n");
    if (lines.length === 1 && !lines[0]!.trim()) {
      const text = prefix + sample;
      apply(value.slice(0, lineStart) + text + value.slice(lineEnd), {
        start: lineStart + prefix.length,
        end: lineStart + text.length,
      });
      return;
    }
    const all = lines.every((l) => !l.trim() || l.startsWith(prefix));
    const out = lines
      .map((l) => (!l.trim() ? l : all ? l.slice(prefix.length) : prefix + l.replace(strip, "")))
      .join("\n");
    apply(value.slice(0, lineStart) + out + value.slice(lineEnd), { start: lineStart, end: lineStart + out.length });
  };

  const LINE_MARK = /^(#{1,6}\s+|[-*]\s+)/;
  const run = (key: Action) => {
    if (key === "h") prefixLines("## ", t.headingSample, LINE_MARK);
    else if (key === "b") wrap("**", t.boldSample);
    else if (key === "i") wrap("*", t.italicSample);
    else prefixLines("- ", t.bulletSample, LINE_MARK);
  };

  const actions: { key: Action; label: string; icon: ReactNode; shortcut?: string }[] = [
    { key: "h", label: t.heading, icon: <span className="text-[13px] font-extrabold">H</span> },
    { key: "b", label: t.bold, icon: <span className="text-[13px] font-extrabold">B</span>, shortcut: "B" },
    { key: "i", label: t.italic, icon: <span className="font-serif text-[14px] italic">I</span>, shortcut: "I" },
    {
      key: "ul",
      label: t.bullet,
      icon: (
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden>
          <path d="M9 6h11M9 12h11M9 18h11" />
          <circle cx="4" cy="6" r="1" fill="currentColor" />
          <circle cx="4" cy="12" r="1" fill="currentColor" />
          <circle cx="4" cy="18" r="1" fill="currentColor" />
        </svg>
      ),
    },
  ];

  const onKeyDown = (e: KeyboardEvent<HTMLTextAreaElement>) => {
    if (!(e.metaKey || e.ctrlKey) || e.altKey) return;
    const k = e.key.toLowerCase();
    if (k === "b" || k === "i") {
      e.preventDefault();
      wrap(k === "b" ? "**" : "*", k === "b" ? t.boldSample : t.italicSample);
    }
  };

  const words = countWords(value);

  return (
    <div
      className={cn(
        "overflow-hidden rounded-xl border bg-surface transition-colors focus-within:border-primary focus-within:ring-2 focus-within:ring-primary/25",
        invalid ? "border-danger" : "border-border",
        disabled && "opacity-60",
      )}
    >
      <div className="flex items-center justify-between gap-2 border-b border-border bg-surface-2/50 px-2 py-1.5">
        <div className="flex items-center gap-0.5" role="toolbar" aria-label={t.toolbar} aria-controls={id}>
          {actions.map((a) => (
            <button
              key={a.key}
              type="button"
              onMouseDown={(e) => e.preventDefault()} // keep the textarea selection
              onClick={() => run(a.key)}
              disabled={disabled || mode !== "write"}
              aria-label={a.label}
              title={a.shortcut ? `${a.label} (Ctrl/⌘+${a.shortcut})` : a.label}
              className="grid size-8 place-items-center rounded-lg text-text-muted transition hover:bg-surface-2 hover:text-text disabled:opacity-40 disabled:hover:bg-transparent"
            >
              {a.icon}
            </button>
          ))}
        </div>
        <div className="flex rounded-lg bg-surface-2 p-0.5 text-xs font-semibold" role="group">
          {(["write", "preview"] as const).map((m) => (
            <button
              key={m}
              type="button"
              aria-pressed={mode === m}
              onClick={() => setMode(m)}
              className={cn("rounded-md px-2.5 py-1 transition", mode === m ? "bg-surface text-text shadow" : "text-text-dim hover:text-text")}
            >
              {m === "write" ? t.write : t.preview}
            </button>
          ))}
        </div>
      </div>

      {mode === "write" ? (
        <textarea
          ref={ref}
          id={id}
          value={value}
          onChange={(e) => onChange(e.target.value)}
          onKeyDown={onKeyDown}
          rows={minRows}
          maxLength={maxLength}
          placeholder={placeholder}
          disabled={disabled}
          aria-invalid={invalid || undefined}
          className="block w-full resize-none overflow-hidden bg-transparent px-3.5 py-3 font-mono text-[13px] leading-relaxed text-text placeholder:text-text-dim focus:outline-none"
        />
      ) : (
        <div className="min-h-40 px-4 py-3">
          {value.trim() ? <RichText text={value} size="sm" /> : <p className="text-sm text-text-dim">{t.emptyPreview}</p>}
        </div>
      )}

      <div className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-t border-border px-3 py-2 text-[11px] text-text-dim">
        <span className="hidden sm:inline">{t.syntax}</span>
        <span className="ml-auto tabular-nums">
          {plural(words, t.words)}
          {maxLength ? ` · ${fmt(t.chars, { n: value.length.toLocaleString("en-US"), max: maxLength.toLocaleString("en-US") })}` : ""}
        </span>
        {adsenseHint && (
          <p className={cn("w-full", words >= ADSENSE_WORDS ? "text-success" : "text-text-dim")}>
            {words >= ADSENSE_WORDS ? t.adsenseOk : t.adsenseHint}
          </p>
        )}
      </div>
    </div>
  );
}
