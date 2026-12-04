"use client";

import { useEffect, useRef, useState } from "react";
import { useLocale } from "@/i18n/client";
import { Spinner } from "../ui/Feedback";

/** Google OAuth web client id. Empty means the feature stays hidden. */
export const GOOGLE_CLIENT_ID = (process.env.NEXT_PUBLIC_GOOGLE_CLIENT_ID ?? "").trim();

const GSI_SRC = "https://accounts.google.com/gsi/client";

type GsiButtonOptions = {
  type?: "standard" | "icon";
  theme?: "outline" | "filled_blue" | "filled_black";
  size?: "large" | "medium" | "small";
  text?: "signin_with" | "signup_with" | "continue_with" | "signin";
  shape?: "rectangular" | "pill" | "circle" | "square";
  logo_alignment?: "left" | "center";
  width?: number;
  locale?: string;
};

type GsiId = {
  initialize: (config: {
    client_id: string;
    callback: (res: { credential?: string }) => void;
    auto_select?: boolean;
    cancel_on_tap_outside?: boolean;
    use_fedcm_for_button?: boolean;
  }) => void;
  renderButton: (parent: HTMLElement, options: GsiButtonOptions) => void;
  disableAutoSelect: () => void;
};

declare global {
  interface Window {
    google?: { accounts?: { id?: GsiId } };
  }
}

let gsiPromise: Promise<GsiId> | null = null;

/** Loads Google Identity Services once per page load. */
function loadGsi(): Promise<GsiId> {
  if (window.google?.accounts?.id) return Promise.resolve(window.google.accounts.id);
  if (gsiPromise) return gsiPromise;
  gsiPromise = new Promise<GsiId>((resolve, reject) => {
    const done = () => (window.google?.accounts?.id ? resolve(window.google.accounts.id) : reject(new Error("gsi")));
    let script = document.querySelector<HTMLScriptElement>(`script[src="${GSI_SRC}"]`);
    if (!script) {
      script = document.createElement("script");
      script.src = GSI_SRC;
      script.async = true;
      script.defer = true;
      document.head.appendChild(script);
    }
    script.addEventListener("load", done, { once: true });
    script.addEventListener("error", () => reject(new Error("gsi")), { once: true });
  }).catch((e) => {
    gsiPromise = null; // allow a retry on the next mount
    throw e;
  });
  return gsiPromise;
}

// The latest credential handler, so GSI is initialized only once per page.
let onCredentialRef: ((idToken: string) => void) | null = null;
let initializedFor: string | null = null;

/** Google's multi-colour "G" (no white disc behind it). */
function GoogleG({ size = 20 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 48 48" aria-hidden="true">
      <path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34.1 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z" />
      <path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34.1 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" />
      <path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z" />
      <path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z" />
    </svg>
  );
}

/**
 * "Continue with Google". Our own pill (matching the site, the "G" level with the text, no white disc)
 * is what people see; Google's official button sits on top of it, invisible, and receives the click,
 * so the real Google sign-in popup still opens. Renders nothing when NEXT_PUBLIC_GOOGLE_CLIENT_ID is unset.
 */
export function GoogleSignIn({
  onCredential,
  busy,
  busyLabel,
  label = "Continue with Google",
}: {
  onCredential: (idToken: string) => void;
  busy?: boolean;
  busyLabel?: string;
  label?: string;
}) {
  const locale = useLocale();
  const wrapRef = useRef<HTMLDivElement>(null);
  const btnRef = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(0);

  useEffect(() => {
    onCredentialRef = onCredential;
  }, [onCredential]);

  // Track the form width (Google accepts 200 to 400 px).
  useEffect(() => {
    const el = wrapRef.current;
    if (!el) return;
    const measure = () => setWidth(Math.round(Math.min(400, Math.max(200, el.clientWidth))));
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  useEffect(() => {
    if (!GOOGLE_CLIENT_ID || !width) return;
    let alive = true;
    loadGsi()
      .then((gsi) => {
        if (!alive || !btnRef.current) return;
        if (initializedFor !== GOOGLE_CLIENT_ID) {
          gsi.initialize({
            client_id: GOOGLE_CLIENT_ID,
            callback: (res) => {
              if (res.credential) onCredentialRef?.(res.credential);
            },
            auto_select: false,
            cancel_on_tap_outside: true,
          });
          initializedFor = GOOGLE_CLIENT_ID;
        }
        btnRef.current.innerHTML = "";
        gsi.renderButton(btnRef.current, {
          type: "standard",
          theme: "outline",
          size: "large",
          text: "continue_with",
          shape: "pill",
          logo_alignment: "center",
          width,
          locale,
        });
      })
      .catch(() => {
        /* script blocked or offline: the email form still works */
      });
    return () => {
      alive = false;
    };
  }, [width, locale]);

  if (!GOOGLE_CLIENT_ID) return null;

  return (
    <div ref={wrapRef} className="relative w-full" data-testid="google-signin">
      {/* What people see. */}
      <div
        aria-hidden="true"
        className={`flex h-11 w-full items-center justify-center gap-3 rounded-full border border-border bg-surface-2 text-[15px] font-semibold text-text transition ${busy ? "opacity-40" : ""}`}
      >
        <GoogleG size={20} />
        <span className="leading-none">{label}</span>
      </div>
      {/* Google's real button, invisible on top, so the click opens Google's own sign-in. */}
      <div
        ref={btnRef}
        aria-label={label}
        className={`absolute inset-0 flex items-center justify-center overflow-hidden rounded-full opacity-[0.01] ${busy ? "pointer-events-none" : ""}`}
        style={{ colorScheme: "light" }}
      />
      {busy && (
        <div className="absolute inset-0 grid place-items-center" role="status" aria-label={busyLabel}>
          <Spinner size={20} className="text-primary" />
        </div>
      )}
    </div>
  );
}
