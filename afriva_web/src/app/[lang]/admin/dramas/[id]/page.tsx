"use client";

import Link from "next/link";
import { useParams } from "next/navigation";
import { LoadError } from "@/components/admin/helpers";
import { PageHeader } from "@/components/portal/Kit";
import { DramaForm } from "@/components/studio/DramaForm";
import { Button } from "@/components/ui/Button";
import { Skeleton } from "@/components/ui/Feedback";
import { Icon } from "@/components/ui/Icon";
import { useT } from "@/i18n/client";
import { useApi } from "@/lib/hooks";
import type { Drama } from "@/lib/types";

/** Admin: full edit of a series, including cover/backdrop image upload. */
export default function AdminEditDramaPage() {
  const { id } = useParams<{ id: string }>();
  const { data, loading, error, reload } = useApi<Drama>(`/admin/dramas/${id}`);
  const { admin } = useT();
  const t = admin.dramaForm;
  return (
    <>
      <PageHeader
        back={
          <Link href="/admin/dramas" className="inline-flex items-center gap-1 text-sm text-text-muted hover:text-text">
            <Icon name="chevron-left" size={16} /> {admin.dramas.title}
          </Link>
        }
        title={data?.title ?? t.editTitle}
        description={t.editDescription}
        actions={
          <Button href={`/admin/dramas/${id}/episodes`} variant="secondary" size="sm">
            <Icon name="list" size={16} /> {t.episodes}
          </Button>
        }
      />
      {loading && !data ? (
        <div className="grid gap-4 lg:grid-cols-[1fr_320px]">
          <Skeleton className="h-[520px] rounded-2xl" />
          <Skeleton className="h-[520px] rounded-2xl" />
        </div>
      ) : error && !data ? (
        <LoadError onRetry={reload} />
      ) : data ? (
        <DramaForm key={data.id} drama={data} scope="admin" />
      ) : null}
    </>
  );
}
