"use client";

import Link from "next/link";
import { useState } from "react";
import { toast } from "sonner";
import { LoadError } from "@/components/admin/helpers";
import { REVIEWS_CHANGED } from "@/components/portal/DramaStatus";
import { PageHeader, Pagination, Thumb } from "@/components/portal/Kit";
import { StreamVideo } from "@/components/site/StreamVideo";
import { Button } from "@/components/ui/Button";
import { Field, Textarea } from "@/components/ui/Form";
import { Icon } from "@/components/ui/Icon";
import { Modal } from "@/components/ui/Modal";
import { useLocale, useT } from "@/i18n/client";
import { fmt } from "@/i18n/format";
import { api, asArray, errorMessage } from "@/lib/api";
import { formatDate } from "@/lib/format";
import { useApi } from "@/lib/hooks";

type ReviewEpisode = {
  id: number;
  drama_id: number;
  number: number;
  title: string;
  description?: string | null;
  orientation?: "portrait" | "landscape";
  thumbnail_preview_url?: string | null;
  playback_url?: string | null;
  video_status?: string;
  review_status: string;
  review_note?: string | null;
  submitted_at?: string | null;
  drama: { id: number; title: string; slug: string; status: string; poster_url?: string | null; company?: string | null };
};

const notify = () => window.dispatchEvent(new CustomEvent(REVIEWS_CHANGED));

/** Admin review queue: series submitted by studios, and new or replaced episode videos. */
export default function AdminReviews() {
  const tr = useT().admin.reviews;
  const locale = useLocale();
  const [tab, setTab] = useState<"pending" | "rejected">("pending");
  const [page, setPage] = useState(1);
  const { data, meta, loading, error, reload } = useApi<ReviewEpisode[]>("/admin/episodes/review", { status: tab, page, per_page: 12 });
  const series = useApi<unknown>("/admin/dramas", { status: "pending", per_page: 1 });
  const seriesCount = series.meta?.total ?? 0;
  const rows = asArray<ReviewEpisode>(data);
  const [playing, setPlaying] = useState<ReviewEpisode | null>(null);
  const [rejecting, setRejecting] = useState<ReviewEpisode | null>(null);
  const [busy, setBusy] = useState<number | null>(null);

  const approve = async (e: ReviewEpisode) => {
    setBusy(e.id);
    try {
      await api.post(`/admin/dramas/${e.drama_id}/episodes/${e.id}/approve`);
      toast.success(fmt(tr.approved, { title: `${e.drama.title} · ${e.number}` }));
      notify();
      reload();
    } catch (err) {
      toast.error(errorMessage(err));
    } finally {
      setBusy(null);
    }
  };

  return (
    <>
      <PageHeader title={tr.title} description={tr.description} />

      {seriesCount > 0 && (
        <Link
          href="/admin/dramas?tab=pending"
          className="mb-4 flex items-center justify-between gap-3 rounded-2xl border border-primary/40 bg-primary/10 p-4 text-sm font-semibold"
        >
          <span>{fmt(tr.seriesWaiting, { n: seriesCount })}</span>
          <Icon name="arrow-right" size={16} />
        </Link>
      )}

      <div className="mb-4 flex gap-2">
        {(["pending", "rejected"] as const).map((t) => (
          <button
            key={t}
            type="button"
            onClick={() => {
              setTab(t);
              setPage(1);
            }}
            className={`rounded-full px-4 py-1.5 text-sm font-semibold ${tab === t ? "bg-primary text-white" : "bg-surface-2 text-text-muted"}`}
          >
            {t === "pending" ? tr.tabPending : tr.tabRejected}
            {t === "pending" && meta && tab === "pending" ? ` (${meta.total})` : ""}
          </button>
        ))}
      </div>

      {error && !data ? (
        <LoadError onRetry={reload} />
      ) : loading && !data ? (
        <p className="py-10 text-center text-sm text-text-muted">…</p>
      ) : rows.length === 0 ? (
        <div className="rounded-2xl bg-surface p-10 text-center">
          <Icon name="check" size={28} className="mx-auto text-success" />
          <p className="mt-3 font-semibold">{tab === "pending" ? tr.emptyPending : tr.emptyRejected}</p>
        </div>
      ) : (
        <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
          {rows.map((e) => (
            <div key={e.id} className="flex flex-col overflow-hidden rounded-2xl bg-surface">
              <button
                type="button"
                onClick={() => setPlaying(e)}
                className="group relative block aspect-video w-full overflow-hidden bg-black"
                aria-label={tr.watch}
              >
                {e.thumbnail_preview_url && (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={e.thumbnail_preview_url} alt="" className="absolute inset-0 h-full w-full object-contain opacity-80" />
                )}
                <span className="absolute inset-0 grid place-items-center">
                  <span className="grid size-12 place-items-center rounded-full bg-black/60 text-white group-hover:bg-primary">
                    <Icon name="play" size={22} />
                  </span>
                </span>
                <span className="absolute left-2 top-2 rounded-full bg-black/70 px-2 py-0.5 text-[11px] font-semibold text-white">
                  {e.orientation === "landscape" ? "16:9" : "9:16"} · {e.video_status}
                </span>
              </button>
              <div className="flex flex-1 flex-col gap-2 p-4">
                <div className="flex items-start gap-3">
                  <Thumb src={e.drama.poster_url} alt={e.drama.title} />
                  <div className="min-w-0">
                    <p className="truncate font-semibold">{e.drama.title}</p>
                    <p className="truncate text-xs text-text-dim">
                      {fmt(tr.episodeN, { n: e.number })} · {e.title}
                    </p>
                    <p className="truncate text-xs text-text-dim">
                      {e.drama.company ?? ""} {e.submitted_at ? `· ${formatDate(e.submitted_at, true, locale)}` : ""}
                    </p>
                  </div>
                </div>
                {e.review_note && (
                  <p className="rounded-lg bg-danger/10 p-2 text-xs text-danger">
                    {tr.note}: {e.review_note}
                  </p>
                )}
                <div className="mt-auto flex gap-2 pt-2">
                  <Button size="sm" className="flex-1" loading={busy === e.id} onClick={() => approve(e)}>
                    {tr.approve}
                  </Button>
                  {tab === "pending" && (
                    <Button size="sm" variant="ghost" className="flex-1" disabled={busy === e.id} onClick={() => setRejecting(e)}>
                      {tr.reject}
                    </Button>
                  )}
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
      <div className="mt-4">
        <Pagination meta={meta} onPage={setPage} />
      </div>

      <Modal open={!!playing} onClose={() => setPlaying(null)} title={playing ? `${playing.drama.title} · ${fmt(tr.episodeN, { n: playing.number })}` : ""}>
        {playing?.playback_url ? (
          <StreamVideo
            src={playing.playback_url}
            controls
            autoPlay
            playsInline
            className={`mx-auto max-h-[70vh] w-full rounded-xl bg-black ${playing.orientation === "landscape" ? "aspect-video" : "aspect-[9/16]"}`}
          />
        ) : (
          <p className="py-8 text-center text-sm text-text-muted">{tr.notReady}</p>
        )}
        {playing?.description && <p className="mt-3 whitespace-pre-line text-sm text-text-muted">{playing.description}</p>}
      </Modal>

      <RejectEpisodeModal
        episode={rejecting}
        onClose={() => setRejecting(null)}
        onDone={() => {
          setRejecting(null);
          notify();
          reload();
        }}
      />
    </>
  );
}

function RejectEpisodeModal({ episode, onClose, onDone }: { episode: ReviewEpisode | null; onClose: () => void; onDone: () => void }) {
  const { admin, common } = useT();
  const tr = admin.reviews;
  const [reason, setReason] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async (ev: React.FormEvent) => {
    ev.preventDefault();
    if (!episode) return;
    if (!reason.trim()) {
      setError(admin.dramas.reasonRequired);
      return;
    }
    setBusy(true);
    try {
      await api.post(`/admin/dramas/${episode.drama_id}/episodes/${episode.id}/reject`, { reason: reason.trim() });
      toast.success(tr.rejected);
      setReason("");
      setError(null);
      onDone();
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal open={!!episode} onClose={() => !busy && onClose()} title={episode ? `${tr.reject}: ${episode.drama.title} · ${fmt(tr.episodeN, { n: episode.number })}` : ""}>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <Field label={admin.dramas.rejectReason} htmlFor="ep-reject-reason" hint={tr.rejectHint} error={error}>
          <Textarea
            id="ep-reject-reason"
            rows={4}
            maxLength={1000}
            autoFocus
            value={reason}
            onChange={(e) => {
              setReason(e.target.value);
              if (error) setError(null);
            }}
          />
        </Field>
        <div className="flex justify-end gap-2">
          <Button type="button" variant="ghost" onClick={onClose} disabled={busy}>
            {common.actions.cancel}
          </Button>
          <Button type="submit" variant="danger" loading={busy}>
            {tr.reject}
          </Button>
        </div>
      </form>
    </Modal>
  );
}
