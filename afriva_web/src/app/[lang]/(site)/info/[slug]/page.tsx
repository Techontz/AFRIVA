import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Suspense } from "react";
import { ContactCards } from "@/components/site/ContactCards";
import { RichText, excerpt } from "@/components/ui/RichText";
import en from "@/i18n/dictionaries/en/site";
import { getDict } from "@/i18n/server";

/** `press` is an alias of `media`. */
const pageKey = (slug: string) => (slug === "press" ? "media" : slug);

export function generateStaticParams() {
  return [...Object.keys(en.info), "press"].map((slug) => ({ slug }));
}

export async function generateMetadata({ params }: PageProps<"/[lang]/info/[slug]">): Promise<Metadata> {
  const [{ slug }, t] = await Promise.all([params, getDict()]);
  const page = t.site.info[pageKey(slug)];
  if (!page) return { title: "Afriva" };
  const description = excerpt(page.body.filter((p) => !p.startsWith("Last updated") && !p.startsWith("Imesasishwa")).join("\n\n"));
  return { title: page.title, description };
}

export default function InfoPage({ params }: PageProps<"/[lang]/info/[slug]">) {
  return (
    <Suspense fallback={<InfoSkeleton />}>
      <InfoBody params={params} />
    </Suspense>
  );
}

async function InfoBody({ params }: { params: Promise<{ slug: string }> }) {
  const [{ slug }, t] = await Promise.all([params, getDict()]);
  const page = t.site.info[pageKey(slug)];
  if (!page) notFound();
  return (
    <article className="mx-auto min-h-[60dvh] max-w-2xl px-4 pt-14 sm:px-6 lg:pt-20">
      <h1 className="text-3xl font-extrabold tracking-tight lg:text-[42px] lg:leading-[1.1]">{page.title}</h1>
      {/* Body items are paragraphs; "## " starts a heading, "- " lines are bullets (RichText subset). */}
      <RichText text={page.body.join("\n\n")} headingLevel={2} links size="lg" className="mt-8" />
      {slug === "contact" && (
        <Suspense fallback={<div className="skeleton mt-10 h-64 rounded-2xl" />}>
          <ContactCards />
        </Suspense>
      )}
    </article>
  );
}

function InfoSkeleton() {
  return (
    <div className="mx-auto min-h-[60dvh] max-w-2xl space-y-5 px-4 pt-14 sm:px-6 lg:pt-20">
      <div className="skeleton h-10 w-2/3 rounded-lg" />
      <div className="skeleton mt-8 h-24 rounded-lg" />
      <div className="skeleton h-16 rounded-lg" />
    </div>
  );
}
