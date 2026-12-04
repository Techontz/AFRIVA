"use client";

import { useEffect, useId, useMemo, useRef, useState } from "react";
import { isVip, useAuth } from "@/lib/auth";
import { cn } from "@/lib/format";

/**
 * No allow-same-origin: the ad code runs in an opaque origin, so it can't read our cookies, storage or
 * DOM, and a broken script can't break the page. Clicks may open the advertiser in a new tab.
 */
const SANDBOX = "allow-scripts allow-popups allow-popups-to-escape-sandbox allow-top-navigation-by-user-activation";

/** Height kept free until the ad reports its real size (px). */
const RESERVE = { banner: { mobile: 250, desktop: 90 }, native: { mobile: 250, desktop: 250 } } as const;
const MIN_H = 50;
const MAX_H = 600;

/** Wraps the admin's code and reports the ad's height to the page with postMessage. */
function srcDoc(code: string, id: string) {
  return `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><base target="_blank"><style>html,body{margin:0;padding:0;background:transparent;overflow:hidden}#afriva-ad{display:flex;flex-direction:column;align-items:center;width:100%}</style></head><body><div id="afriva-ad">${code}</div><script>(function(){var el=document.getElementById("afriva-ad"),last=-1;function send(){var h=Math.ceil(el.getBoundingClientRect().height);if(h!==last){last=h;try{parent.postMessage({type:"afriva-ad-size",id:${JSON.stringify(id)},height:h},"*")}catch(e){}}}if(window.ResizeObserver){new ResizeObserver(send).observe(el)}var n=0,t=setInterval(function(){send();if(++n>40)clearInterval(t)},500);window.addEventListener("load",send)})();</script></body></html>`;
}

/**
 * Admin-provided Adsterra code (banner or native) in a sandboxed `srcdoc` iframe. Mounted only when it
 * scrolls near the viewport; hidden for VIP members; resized to the ad's own height.
 */
export function AdsterraFrame({
  code,
  format,
  label,
  className,
}: {
  code: string;
  format: "banner" | "native";
  label: string;
  className?: string;
}) {
  const { user, loading } = useAuth();
  const hidden = isVip(user);
  const id = useId();
  const box = useRef<HTMLDivElement>(null);
  const frame = useRef<HTMLIFrameElement>(null);
  const [visible, setVisible] = useState(false);
  const [height, setHeight] = useState<number | null>(null);
  const [wide, setWide] = useState(false);
  const doc = useMemo(() => srcDoc(code, id), [code, id]);

  useEffect(() => {
    const mq = window.matchMedia("(min-width: 640px)");
    const apply = () => setWide(mq.matches);
    apply();
    mq.addEventListener("change", apply);
    return () => mq.removeEventListener("change", apply);
  }, []);

  // Lazy: only load the third-party code when the slot is about to be seen.
  useEffect(() => {
    const el = box.current;
    if (loading || hidden || visible || !el) return;
    const io = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          setVisible(true);
          io.disconnect();
        }
      },
      { rootMargin: "200px 0px" },
    );
    io.observe(el);
    return () => io.disconnect();
  }, [loading, hidden, visible]);

  useEffect(() => {
    if (!visible) return;
    const onMessage = (e: MessageEvent) => {
      const d = e.data as { type?: string; id?: string; height?: number } | null;
      if (!d || d.type !== "afriva-ad-size" || d.id !== id) return;
      if (e.source !== frame.current?.contentWindow) return;
      const h = Number(d.height);
      // Below MIN_H the ad hasn't rendered yet (or there's no fill): keep the reserved space.
      if (Number.isFinite(h) && h >= MIN_H) setHeight(Math.min(MAX_H, h));
    };
    window.addEventListener("message", onMessage);
    return () => window.removeEventListener("message", onMessage);
  }, [visible, id]);

  if (hidden) return null;
  const reserve = RESERVE[format][wide ? "desktop" : "mobile"];

  return (
    <aside aria-label={label} className={cn("mx-auto w-full max-w-[970px]", className)}>
      <p className="mb-1.5 text-center text-[10px] font-semibold uppercase tracking-[0.14em] text-text-dim">{label}</p>
      <div ref={box} className="overflow-hidden rounded-xl bg-text/[0.03]" style={{ height: height ?? reserve }}>
        {visible && !loading && (
          <iframe
            ref={frame}
            title={label}
            srcDoc={doc}
            sandbox={SANDBOX}
            referrerPolicy="strict-origin-when-cross-origin"
            scrolling="no"
            className="block h-full w-full border-0"
          />
        )}
      </div>
    </aside>
  );
}
