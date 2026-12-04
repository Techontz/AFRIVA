"use client";

import { useEffect, useRef } from "react";
import { isVip, useAuth } from "@/lib/auth";
import { cn } from "@/lib/format";

declare global {
  interface Window {
    adsbygoogle?: unknown[];
  }
}

/** Space kept free before the ad loads, so the page doesn't jump. */
const RESERVE = { banner: "min-h-[100px] sm:min-h-[120px]", article: "min-h-[250px]" } as const;

/**
 * One responsive AdSense unit. Hidden for VIP members; collapses if Google has
 * no ad to show (`data-ad-status="unfilled"`).
 */
export function AdUnit({
  client,
  slot,
  kind,
  label,
  className,
}: {
  client: string;
  slot: string;
  kind: "banner" | "article";
  label: string;
  className?: string;
}) {
  const { user, loading } = useAuth();
  const hidden = isVip(user);
  const ref = useRef<HTMLModElement>(null);
  const pushed = useRef(false);

  useEffect(() => {
    const ins = ref.current;
    if (loading || hidden || !ins || pushed.current || ins.dataset.adsbygoogleStatus) return;
    const push = () => {
      if (pushed.current) return;
      pushed.current = true;
      try {
        (window.adsbygoogle = window.adsbygoogle || []).push({});
      } catch {
        /* blocked by an ad blocker or not ready: leave the slot empty */
      }
    };
    // Lazy: request the ad only when the slot is about to scroll into view.
    if (!("IntersectionObserver" in window)) return push();
    const io = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          io.disconnect();
          push();
        }
      },
      { rootMargin: "200px 0px" },
    );
    io.observe(ins.parentElement ?? ins);
    return () => io.disconnect();
  }, [loading, hidden]);

  if (hidden) return null;

  return (
    <aside
      aria-label={label}
      className={cn("mx-auto w-full max-w-[970px] has-[ins[data-ad-status=unfilled]]:hidden", className)}
    >
      <p className="mb-1.5 text-center text-[10px] font-semibold uppercase tracking-[0.14em] text-text-dim">{label}</p>
      <div className={cn("overflow-hidden rounded-xl bg-text/[0.03]", RESERVE[kind])}>
        {!loading && (
          <ins
            ref={ref}
            className="adsbygoogle"
            style={{ display: "block", ...(kind === "article" ? { textAlign: "center" as const } : {}) }}
            data-ad-client={client}
            data-ad-slot={slot}
            {...(kind === "article"
              ? { "data-ad-layout": "in-article", "data-ad-format": "fluid" }
              : { "data-ad-format": "auto", "data-full-width-responsive": "true" })}
          />
        )}
      </div>
    </aside>
  );
}
