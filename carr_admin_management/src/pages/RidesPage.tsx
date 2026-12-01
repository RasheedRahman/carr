import { useEffect, useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import axios from 'axios';
import { Search, Filter, Eye, Banknote, Smartphone, Wallet } from 'lucide-react';
import { isCompanyAdmin } from '../lib/auth';
import { formatDateTime } from '../lib/datetime';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';

const API = 'http://localhost:8000';
const categoryLabels: Record<string, string> = {
  bike: 'Bike',
  auto: 'Auto',
  mini: 'Mini',
  sedan: 'Sedan',
  suv: 'SUV',
};

export default function RidesPage() {
  const companyMode = isCompanyAdmin();
  const navigate = useNavigate();
  const location = useLocation();
  const [rides, setRides] = useState<any[]>([]);
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [categoryFilter, setCategoryFilter] = useState('');
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [loading, setLoading] = useState(true);

  const load = () => {
    const url = companyMode ? `${API}/company/rides` : `${API}/admin/rides`;
    const params: any = {
      page,
      limit: 15,
      search: search || undefined,
      vehicle_category: categoryFilter || undefined,
    };
    if (statusFilter) params.status_filter = statusFilter;
    setLoading(true);
    axios.get(url, { params }).then((r) => {
      const d = r.data;
      if (Array.isArray(d)) {
        setRides(d); setTotal(d.length); setPages(1);
      } else {
        setRides(d.items || []); setTotal(d.total ?? 0); setPages(d.pages ?? 1); setPage(d.page ?? page);
      }
    }).catch(() => {}).finally(() => setLoading(false));
  };

  useEffect(() => {
    const t = setTimeout(() => { load(); }, 250);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [companyMode, page, search, statusFilter, categoryFilter]);

  const paymentIcons: Record<string, any> = {
  cash: Banknote,
  upi: Smartphone,
  wallet: Wallet,
};

const statusColors: Record<string, string> = {
    scheduled: 'bg-warning/10 text-warning',
    completed: 'bg-success/10 text-success',
    pending: 'bg-accent-soft text-brand',
    accepted: 'bg-brand/10 text-brand',
    picked_up: 'bg-warning/10 text-warning',
    in_progress: 'bg-accent/15 text-brand',
    cancelled: 'bg-danger/10 text-danger',
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Rides</h2>
          <p className="text-muted mt-1">Manage all taxi bookings and ride status</p>
        </div>
        <div className="flex gap-3">
          <div className="relative">
            <Search
              className="absolute left-3 top-1/2 -translate-y-1/2 text-muted"
              size={16}
            />
            <input
              type="text"
              placeholder="Search customer, phone, location..."
              value={search}
              onChange={(e) => { setSearch(e.target.value); setPage(1); }}
              className="pl-9 pr-4 py-2.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent focus:ring-4 focus:ring-accent/15 transition-all w-72"
            />
          </div>
          <div className="relative">
            <Filter
              className="absolute left-3 top-1/2 -translate-y-1/2 text-muted"
              size={16}
            />
            <select
              value={statusFilter}
              onChange={(e) => { setStatusFilter(e.target.value); setPage(1); }}
              className="pl-9 pr-4 py-2.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent bg-card text-muted appearance-none w-44"
            >
              <option value="">All Status</option>
              <option value="pending">Pending</option>
              <option value="accepted">Accepted</option>
              <option value="picked_up">Picked Up</option>
              <option value="in_progress">In Progress</option>
              <option value="completed">Completed</option>
              <option value="cancelled">Cancelled</option>
            </select>
          </div>
          <select
            value={categoryFilter}
            onChange={(e) => { setCategoryFilter(e.target.value); setPage(1); }}
            className="px-4 py-2.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent bg-card text-muted w-36"
          >
            <option value="">All vehicles</option>
            <option value="bike">Bike</option>
            <option value="auto">Auto</option>
            <option value="mini">Mini</option>
            <option value="sedan">Sedan</option>
            <option value="suv">SUV</option>
          </select>
        </div>
      </div>

      <div
        className={`bg-card rounded-3xl shadow-sm border border-line overflow-hidden overflow-x-auto transition-opacity duration-150 ${
          loading && rides.length > 0 ? 'opacity-60 pointer-events-none' : ''
        }`}
      >
        <table className="w-full text-sm min-w-[1180px]">
          <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
            <tr>
              <th className="text-left px-6 py-4">Customer</th>
              <th className="text-left px-6 py-4">Distance</th>
              <th className="text-left px-6 py-4">Vehicle</th>
              <th className="text-left px-6 py-4">Driver</th>
              <th className="text-left px-6 py-4">Status</th>
              <th className="text-left px-6 py-4">Payment</th>
              <th className="text-left px-6 py-4">Fare</th>
              <th className="text-left px-6 py-4">Created</th>
              <th className="text-left px-6 py-4">Action</th>
            </tr>
          </thead>
          <tbody>
            {loading && rides.length === 0 && <SkeletonRows rows={6} cols={9} />}
            {!loading && rides.length === 0 && (
              <tr>
                <td colSpan={9} className="px-6 py-12 text-center text-muted">
                  No rides match your filters.
                </td>
              </tr>
            )}
            {rides.map((r: any) => (
              <tr
                key={r.id}
                className="border-t border-line hover:bg-page/40 transition-colors"
              >
                <td className="px-6 py-5">
                  <div className="flex items-center gap-3">
                    <div className="w-9 h-9 rounded-full bg-gradient-brand text-white flex items-center justify-center text-xs font-extrabold overflow-hidden shrink-0">
                      {r.customer_avatar ? (
                        <img
                          src={r.customer_avatar}
                          alt={r.customer_name || 'Customer'}
                          className="h-full w-full object-cover"
                        />
                      ) : (
                        (r.customer_name || 'C')[0].toUpperCase()
                      )}
                    </div>
                    <div>
                      <div className="font-bold text-ink">
                        {r.customer_name || '—'}
                      </div>
                      <div className="text-xs text-muted">{r.customer_phone}</div>
                    </div>
                  </div>
                </td>
                <td className="px-6 py-5 font-semibold text-ink">
                  {r.distance_km != null && Number(r.distance_km) > 0
                    ? `${Number(r.distance_km).toFixed(1)} km`
                    : '—'}
                </td>
                <td className="px-6 py-5">
                  <div className="flex items-center gap-1.5">
                    <span className="inline-flex px-2.5 py-1 rounded-lg text-xs font-bold bg-brand/10 text-brand">
                      {categoryLabels[r.vehicle_category] || 'Sedan'}
                    </span>
                    <span
                      className={`inline-flex px-2.5 py-1 rounded-lg text-xs font-bold capitalize ${
                        r.ride_type === 'city_to_city'
                          ? 'bg-warning/10 text-warning'
                          : 'bg-accent/15 text-brand'
                      }`}
                    >
                      {r.ride_type.replace('_', ' ')}
                    </span>
                  </div>
                  <div className="mt-1.5">
                    <span className="inline-flex items-center font-mono text-[11px] font-extrabold tracking-[0.14em] text-neutral-900 bg-white border border-neutral-300 rounded px-2 py-0.5 shadow-sm">
                      {r.driver_vehicle_number || '—'}
                    </span>
                  </div>
                  {r.assignment_type === 'manual' && (
                    <div className="text-[10px] text-accent font-bold mt-1">
                      Manual assignment
                    </div>
                  )}
                </td>
                <td className="px-6 py-5">
                  {r.driver_name ? (
                    <div className="flex items-center gap-3">
                      <div className="w-9 h-9 rounded-full bg-gradient-brand text-white flex items-center justify-center text-xs font-extrabold overflow-hidden shrink-0">
                        {r.driver_avatar ? (
                          <img
                            src={r.driver_avatar}
                            alt={r.driver_name}
                            className="h-full w-full object-cover"
                          />
                        ) : (
                          r.driver_name[0].toUpperCase()
                        )}
                      </div>
                      <div>
                        <div className="font-bold text-ink">{r.driver_name}</div>
                        <div className="text-xs text-muted">{r.driver_phone}</div>
                      </div>
                    </div>
                  ) : (
                    <span className="text-muted">—</span>
                  )}
                </td>
                <td className="px-6 py-5">
                  <span
                    className={`inline-flex px-3 py-1 rounded-full text-xs font-extrabold uppercase tracking-wide ${
                      statusColors[r.status] || 'bg-page text-muted'
                    }`}
                  >
                    {r.status.replace('_', ' ')}
                  </span>
                </td>
                <td className="px-6 py-5">
                  {(() => {
                    const method = (r.payment_method || 'cash').toLowerCase();
                    const Icon = paymentIcons[method] || Banknote;
                    return (
                      <span className="inline-flex items-center gap-1.5 text-xs font-extrabold uppercase text-muted bg-page rounded-lg px-2.5 py-1.5">
                        <Icon size={13} className="text-brand" />
                        {method}
                      </span>
                    );
                  })()}
                </td>
                <td className="px-6 py-5 font-extrabold text-ink">
                  ₹{r.final_fare || r.estimated_fare}
                </td>
                <td className="px-6 py-5 text-muted text-xs">
                  {formatDateTime(
                    r.created_at,
                    {
                      month: 'short',
                      day: 'numeric',
                      hour: '2-digit',
                      minute: '2-digit',
                    },
                    'en-US'
                  )}
                </td>
                <td className="px-6 py-5">
                  <button
                    onClick={() => navigate(`/rides/${r.id}`, { state: { from: '/rides' } })}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover transition-colors shadow-md shadow-primary/10"
                  >
                    <Eye size={14} /> View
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
