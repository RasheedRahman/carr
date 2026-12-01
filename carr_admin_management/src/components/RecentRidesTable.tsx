import { useEffect, useState } from 'react';
import axios from 'axios';
import { Eye, CarFront, Building2, Banknote, Smartphone, Wallet } from 'lucide-react';
import { useLocation, useNavigate } from 'react-router-dom';
import { isCompanyAdmin } from '../lib/auth';
import { formatDateTime } from '../lib/datetime';
import Pagination from './Pagination';

const API = 'http://localhost:8000';

const statusColors: Record<string, string> = {
  scheduled: 'bg-warning/10 text-warning',
  completed: 'bg-success/10 text-success',
  pending: 'bg-accent-soft text-brand',
  accepted: 'bg-brand/10 text-brand',
  picked_up: 'bg-warning/10 text-warning',
  in_progress: 'bg-accent/15 text-brand',
  cancelled: 'bg-danger/10 text-danger',
};

const categoryLabels: Record<string, string> = {
  bike: 'Bike',
  auto: 'Auto',
  mini: 'Mini',
  sedan: 'Sedan',
  suv: 'SUV',
};

const paymentIcons: Record<string, any> = {
  cash: Banknote,
  upi: Smartphone,
  wallet: Wallet,
};

interface RecentRidesTableProps {
  customerId?: string;
  driverId?: string;
}

export default function RecentRidesTable({ customerId, driverId }: RecentRidesTableProps) {
  const companyMode = isCompanyAdmin();
  const navigate = useNavigate();
  const location = useLocation();
  const [rides, setRides] = useState<any[]>([]);
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [loading, setLoading] = useState(true);

  const isDriverView = driverId != null;

  useEffect(() => {
    const params: any = { page, limit: 10 };
    if (customerId) params.customer_id = customerId;
    if (driverId) params.driver_id = driverId;
    const url = companyMode ? `${API}/company/rides` : `${API}/admin/rides`;
    setLoading(true);
    axios
      .get(url, { params })
      .then((r) => {
        const d = r.data;
        if (Array.isArray(d)) {
          setRides(d);
          setTotal(d.length);
          setPages(1);
        } else {
          setRides(d.items || []);
          setTotal(d.total ?? 0);
          setPages(d.pages ?? 1);
          setPage(d.page ?? page);
        }
      })
      .catch(() => {
        setRides([]);
        setTotal(0);
        setPages(1);
      })
      .finally(() => setLoading(false));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [companyMode, customerId, driverId, page]);

  const showIdentity = !companyMode;

  return (
    <div className="bg-card rounded-3xl border border-line overflow-hidden overflow-x-auto">
      <div className="flex items-center justify-between px-6 py-4 border-b border-line">
        <div>
          <h3 className="font-extrabold text-ink">Recent rides</h3>
          <p className="text-xs text-muted mt-0.5">
            {companyMode
              ? 'This driver’s ride history'
              : isDriverView
                ? 'The driver’s recent rides, including customer details'
                : 'The customer’s recent rides, including driver details'}
          </p>
        </div>
        <span className="text-xs font-bold text-muted">
          {total} ride{total === 1 ? '' : 's'}
        </span>
      </div>
      <table className="w-full text-sm min-w-[980px]">
        <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
          <tr>
            {showIdentity && (
              <th className="text-left px-6 py-3">{isDriverView ? 'Customer' : 'Driver'}</th>
            )}
            <th className="text-left px-6 py-3">Distance</th>
            <th className="text-left px-6 py-3">Vehicle</th>
            <th className="text-left px-6 py-3">Status</th>
            <th className="text-left px-6 py-3">Payment</th>
            <th className="text-left px-6 py-3">Fare</th>
            <th className="text-left px-6 py-3">Date</th>
            <th className="text-left px-6 py-3">View</th>
          </tr>
        </thead>
        <tbody>
          {loading && (
            <tr>
              <td
                colSpan={showIdentity ? 8 : 7}
                className="px-6 py-10 text-center text-muted"
              >
                Loading…
              </td>
            </tr>
          )}
          {!loading && rides.length === 0 && (
            <tr>
              <td
                colSpan={showIdentity ? 8 : 7}
                className="px-6 py-12 text-center text-muted"
              >
                No rides yet.
              </td>
            </tr>
          )}
          {rides.map((ride) => {
            const identity = isDriverView
              ? { name: ride.customer_name, avatar: ride.customer_avatar, phone: ride.customer_phone, label: 'Customer' }
              : { name: ride.driver_name, avatar: ride.driver_avatar, phone: ride.driver_phone, label: 'Driver' };
            const paymentMethod = (ride.payment_method || 'cash').toLowerCase();
            const PaymentIcon = paymentIcons[paymentMethod] || Banknote;
            return (
              <tr
                key={ride.id}
                className="border-t border-line hover:bg-page/40 transition-colors"
              >
                {showIdentity && (
                  <td className="px-6 py-4">
                    {identity.name ? (
                      <div className="flex items-center gap-3">
                        <div className="w-9 h-9 rounded-full bg-gradient-brand text-white flex items-center justify-center text-xs font-extrabold overflow-hidden shrink-0">
                          {identity.avatar ? (
                            <img
                              src={identity.avatar}
                              alt={identity.name}
                              className="h-full w-full object-cover"
                            />
                          ) : (
                            identity.name[0].toUpperCase()
                          )}
                        </div>
                        <div>
                          <div className="font-bold text-ink">{identity.name}</div>
                          <div className="text-xs text-muted">{identity.phone}</div>
                        </div>
                      </div>
                    ) : (
                      <span className="text-muted">—</span>
                    )}
                  </td>
                )}
                <td className="px-6 py-4 font-semibold text-ink">
                  {ride.distance_km != null && Number(ride.distance_km) > 0
                    ? `${Number(ride.distance_km).toFixed(1)} km`
                    : '—'}
                </td>
                <td className="px-6 py-4">
                  <div className="flex items-center gap-1.5">
                    <span className="inline-flex px-2.5 py-1 rounded-lg text-xs font-bold bg-brand/10 text-brand">
                      {categoryLabels[ride.vehicle_category] || 'Sedan'}
                    </span>
                    <span
                      className={`inline-flex px-2.5 py-1 rounded-lg text-xs font-bold capitalize ${
                        ride.ride_type === 'city_to_city'
                          ? 'bg-warning/10 text-warning'
                          : 'bg-accent/15 text-brand'
                      }`}
                    >
                      {String(ride.ride_type).replace('_', ' ')}
                    </span>
                  </div>
                  <div className="mt-1.5">
                    <span className="inline-flex items-center font-mono text-[11px] font-extrabold tracking-[0.14em] text-neutral-900 bg-white border border-neutral-300 rounded px-2 py-0.5 shadow-sm">
                      {ride.driver_vehicle_number || '—'}
                    </span>
                  </div>
                  {ride.assignment_type === 'manual' && (
                    <div className="text-[10px] text-accent font-bold mt-1">
                      Manual assignment
                    </div>
                  )}
                </td>
                <td className="px-6 py-4">
                  <span
                    className={`inline-flex px-2.5 py-1 rounded-full text-[11px] font-extrabold uppercase tracking-wide ${
                      statusColors[ride.status] || 'bg-page text-muted'
                    }`}
                  >
                    {String(ride.status).replace('_', ' ')}
                  </span>
                </td>
                <td className="px-6 py-4">
                  <span className="inline-flex items-center gap-1.5 text-xs font-extrabold uppercase text-muted bg-page rounded-lg px-2.5 py-1.5">
                    <PaymentIcon size={13} className="text-brand" />
                    {paymentMethod}
                  </span>
                </td>
                <td className="px-6 py-4 font-extrabold text-ink">
                  ₹{ride.final_fare || ride.estimated_fare}
                </td>
                <td className="px-6 py-4 text-muted text-xs">
                  {formatDateTime(
                    ride.created_at,
                    {
                      month: 'short',
                      day: 'numeric',
                      hour: '2-digit',
                      minute: '2-digit',
                    },
                    'en-IN'
                  )}
                </td>
                <td className="px-6 py-4">
                  <button
                    onClick={() => navigate(`/rides/${ride.id}`, { state: { from: location.pathname } })}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover transition-colors"
                  >
                    <Eye size={13} /> View
                  </button>
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
      <Pagination page={page} pages={pages} total={total} limit={10} onChange={setPage} />
    </div>
  );
}
