import { useEffect, useState } from 'react';
import axios from 'axios';
import { AlertTriangle, CarFront, CheckCircle, Clock, MapPin } from 'lucide-react';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';
import { formatDateTime } from '../lib/datetime';

const API = 'http://localhost:8000';

export default function IncidentsPage() {
  const [items, setItems] = useState<any[]>([]);
  const [filter, setFilter] = useState('');
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [loading, setLoading] = useState(true);

  const load = () => {
    setLoading(true);
    axios
      .get(`${API}/admin/incidents`, {
        params: { status: filter || undefined, page, limit: 15 },
      })
      .then((r) => {
        const d = r.data;
        if (Array.isArray(d)) {
          setItems(d); setTotal(d.length); setPages(1);
        } else {
          setItems(d.items || []); setTotal(d.total ?? 0); setPages(d.pages ?? 1); setPage(d.page ?? page);
        }
      })
      .catch(() => {})
      .finally(() => setLoading(false));
  };

  useEffect(() => { const t = setTimeout(() => { load(); }, 250); return () => clearTimeout(t); }, [filter, page]);

  const resolve = async (id: string) => {
    try {
      await axios.patch(`${API}/admin/incidents/${id}`, { status: 'resolved', notes: 'Resolved by admin' });
      load();
    } catch {}
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Incidents</h2>
          <p className="text-muted mt-1">SOS and safety reports from rides</p>
        </div>
        <select value={filter} onChange={(e) => { setFilter(e.target.value); setPage(1); }} className="pl-3 pr-8 py-2.5 rounded-xl border border-line text-sm bg-card text-muted focus:outline-none focus:border-accent">
          <option value="">All</option>
          <option value="open">Open</option>
          <option value="resolved">Resolved</option>
        </select>
      </div>
      <div
        className={`bg-card rounded-3xl shadow-sm border border-line overflow-hidden transition-opacity duration-150 ${
          loading && items.length > 0 ? 'opacity-60 pointer-events-none' : ''
        }`}
      >
        <table className="w-full text-sm">
          <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
            <tr><th className="text-left px-6 py-4">Ride</th><th className="text-left px-6 py-4">Type</th><th className="text-left px-6 py-4">Status</th><th className="text-left px-6 py-4">Created</th><th className="text-left px-6 py-4">Action</th></tr>
          </thead>
          <tbody>
            {loading && items.length === 0 && <SkeletonRows rows={5} cols={5} />}
            {items.map((i: any) => (
              <tr key={i.id} className="border-t border-line hover:bg-page/40">
                <td className="px-6 py-4">
                  <div className="font-bold text-ink">{i.ride?.pickup_location ?? '—'} → {i.ride?.drop_location ?? '—'}</div>
                  <div className="text-xs text-muted">{i.customer_name ?? 'Customer'} / {i.driver_name ?? 'Driver'}</div>
                  {i.description && (
                    <div className={`text-xs mt-1 ${i.type === 'accident' ? 'text-danger font-semibold' : 'text-muted'}`}>
                      {i.description}
                    </div>
                  )}
                </td>
                <td className="px-6 py-4">
                  {i.type === 'accident' ? (
                    <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-lg text-xs font-bold bg-danger/15 text-danger">
                      <CarFront size={12} /> accident
                    </span>
                  ) : (
                    <span className="inline-flex px-2 py-0.5 rounded-lg text-xs font-bold bg-brand/10 text-brand">{i.type}</span>
                  )}
                </td>
                <td className="px-6 py-4"><span className={`inline-flex px-2 py-0.5 rounded-full text-xs font-bold ${i.status === 'open' ? 'bg-danger/10 text-danger' : 'bg-success/10 text-success'}`}>{i.status}</span></td>
                <td className="px-6 py-4 text-muted text-xs">{formatDateTime(i.created_at)}</td>
                <td className="px-6 py-4">
                  {i.status === 'open' && <button onClick={() => resolve(i.id)} className="inline-flex items-center gap-1 px-2 py-1 rounded-lg bg-success text-white text-xs font-bold hover:opacity-90">Resolve</button>}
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