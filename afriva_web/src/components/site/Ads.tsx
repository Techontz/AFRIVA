import { Suspense } from "react";
import { getDict } from "@/i18n/server";
import { getPlacementAd, getWebAds, type AdKind, type AdPlacement } from "@/lib/ads";
import { AdsterraFrame } from "./AdsterraFrame";
import { AdUnit } from "./AdUnit";

/**
 * AdSense loader + site-verification meta tag. Rendered by the viewer site
 * layout only (never admin/studio) and only once ads are enabled with a
 * publisher ID in Admin → Settings. React hoists both tags into <head>.
 */
export function AdSenseScript() {
  return (
    <Suspense fallback={null}>
      <AdSenseTags />
    </Suspense>
  );
}

async function AdSenseTags() {
  const ads = await getWebAds();
  if (!ads) return null;
  return (
    <>
      <meta name="google-adsense-account" content={ads.client} />
      <script
        async
        src={`https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=${encodeURIComponent(ads.client)}`}
        crossOrigin="anonymous"
      />
    </>
  );
}

/**
 * One of the website's two ad slots ("player": banner under the episode player; "episodes": native ad
 * inside a drama's episode list). AdSense or the admin's Adsterra code, following Admin → Settings.
 * Renders nothing when ads are off or the slot isn't configured, and nothing for VIP members.
 */
export function PlacementAd({ placement, className }: { placement: AdPlacement; className?: string }) {
  return (
    <Suspense fallback={null}>
      <PlacementAdInner placement={placement} className={className} />
    </Suspense>
  );
}

async function PlacementAdInner({ placement, className }: { placement: AdPlacement; className?: string }) {
  const [ad, t] = await Promise.all([getPlacementAd(placement), getDict()]);
  if (!ad) return null;
  if (ad.network === "adsterra") {
    return (
      <AdsterraFrame
        code={ad.code}
        format={placement === "player" ? "banner" : "native"}
        label={t.site.ads.label}
        className={className}
      />
    );
  }
  return <AdUnit client={ad.client} slot={ad.slot} kind={ad.kind} label={t.site.ads.label} className={className} />;
}

/**
 * A single AdSense placement (no longer placed on any page: the site keeps to the two slots above).
 * Renders nothing until ads are configured and the slot
 * has an ID, and nothing for VIP members (decided client-side in AdUnit).
 */
export function AdSlot({ kind, className }: { kind: AdKind; className?: string }) {
  return (
    <Suspense fallback={null}>
      <AdSlotInner kind={kind} className={className} />
    </Suspense>
  );
}

async function AdSlotInner({ kind, className }: { kind: AdKind; className?: string }) {
  const [ads, t] = await Promise.all([getWebAds(), getDict()]);
  const slot = ads?.slots[kind];
  if (!ads || !slot) return null;
  return <AdUnit client={ads.client} slot={slot} kind={kind} label={t.site.ads.label} className={className} />;
}
