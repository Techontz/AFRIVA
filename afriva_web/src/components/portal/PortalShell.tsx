"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { stripLocale } from "@/i18n/config";
import { useEffect, useState } from "react";
import { useT } from "@/i18n/client";
import { fmt } from "@/i18n/format";
import { normalizePage } from "@/lib/api";
import { useAuth } from "@/lib/auth";
import { useApi } from "@/lib/hooks";
import { cn, initials } from "@/lib/format";
import type { Role } from "@/lib/types";
import { LanguageMenu } from "../LanguageMenu";
import { ThemeToggle } from "../ThemeToggle";
import { RoleGuard } from "../RoleGuard";
import { REVIEWS_CHANGED } from "./DramaStatus";
import { Icon, type IconName } from "../ui/Icon";
import { Logo } from "../ui/Logo";

export interface NavItem {
  href: string;
  label: string;
  icon: IconName;
  exact?: boolean;
  /** Paginated list whose total is shown as a badge (e.g. the review queue). */
  countPath?: string;
  countQuery?: Record<string, string | number>;
}

/** Small count badge next to a nav item; refreshes when a review decision is made. */
function NavCount({ path, query }: { path: string; query?: Record<string, string | number> }) {
  const { data, meta, reload } = useApi<unknown>(path, { ...query, per_page: 1 });
  useEffect(() => {
    window.addEventListener(REVIEWS_CHANGED, reload);
    return () => window.removeEventListener(REVIEWS_CHANGED, reload);
  }, [reload]);
  const n = meta?.total ?? (data ? normalizePage({ data }).meta.total : 0);
  if (!n) return null;
  return (
    <span className="ml-auto grid min-w-5 place-items-center rounded-full bg-primary px-1.5 text-[11px] font-bold leading-5 text-white">
      {n > 99 ? "99+" : n}
    </span>
  );
}

export function PortalShell({
  role,
  title,
  nav,
  children,
}: {
  role: Role;
  title: string;
  nav: NavItem[];
  children: React.ReactNode;
}) {
  return (
    <RoleGuard roles={[role]}>
      <ShellInner title={title} nav={nav}>
        {children}
      </ShellInner>
    </RoleGuard>
  );
}

function ShellInner({ title, nav, children }: { title: string; nav: NavItem[]; children: React.ReactNode }) {
  const pathname = stripLocale(usePathname());
  const { user, logout } = useAuth();
  const t = useT().common;
  const [open, setOpen] = useState(false);

  const isActive = (item: NavItem) =>
    item.exact ? pathname === item.href : pathname === item.href || pathname.startsWith(item.href + "/");

  const sidebar = (
    <div className="flex h-full flex-col">
      <div className="flex h-16 items-center justify-between px-5">
        <Link href="/" className="flex items-center gap-2" onClick={() => setOpen(false)}>
          <Logo size={24} />
        </Link>
        <span className="rounded-full bg-surface-2 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-text-muted">
          {title}
        </span>
      </div>
      <nav className="flex-1 space-y-0.5 overflow-y-auto px-3 py-2" aria-label={fmt(t.portalNav, { title })}>
        {nav.map((item) => {
          const active = isActive(item);
          return (
            <Link
              key={item.href}
              href={item.href}
              onClick={() => setOpen(false)}
              aria-current={active ? "page" : undefined}
              className={cn(
                "group flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-semibold transition-colors duration-150",
                active ? "bg-primary/12 text-text" : "text-text-muted hover:bg-surface-2 hover:text-text",
              )}
            >
              <span
                className={cn(
                  "grid h-8 w-8 place-items-center rounded-lg transition-colors",
                  active ? "bg-primary text-white" : "bg-surface-2 group-hover:bg-[#222222]",
                )}
              >
                <Icon name={item.icon} size={17} />
              </span>
              {item.label}
              {item.countPath && <NavCount path={item.countPath} query={item.countQuery} />}
            </Link>
          );
        })}
      </nav>
      <div className="border-t border-border p-3">
        <div className="flex items-center justify-between gap-2 px-2 pb-2">
          <LanguageMenu up buttonClassName="py-1.5 text-sm font-semibold text-text-muted hover:text-text" />
          <ThemeToggle withLabel className="py-1.5 text-sm font-semibold text-text-muted hover:text-text" />
        </div>
        <div className="flex items-center gap-3 rounded-xl p-2">
          <div className="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-primary text-xs font-bold">
            {initials(user?.name)}
          </div>
          <div className="min-w-0 flex-1">
            <p className="truncate text-sm font-semibold">{user?.name}</p>
            <p className="truncate text-xs text-text-dim">{user?.company?.name ?? user?.email}</p>
          </div>
          <button
            onClick={() => logout()}
            className="grid h-9 w-9 place-items-center rounded-full text-text-muted transition hover:bg-surface-2 hover:text-danger"
            aria-label={t.header.logOut}
            title={t.header.logOut}
          >
            <Icon name="logout" size={18} />
          </button>
        </div>
      </div>
    </div>
  );

  return (
    <div className="flex min-h-dvh w-full">
      <aside className="sticky top-0 hidden h-dvh w-64 shrink-0 border-r border-border bg-surface/60 lg:block">{sidebar}</aside>

      {open && (
        <div className="fixed inset-0 z-50 lg:hidden">
          <div className="absolute inset-0 bg-black/60 animate-fade-in" onClick={() => setOpen(false)} />
          <aside className="absolute inset-y-0 left-0 w-72 max-w-[85vw] border-r border-border bg-surface animate-pop-in">
            {sidebar}
          </aside>
        </div>
      )}

      <div className="flex min-w-0 flex-1 flex-col">
        <header className="sticky top-0 z-40 flex h-14 items-center gap-3 border-b border-border bg-bg/80 px-4 backdrop-blur-xl lg:hidden">
          <button
            onClick={() => setOpen(true)}
            className="grid h-9 w-9 place-items-center rounded-full hover:bg-surface-2"
            aria-label={t.header.openMenu}
          >
            <Icon name="menu" />
          </button>
          <Logo size={20} />
          <span className="ml-auto rounded-full bg-surface-2 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-text-muted">
            {title}
          </span>
        </header>
        <main className="mx-auto w-full max-w-[1400px] flex-1 px-4 py-6 sm:px-6 lg:px-8 lg:py-8">{children}</main>
      </div>
    </div>
  );
}
