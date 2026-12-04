"use client";

import Link from "next/link";
import { useSearchParams } from "next/navigation";
import { useEffect, useState } from "react";
import { toast } from "sonner";
import { RejectDramaModal, approveDrama } from "@/components/admin/DramaReview";
import { LoadError } from "@/components/admin/helpers";
import { DramaStatusPill, REVIEWS_CHANGED } from "@/components/portal/DramaStatus";
import { DataTable, PageHeader, Pagination, SearchBox, Thumb, Toolbar } from "@/components/portal/Kit";
import { Button } from "@/components/ui/Button";
import { RichTextEditor } from "@/components/portal/RichTextEditor";
import { EmptyState } from "@/components/ui/Feedback";
import { Field, Input, Select, Textarea, Toggle } from "@/components/ui/Form";
import { Icon } from "@/components/ui/Icon";
import { ConfirmModal, Modal } from "@/components/ui/Modal";
import { useLocale, useT } from "@/i18n/client";
import { fmt, plural } from "@/i18n/format";
import { api, asArray, errorMessage, normalizePage } from "@/lib/api";
import { cn, formatCompact, formatDate } from "@/lib/format";
import { useApi, useDebounced, useList } from "@/lib/hooks";
import { siteUrl } from "@/lib/portals";
import type { Category, Company, Drama } from "@/lib/types";

interface Form {
  title: string;
  synopsis: string;
  description: string;
  poster_url: string;
  backdrop_url: string;
  free_episodes: string;
  coins_per_episode: string;
  badge: string;
  category_ids: number[];
}

export default function AdminDramasPage() {
  const { admin, common, portal } = useT();
  const tr = admin.dramas;
  const col = admin.cols;
  const locale = useLocale();
  const [search, setSearch] = useState("");
  // `?tab=pending` opens the review queue (linked from the dashboard and nav badge).
  const [tab, setTab] = useState<"all" | "pending">(useSearchParams().get("tab") === "pending" ? "pending" : "all");
  const [status, setStatus] = useState("");
  const [company, setCompany] = useState("");
  const [page, setPage] = useState(1);
  const q = useDebounced(search);
  const { items, meta, loading, error, reload, setItems } = useList<Drama>("/admin/dramas", {
    q,
    status: tab === "pending" ? "pending" : status,
    company_id: company,
    page,
  });
  // Size of the review queue, for the tab badge.
  const queue = useApi<unknown>("/admin/dramas", { status: "pending", per_page: 1 });
  const pendingCount = queue.meta?.total ?? normalizePage({ data: queue.data }).meta.total;
  const reloadQueue = queue.reload;
  useEffect(() => {
    window.addEventListener(REVIEWS_CHANGED, reloadQueue);
    return () => window.removeEventListener(REVIEWS_CHANGED, reloadQueue);
  }, [reloadQueue]);
  const [rejecting, setRejecting] = useState<Drama | null>(null);
  const [approving, setApproving] = useState<number | null>(null);

  /** After a review decision: drop it from the queue tab, update it in the full list. */
  const applyReview = (d: Drama) =>
    setItems((list) => (tab === "pending" ? list.filter((x) => x.id !== d.id) : list.map((x) => (x.id === d.id ? d : x))));

  const approve = async (d: Drama) => {
    setApproving(d.id);
    const updated = await approveDrama(d, tr.approved);
    setApproving(null);
    if (updated) applyReview(updated);
  };
  const companies = useApi<unknown>("/admin/companies", { per_page: 100 });
  const categories = useApi<unknown>("/admin/categories");
  const companyList = asArray<Company>(companies.data);
  const categoryList = asArray<Category>(categories.data);

  const [editing, setEditing] = useState<Drama | null>(null);
  const [form, setForm] = useState<Form | null>(null);
  const [saving, setSaving] = useState(false);
  const [deleting, setDeleting] = useState<Drama | null>(null);
  const [busy, setBusy] = useState(false);

  const patch = async (d: Drama, body: Partial<Drama>, msg: string) => {
    const prev = d;
    setItems((list) => list.map((x) => (x.id === d.id ? { ...x, ...body } : x)));
    try {
      await api.put(`/admin/dramas/${d.id}`, body);
      toast.success(msg);
    } catch (err) {
      setItems((list) => list.map((x) => (x.id === d.id ? prev : x)));
      toast.error(errorMessage(err));
    }
  };

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editing || !form) return;
    setSaving(true);
    const body = {
      title: form.title,
      synopsis: form.synopsis,
      description: form.description.trim() ? form.description : null,
      poster_url: form.poster_url,
      backdrop_url: form.backdrop_url,
      free_episodes: Number(form.free_episodes || 0),
      coins_per_episode: Number(form.coins_per_episode || 0),
      badge: form.badge || null,
      category_ids: form.category_ids,
    };
    try {
      const updated = await api.put<Drama>(`/admin/dramas/${editing.id}`, body);
      const cats = categoryList.filter((c) => form.category_ids.includes(c.id));
      setItems((list) =>
        list.map((x) =>
          x.id === editing.id ? { ...x, ...body, categories: cats, ...(updated && typeof updated === "object" ? updated : {}) } as Drama : x,
        ),
      );
      toast.success(tr.updated);
      setEditing(null);
    } catch (err) {
      toast.error(errorMessage(err));
    } finally {
      setSaving(false);
    }
  };

  const remove = async () => {
    if (!deleting) return;
    setBusy(true);
    try {
      await api.del(`/admin/dramas/${deleting.id}`);
      setItems((list) => list.filter((x) => x.id !== deleting.id));
      toast.success(tr.deleted);
      setDeleting(null);
    } catch (err) {
      toast.error(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  const set = (k: keyof Form) => (e: { target: { value: string } }) => setForm((f) => (f ? { ...f, [k]: e.target.value } : f));

  return (
    <>
      <PageHeader
        title={tr.title}
        description={tr.description}
        actions={
          <Button href="/admin/dramas/new" size="sm">
            <Icon name="plus" size={16} /> {admin.dramaForm.newTitle}
          </Button>
        }
      />
      <div className="mb-4 flex gap-1 rounded-xl bg-surface-2 p-1 text-sm font-semibold sm:w-fit" role="tablist">
        {(["all", "pending"] as const).map((k) => (
          <button
            key={k}
            type="button"
            role="tab"
            aria-selected={tab === k}
            onClick={() => {
              setTab(k);
              setPage(1);
            }}
            className={cn(
              "inline-flex flex-1 items-center justify-center gap-2 rounded-lg px-4 py-2 transition sm:flex-none",
              tab === k ? "bg-surface text-text shadow" : "text-text-dim hover:text-text",
            )}
          >
            {k === "all" ? tr.allTab : tr.pendingTab}
            {k === "pending" && pendingCount > 0 && (
              <span className="grid min-w-5 place-items-center rounded-full bg-primary px-1.5 text-[11px] font-bold leading-5 text-white">
                {pendingCount}
              </span>
            )}
          </button>
        ))}
      </div>
      <Toolbar>
        <SearchBox
          value={search}
          onChange={(v) => {
            setSearch(v);
            setPage(1);
          }}
          placeholder={tr.search}
        />
        {tab === "all" && (
        <Select
          className="sm:w-44"
          value={status}
          onChange={(e) => {
            setStatus(e.target.value);
            setPage(1);
          }}
          aria-label={admin.filterStatus}
        >
          <option value="">{admin.allStatuses}</option>
          {(["pending", "published", "draft", "rejected"] as const).map((st) => (
            <option key={st} value={st}>
              {portal.review.status[st]}
            </option>
          ))}
        </Select>
        )}
        <Select
          className="sm:w-52"
          value={company}
          onChange={(e) => {
            setCompany(e.target.value);
            setPage(1);
          }}
          aria-label={tr.filterCompany}
        >
          <option value="">{tr.allCompanies}</option>
          {companyList.map((c) => (
            <option key={c.id} value={c.id}>
              {c.name}
            </option>
          ))}
        </Select>
      </Toolbar>

      {error && !items.length ? (
        <LoadError onRetry={reload} />
      ) : (
        <>
          <DataTable
            loading={loading}
            rows={items}
            rowKey={(d) => d.id}
            empty={tab === "pending" ? <EmptyState className="border-0 bg-transparent" icon="check" title={tr.queueEmpty} description={tr.queueEmptyHint} /> : undefined}
            columns={[
              {
                key: "title",
                header: col.drama,
                render: (d) => (
                  <div className="flex items-center gap-3">
                    <Thumb src={d.poster_url} alt={d.title} />
                    <div className="min-w-0 max-w-[240px]">
                      <Link href={siteUrl(`/drama/${d.slug}`)} target="_blank" className="block truncate font-semibold hover:text-primary">
                        {d.title}
                      </Link>
                      <p className="truncate text-xs text-text-dim">
                        {d.company?.name ?? "-"} · {plural(d.total_episodes ?? 0, common.episodes)}
                      </p>
                    </div>
                  </div>
                ),
              },
              { key: "views", header: col.views, render: (d) => formatCompact(d.views) },
              {
                key: "badge",
                header: tr.badge,
                render: (d) => (
                  <Select
                    className="h-8 w-24 py-0 text-xs"
                    value={d.badge ?? ""}
                    onChange={(e) => patch(d, { badge: (e.target.value || null) as Drama["badge"] }, tr.badgeUpdated)}
                    aria-label={tr.badge}
                  >
                    <option value="">{tr.badges.none}</option>
                    <option value="hot">{tr.badges.hot}</option>
                    <option value="new">{tr.badges.new}</option>
                    <option value="vip">VIP</option>
                  </Select>
                ),
              },
              {
                key: "featured",
                header: tr.featured,
                render: (d) => (
                  <Toggle
                    size="sm"
                    label={tr.featured}
                    checked={!!d.is_featured}
                    onChange={(v) => patch(d, { is_featured: v }, v ? tr.heroAdded : tr.heroRemoved)}
                  />
                ),
              },
              {
                key: "status",
                header: col.status,
                render: (d) => (
                  <div className="max-w-[220px]">
                    <DramaStatusPill status={d.status ?? "published"} />
                    {d.status === "pending" && d.submitted_at && (
                      <p className="mt-1 text-[11px] text-text-dim">{fmt(tr.submittedOn, { date: formatDate(d.submitted_at, false, locale) })}</p>
                    )}
                    {d.status === "rejected" && d.review_note && (
                      <p className="mt-1 line-clamp-2 text-[11px] text-danger" title={d.review_note}>
                        {d.review_note}
                      </p>
                    )}
                  </div>
                ),
              },
              {
                key: "actions",
                header: "",
                className: "text-right",
                render: (d) => (
                  <div className="flex justify-end gap-1">
                    {d.status === "pending" ? (
                      <>
                        <Button size="sm" loading={approving === d.id} onClick={() => approve(d)}>
                          <Icon name="check" size={14} /> {tr.approve}
                        </Button>
                        <Button size="sm" variant="ghost" className="text-danger" onClick={() => setRejecting(d)}>
                          {tr.reject}
                        </Button>
                      </>
                    ) : (
                    <Button
                      size="sm"
                      variant={d.status === "published" ? "ghost" : "secondary"}
                      onClick={() =>
                        patch(
                          d,
                          { status: d.status === "published" ? "draft" : "published" },
                          d.status === "published" ? tr.unpublished : tr.published,
                        )
                      }
                    >
                      {d.status === "published" ? admin.unpublish : admin.publish}
                    </Button>
                    )}
                    <Button size="sm" variant="primary" href={`/admin/dramas/${d.id}/episodes`}>
                      {d.status === "pending" ? (
                        <>
                          <Icon name="play" size={13} /> {tr.reviewEpisodes}
                        </>
                      ) : (
                        <>
                          <Icon name="upload" size={13} /> {admin.episodesAndVideos}
                        </>
                      )}
                    </Button>
                    <Button size="sm" variant="ghost" href={`/admin/dramas/${d.id}`}>
                      {common.actions.edit}
                    </Button>
                    <button
                      onClick={() => setDeleting(d)}
                      className="grid h-8 w-8 place-items-center rounded-full text-text-dim hover:bg-danger/15 hover:text-danger"
                      aria-label={fmt(admin.deleteNamed, { name: d.title })}
                    >
                      <Icon name="trash" size={16} />
                    </button>
                  </div>
                ),
              },
            ]}
          />
          <Pagination meta={meta} onPage={setPage} />
        </>
      )}

      <Modal open={!!editing && !!form} onClose={() => setEditing(null)} title={fmt(admin.editNamed, { name: editing?.title ?? "" })} size="lg">
        {form && (
          <form onSubmit={save} className="grid gap-4 sm:grid-cols-2">
            <Field label={admin.fields.title} className="sm:col-span-2">
              <Input required value={form.title} onChange={set("title")} />
            </Field>
            <Field label={tr.synopsis} className="sm:col-span-2">
              <Textarea value={form.synopsis} onChange={set("synopsis")} rows={4} />
            </Field>
            <Field label={tr.descriptionField} htmlFor="admin-description" className="sm:col-span-2">
              <RichTextEditor
                id="admin-description"
                value={form.description}
                onChange={(v) => setForm((f) => (f ? { ...f, description: v } : f))}
                maxLength={50000}
                minRows={6}
              />
            </Field>
            <Field label={tr.poster}>
              <Input type="url" value={form.poster_url} onChange={set("poster_url")} />
            </Field>
            <Field label={tr.backdrop}>
              <Input type="url" value={form.backdrop_url} onChange={set("backdrop_url")} />
            </Field>
            <Field label={tr.freeEpisodes}>
              <Input type="number" min={0} value={form.free_episodes} onChange={set("free_episodes")} />
            </Field>
            <Field label={tr.coinsPerEpisode}>
              <Input type="number" min={0} value={form.coins_per_episode} onChange={set("coins_per_episode")} />
            </Field>
            <Field label={tr.badge}>
              <Select value={form.badge} onChange={set("badge")}>
                <option value="">{tr.badges.none}</option>
                <option value="hot">{tr.badges.hot}</option>
                <option value="new">{tr.badges.new}</option>
                <option value="vip">VIP</option>
              </Select>
            </Field>
            <Field label={admin.nav.categories} className="sm:col-span-2">
              <div className="flex flex-wrap gap-2">
                {categoryList.map((c) => {
                  const on = form.category_ids.includes(c.id);
                  return (
                    <button
                      type="button"
                      key={c.id}
                      onClick={() =>
                        setForm((f) =>
                          f
                            ? {
                                ...f,
                                category_ids: on ? f.category_ids.filter((x) => x !== c.id) : [...f.category_ids, c.id],
                              }
                            : f,
                        )
                      }
                      className={cn(
                        "rounded-full border px-3 py-1.5 text-xs font-semibold transition",
                        on ? "border-primary bg-primary/15 text-text" : "border-border text-text-muted hover:text-text",
                      )}
                    >
                      {c.name}
                    </button>
                  );
                })}
                {!categoryList.length && <span className="text-xs text-text-dim">{tr.noCategories}</span>}
              </div>
            </Field>
            <div className="flex justify-end gap-2 sm:col-span-2">
              <Button type="button" variant="ghost" onClick={() => setEditing(null)}>
                {common.actions.cancel}
              </Button>
              <Button type="submit" loading={saving}>
                {admin.saveChanges}
              </Button>
            </div>
          </form>
        )}
      </Modal>

      <RejectDramaModal
        drama={rejecting}
        onClose={() => setRejecting(null)}
        onRejected={(d) => {
          setRejecting(null);
          applyReview(d);
        }}
      />

      <ConfirmModal
        open={!!deleting}
        onClose={() => setDeleting(null)}
        onConfirm={remove}
        loading={busy}
        danger
        title={tr.deleteTitle}
        message={
          <>
            <b className="text-text">{deleting?.title}</b>
            {tr.deleteAfter}
          </>
        }
        confirmLabel={common.actions.delete}
      />
    </>
  );
}
