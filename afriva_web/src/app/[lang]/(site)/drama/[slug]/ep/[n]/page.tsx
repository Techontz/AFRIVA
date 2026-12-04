import type { Metadata } from "next";
import { Suspense } from "react";
import { PlacementAd } from "@/components/site/Ads";
import { WatchPlayer } from "@/components/site/WatchPlayer";
import { excerpt } from "@/components/ui/RichText";
import { fmt } from "@/i18n/format";
import { getDict } from "@/i18n/server";
import { getVast } from "@/lib/ads";
import { serverGet } from "@/lib/server-api";
import type { DramaDetail } from "@/lib/types";

export async function generateMetadata({ params }: PageProps<"/[lang]/drama/[slug]/ep/[n]">): Promise<Metadata> {
  const { slug, n } = await params;
  const number = Math.max(1, parseInt(n, 10) || 1);
  const [drama, t] = await Promise.all([serverGet<DramaDetail>(`/dramas/${encodeURIComponent(slug)}`), getDict()]);
  if (!drama) return { title: t.site.meta.watch };
  const title = fmt(t.site.meta.watchTitle, { title: drama.title, n: number });
  const ep = drama.episodes?.find((e) => e.number === number);
  const description = excerpt(ep?.description) || excerpt(drama.description) || excerpt(drama.synopsis);
  return {
    title,
    description,
    openGraph: { title, description, images: drama.backdrop_url ? [drama.backdrop_url] : [] },
  };
}

export default function WatchPage({ params }: PageProps<"/[lang]/drama/[slug]/ep/[n]">) {
  return (
    <Suspense fallback={<div className="skeleton mx-auto mt-6 aspect-[9/16] h-[70vh] rounded-2xl" />}>
      <Watch params={params} />
    </Suspense>
  );
}

async function Watch({ params }: { params: Promise<{ slug: string; n: string }> }) {
  const { slug, n } = await params;
  const number = Math.max(1, parseInt(n, 10) || 1);
  const vast = await getVast();
  return (
    <WatchPlayer
      key={slug}
      slug={slug}
      initialNumber={number}
      vast={vast}
      belowPlayer={<PlacementAd placement="player" />}
    />
  );
}
