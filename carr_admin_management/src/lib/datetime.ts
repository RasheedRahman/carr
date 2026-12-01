const hasZone = (raw: string) => /(?:Z|[+-]\d{2}:?\d{2})$/i.test(raw);

export function parseServerTime(value: unknown): Date | null {
  if (value == null || value === '') return null;
  const raw = String(value);
  const date = new Date(hasZone(raw) ? raw : `${raw}Z`);
  return Number.isNaN(date.getTime()) ? null : date;
}

export function formatDateTime(
  value: unknown,
  options?: Intl.DateTimeFormatOptions,
  locale = 'en-IN'
) {
  const date = parseServerTime(value);
  if (!date) return '—';
  return date.toLocaleString(locale, {
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    ...options,
  });
}
