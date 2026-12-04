"use client";

import { useRouter } from "@/lib/navigation";
import { useState, type FormEvent, type KeyboardEvent } from "react";
import { toast } from "sonner";
import { Card } from "@/components/portal/Kit";
import { DramaStatusPill, ReviewNote } from "@/components/portal/DramaStatus";
import { appendMedia, MediaInput, type MediaValue } from "@/components/portal/MediaInput";
import { RichTextEditor } from "@/components/portal/RichTextEditor";
import { Button } from "@/components/ui/Button";
import { Skeleton } from "@/components/ui/Feedback";
import { Field, Input, Select, Textarea } from "@/components/ui/Form";
import { Icon } from "@/components/ui/Icon";
import { useT } from "@/i18n/client";
import { fmt } from "@/i18n/format";
import { api, ApiError, asArray, errorMessage } from "@/lib/api";
import { cn } from "@/lib/format";
import { useApi } from "@/lib/hooks";
import type { Category, Drama, DramaStatus } from "@/lib/types";

export function TagInput({ value, onChange }: { value: string[]; onChange: (v: string[]) => void }) {
  const [text, setText] = useState("");
  const tf = useT().studio.form;
  const commit = (raw: string) => {
    const parts = raw
      .split(",")
      .map((t) => t.trim())
      .filter(Boolean);
    if (!parts.length) return;
    const next = [...value];
    for (const p of parts) if (!next.some((t) => t.toLowerCase() === p.toLowerCase())) next.push(p);
    onChange(next);
    setText("");
  };
  const onKey = (e: KeyboardEvent<HTMLInputElement>) => {
    if (e.key === "Enter" || e.key === ",") {
      e.preventDefault();
      commit(text);
    } else if (e.key === "Backspace" && !text && value.length) {
      onChange(value.slice(0, -1));
    }
  };
  return (
    <div className="flex min-h-[44px] flex-wrap items-center gap-1.5 rounded-xl border border-border bg-surface px-2.5 py-2 focus-within:border-primary focus-within:ring-2 focus-within:ring-primary/25">
      {value.map((t) => (
        <span key={t} className="inline-flex items-center gap-1 rounded-full bg-surface-2 py-0.5 pl-2.5 pr-1 text-xs font-semibold">
          {t}
          <button
            type="button"
            onClick={() => onChange(value.filter((x) => x !== t))}
            className="grid h-4 w-4 place-items-center rounded-full text-text-dim hover:bg-border hover:text-text"
            aria-label={fmt(tf.removeTag, { tag: t })}
          >
            <Icon name="x" size={11} strokeWidth={2.5} />
          </button>
        </span>
      ))}
      <input
        value={text}
        onChange={(e) => setText(e.target.value)}
        onKeyDown={onKey}
        onBlur={() => commit(text)}
        placeholder={value.length ? "" : tf.tagsPlaceholder}
        className="min-w-[120px] flex-1 bg-transparent px-1 text-sm placeholder:text-text-dim focus:outline-none"
        aria-label={tf.addTag}
      />
    </div>
  );
}

interface FormState {
  title: string;
  synopsis: string;
  description: string;
  poster: MediaValue;
  backdrop: MediaValue;
  category_ids: number[];
  tags: string[];
  language: string;
  release_date: string;
  badge: string;
  free_episodes: string;
  coins_per_episode: string;
  /**
   * What the studio asks for: "published" means "submit for review" (the API
   * stores `pending` until Afriva approves). null = keep the current status
   * (a rejected drama until the studio resubmits it).
   */
  status: "draft" | "published" | null;
}

/** The form's choice for a drama's current status. */
function intentFor(status: DramaStatus | undefined): FormState["status"] {
  if (status === "pending" || status === "published") return "published";
  if (status === "rejected") return null;
  return "draft";
}

function initial(d?: Drama): FormState {
  return {
    title: d?.title ?? "",
    synopsis: d?.synopsis ?? "",
    description: d?.description ?? "",
    poster: { url: d?.poster_url ?? "", file: null },
    backdrop: { url: d?.backdrop_url ?? "", file: null },
    category_ids: d?.categories?.map((c) => c.id) ?? [],
    tags: d?.tags ?? [],
    language: d?.language ?? "Swahili",
    release_date: d?.release_date ? d.release_date.slice(0, 10) : "",
    badge: d?.badge ?? "",
    free_episodes: String(d?.free_episodes ?? 5),
    coins_per_episode: String(d?.coins_per_episode ?? 30),
    status: intentFor(d?.status ?? "draft"),
  };
}

export function DramaForm({ drama, scope = "studio" }: { drama?: Drama; scope?: "studio" | "admin" }) {
  const isAdmin = scope === "admin";
  const base = isAdmin ? "/admin/dramas" : "/studio/dramas";
  const ta = useT().admin.dramaForm;
  const companies = useApi<{ id: number; name: string }[]>(isAdmin ? "/admin/companies" : null, { per_page: 100 });
  const companyList = asArray<{ id: number; name: string }>(companies.data);
  const [companyId, setCompanyId] = useState<string>(drama?.company?.id ? String(drama.company.id) : "");
  const router = useRouter();
  const t = useT().studio.form;
  const tc = useT().common;
  const [f, setF] = useState<FormState>(() => initial(drama));
  const [saving, setSaving] = useState(false);
  const [errors, setErrors] = useState<Record<string, string[]>>({});
  /** Status / review note as last returned by the API. */
  const [current, setCurrent] = useState<{ status: DramaStatus; note: string | null }>({
    status: drama?.status ?? "draft",
    note: drama?.review_note ?? null,
  });
  const cats = useApi<Category[]>("/categories");
  const categories = asArray<Category>(cats.data);

  const set = <K extends keyof FormState>(k: K, v: FormState[K]) => setF((s) => ({ ...s, [k]: v }));
  const err = (k: string) => errors[k]?.[0] ?? null;

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void save();
  };

  const save = async (override?: "published") => {
    const status = override ?? f.status;
    if (!f.title.trim()) {
      setErrors({ title: [t.titleRequired] });
      return;
    }
    if (isAdmin && !companyId) {
      setErrors({ company_id: [ta.companyRequired] });
      return;
    }
    setSaving(true);
    setErrors({});
    const scalar = {
      title: f.title.trim(),
      synopsis: f.synopsis,
      description: f.description.trim() ? f.description : null,
      language: f.language || null,
      release_date: f.release_date || null,
      badge: f.badge || null,
      free_episodes: Number(f.free_episodes) || 0,
      coins_per_episode: Number(f.coins_per_episode) || 0,
      ...(isAdmin ? { company_id: Number(companyId) } : {}),
      // Only send a status change; editing a published drama keeps it live.
      ...(status && (!drama || status !== intentFor(current.status)) ? { status } : {}),
    };
    let body: FormData | Record<string, unknown>;
    if (f.poster.file || f.backdrop.file) {
      const fd = new FormData();
      // Empty strings reach Laravel as null, so cleared fields and empty lists are still sent.
      for (const [k, v] of Object.entries(scalar)) fd.append(k, v === null ? "" : String(v));
      appendMedia(fd, "poster", f.poster);
      appendMedia(fd, "backdrop", f.backdrop);
      if (f.category_ids.length) f.category_ids.forEach((id) => fd.append("category_ids[]", String(id)));
      else fd.append("category_ids", "");
      if (f.tags.length) f.tags.forEach((t) => fd.append("tags[]", t));
      else fd.append("tags", "");
      body = fd;
    } else {
      body = {
        ...scalar,
        poster_url: f.poster.url || null,
        backdrop_url: f.backdrop.url || null,
        category_ids: f.category_ids,
        tags: f.tags,
      };
    }
    try {
      if (drama) {
        const updated = await api.put<Drama>(`${base}/${drama.id}`, body);
        const next = updated?.status ?? current.status;
        setCurrent({ status: next, note: updated?.review_note ?? (next === "rejected" ? current.note : null) });
        setF((s) => ({ ...s, status: intentFor(next) }));
        toast.success(next === "pending" && current.status !== "pending" ? t.submitted : t.saved);
        router.refresh();
      } else {
        const created = await api.post<Drama>(base, body);
        toast.success(created?.status === "pending" ? t.submitted : t.created);
        router.push(created?.id ? `${base}/${created.id}/episodes` : base);
      }
    } catch (e) {
      if (e instanceof ApiError && e.errors) setErrors(e.errors);
      toast.error(errorMessage(e));
    } finally {
      setSaving(false);
    }
  };

  return (
    <form onSubmit={submit} className="grid gap-4 lg:grid-cols-[1fr_320px]">
      <div className="space-y-4">
        <Card title={t.details}>
          <div className="grid gap-4">
            {isAdmin && (
              <Field label={ta.company} htmlFor="company_id" hint={ta.companyHint} error={err("company_id")}>
                <Select id="company_id" value={companyId} onChange={(e) => setCompanyId(e.target.value)}>
                  <option value="">{ta.chooseCompany}</option>
                  {companyList.map((c) => (
                    <option key={c.id} value={c.id}>
                      {c.name}
                    </option>
                  ))}
                </Select>
              </Field>
            )}
            <Field label={t.title} htmlFor="title" error={err("title")}>
              <Input id="title" value={f.title} onChange={(e) => set("title", e.target.value)} placeholder={t.titlePlaceholder} />
            </Field>
            <Field label={t.synopsis} htmlFor="synopsis" error={err("synopsis")}>
              <Textarea
                id="synopsis"
                rows={5}
                value={f.synopsis}
                onChange={(e) => set("synopsis", e.target.value)}
                placeholder={t.synopsisPlaceholder}
              />
            </Field>
            <Field label={t.description} htmlFor="description" hint={t.descriptionHint} error={err("description")}>
              <RichTextEditor
                id="description"
                value={f.description}
                onChange={(v) => set("description", v)}
                maxLength={50000}
                placeholder={t.descriptionPlaceholder}
                invalid={!!err("description")}
              />
            </Field>
            <Field label={t.categories} error={err("category_ids")}>
              {cats.loading ? (
                <div className="flex gap-2">
                  {Array.from({ length: 5 }).map((_, i) => (
                    <Skeleton key={i} className="h-8 w-20 rounded-full" />
                  ))}
                </div>
              ) : categories.length ? (
                <div className="flex flex-wrap gap-2">
                  {categories.map((c) => {
                    const on = f.category_ids.includes(c.id);
                    return (
                      <button
                        type="button"
                        key={c.id}
                        aria-pressed={on}
                        onClick={() =>
                          set("category_ids", on ? f.category_ids.filter((x) => x !== c.id) : [...f.category_ids, c.id])
                        }
                        className={cn(
                          "inline-flex items-center gap-1 rounded-full border px-3 py-1.5 text-xs font-semibold transition",
                          on ? "border-transparent bg-primary text-white" : "border-border text-text-muted hover:border-text-dim hover:text-text",
                        )}
                      >
                        {on && <Icon name="check" size={13} strokeWidth={2.5} />}
                        {c.name}
                      </button>
                    );
                  })}
                </div>
              ) : (
                <p className="text-xs text-text-dim">{t.categoriesError}</p>
              )}
            </Field>
            <Field label={t.tags} hint={t.tagsHint} error={err("tags")}>
              <TagInput value={f.tags} onChange={(v) => set("tags", v)} />
            </Field>
            <div className="grid gap-4 sm:grid-cols-3">
              <Field label={t.language} htmlFor="language">
                <Select id="language" value={f.language} onChange={(e) => set("language", e.target.value)}>
                  {["Swahili", "English", "Yoruba", "Hausa", "Igbo", "Amharic", "French", "Zulu"].map((l) => (
                    <option key={l} value={l}>
                      {t.languages[l] ?? l}
                    </option>
                  ))}
                </Select>
              </Field>
              <Field label={t.releaseDate} htmlFor="release_date" error={err("release_date")}>
                <Input id="release_date" type="date" value={f.release_date} onChange={(e) => set("release_date", e.target.value)} />
              </Field>
              <Field label={t.badge} htmlFor="badge">
                <Select id="badge" value={f.badge} onChange={(e) => set("badge", e.target.value)}>
                  <option value="">{t.badgeNone}</option>
                  <option value="hot">{t.badgeHot}</option>
                  <option value="new">{t.badgeNew}</option>
                  <option value="vip">{t.badgeVip}</option>
                </Select>
              </Field>
            </div>
          </div>
        </Card>

        <Card title={t.monetisation}>
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label={t.freeEpisodes} htmlFor="free" hint={t.freeHint} error={err("free_episodes")}>
              <Input id="free" type="number" min={0} value={f.free_episodes} onChange={(e) => set("free_episodes", e.target.value)} />
            </Field>
            <Field label={t.coinsPerEpisode} htmlFor="coins" hint={t.coinsHint} error={err("coins_per_episode")}>
              <Input id="coins" type="number" min={0} value={f.coins_per_episode} onChange={(e) => set("coins_per_episode", e.target.value)} />
            </Field>
          </div>
        </Card>
      </div>

      <div className="space-y-4">
        <Card title={t.artwork}>
          <div className="space-y-5">
            <MediaInput label={t.poster} value={f.poster} onChange={(v) => set("poster", v)} />
            <MediaInput label={t.backdrop} value={f.backdrop} onChange={(v) => set("backdrop", v)} aspect="aspect-video w-48!" />
            {(err("poster") || err("poster_url") || err("backdrop")) && (
              <p className="text-xs text-danger">{err("poster") || err("poster_url") || err("backdrop")}</p>
            )}
          </div>
        </Card>
        {current.status === "rejected" && (
          <ReviewNote title={t.rejectedTitle} note={current.note}>
            <p className="text-xs text-text-muted">{t.rejectedHint}</p>
            <Button type="button" size="sm" className="mt-3" loading={saving} onClick={() => void save("published")}>
              <Icon name="upload" size={15} /> {t.resubmit}
            </Button>
          </ReviewNote>
        )}
        <Card title={t.visibility} actions={drama ? <DramaStatusPill status={current.status} /> : undefined}>
          <div className="grid grid-cols-2 gap-2 rounded-xl bg-surface-2 p-1">
            {(["draft", "published"] as const).map((s) => (
              <button
                key={s}
                type="button"
                onClick={() => set("status", s)}
                aria-pressed={f.status === s}
                className={cn(
                  "rounded-lg px-2 py-2 text-sm font-semibold transition",
                  f.status === s ? (s === "published" ? "bg-success/20 text-success" : "bg-surface text-text") : "text-text-dim hover:text-text",
                )}
              >
                {s === "draft" ? t.draft : current.status === "published" || isAdmin ? t.published : t.submitForReview}
              </button>
            ))}
          </div>
          <p className="mt-2 text-xs text-text-dim">
            {f.status === "draft"
              ? t.draftHint
              : f.status === null
                ? t.rejectedHint
                : current.status === "published" || isAdmin
                  ? t.visibleHint
                  : current.status === "pending"
                    ? t.pendingHint
                    : t.submitHint}
          </p>
        </Card>
        <div className="flex gap-2 lg:sticky lg:top-6">
          <Button type="button" variant="secondary" className="flex-1" onClick={() => router.push(base)}>
            {tc.actions.cancel}
          </Button>
          <Button type="submit" loading={saving} className="flex-1">
            {drama ? t.saveChanges : t.createDrama}
          </Button>
        </div>
      </div>
    </form>
  );
}
