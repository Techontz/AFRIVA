import Link from "next/link";
import { Fragment, type ReactNode } from "react";
import { cn } from "@/lib/format";

/**
 * Safe renderer for the small Markdown subset used in drama and episode
 * descriptions: blank-line separated paragraphs, `## ` headings, `- ` bullet
 * items, `**bold**` and `*italic*`. Everything else is plain text: React
 * escapes it, and no HTML is ever injected.
 */

type Block = { type: "h"; text: string } | { type: "p"; lines: string[] } | { type: "ul"; items: string[] };

export function parseRichText(src: string | null | undefined): Block[] {
  const blocks: Block[] = [];
  let para: string[] | null = null;
  let list: string[] | null = null;
  const flush = () => {
    if (para?.length) blocks.push({ type: "p", lines: para });
    if (list?.length) blocks.push({ type: "ul", items: list });
    para = null;
    list = null;
  };
  for (const raw of (src ?? "").replace(/\r\n?/g, "\n").split("\n")) {
    const line = raw.trimEnd();
    if (!line.trim()) {
      flush();
    } else if (/^#{2,3}\s+/.test(line.trimStart())) {
      flush();
      blocks.push({ type: "h", text: line.trimStart().replace(/^#{2,3}\s+/, "") });
    } else if (/^[-*]\s+/.test(line.trimStart())) {
      if (para) {
        blocks.push({ type: "p", lines: para });
        para = null;
      }
      (list ??= []).push(line.trimStart().replace(/^[-*]\s+/, ""));
    } else {
      if (list) {
        blocks.push({ type: "ul", items: list });
        list = null;
      }
      (para ??= []).push(line.trim());
    }
  }
  flush();
  return blocks;
}

const INLINE = /\*\*(.+?)\*\*|\*(?=\S)(.+?)(?<=\S)\*/g;
/** https URLs, email addresses and on-site `/info/…` paths (only for our own copy, see `links`). */
const LINKS = /(https:\/\/[^\s<>"]*[^\s<>".,;:)])|([\w.+-]+@[\w-]+(?:\.[\w-]+)+)|(\/info\/[a-z-]+)/g;
const linkClass = "font-semibold text-primary underline-offset-2 hover:underline";

function linkify(text: string, keyPrefix: string): ReactNode[] {
  const out: ReactNode[] = [];
  let last = 0;
  let n = 0;
  for (const m of text.matchAll(LINKS)) {
    const at = m.index ?? 0;
    if (at > last) out.push(text.slice(last, at));
    const key = `${keyPrefix}-l${n++}`;
    if (m[1]) {
      out.push(
        <a key={key} href={m[1]} target="_blank" rel="noopener noreferrer" className={cn(linkClass, "break-all")}>
          {m[1].replace(/^https:\/\//, "")}
        </a>,
      );
    } else if (m[2]) {
      out.push(
        <a key={key} href={`mailto:${m[2]}`} className={linkClass}>
          {m[2]}
        </a>,
      );
    } else {
      out.push(
        <Link key={key} href={m[3]!} className={linkClass}>
          {m[3]}
        </Link>,
      );
    }
    last = at + m[0].length;
  }
  if (last < text.length) out.push(text.slice(last));
  return out;
}

/** `**bold**` and `*italic*` (bold may contain italic); `links` also turns URLs and emails into links. */
export function renderInline(text: string, keyPrefix = "i", links = false): ReactNode[] {
  const out: ReactNode[] = [];
  const plain = (t: string, k: string) => (links ? out.push(...linkify(t, k)) : out.push(t));
  let last = 0;
  let n = 0;
  for (const m of text.matchAll(INLINE)) {
    const at = m.index ?? 0;
    if (at > last) plain(text.slice(last, at), `${keyPrefix}-t${n}`);
    const key = `${keyPrefix}-${n++}`;
    if (m[1] !== undefined) {
      out.push(
        <strong key={key} className="font-semibold text-text">
          {renderInline(m[1], key, links)}
        </strong>,
      );
    } else {
      out.push(<em key={key}>{m[2]}</em>);
    }
    last = at + m[0].length;
  }
  if (last < text.length) plain(text.slice(last), `${keyPrefix}-t${n}`);
  return out;
}

/** Plain text (no markup), whitespace collapsed; for meta descriptions and previews. */
export function richTextToPlain(src: string | null | undefined): string {
  return parseRichText(src)
    .map((b) => (b.type === "h" ? b.text : b.type === "p" ? b.lines.join(" ") : b.items.join(". ")))
    .join(" ")
    .replace(/\*\*(.+?)\*\*/g, "$1")
    .replace(/\*(?=\S)(.+?)(?<=\S)\*/g, "$1")
    .replace(/\s+/g, " ")
    .trim();
}

/** First ~`max` characters of plain text, cut at a word boundary. */
export function excerpt(src: string | null | undefined, max = 160): string {
  const plain = richTextToPlain(src);
  if (plain.length <= max) return plain;
  const cut = plain.slice(0, max - 1);
  const space = cut.lastIndexOf(" ");
  return `${(space > max * 0.6 ? cut.slice(0, space) : cut).replace(/[\s,.;:]+$/, "")}…`;
}

const SIZES = {
  sm: "space-y-3 text-sm leading-relaxed",
  base: "space-y-4 text-[15px] leading-[1.75]",
  lg: "space-y-5 text-base leading-[1.7]",
} as const;

export function RichText({
  text,
  className,
  headingLevel = 3,
  links = false,
  size = "base",
}: {
  text: string | null | undefined;
  className?: string;
  size?: keyof typeof SIZES;
  /** Tag used for `## ` lines (the page already has its own h1/h2). */
  headingLevel?: 2 | 3 | 4;
  /** Auto-link URLs, emails and /info/ paths. Only for Afriva's own copy, never user content. */
  links?: boolean;
}) {
  const blocks = parseRichText(text);
  if (!blocks.length) return null;
  const H = `h${headingLevel}` as "h2" | "h3" | "h4";
  return (
    <div className={cn("text-text-muted", SIZES[size], className)}>
      {blocks.map((b, i) => {
        const key = `b${i}`;
        if (b.type === "h") {
          return (
            <H key={key} className={cn("font-bold tracking-tight text-text", headingLevel === 2 ? "pt-4 text-xl" : "pt-2 text-lg")}>
              {renderInline(b.text, key, links)}
            </H>
          );
        }
        if (b.type === "ul") {
          return (
            <ul key={key} className="list-disc space-y-1.5 pl-5 marker:text-primary">
              {b.items.map((it, j) => (
                <li key={j}>{renderInline(it, `${key}-${j}`, links)}</li>
              ))}
            </ul>
          );
        }
        return (
          <p key={key}>
            {b.lines.map((l, j) => (
              <Fragment key={j}>
                {j > 0 && <br />}
                {renderInline(l, `${key}-${j}`, links)}
              </Fragment>
            ))}
          </p>
        );
      })}
    </div>
  );
}
