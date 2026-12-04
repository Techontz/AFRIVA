"use client";

import { useEffect, useId, useMemo, useState } from "react";
import { useT } from "@/i18n/client";
import { cn } from "@/lib/format";
import { StreamVideo } from "../site/StreamVideo";
import { Icon } from "../ui/Icon";
import { inputClass } from "../ui/Form";

/**
 * Shrinks a picked image in the browser (longest side 1280px, JPEG) so covers stay small
 * and never hit the server's upload size limit. Returns the original file if it cannot.
 */
export async function shrinkImage(file: File, max = 1280): Promise<File> {
  if (!file.type.startsWith("image/") || file.type === "image/gif" || file.type === "image/svg+xml") return file;
  try {
    const bmp = await createImageBitmap(file);
    const scale = Math.min(1, max / Math.max(bmp.width, bmp.height));
    const w = Math.round(bmp.width * scale);
    const h = Math.round(bmp.height * scale);
    const canvas = document.createElement("canvas");
    canvas.width = w;
    canvas.height = h;
    canvas.getContext("2d")!.drawImage(bmp, 0, 0, w, h);
    bmp.close();
    const blob = await new Promise<Blob | null>((res) => canvas.toBlob(res, "image/jpeg", 0.86));
    if (!blob || (blob.size >= file.size && scale === 1)) return file;
    return new File([blob], file.name.replace(/\.[^.]+$/, "") + ".jpg", { type: "image/jpeg" });
  } catch {
    return file;
  }
}

export interface MediaValue {
  url: string;
  file: File | null;
}

/**
 * URL-or-upload input used for posters, backdrops and logos. Episode videos
 * use `EpisodeVideoInput` (direct resumable upload to the video host).
 * The parent decides how to send it (JSON `*_url` vs multipart file field).
 */
export function MediaInput({
  label,
  value,
  onChange,
  accept = "image/*",
  kind = "image",
  aspect = "aspect-[9/16]",
}: {
  label: string;
  value: MediaValue;
  onChange: (v: MediaValue) => void;
  accept?: string;
  kind?: "image" | "video";
  aspect?: string;
}) {
  const id = useId();
  const t = useT().portal.media;
  const [mode, setMode] = useState<"url" | "file">(value.file ? "file" : "url");
  const preview = useMemo(() => (value.file ? URL.createObjectURL(value.file) : null), [value.file]);
  useEffect(() => {
    if (!preview) return;
    return () => URL.revokeObjectURL(preview);
  }, [preview]);

  const shown = preview ?? (value.url || null);

  return (
    <div className="flex flex-col gap-2">
      <div className="flex items-center justify-between">
        <span className="text-[13px] font-semibold text-text-muted">{label}</span>
        <div className="flex rounded-full bg-surface-2 p-0.5 text-[11px] font-semibold">
          {(["url", "file"] as const).map((m) => (
            <button
              key={m}
              type="button"
              onClick={() => setMode(m)}
              className={cn(
                "rounded-full px-2.5 py-1 transition",
                mode === m ? "bg-surface text-text shadow" : "text-text-dim hover:text-text",
              )}
            >
              {m === "url" ? t.url : t.upload}
            </button>
          ))}
        </div>
      </div>
      {mode === "url" ? (
        <input
          type="url"
          placeholder={kind === "video" ? "https://…/episode.mp4" : "https://…/poster.jpg"}
          className={inputClass}
          value={value.url}
          onChange={(e) => onChange({ url: e.target.value, file: null })}
        />
      ) : (
        <label
          htmlFor={id}
          className="flex cursor-pointer items-center gap-3 rounded-xl border border-dashed border-border bg-surface px-3.5 py-3 text-sm text-text-muted transition hover:border-primary hover:text-text"
        >
          <Icon name="upload" size={18} />
          <span className="truncate">{value.file ? value.file.name : kind === "video" ? t.chooseVideo : t.chooseImage}</span>
          <input
            id={id}
            type="file"
            accept={accept}
            className="sr-only"
            onChange={async (e) => {
              const picked = e.target.files?.[0] ?? null;
              e.target.value = "";
              const f = picked && kind === "image" ? await shrinkImage(picked) : picked;
              onChange({ url: value.url, file: f });
            }}
          />
        </label>
      )}
      {kind === "image" && shown && (
        <div className="flex items-end gap-2">
          <div className={cn("w-28 overflow-hidden rounded-lg border border-border bg-surface-2", aspect)}>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={shown} alt="" className="h-full w-full object-cover" />
          </div>
          <button
            type="button"
            onClick={() => onChange({ url: "", file: null })}
            className="flex items-center gap-1 rounded-full bg-surface-2 px-2.5 py-1 text-[11px] font-semibold text-text-muted transition hover:bg-danger hover:text-white"
          >
            <Icon name="trash" size={13} />
            {t.remove}
          </button>
        </div>
      )}
      {kind === "video" && shown && (
        // StreamVideo so pasted .m3u8 (HLS) links preview too, not only mp4.
        <StreamVideo src={shown} className="h-32 w-auto max-w-full rounded-lg border border-border bg-black" controls muted preload="metadata" />
      )}
    </div>
  );
}

/** Adds a MediaValue to FormData as either `<field>` (file) or `<field>_url`. */
export function appendMedia(fd: FormData, field: string, v: MediaValue) {
  if (v.file) fd.append(field, v.file);
  else if (v.url) fd.append(`${field}_url`, v.url);
}
