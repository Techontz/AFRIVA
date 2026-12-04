"use client";

import { useState } from "react";
import { toast } from "sonner";
import { LoadError } from "@/components/admin/helpers";
import { Card, PageHeader } from "@/components/portal/Kit";
import { Button } from "@/components/ui/Button";
import { Skeleton } from "@/components/ui/Feedback";
import { Field, Input, Select, Textarea, Toggle } from "@/components/ui/Form";
import { Icon } from "@/components/ui/Icon";
import { useT } from "@/i18n/client";
import { fmt } from "@/i18n/format";
import { API_URL, ApiError, api, errorMessage } from "@/lib/api";
import { SITE_URL } from "@/lib/portals";
import { useApi } from "@/lib/hooks";
import type { Settings } from "@/lib/types";

type KnownKey =
  | "platform_name"
  | "support_email"
  | "default_currency"
  | "coin_value_tzs"
  | "creator_revenue_share_percent"
  | "infra_monthly_budget_usd";

const KNOWN: { key: KnownKey; type?: string }[] = [
  { key: "platform_name" },
  { key: "support_email", type: "email" },
  { key: "default_currency" },
  { key: "coin_value_tzs", type: "number" },
  { key: "creator_revenue_share_percent", type: "number" },
  { key: "infra_monthly_budget_usd", type: "number" },
];

const SOCIAL = ["social_facebook", "social_youtube", "social_tiktok", "social_instagram"] as const;

type AdField = {
  key: string;
  kind?: "switch" | "number" | "textarea" | "select" | "password" | "url";
  placeholder?: string;
  options?: string[];
  max?: number;
  wide?: boolean;
};
const UNIT = "ca-app-pub-XXXXXXXXXXXXXXXX/NNNNNNNNNN";
const MAX_UNIT = "0123456789abcdef";
type AdGroup = "webAds" | "adsense" | "vast" | "appAds" | "admob" | "rewarded" | "adsTxt";

/** Monetization settings, grouped as shown. Switches are sent as true / false and stored as "1" / "0". */
const ADS: { group: AdGroup; fields: AdField[] }[] = [
  {
    group: "webAds",
    fields: [
      { key: "web_ad_network", kind: "select", options: ["adsense", "adsterra"] },
      { key: "adsterra_banner_code", kind: "textarea", placeholder: "<script>…</script>" },
      { key: "adsterra_native_code", kind: "textarea", placeholder: "<script>…</script>" },
    ],
  },
  {
    group: "adsense",
    fields: [
      { key: "adsense_publisher_id", placeholder: "ca-pub-XXXXXXXXXXXXXXXX" },
      { key: "adsense_slot_banner", placeholder: "NNNNNNNNNN" },
      { key: "adsense_slot_article", placeholder: "NNNNNNNNNN" },
    ],
  },
  {
    group: "vast",
    fields: [
      { key: "vast_enabled", kind: "switch" },
      { key: "vast_tag_url", kind: "url", placeholder: "https://…", wide: true },
      { key: "vast_skip_after", kind: "number", placeholder: "5", max: 60 },
    ],
  },
  {
    group: "appAds",
    fields: [
      { key: "app_ad_network", kind: "select", options: ["applovin", "admob"] },
      { key: "applovin_sdk_key", placeholder: "AppLovin SDK key" },
      { key: "applovin_android_rewarded_unit", placeholder: MAX_UNIT },
      { key: "applovin_android_interstitial_unit", placeholder: MAX_UNIT },
      { key: "applovin_ios_rewarded_unit", placeholder: MAX_UNIT },
      { key: "applovin_ios_interstitial_unit", placeholder: MAX_UNIT },
      { key: "applovin_event_key", kind: "password" },
    ],
  },
  {
    group: "admob",
    fields: [
      { key: "admob_publisher_id", placeholder: "pub-XXXXXXXXXXXXXXXX" },
      { key: "admob_android_rewarded_unit", placeholder: UNIT },
      { key: "admob_android_interstitial_unit", placeholder: UNIT },
      { key: "admob_ios_rewarded_unit", placeholder: UNIT },
      { key: "admob_ios_interstitial_unit", placeholder: UNIT },
    ],
  },
  {
    group: "rewarded",
    fields: [
      { key: "ad_unlock_enabled", kind: "switch" },
      { key: "ad_unlocks_per_day", kind: "number", placeholder: "5" },
      { key: "admob_ssv_required", kind: "switch" },
      { key: "interstitial_every_episodes", kind: "number", placeholder: "0" },
      { key: "interstitial_min_minutes", kind: "number", placeholder: "3" },
    ],
  },
  { group: "adsTxt", fields: [{ key: "ads_txt_extra", kind: "textarea", placeholder: "example.com, 12345, DIRECT" }] },
];
const CONTACT = ["contact_phone", "contact_whatsapp", "contact_address"] as const;
const SECTIONED = new Set<string>([
  ...SOCIAL,
  ...CONTACT,
  "ads_enabled",
  ...ADS.flatMap((g) => g.fields.map((f) => f.key)),
]);

const isOn = (v: Settings[string]) => v === true || v === 1 || v === "1" || v === "true";

/** Switches (stored "1"/"0" by the API). */
const FLAGS = ["ads_enabled", ...ADS.flatMap((g) => g.fields.filter((f) => f.kind === "switch").map((f) => f.key))];

/** AppLovin MAX S2S rewarded callback; MAX fills in the {MACROS}. */
const APPLOVIN_CALLBACK = `${API_URL}/ads/applovin/reward?user_id={USER_ID}&custom_data={CUSTOM_DATA}&event_id={EVENT_ID}&event_token={EVENT_TOKEN}&ad_unit={AD_UNIT_ID}`;

function CopyRow({ label, value, copy, copied }: { label: string; value: string; copy: string; copied: string }) {
  const [done, setDone] = useState(false);
  return (
    <div className="flex items-center gap-2 rounded-xl border border-border bg-surface-2/50 px-3 py-2">
      <code className="min-w-0 flex-1 truncate font-mono text-xs text-text" title={value}>
        {value}
      </code>
      <button
        type="button"
        aria-label={`${copy}: ${label}`}
        onClick={() =>
          navigator.clipboard?.writeText(value).then(
            () => {
              setDone(true);
              setTimeout(() => setDone(false), 1500);
            },
            () => {},
          )
        }
        className="shrink-0 rounded-lg px-2 py-1 text-xs font-semibold text-primary hover:bg-primary/10"
      >
        {done ? copied : copy}
      </button>
    </div>
  );
}

const humanize = (k: string) => k.replace(/_/g, " ").replace(/^\w/, (c) => c.toUpperCase());

/** GET may return `{key: value}` or `[{key, value}]`. */
function normalize(raw: unknown): Settings {
  if (Array.isArray(raw)) {
    return Object.fromEntries(
      raw.map((r: { key?: string; value?: unknown }) => [String(r.key), (r.value ?? null) as Settings[string]]),
    );
  }
  return (raw ?? {}) as Settings;
}

export default function SettingsPage() {
  const { admin } = useT();
  const tr = admin.settings;
  const { data, loading, error, reload } = useApi<unknown>("/admin/settings");
  const [draft, setDraft] = useState<Settings>({});
  const [saving, setSaving] = useState(false);
  const [errors, setErrors] = useState<Record<string, string>>({});

  const server = normalize(data);
  const values: Settings = { ...server, ...draft };
  const extraKeys = Object.keys(server).filter((k) => !KNOWN.some((f) => f.key === k) && !SECTIONED.has(k));
  const site = SITE_URL || (typeof window !== "undefined" ? window.location.origin : "");
  const fieldText = (k: string) => (tr.fields as Record<string, { label: string; hint: string } | undefined>)[k];

  const setVal = (k: string, v: Settings[string]) => {
    setDraft((d) => ({ ...d, [k]: v }));
    if (errors[k])
      setErrors((e) => {
        const next = { ...e };
        delete next[k];
        return next;
      });
  };
  const dirty = Object.keys(draft).length > 0;

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    setSaving(true);
    try {
      const payload: Settings = { ...values };
      if (payload.coin_value_tzs !== undefined && payload.coin_value_tzs !== null && payload.coin_value_tzs !== "")
        payload.coin_value_tzs = Number(payload.coin_value_tzs);
      if (payload.creator_revenue_share_percent !== undefined && payload.creator_revenue_share_percent !== null && payload.creator_revenue_share_percent !== "")
        payload.creator_revenue_share_percent = Number(payload.creator_revenue_share_percent);
      if (payload.infra_monthly_budget_usd === "") payload.infra_monthly_budget_usd = null;
      for (const k of FLAGS) if (k in payload) payload[k] = isOn(payload[k]);
      await api.put("/admin/settings", payload);
      toast.success(tr.saved);
      setDraft({});
      setErrors({});
      reload();
    } catch (err) {
      // 422: show each message under its field ("settings.key" or "key").
      if (err instanceof ApiError && err.errors) {
        setErrors(
          Object.fromEntries(
            Object.entries(err.errors).map(([k, msgs]) => [k.replace(/^settings\./, ""), msgs?.[0] ?? ""]),
          ),
        );
      }
      toast.error(errorMessage(err));
    } finally {
      setSaving(false);
    }
  };

  const renderField = (key: string, label: string, hint?: string, type?: string) => {
    const v = values[key];
    if (typeof v === "boolean") {
      return (
        <label key={key} className="flex items-center justify-between gap-3 rounded-xl border border-border px-4 py-3 text-sm">
          <span className="font-semibold">{label}</span>
          <Toggle checked={v} onChange={(nv) => setVal(key, nv)} label={label} />
        </label>
      );
    }
    return (
      <Field key={key} label={label} hint={hint} error={errors[key]}>
        <Input type={type ?? (typeof v === "number" ? "number" : "text")} value={v === null || v === undefined ? "" : String(v)} onChange={(e) => setVal(key, e.target.value)} />
      </Field>
    );
  };

  const renderAdField = (f: AdField) => {
    const text = fieldText(f.key);
    const label = text?.label ?? humanize(f.key);
    const v = values[f.key];
    if (f.kind === "switch") {
      return (
        <label key={f.key} className="flex items-center justify-between gap-3 rounded-xl border border-border px-4 py-3 text-sm sm:col-span-2">
          <span>
            <span className="font-semibold">{label}</span>
            {text?.hint && <span className="mt-0.5 block text-xs text-text-dim">{text.hint}</span>}
          </span>
          <Toggle checked={isOn(v)} onChange={(nv) => setVal(f.key, nv)} label={label} />
          {errors[f.key] && <span className="text-xs font-medium text-danger">{errors[f.key]}</span>}
        </label>
      );
    }
    const str = v === null || v === undefined ? "" : String(v);
    const error = errors[f.key];
    if (f.kind === "textarea") {
      return (
        <Field key={f.key} label={label} hint={text?.hint || undefined} error={error} htmlFor={f.key} className="sm:col-span-2">
          <Textarea id={f.key} rows={4} value={str} placeholder={f.placeholder} onChange={(e) => setVal(f.key, e.target.value)} className="font-mono text-xs" spellCheck={false} />
        </Field>
      );
    }
    if (f.kind === "select") {
      const options = f.options ?? [];
      return (
        <Field key={f.key} label={label} hint={text?.hint || undefined} error={error} htmlFor={f.key}>
          <Select id={f.key} value={options.includes(str) ? str : options[0]} onChange={(e) => setVal(f.key, e.target.value)}>
            {options.map((o) => (
              <option key={o} value={o}>
                {(tr.networks as Record<string, string>)[o] ?? o}
              </option>
            ))}
          </Select>
        </Field>
      );
    }
    return (
      <Field key={f.key} label={label} hint={text?.hint || undefined} error={error} htmlFor={f.key} className={f.wide ? "sm:col-span-2" : undefined}>
        <Input
          id={f.key}
          type={f.kind === "number" ? "number" : f.kind === "password" ? "password" : f.kind === "url" ? "url" : "text"}
          autoComplete={f.kind === "password" ? "new-password" : undefined}
          min={f.kind === "number" ? 0 : undefined}
          max={f.kind === "number" ? f.max : undefined}
          inputMode={f.kind === "number" ? "numeric" : undefined}
          value={str}
          placeholder={f.placeholder}
          onChange={(e) => setVal(f.key, e.target.value.trim())}
          className={f.kind === "number" ? undefined : "font-mono text-[13px]"}
        />
      </Field>
    );
  };

  return (
    <>
      <PageHeader title={admin.nav.settings} description={tr.description} />
      {error && !data ? (
        <LoadError onRetry={reload} />
      ) : (
        <form onSubmit={save} className="flex max-w-3xl flex-col gap-4">
          <Card title={tr.general}>
            {loading ? (
              <div className="grid gap-4 sm:grid-cols-2">
                {KNOWN.map((f) => (
                  <Skeleton key={f.key} className="h-16" />
                ))}
              </div>
            ) : (
              <div className="grid gap-4 sm:grid-cols-2">{KNOWN.map((f) =>
                  renderField(
                    f.key,
                    tr.fields[f.key].label,
                    f.key === "creator_revenue_share_percent"
                      ? fmt(tr.fields[f.key].hint, { platform: Math.round((100 - Number(values[f.key] ?? 60)) * 100) / 100 })
                      : tr.fields[f.key].hint || undefined,
                    f.type,
                  ),
                )}</div>
            )}
          </Card>
          <Card title={tr.social}>
            {loading ? (
              <div className="grid gap-4 sm:grid-cols-2">
                {SOCIAL.map((k) => (
                  <Skeleton key={k} className="h-16" />
                ))}
              </div>
            ) : (
              <div className="grid gap-4 sm:grid-cols-2">{SOCIAL.map((k) => renderField(k, tr.fields[k].label, tr.fields[k].hint, "url"))}</div>
            )}
          </Card>
          <Card title={tr.monetization}>
            {loading ? (
              <Skeleton className="h-40" />
            ) : (
              <div className="space-y-6">
                <p className="text-xs text-text-dim">{tr.monetizationHint}</p>
                <div className="grid gap-4 sm:grid-cols-2">
                  {renderAdField({ key: "ads_enabled", kind: "switch" })}
                </div>
                {ADS.map((g) => (
                  <fieldset key={g.group} className="space-y-3">
                    <legend className="mb-3 text-[13px] font-bold uppercase tracking-wide text-text-dim">{tr[g.group]}</legend>
                    <div className="grid gap-4 sm:grid-cols-2">{g.fields.map(renderAdField)}</div>
                    {g.group === "appAds" && (
                      <div className="space-y-1.5">
                        <p className="text-[13px] font-semibold text-text-muted">{tr.applovinCallback}</p>
                        <CopyRow label={tr.applovinCallback} value={APPLOVIN_CALLBACK} copy={tr.copy} copied={tr.copied} />
                        <p className="text-xs text-text-dim">{tr.applovinCallbackHint}</p>
                        <p className="text-xs text-text-dim">{tr.unityHint}</p>
                      </div>
                    )}
                    {g.group === "rewarded" && (
                      <div className="space-y-1.5">
                        <p className="text-[13px] font-semibold text-text-muted">{tr.ssvUrl}</p>
                        <CopyRow label={tr.ssvUrl} value={`${API_URL}/ads/admob/ssv`} copy={tr.copy} copied={tr.copied} />
                        <p className="text-xs text-text-dim">{tr.ssvHint}</p>
                      </div>
                    )}
                    {g.group === "adsTxt" && (
                      <ul className="space-y-1.5 text-xs text-text-dim">
                        {(["ads.txt", "app-ads.txt"] as const).map((file) => (
                          <li key={file}>
                            <a
                              href={`${site}/${file}`}
                              target="_blank"
                              rel="noopener noreferrer"
                              className="inline-flex items-start gap-1.5 hover:text-text"
                            >
                              <Icon name="external" size={13} className="mt-0.5 shrink-0 text-primary" />
                              <span>{fmt(file === "ads.txt" ? tr.adsTxtAt : tr.appAdsTxtAt, { url: `${site}/${file}` })}</span>
                            </a>
                          </li>
                        ))}
                        <li>{tr.adsTxtHint}</li>
                      </ul>
                    )}
                  </fieldset>
                ))}
              </div>
            )}
          </Card>
          <Card title={tr.contact}>
            {loading ? (
              <Skeleton className="h-24" />
            ) : (
              <div className="space-y-4">
                <p className="text-xs text-text-dim">{tr.contactHint}</p>
                <div className="grid gap-4 sm:grid-cols-2">
                  {CONTACT.map((k) => (
                    <Field key={k} label={tr.fields[k].label} hint={tr.fields[k].hint} htmlFor={k} className={k === "contact_address" ? "sm:col-span-2" : undefined}>
                      <Input
                        id={k}
                        type={k === "contact_address" ? "text" : "tel"}
                        value={values[k] === null || values[k] === undefined ? "" : String(values[k])}
                        placeholder={k === "contact_address" ? undefined : "+255 7XX XXX XXX"}
                        onChange={(e) => setVal(k, e.target.value)}
                      />
                    </Field>
                  ))}
                </div>
              </div>
            )}
          </Card>
          {!loading && extraKeys.length > 0 && (
            <Card title={tr.other}>
              <div className="grid gap-4 sm:grid-cols-2">{extraKeys.map((k) => renderField(k, humanize(k)))}</div>
            </Card>
          )}
          <div className="flex justify-end gap-2">
            {dirty && (
              <Button type="button" variant="ghost" onClick={() => setDraft({})}>
                {tr.discard}
              </Button>
            )}
            <Button type="submit" loading={saving} disabled={loading}>
              {tr.save}
            </Button>
          </div>
        </form>
      )}
    </>
  );
}
