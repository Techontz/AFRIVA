"use client";

import { useState } from "react";
import { toast } from "sonner";
import { REVIEWS_CHANGED } from "@/components/portal/DramaStatus";
import { Button } from "@/components/ui/Button";
import { Field, Textarea } from "@/components/ui/Form";
import { Modal } from "@/components/ui/Modal";
import { useT } from "@/i18n/client";
import { fmt } from "@/i18n/format";
import { api, errorMessage } from "@/lib/api";
import type { Drama } from "@/lib/types";

const notify = () => window.dispatchEvent(new CustomEvent(REVIEWS_CHANGED));

/** Approve a pending drama (→ published). Returns the updated drama, or null on failure. */
export async function approveDrama(d: Drama, message: string): Promise<Drama | null> {
  try {
    const updated = await api.post<Drama>(`/admin/dramas/${d.id}/approve`);
    toast.success(fmt(message, { title: d.title }));
    notify();
    return { ...d, ...(updated ?? {}), status: updated?.status ?? "published", review_note: updated?.review_note ?? null };
  } catch (e) {
    toast.error(errorMessage(e));
    return null;
  }
}

/** Asks for the reason the studio will see, then rejects the drama. */
export function RejectDramaModal({
  drama,
  onClose,
  onRejected,
}: {
  drama: Drama | null;
  onClose: () => void;
  onRejected: (d: Drama) => void;
}) {
  const { admin, common } = useT();
  const tr = admin.dramas;
  const [reason, setReason] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const close = () => {
    if (busy) return;
    setReason("");
    setError(null);
    onClose();
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!drama) return;
    const text = reason.trim();
    if (!text) {
      setError(tr.reasonRequired);
      return;
    }
    setBusy(true);
    try {
      const updated = await api.post<Drama>(`/admin/dramas/${drama.id}/reject`, { reason: text });
      toast.success(fmt(tr.rejected, { title: drama.title }));
      notify();
      onRejected({ ...drama, ...(updated ?? {}), status: updated?.status ?? "rejected", review_note: updated?.review_note ?? text });
      setReason("");
      setError(null);
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal open={!!drama} onClose={close} title={fmt(tr.rejectTitle, { title: drama?.title ?? "" })}>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <Field label={tr.rejectReason} htmlFor="reject-reason" hint={`${tr.rejectHint} · ${reason.length}/1000`} error={error}>
          <Textarea
            id="reject-reason"
            rows={5}
            maxLength={1000}
            autoFocus
            value={reason}
            onChange={(e) => {
              setReason(e.target.value);
              if (error) setError(null);
            }}
            placeholder={tr.rejectPlaceholder}
          />
        </Field>
        <div className="flex justify-end gap-2">
          <Button type="button" variant="ghost" onClick={close} disabled={busy}>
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
