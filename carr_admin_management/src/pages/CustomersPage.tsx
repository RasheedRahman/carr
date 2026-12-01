import { useEffect, useState } from 'react';
import axios from 'axios';
import { Phone, Mail, Search, Eye } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';
import { formatDateTime } from '../lib/datetime';

export default function CustomersPage() {
  const navigate = useNavigate();
  const [customers, setCustomers] = useState<any[]>([]);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const t = setTimeout(() => {
      setLoading(true);
      axios
        .get('http://localhost:8000/admin/customers', {
          params: { search: search || undefined, page, limit: 15 },
        })
        .then((r) => {
          const d = r.data;
          if (Array.isArray(d)) {
            setCustomers(d); setTotal(d.length); setPages(1);
          } else {
            setCustomers(d.items || []); setTotal(d.total ?? 0); setPages(d.pages ?? 1); setPage(d.page ?? page);
          }
        })
        .catch(() => {})
        .finally(() => setLoading(false));
    }, 250);
    return () => clearTimeout(t);
  }, [search, page]);

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Customers</h2>
          <p className="text-muted mt-1">Manage customer accounts and ride history</p>
        </div>
        <div className="relative">
          <Search
            className="absolute left-3 top-1/2 -translate-y-1/2 text-muted"
            size={16}
          />
          <input
            type="text"
            placeholder="Search customers..."
            value={search}
            onChange={(e) => { setSearch(e.target.value); setPage(1); }}
            className="pl-9 pr-4 py-2.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent focus:ring-4 focus:ring-accent/15 w-72 transition-all"
          />
        </div>
      </div>

      <div
        className={`bg-card rounded-3xl shadow-sm border border-line overflow-hidden transition-opacity duration-150 ${
          loading && customers.length > 0 ? 'opacity-60 pointer-events-none' : ''
        }`}
      >
        <table className="w-full text-sm">
          <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
            <tr>
              <th className="text-left px-6 py-4">Customer</th>
              <th className="text-left px-6 py-4">Contact</th>
              <th className="text-left px-6 py-4">Rides</th>
              <th className="text-left px-6 py-4">Spent</th>
              <th className="text-left px-6 py-4">Joined</th>
              <th className="text-left px-6 py-4">Status</th>
              <th className="text-left px-6 py-4">View</th>
            </tr>
          </thead>
          <tbody>
            {loading && customers.length === 0 && <SkeletonRows rows={6} cols={7} />}
            {customers.map((c: any) => (
              <tr
                key={c.id}
                className="border-t border-line hover:bg-page/40 transition-colors"
              >
                <td className="px-6 py-5">
                  <div className="flex items-center gap-3">
                    <div className="w-10 h-10 rounded-full bg-gradient-brand text-white flex items-center justify-center font-extrabold text-sm shadow-md shadow-accent/20 overflow-hidden">
                      {c.profile_picture_url ? (
                        <img
                          src={c.profile_picture_url}
                          alt={c.name}
                          className="h-full w-full object-cover"
                        />
                      ) : (
                        c.name[0]
                      )}
                    </div>
                    <div>
                      <div className="font-bold text-ink">{c.name}</div>
                      <div className="text-xs text-muted">ID: {c.id}</div>
                    </div>
                  </div>
                </td>
                <td className="px-6 py-5">
                  <div className="flex items-center gap-2 text-muted text-sm">
                    <Mail size={14} className="text-brand" /> {c.email}
                  </div>
                  <div className="flex items-center gap-2 text-muted text-sm mt-1">
                    <Phone size={14} className="text-brand" /> {c.phone}
                  </div>
                </td>
                <td className="px-6 py-5 font-extrabold text-ink">
                  {c.total_rides || 0}
                </td>
                <td className="px-6 py-5 font-extrabold text-ink">
                  ₹{(c.total_spent || 0).toLocaleString()}
                </td>
                <td className="px-6 py-5 text-muted text-xs">
                  {formatDateTime(
                    c.created_at,
                    {
                      month: 'short',
                      day: 'numeric',
                      year: '2-digit',
                      hour: undefined,
                      minute: undefined,
                    },
                    'en-IN'
                  )}
                </td>
                <td className="px-6 py-5">
                  <span
                    className={`inline-flex px-3 py-1 rounded-full text-xs font-extrabold ${
                      c.is_active
                        ? 'bg-success/10 text-success'
                        : 'bg-muted/10 text-muted'
                    }`}
                  >
                    {c.is_active ? 'Active' : 'Inactive'}
                  </span>
                </td>
                <td className="px-6 py-5">
                  <button
                    onClick={() => navigate(`/customers/${c.id}`)}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover transition-colors"
                  >
                    <Eye size={13} /> View
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        <Pagination page={page} pages={pages} total={total} limit={15} onChange={setPage} />
      </div>
    </div>
  );
}
