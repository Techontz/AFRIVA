"use client";

import Link from "next/link";
import { PageHeader } from "@/components/portal/Kit";
import { DramaForm } from "@/components/studio/DramaForm";
import { Icon } from "@/components/ui/Icon";
import { useT } from "@/i18n/client";

/** Admin: create a series for any company (cover upload, long description, categories, price). */
export default function AdminNewDramaPage() {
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
        title={t.newTitle}
        description={t.newDescription}
      />
      <DramaForm scope="admin" />
    </>
  );
}
