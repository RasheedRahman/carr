import { ChevronLeft, ChevronRight } from 'lucide-react';

interface PaginationProps {
  page: number;
  pages: number;
  total: number;
  limit?: number;
  onChange: (page: number) => void;
}

export default function Pagination({
  page,
  pages,
  total,
  limit = 15,
  onChange,
}: PaginationProps) {
  if (total === 0 || pages <= 1) return null;

  const from = (page - 1) * limit + 1;
  const to = Math.min(total, page * limit);

  const candidates = new Set<number>([1, pages, page - 1, page, page + 1]);
  const sorted = [...candidates].filter((p) => p >= 1 && p <= pages).sort((a, b) => a - b);
  const items: (number | 'ellipsis')[] = [];
  sorted.forEach((p, index) => {
    if (index > 0 && p - sorted[index - 1] > 1) items.push('ellipsis');
    items.push(p);
  });

  return (
    <div className="flex flex-wrap items-center justify-between gap-3 border-t border-line px-6 py-3">
      <p className="text-xs text-muted">
        Showing <span className="font-bold text-ink">{from}-{to}</span> of{' '}
        <span className="font-bold text-ink">{total}</span>
      </p>
      <div className="flex items-center gap-1">
        <button
          onClick={() => onChange(page - 1)}
          disabled={page <= 1}
          aria-label="Previous page"
          className="p-1.5 rounded-lg border border-line text-muted hover:text-ink hover:border-accent disabled:opacity-40 disabled:hover:border-line disabled:hover:text-muted transition-colors"
        >
          <ChevronLeft size={15} />
        </button>
        {items.map((item, index) =>
          item === 'ellipsis' ? (
            <span key={`ellipsis-${index}`} className="px-1.5 text-xs text-muted">
              …
            </span>
          ) : (
            <button
              key={item}
              onClick={() => onChange(item)}
              className={`w-7 h-7 rounded-lg text-xs font-bold transition-colors ${
                item === page
                  ? 'bg-brand text-white'
                  : 'text-muted hover:bg-page hover:text-ink'
              }`}
            >
              {item}
            </button>
          )
        )}
        <button
          onClick={() => onChange(page + 1)}
          disabled={page >= pages}
          aria-label="Next page"
          className="p-1.5 rounded-lg border border-line text-muted hover:text-ink hover:border-accent disabled:opacity-40 disabled:hover:border-line disabled:hover:text-muted transition-colors"
        >
          <ChevronRight size={15} />
        </button>
      </div>
    </div>
  );
}
