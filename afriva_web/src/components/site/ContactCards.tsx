import { getDict } from "@/i18n/server";
import { serverGet } from "@/lib/server-api";
import type { SiteContact } from "@/lib/types";
import { Icon, type IconName } from "../ui/Icon";

const CHANNELS = [
  { key: "support", email: "support@afriva.co.tz", icon: "headset" },
  { key: "business", email: "studios@afriva.co.tz", icon: "film" },
  { key: "press", email: "press@afriva.co.tz", icon: "sparkles" },
  { key: "privacy", email: "privacy@afriva.co.tz", icon: "shield" },
] as const satisfies readonly { key: string; email: string; icon: IconName }[];

const digits = (v: string) => v.replace(/[^\d+]/g, "");

/** Contact page cards: fixed team addresses + phone / WhatsApp / address from Admin → Settings (hidden when empty). */
export async function ContactCards() {
  const [t, info] = await Promise.all([getDict(), serverGet<{ contact?: SiteContact }>("/site-info")]);
  const c = t.site.contact;
  const contact = info?.contact ?? {};
  const phone = contact.phone?.trim();
  const whatsapp = contact.whatsapp?.trim();
  const address = contact.address?.trim();

  return (
    <div className="mt-10 space-y-8">
      <p className="text-sm text-text-dim">{c.intro}</p>
      <ul className="grid gap-3 sm:grid-cols-2">
        {CHANNELS.map((ch) => (
          <li key={ch.key}>
            <a
              href={`mailto:${ch.email}`}
              className="group flex h-full flex-col gap-2 rounded-2xl bg-surface p-5 ring-1 ring-border transition hover:ring-primary/60"
            >
              <span className="grid size-10 place-items-center rounded-xl bg-primary/12 text-primary">
                <Icon name={ch.icon} size={19} />
              </span>
              <span className="mt-1 font-bold text-text">{c.channels[ch.key].title}</span>
              <span className="text-sm leading-relaxed text-text-muted">{c.channels[ch.key].text}</span>
              <span className="mt-auto pt-2 text-sm font-semibold text-primary group-hover:underline">{ch.email}</span>
            </a>
          </li>
        ))}
      </ul>
      {(phone || whatsapp || address) && (
        <div>
          <h2 className="text-xl font-bold tracking-tight text-text">{c.other}</h2>
          <dl className="mt-4 grid gap-3 sm:grid-cols-2">
            {phone && (
              <div className="rounded-2xl bg-surface p-5 ring-1 ring-border">
                <dt className="text-xs font-semibold uppercase tracking-wide text-text-dim">{c.phone}</dt>
                <dd className="mt-1.5">
                  <a href={`tel:${digits(phone)}`} className="font-semibold text-text hover:text-primary">
                    {phone}
                  </a>
                </dd>
              </div>
            )}
            {whatsapp && (
              <div className="rounded-2xl bg-surface p-5 ring-1 ring-border">
                <dt className="text-xs font-semibold uppercase tracking-wide text-text-dim">{c.whatsapp}</dt>
                <dd className="mt-1.5">
                  <a
                    href={`https://wa.me/${digits(whatsapp).replace(/^\+/, "")}`}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="font-semibold text-text hover:text-primary"
                  >
                    {whatsapp}
                  </a>
                </dd>
              </div>
            )}
            {address && (
              <div className="rounded-2xl bg-surface p-5 ring-1 ring-border sm:col-span-2">
                <dt className="text-xs font-semibold uppercase tracking-wide text-text-dim">{c.address}</dt>
                <dd className="mt-1.5 whitespace-pre-line text-text">{address}</dd>
              </div>
            )}
          </dl>
        </div>
      )}
    </div>
  );
}
