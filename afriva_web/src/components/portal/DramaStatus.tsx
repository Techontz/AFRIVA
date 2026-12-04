"use client";

import { Pill, type Tone } from "@/components/ui/Feedback";
import { Icon } from "@/components/ui/Icon";
import { useT } from "@/i18n/client";
import type { DramaStatus } from "@/lib/types";

const TONES: Record<DramaStatus, Tone> = {
  draft: "neutral",
  pending: "gold",
  published: "success",
  rejected: "danger",
};

/** Fired after a review decision so counters (e.g. the admin nav badge) can refresh. */
export const REVIEWS_CHANGED = "afriva:reviews-changed";

export function DramaStatusPill({ status }: { status: DramaStatus | string | null | undefined }) {
  const t = useT().portal.review.status;
  const s = (status ?? "draft") as DramaStatus;
  return (
    <Pill tone={TONES[s] ?? "neutral"} className="normal-case">
      {s === "pending" && <Icon name="clock" size={12} />}
      {t[s] ?? s}
    </Pill>
  );
}

/** The rejection reason, shown prominently to the studio (and to admins). */
export function ReviewNote({ title, note, children }: { title: string; note: string | null | undefined; children?: React.ReactNode }) {
  return (
    <div role="status" className="rounded-2xl border border-danger/40 bg-danger/10 p-4">
      <p className="flex items-center gap-2 text-sm font-bold text-danger">
        <Icon name="alert" size={16} /> {title}
      </p>
      {note?.trim() && <p className="mt-2 whitespace-pre-line text-sm leading-relaxed text-text">{note}</p>}
      {children && <div className="mt-3">{children}</div>}
    </div>
  );
}
