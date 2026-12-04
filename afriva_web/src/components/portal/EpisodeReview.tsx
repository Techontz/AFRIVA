"use client";

import { Pill } from "@/components/ui/Feedback";
import { useT } from "@/i18n/client";
import type { Episode } from "@/lib/types";

/** Admin review state of a studio episode: live, waiting for approval, or sent back with a reason. */
export function EpisodeReviewBadge({ episode }: { episode: Episode }) {
  const t = useT().portal.episodeReview;
  const status = episode.review_status ?? "approved";
  if (status === "pending") return <Pill tone="info">{t.pending}</Pill>;
  if (status === "rejected")
    return (
      <span className="flex flex-col gap-1">
        <Pill tone="danger">{t.rejected}</Pill>
        {episode.review_note && <span className="max-w-[220px] text-[11px] leading-tight text-danger">{episode.review_note}</span>}
      </span>
    );
  return <Pill tone="success">{t.live}</Pill>;
}
