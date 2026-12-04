"use client";

import { useEffect, useRef, useState, type RefObject } from "react";
import { useLocale, useT } from "@/i18n/client";
import { fmt } from "@/i18n/format";
import { Spinner } from "../ui/Feedback";
import { Icon } from "../ui/Icon";

/* ---- The small part of the Google IMA SDK (ima3.js) we use. ---- */
interface ImaEvent {
  type: string;
}
interface ImaAdsManager {
  addEventListener(type: string, cb: (e: ImaEvent) => void): void;
  init(width: number, height: number, viewMode?: string): void;
  start(): void;
  resize(width: number, height: number, viewMode?: string): void;
  setVolume(v: number): void;
  destroy(): void;
}
interface ImaManagerLoadedEvent extends ImaEvent {
  getAdsManager(content: HTMLVideoElement, settings?: object): ImaAdsManager;
}
interface ImaAdsLoader {
  addEventListener(type: string, cb: (e: ImaManagerLoadedEvent) => void, capture?: boolean): void;
  requestAds(req: object): void;
  destroy?(): void;
}
interface ImaAdsRequest {
  adTagUrl: string;
  linearAdSlotWidth: number;
  linearAdSlotHeight: number;
  nonLinearAdSlotWidth: number;
  nonLinearAdSlotHeight: number;
  vastLoadTimeout: number;
  setAdWillAutoPlay(v: boolean): void;
  setAdWillPlayMuted(v: boolean): void;
}
interface ImaAdDisplayContainer {
  initialize(): void;
  destroy(): void;
}
interface Ima {
  settings: { setDisableCustomPlaybackForIOS10Plus(v: boolean): void; setLocale?(l: string): void; setVpaidMode?(m: number): void };
  VpaidMode?: { ENABLED: number; INSECURE: number; DISABLED: number };
  AdDisplayContainer: new (el: HTMLElement, video?: HTMLVideoElement) => ImaAdDisplayContainer;
  AdsLoader: new (c: ImaAdDisplayContainer) => ImaAdsLoader;
  AdsRequest: new () => ImaAdsRequest;
  AdsRenderingSettings: new () => { restoreCustomPlaybackStateOnAdBreakComplete: boolean; loadVideoTimeout: number };
  AdsManagerLoadedEvent: { Type: { ADS_MANAGER_LOADED: string } };
  AdErrorEvent: { Type: { AD_ERROR: string } };
  AdEvent: {
    Type: {
      STARTED: string;
      AD_PROGRESS: string;
      PAUSED: string;
      RESUMED: string;
      CONTENT_PAUSE_REQUESTED: string;
      CONTENT_RESUME_REQUESTED: string;
      ALL_ADS_COMPLETED: string;
      SKIPPED: string;
    };
  };
  ViewMode: { NORMAL: string };
}

/** `window.google.ima` (window.google is also typed by the Google sign-in button). */
const imaGlobal = () => (window as unknown as { google?: { ima?: Ima } }).google?.ima;

const IMA_SRC = "https://imasdk.googleapis.com/js/sdkloader/ima3.js";
/** No ad playing by then (script blocked, slow tag, no fill...): start the episode. */
const NO_AD_TIMEOUT_MS = 6000;
/** An ad that stops progressing for this long (and isn't paused by the viewer) is abandoned. */
const STALL_MS = 8000;

let imaLoad: Promise<Ima> | null = null;

/** Loads ima3.js once, on first use only. Rejects when blocked (ad blockers) or unreachable. */
function loadIma(): Promise<Ima> {
  const ready = imaGlobal();
  if (ready) return Promise.resolve(ready);
  if (!imaLoad) {
    imaLoad = new Promise<Ima>((resolve, reject) => {
      const s = document.createElement("script");
      s.src = IMA_SRC;
      s.async = true;
      s.onload = () => {
        const ima = imaGlobal();
        if (ima) resolve(ima);
        else reject(new Error("ima"));
      };
      s.onerror = () => reject(new Error("ima"));
      document.head.appendChild(s);
    }).catch((e) => {
      imaLoad = null; // try again on the next episode
      throw e;
    });
  }
  return imaLoad;
}

/** Google tags want a fresh cache-buster in an empty `correlator=`. */
function withCorrelator(url: string) {
  return url.replace(/([?&]correlator=)(?=&|$)/, `$1${Date.now()}`);
}

/**
 * VAST pre-roll over the episode player, with the IMA SDK for HTML5. Never blocks watching: every
 * error, a blocked script, no ad within 6 s or a stalled ad calls `onDone` and the episode starts.
 * Plays muted (autoplay friendly) with a "Tap for sound" button; our own "Skip ad" button appears
 * after `skipAfter` seconds even when the creative isn't skippable.
 */
export function VastPreroll({
  tagUrl,
  skipAfter,
  video,
  onDone,
}: {
  tagUrl: string;
  skipAfter: number;
  video: RefObject<HTMLVideoElement | null>;
  onDone: () => void;
}) {
  const t = useT().site.ads;
  const lang = useLocale();
  const slot = useRef<HTMLDivElement>(null);
  const [playing, setPlaying] = useState(false);
  const [left, setLeft] = useState(skipAfter);
  const [muted, setMuted] = useState(true);
  const manager = useRef<ImaAdsManager | null>(null);
  const finishRef = useRef<() => void>(() => {});
  const doneRef = useRef(onDone);
  useEffect(() => {
    doneRef.current = onDone;
  }, [onDone]);

  useEffect(() => {
    let over = false;
    let loader: ImaAdsLoader | null = null;
    let display: ImaAdDisplayContainer | null = null;
    let ro: ResizeObserver | null = null;
    let lastProgress = 0;
    let paused = false;
    let started = false;
    const timers: ReturnType<typeof setTimeout>[] = [];

    const teardown = () => {
      timers.forEach((id) => clearTimeout(id));
      ro?.disconnect();
      try {
        manager.current?.destroy();
      } catch {
        /* already gone */
      }
      manager.current = null;
      try {
        loader?.destroy?.();
        display?.destroy();
      } catch {
        /* already gone */
      }
    };
    const finish = () => {
      if (over) return;
      over = true;
      teardown();
      doneRef.current();
    };
    finishRef.current = finish;

    timers.push(setTimeout(() => !started && finish(), NO_AD_TIMEOUT_MS));
    // Stall guard: an ad that stops moving (and wasn't paused by a click-through) gives way to the episode.
    const watchdog = setInterval(() => {
      if (started && !paused && Date.now() - lastProgress > STALL_MS) finish();
    }, 1000);
    timers.push(watchdog as unknown as ReturnType<typeof setTimeout>);

    loadIma()
      .then((ima) => {
        const el = slot.current;
        const content = video.current;
        if (over) return;
        if (!el || !content) return finish();
        ima.settings.setDisableCustomPlaybackForIOS10Plus(true); // ad in its own <video>, inline on iOS
        ima.settings.setLocale?.(lang);
        if (ima.VpaidMode && ima.settings.setVpaidMode) ima.settings.setVpaidMode(ima.VpaidMode.ENABLED);
        display = new ima.AdDisplayContainer(el, content);
        display.initialize();
        loader = new ima.AdsLoader(display);
        loader.addEventListener(ima.AdErrorEvent.Type.AD_ERROR, finish, false);
        loader.addEventListener(
          ima.AdsManagerLoadedEvent.Type.ADS_MANAGER_LOADED,
          (e) => {
            if (over) return;
            const settings = new ima.AdsRenderingSettings();
            settings.restoreCustomPlaybackStateOnAdBreakComplete = true;
            settings.loadVideoTimeout = 5000;
            const m = e.getAdsManager(content, settings);
            manager.current = m;
            const T = ima.AdEvent.Type;
            m.addEventListener(ima.AdErrorEvent.Type.AD_ERROR, finish);
            m.addEventListener(T.CONTENT_PAUSE_REQUESTED, () => !content.paused && content.pause());
            m.addEventListener(T.CONTENT_RESUME_REQUESTED, finish);
            m.addEventListener(T.ALL_ADS_COMPLETED, finish);
            m.addEventListener(T.SKIPPED, finish);
            m.addEventListener(T.STARTED, () => {
              started = true;
              lastProgress = Date.now();
              setPlaying(true);
            });
            m.addEventListener(T.AD_PROGRESS, () => {
              lastProgress = Date.now();
            });
            m.addEventListener(T.PAUSED, () => {
              paused = true;
            });
            m.addEventListener(T.RESUMED, () => {
              paused = false;
              lastProgress = Date.now();
            });
            try {
              const r = el.getBoundingClientRect();
              m.init(Math.round(r.width), Math.round(r.height), ima.ViewMode.NORMAL);
              m.setVolume(0);
              m.start();
              ro = new ResizeObserver(() => {
                const b = el.getBoundingClientRect();
                try {
                  m.resize(Math.round(b.width), Math.round(b.height), ima.ViewMode.NORMAL);
                } catch {
                  /* ignore */
                }
              });
              ro.observe(el);
            } catch {
              finish();
            }
          },
          false,
        );
        const r = el.getBoundingClientRect();
        const req = new ima.AdsRequest();
        req.adTagUrl = withCorrelator(tagUrl);
        req.linearAdSlotWidth = Math.round(r.width);
        req.linearAdSlotHeight = Math.round(r.height);
        req.nonLinearAdSlotWidth = Math.round(r.width);
        req.nonLinearAdSlotHeight = Math.round(r.height / 3);
        req.vastLoadTimeout = 5000;
        req.setAdWillAutoPlay(true);
        req.setAdWillPlayMuted(true);
        loader.requestAds(req);
      })
      .catch(finish);

    return () => {
      // Unmount (e.g. the viewer picked another episode): clean up without starting this one.
      over = true;
      clearInterval(watchdog);
      teardown();
    };
  }, [tagUrl, video, lang]);

  // Our skip countdown, from the moment the ad really starts.
  useEffect(() => {
    if (!playing || left <= 0) return;
    const id = setTimeout(() => setLeft((n) => n - 1), 1000);
    return () => clearTimeout(id);
  }, [playing, left]);

  const toggleSound = () => {
    const next = !muted;
    setMuted(next);
    try {
      manager.current?.setVolume(next ? 0 : 1);
    } catch {
      /* ignore */
    }
  };

  return (
    <div className="absolute inset-0 z-30 bg-black">
      {/* IMA draws the ad (and its own click-through / skip UI) in here. */}
      <div ref={slot} className="absolute inset-0" />
      {!playing && (
        <div className="pointer-events-none absolute inset-0 grid place-items-center">
          <Spinner size={36} className="text-white" />
        </div>
      )}
      {playing && (
        <>
          <p className="pointer-events-none absolute left-3 top-3 rounded-full bg-black/60 px-2.5 py-1 text-[11px] font-semibold text-white/85 backdrop-blur">
            {t.preroll}
          </p>
          <button
            type="button"
            onClick={toggleSound}
            aria-pressed={!muted}
            className="absolute bottom-16 left-3 inline-flex items-center gap-1.5 rounded-full bg-black/60 px-3 py-2 text-xs font-semibold text-white backdrop-blur transition hover:bg-black/80"
          >
            <Icon name={muted ? "volume-off" : "volume"} size={15} />
            {muted ? t.sound : t.mute}
          </button>
          {left > 0 ? (
            <span className="pointer-events-none absolute bottom-16 right-0 rounded-l-lg bg-black/70 px-3 py-2 text-xs font-semibold text-white/80">
              {fmt(t.skipIn, { n: left })}
            </span>
          ) : (
            <button
              type="button"
              onClick={() => finishRef.current()}
              className="absolute bottom-16 right-0 inline-flex items-center gap-1.5 rounded-l-lg border border-r-0 border-white/30 bg-black/75 px-4 py-2.5 text-sm font-bold text-white transition hover:bg-black/90"
            >
              {t.skip} <Icon name="skip-next" size={15} />
            </button>
          )}
        </>
      )}
    </div>
  );
}
