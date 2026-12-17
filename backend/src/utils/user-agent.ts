/**
 * Ringkasan perangkat/browser dari header User-Agent untuk audit log.
 * Header ini dikirim klien sehingga bisa dipalsukan: hanya informasi pendukung, bukan bukti identitas.
 */
export interface Perangkat {
  browser: string;
  os: string;
  device: string;
}

const MAX_LENGTH = 500; // selaras dengan kolom audit_logs.user_agent VARCHAR(500)
const CONTROL_CHARS = /[\u0000-\u001F\u007F]/g;

/** Bersihkan & potong nilai header mentah sebelum disimpan. Kosong -> null. */
export function normalizeUserAgent(raw: string | string[] | undefined): string | null {
  const value = Array.isArray(raw) ? raw[0] : raw;
  if (!value) return null;
  const cleaned = value.replace(CONTROL_CHARS, ' ').trim().slice(0, MAX_LENGTH);
  return cleaned === '' ? null : cleaned;
}

function major(match: RegExpMatchArray | null): string {
  return match?.[1] ? ` ${match[1].split('.')[0]}` : '';
}

function detectBrowser(ua: string): string {
  // Urutan penting: Edge/Opera/Samsung/Chrome iOS memuat kata "Chrome" atau "Safari" juga.
  let m: RegExpMatchArray | null;
  if ((m = ua.match(/\bEdg(?:e|A|iOS)?\/([\d.]+)/))) return `Edge${major(m)}`;
  if ((m = ua.match(/\bOPR\/([\d.]+)/)) || (m = ua.match(/\bOpera\/([\d.]+)/))) return `Opera${major(m)}`;
  if ((m = ua.match(/\bSamsungBrowser\/([\d.]+)/))) return `Samsung Internet${major(m)}`;
  if ((m = ua.match(/\b(?:Firefox|FxiOS)\/([\d.]+)/))) return `Firefox${major(m)}`;
  if ((m = ua.match(/\b(?:Chrome|CriOS)\/([\d.]+)/))) return `Chrome${major(m)}`;
  if (/\bSafari\//.test(ua) && (m = ua.match(/\bVersion\/([\d.]+)/))) return `Safari${major(m)}`;
  if (/\bSafari\//.test(ua)) return 'Safari';
  if ((m = ua.match(/\bPostmanRuntime\/([\d.]+)/))) return `Postman${major(m)}`;
  if ((m = ua.match(/\bcurl\/([\d.]+)/))) return `curl${major(m)}`;
  if (/^axios\//i.test(ua) || /\bnode\b/i.test(ua)) return 'Klien API';
  return 'Tidak dikenali';
}

function detectOs(ua: string): string {
  let m: RegExpMatchArray | null;
  if ((m = ua.match(/Windows NT ([\d.]+)/))) {
    // NT 10.0 dipakai Windows 10 dan 11; browser tidak membedakan keduanya.
    const map: Record<string, string> = { '10.0': '10/11', '6.3': '8.1', '6.2': '8', '6.1': '7' };
    return `Windows ${map[m[1]!] ?? m[1]}`;
  }
  if ((m = ua.match(/Android ([\d.]+)/))) return `Android ${m[1]!.split('.')[0]}`;
  if (/Android/.test(ua)) return 'Android';
  if ((m = ua.match(/(?:iPhone|CPU) OS (\d+)[_\d]*/)) && /iPhone|iPad|iPod/.test(ua)) return `${/iPad/.test(ua) ? 'iPadOS' : 'iOS'} ${m[1]}`;
  if (/iPhone|iPad|iPod/.test(ua)) return 'iOS';
  if (/Mac OS X/.test(ua)) return 'macOS';
  if (/CrOS/.test(ua)) return 'ChromeOS';
  if (/Linux|X11/.test(ua)) return 'Linux';
  return 'Tidak dikenali';
}

function detectDevice(ua: string): string {
  if (/iPad|Tablet/.test(ua) || (/Android/.test(ua) && !/Mobile/.test(ua))) return 'Tablet';
  if (/Mobi|iPhone|iPod|Android/.test(ua)) return 'Ponsel';
  if (/Windows NT|Mac OS X|CrOS|Linux|X11/.test(ua)) return 'Komputer';
  return 'Tidak dikenali';
}

/** null bila User-Agent tidak tercatat (mis. baris audit lama). */
export function parseUserAgent(ua: string | null | undefined): Perangkat | null {
  if (!ua) return null;
  return { browser: detectBrowser(ua), os: detectOs(ua), device: detectDevice(ua) };
}
