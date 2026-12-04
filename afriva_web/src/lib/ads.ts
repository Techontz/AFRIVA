import { connection } from "next/server";
import { API_URL } from "./api";
import type { AdsConfig } from "./types";

/** Same read path as server-api: the CDN in front of the API when configured. */
const READ_BASE = (process.env.API_CDN_URL || "").replace(/\/$/, "") || API_URL;

/**
 * Server-side `GET /ads/config`. Deferred to request time so a build without
 * the API never bakes "no ads" in; successful answers are cached for
 * `revalidate` seconds. Never throws: null when the API is unreachable.
 */
export async function fetchAdsConfig(revalidate = 60): Promise<AdsConfig | null> {
  await connection();
  try {
    const res = await fetch(`${READ_BASE}/ads/config`, {
      headers: { Accept: "application/json" },
      next: { revalidate },
      signal: AbortSignal.timeout(8000),
    });
    if (!res.ok) return null;
    const json = (await res.json()) as { data?: AdsConfig };
    return json?.data ?? null;
  } catch {
    return null;
  }
}

/** AdSense wants `ca-pub-…`; the admin may have pasted `pub-…`. */
export function adsenseClient(raw: string | null | undefined): string {
  const v = (raw ?? "").trim();
  if (!v) return "";
  if (/^ca-pub-\d+$/.test(v)) return v;
  if (/^pub-\d+$/.test(v)) return `ca-${v}`;
  return "";
}

export type AdKind = "banner" | "article";

export interface WebAds {
  client: string;
  slots: Record<AdKind, string>;
}

/**
 * The web (AdSense) part of the config, or null when ads are off or not configured.
 * Also null while the website runs on Adsterra, so the AdSense script isn't loaded for nothing.
 */
export async function getWebAds(): Promise<WebAds | null> {
  const cfg = await fetchAdsConfig(60);
  if (!cfg?.enabled || cfg.web?.network === "adsterra") return null;
  const client = adsenseClient(cfg.adsense?.client);
  if (!client) return null;
  const slot = (s: unknown) => (typeof s === "string" && /^\d+$/.test(s.trim()) ? s.trim() : "");
  return {
    client,
    slots: { banner: slot(cfg.adsense?.slots?.banner), article: slot(cfg.adsense?.slots?.article) },
  };
}

/** The only two ad slots on the website: under the episode player, and inside a drama's episode list. */
export type AdPlacement = "player" | "episodes";

export type PlacementAd =
  | { network: "adsense"; client: string; slot: string; kind: AdKind }
  | { network: "adsterra"; code: string };

/** What to render in one placement, or null when ads are off or that slot isn't configured. */
export async function getPlacementAd(placement: AdPlacement): Promise<PlacementAd | null> {
  const cfg = await fetchAdsConfig(60);
  if (!cfg?.enabled) return null;
  if (cfg.web?.network === "adsterra") {
    const raw = placement === "player" ? cfg.web.adsterra?.banner : cfg.web.adsterra?.native;
    const code = typeof raw === "string" ? raw.trim() : "";
    return code ? { network: "adsterra", code } : null;
  }
  const ads = await getWebAds();
  const kind: AdKind = placement === "player" ? "banner" : "article";
  const slot = ads?.slots[kind];
  return ads && slot ? { network: "adsense", client: ads.client, slot, kind } : null;
}

export interface VastConfig {
  tagUrl: string;
  /** Seconds before our own "Skip ad" button appears (0 = straight away). */
  skipAfter: number;
}

/** Pre-roll settings for the episode player, or null when it is off. */
export async function getVast(): Promise<VastConfig | null> {
  const cfg = await fetchAdsConfig(60);
  const v = cfg?.vast;
  const tagUrl = typeof v?.tag_url === "string" ? v.tag_url.trim() : "";
  if (!cfg?.enabled || !v?.enabled || !/^https:\/\//i.test(tagUrl)) return null;
  const skip = Number(v.skip_after);
  return { tagUrl, skipAfter: Number.isFinite(skip) ? Math.min(60, Math.max(0, Math.round(skip))) : 5 };
}

/** Body of /ads.txt or /app-ads.txt. Always a valid file, even when the API is down or nothing is set. */
export async function adsTxt(kind: "ads_txt" | "app_ads_txt"): Promise<string> {
  const cfg = await fetchAdsConfig(300);
  const body = typeof cfg?.[kind] === "string" ? (cfg[kind] as string).trim() : "";
  if (!body) return "# Afriva: no authorised ad sellers are listed yet.\n";
  return body.replace(/\r\n?/g, "\n") + "\n";
}

export function adsTxtResponse(text: string): Response {
  return new Response(text, {
    status: 200,
    headers: {
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "public, max-age=300, s-maxage=300, stale-while-revalidate=600",
    },
  });
}
