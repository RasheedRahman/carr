export type RateEntry = {
  base_fare?: number;
  per_km?: number;
  per_minute?: number;
  surge_max?: number;
};

export type RateCard = Record<string, RateEntry>;

const categories = [
  { key: 'bike', label: 'Bike' },
  { key: 'auto', label: 'Auto' },
  { key: 'mini', label: 'Mini' },
  { key: 'sedan', label: 'Sedan' },
  { key: 'suv', label: 'SUV' },
];

const scopes = [
  { key: 'local', label: 'Local' },
  { key: 'city_to_city', label: 'City to City' },
];

const LOCAL_ONLY = new Set(['bike', 'auto']);

const fields: { key: keyof RateEntry; label: string }[] = [
  { key: 'base_fare', label: 'Base fare (₹)' },
  { key: 'per_km', label: 'Per km (₹)' },
  { key: 'per_minute', label: 'Per minute (₹)' },
  { key: 'surge_max', label: 'Surge max' },
];

export default function RateCardEditor({
  value,
  onChange,
  disabled = false,
  onlyCategories,
}: {
  value: RateCard;
  onChange: (next: RateCard) => void;
  disabled?: boolean;
  onlyCategories?: string[];
}) {
  const update = (key: string, field: keyof RateEntry, raw: string) => {
    const next: RateCard = { ...value };
    const entry: RateEntry = { ...(next[key] || {}) };
    if (raw === '') {
      delete entry[field];
    } else {
      entry[field] = Number(raw);
    }
    if (Object.keys(entry).length === 0) {
      delete next[key];
    } else {
      next[key] = entry;
    }
    onChange(next);
  };

  const renderCategory = (category: (typeof categories)[number]) => (
        <div key={category.key} className="bg-page rounded-2xl border border-line p-5">
          <h4 className="font-extrabold text-ink mb-4">{category.label}</h4>
          <div
            className={
              LOCAL_ONLY.has(category.key) ? 'grid grid-cols-1 gap-5' : 'grid grid-cols-2 gap-5'
            }
          >
            {scopes.map((scope) => {
              if (LOCAL_ONLY.has(category.key) && scope.key === 'city_to_city') {
                return null;
              }
              const key = `${category.key}_${scope.key}`;
              const entry = value[key] || {};
              return (
                <div key={key}>
                  <div className="text-xs font-bold uppercase tracking-wider text-muted mb-2">
                    {scope.label}
                  </div>
                  <div className="grid grid-cols-2 gap-2">
                    {fields.map((field) => (
                      <label key={field.key} className="text-xs text-muted font-medium">
                        {field.label}
                        <input
                          type="number"
                          min="0"
                          step="0.01"
                          disabled={disabled}
                          value={entry[field.key] ?? ''}
                          placeholder="Global"
                          onChange={(e) => update(key, field.key, e.target.value)}
                          className="mt-1 w-full rounded-lg border border-line bg-card px-2.5 py-2 text-sm text-ink focus:outline-none focus:border-accent disabled:opacity-60"
                        />
                      </label>
                    ))}
                  </div>
                </div>
              );
            })}
          </div>
        </div>
  );

  const visible = onlyCategories
    ? categories.filter((c) => onlyCategories.includes(c.key))
    : categories;
  const bikeAndAuto = visible.filter((c) => LOCAL_ONLY.has(c.key));
  const cars = visible.filter((c) => !LOCAL_ONLY.has(c.key));

  return (
    <div className="space-y-5">
      <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
        {bikeAndAuto.map(renderCategory)}
      </div>
      {cars.map(renderCategory)}
      <p className="text-xs text-muted">
        Leave a field empty to inherit the global Carr rate. Only complete entries are saved.
      </p>
    </div>
  );
}
