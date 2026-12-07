/**
 * Blip-only type size, from `ui_font_size=N` in bridge.conf.
 * 0 = follow Omarchy's Style.font tokens (today: bubbles at bodySmall ~11px).
 * N = pixel size of bubble/bodySmall text; caption and body keep the same ratios.
 */
import { confValue } from "./tapback-actions";

export const UI_FONT_SIZE_MIN = 9;
export const UI_FONT_SIZE_MAX = 24;

export function parseUiFontSize(conf: string): number {
  const val = confValue(conf, "ui_font_size");
  if (!/^\d+$/.test(val)) return 0;
  const n = Number(val);
  if (!Number.isFinite(n) || n <= 0) return 0;
  return Math.min(UI_FONT_SIZE_MAX, Math.max(UI_FONT_SIZE_MIN, Math.round(n)));
}

/** Scale one Style.font token so bodySmall lands on `want` pixels. */
export function scaleFontPx(stylePx: number, want: number, styleBodySmall: number): number {
  if (!(want > 0) || !(styleBodySmall > 0)) return Math.max(1, Math.round(stylePx));
  return Math.max(1, Math.round(stylePx * (want / styleBodySmall)));
}
