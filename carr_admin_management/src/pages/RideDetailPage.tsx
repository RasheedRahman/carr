import { useCallback, useEffect, useMemo, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import axios from 'axios';
import {
  CarFront,
  MapPin,
  CalendarClock,
  Clock,
  CheckCircle2,
  Navigation,
  Wallet,
  UserCheck,
  Banknote,
  Smartphone,
  Star,
  User,
  Gauge,
  XCircle,
  ChevronRight,
} from 'lucide-react';
import MapView, { type MapMarker, type MapPolyline } from '../components/MapView';
import LiveRideVideo from '../components/LiveRideVideo';
import { formatDateTime } from '../lib/datetime';
import { isCompanyAdmin } from '../lib/auth';

const API = 'http://localhost:8000';

const categoryLabels: Record<string, string> = {
  bike: 'Bike',
  auto: 'Auto',
  mini: 'Mini',
  sedan: 'Sedan',
  suv: 'SUV',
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

const paymentIcons: Record<string, any> = {
  cash: Banknote,
  upi: Smartphone,
  wallet: Wallet,
};

const money = (value: any) => {
  const n = Number(value);
  if (Number.isNaN(n)) return '—';
  return n % 1 === 0 ? `₹${n}` : `₹${n.toFixed(2)}`;
};

const fmt = (value: any, options?: Intl.DateTimeFormatOptions) =>
  formatDateTime(value, options, 'en-IN');

export default function RideDetailPage() {
  const { rideId } = useParams();
  const navigate = useNavigate();
  const companyMode = isCompanyAdmin();

  const [detail, setDetail] = useState<any>(null);
  const [tracking, setTracking] = useState<any>(null);
  const [route, setRoute] = useState<{
    points: [number, number][];
    travelled: [number, number][];
    approach: [number, number][];
  }>({ points: [], travelled: [], approach: [] });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [assignDrivers, setAssignDrivers] = useState<any[]>([]);
  const [assignDriverId, setAssignDriverId] = useState('');
  const [assigning, setAssigning] = useState(false);

  const load = useCallback(async () => {
    try {
      const res = await axios.get(`${API}/rides/${rideId}`);
      setDetail(res.data);
      setAssignDriverId('');
      const driversRes = companyMode
        ? await axios.get(`${API}/company/drivers`)
        : await axios.get(`${API}/admin/drivers`, {
            params: {
              vehicle_category: res.data.vehicle_category,
              approval_status: 'approved',
            },
          });
      setAssignDrivers(
        (driversRes.data || []).filter(
          (driver: any) =>
            driver.is_active && driver.vehicle_category === res.data.vehicle_category
        )
      );
    } catch {
      setError('Could not load ride.');
    }
  }, [rideId, companyMode]);

  useEffect(() => {
    load();
  }, [load]);

  const detailId = detail?.id;
  const detailStatus = detail?.status;

  useEffect(() => {
    if (!detailId) {
      setTracking(null);
      return;
    }
    let cancelled = false;
    const token = localStorage.getItem('token');
    const loadTracking = async () => {
      try {
        const res = await axios.get(`${API}/rides/${detailId}/tracking`, {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (!cancelled) setTracking(res.data);
      } catch {
        // tracking is best-effort
      }
    };
    loadTracking();
    const active = ['pending', 'accepted', 'picked_up', 'in_progress'].includes(
      detailStatus
    );
    const timer = active ? setInterval(loadTracking, 5000) : undefined;
    return () => {
      cancelled = true;
      if (timer) clearInterval(timer);
    };
  }, [detailId, detailStatus]);

  useEffect(() => {
    if (!detailId) {
      setRoute({ points: [], travelled: [], approach: [] });
      return;
    }
    let cancelled = false;
    const toPairs = (raw: unknown): [number, number][] =>
      Array.isArray(raw)
        ? (raw as unknown[])
            .filter((p): p is number[] => Array.isArray(p) && p.length >= 2)
            .map((p) => [Number(p[0]), Number(p[1])] as [number, number])
        : [];
    const loadRoute = async () => {
      try {
        const res = await axios.get(`${API}/rides/${detailId}/route`);
        if (cancelled || !res.data) return;
        setRoute({
          points: toPairs(res.data.points),
          travelled: toPairs(res.data.travelled),
          approach: toPairs(res.data.approach),
        });
      } catch {
        // route is best-effort
      }
    };
    loadRoute();
    const active = ['pending', 'accepted', 'picked_up', 'in_progress'].includes(
      detailStatus
    );
    const timer = active ? setInterval(loadRoute, 5000) : undefined;
    return () => {
      cancelled = true;
      if (timer) clearInterval(timer);
    };
  }, [detailId, detailStatus]);

  const polylines = useMemo<MapPolyline[]>(() => {
    const list: MapPolyline[] = [];
    if (route.travelled.length >= 2) {
      list.push({
        id: 'travelled-casing',
        points: route.travelled,
        color: '#ffffff',
        weight: 9,
      });
      list.push({
        id: 'travelled',
        points: route.travelled,
        color: '#16a34a',
        weight: 5,
      });
    }
    if (route.approach.length >= 2) {
      list.push({
        id: 'approach',
        points: route.approach,
        color: '#3B82F6',
        dashed: true,
        weight: 4,
      });
    }
    if (route.points.length >= 2) {
      list.push({
        id: 'remaining',
        points: route.points,
        color: '#ef4444',
        dashed: true,
        weight: 4,
      });
    }
    return list;
  }, [route]);

  const assignRide = async () => {
    if (!detail || !assignDriverId) return;
    setAssigning(true);
    try {
      const prefix = companyMode ? '/company' : '/admin';
      await axios.post(`${API}${prefix}/rides/${detail.id}/assign`, {
        driver_id: assignDriverId,
      });
      await load();
    } catch (err: any) {
      alert(err?.response?.data?.detail || 'Could not assign driver.');
    } finally {
      setAssigning(false);
    }
  };

  const cancelRide = async () => {
    if (!detail) return;
    setBusy(true);
    try {
      await axios.patch(
        `${API}/rides/${detail.id}/cancel?reason=${
          companyMode ? 'Company cancelled' : 'Admin cancelled'
        }`
      );
      navigate('/rides');
    } catch {
      alert('Action failed.');
    } finally {
      setBusy(false);
    }
  };

  if (error || !detail) {
    return (
      <div className="space-y-6">
          <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          {error || 'Loading…'}
        </div>
      </div>
    );
  }

  const markers: MapMarker[] = [];
  const driverLat = tracking?.driver_lat ?? detail.driver_lat;
  const driverLng = tracking?.driver_lng ?? detail.driver_lng;
  if (detail.pickup_lat != null && detail.pickup_lng != null) {
    markers.push({
      id: 'pickup',
      lat: detail.pickup_lat,
      lng: detail.pickup_lng,
      label: `Pickup · ${detail.pickup_location}`,
      kind: 'pickup',
    });
  }
  if (detail.drop_lat != null && detail.drop_lng != null) {
    markers.push({
      id: 'drop',
      lat: detail.drop_lat,
      lng: detail.drop_lng,
      label: `Drop · ${detail.drop_location}`,
      kind: 'drop',
    });
  }
  if (driverLat != null && driverLng != null) {
    markers.push({
      id: 'driver',
      lat: driverLat,
      lng: driverLng,
      label: `Driver · ${detail.driver_name || 'Assigned'}`,
      detail: detail.driver_vehicle_number || undefined,
      kind: 'driver',
      vehicleCategory: detail.vehicle_category,
    });
  }
  const center: [number, number] =
    detail.pickup_lat != null && detail.pickup_lng != null
      ? [detail.pickup_lat, detail.pickup_lng]
      : [12.9716, 77.5946];

  const breakdown = detail.fare_breakdown || {};
  const fareRows = [
    { label: 'Base fare', value: breakdown.base_fare },
    {
      label: `Distance · ${Number(detail.distance_km || 0).toFixed(1)} km`,
      value: breakdown.distance_fare,
    },
    {
      label: `Time · ${detail.duration_minutes ?? 0} min`,
      value: breakdown.time_fare,
    },
    ...(Number(breakdown.surge_multiplier) > 1
      ? [{ label: 'Surge multiplier', value: `×${breakdown.surge_multiplier}` }]
      : []),
    { label: 'Taxes', value: breakdown.taxes },
    { label: 'Subtotal', value: breakdown.subtotal },
  ].filter((row) => row.value != null && row.value !== '');

  const isCompleted = detail.status === 'completed';
  const isCancelled = detail.status === 'cancelled';
  const fare = detail.final_fare || detail.estimated_fare || 0;
  const paymentMethod = (detail.payment_method || 'cash').toLowerCase();
  const PaymentIcon = paymentIcons[paymentMethod] || Banknote;

  const stats = [
    { icon: Navigation, label: 'Distance', value: detail.distance_km != null ? `${Number(detail.distance_km).toFixed(1)} km` : '—' },
    { icon: Clock, label: 'Duration', value: detail.duration_minutes != null ? `${detail.duration_minutes} min` : '—' },
    { icon: PaymentIcon, label: 'Payment', value: paymentMethod.toUpperCase() },
    { icon: UserCheck, label: 'Assignment', value: detail.assignment_type === 'manual' ? 'Manual' : 'Auto' },
  ];

  return (
    <div className="space-y-6">

      {/* Header */}
      <div className="bg-card rounded-3xl border border-line p-6">
        <div className="flex flex-col md:flex-row md:items-center gap-6">
          <div className="flex-1 min-w-0">
            <div className="flex gap-5">
              <div className="flex flex-col items-center pt-1.5 shrink-0">
                <span className="w-6 h-6 rounded-full bg-warning/15 flex items-center justify-center">
                  <span className="w-2.5 h-2.5 rounded-full bg-warning" />
                </span>
                <span className="w-0.5 h-7 my-2 bg-line" />
                <span className="w-6 h-6 rounded-full bg-danger/10 flex items-center justify-center">
                  <MapPin size={12} className="text-danger fill-danger" />
                </span>
              </div>
              <div className="flex-1 min-w-0">
                {[
                  {
                    label: 'Pickup',
                    title: detail.pickup_title || detail.pickup_location,
                    sub: detail.pickup_title && detail.pickup_title !== detail.pickup_location ? detail.pickup_location : '',
                  },
                  {
                    label: 'Drop',
                    title: detail.drop_title || detail.drop_location,
                    sub: detail.drop_title && detail.drop_title !== detail.drop_location ? detail.drop_location : '',
                  },
                ].map((place, index) => (
                  <div key={place.label} className={index === 1 ? 'mt-6' : ''}>
                    <div className="text-xs font-bold text-muted">{place.label}</div>
                    <div className="mt-0.5 text-base font-extrabold text-ink leading-snug">
                      {place.title}
                    </div>
                    {place.sub && (
                      <div className="mt-1 text-[11px] text-muted leading-snug">
                        {place.sub}
                      </div>
                    )}
                  </div>
                ))}
              </div>
            </div>
          </div>
          <div className="flex md:flex-col items-center md:items-end justify-between md:justify-start gap-3 md:gap-2 md:border-l md:border-line md:pl-6 shrink-0">
            <span
              className={`inline-flex px-4 py-1.5 rounded-full text-[11px] font-extrabold uppercase tracking-wide ${
                statusColors[detail.status] || 'bg-page text-muted'
              }`}
            >
              {String(detail.status).replace('_', ' ')}
            </span>
            <div className="text-right">
              <div className="text-[10px] font-bold uppercase tracking-wider text-muted">
                {isCompleted ? 'Final fare' : 'Estimated fare'}
              </div>
              <div className="text-3xl md:text-4xl font-extrabold text-brand tracking-tight">
                {money(fare)}
              </div>
            </div>
          </div>
        </div>
        <div className="mt-5 pt-5 border-t border-line flex flex-wrap items-center gap-x-4 gap-y-2 text-[11px] text-muted">
          <span className="inline-flex items-center gap-1.5 capitalize font-semibold text-ink">
            <CarFront size={12} className="text-brand" />
            {categoryLabels[detail.vehicle_category] || 'Sedan'} ·{' '}
            {String(detail.ride_type).replace('_', ' ')}
          </span>
          <span className="inline-flex items-center gap-1.5">
            <CalendarClock size={12} className="text-brand" /> Booked {fmt(detail.created_at)}
          </span>
          {detail.scheduled_for && (
            <span className="inline-flex items-center gap-1.5">
              <Clock size={12} className="text-brand" /> Scheduled {fmt(detail.scheduled_for)}
            </span>
          )}
          <span className="font-mono ml-auto">
            ID …{String(detail.id).slice(-8)}
          </span>
        </div>
      </div>

      {/* Stat cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        {stats.map((stat) => (
          <div key={stat.label} className="bg-card rounded-2xl border border-line p-5">
            <stat.icon size={20} className="text-brand mb-2" />
            <div className="text-2xl font-extrabold text-ink tracking-tight truncate">
              {stat.value}
            </div>
            <div className="text-xs font-semibold text-muted mt-1">{stat.label}</div>
          </div>
        ))}
      </div>

      <div className="grid gap-6 xl:grid-cols-3">
        <div className="xl:col-span-2 space-y-6">
          {/* Map */}
          <div className="bg-card rounded-3xl border border-line overflow-hidden">
            <div className="px-6 py-4 border-b border-line flex items-center justify-between">
              <div>
                <h3 className="font-extrabold text-ink">Live map</h3>
                <p className="text-xs text-muted mt-0.5">Pickup, drop and driver position</p>
              </div>
              {tracking?.eta_minutes != null && (
                <span className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-brand/10 text-brand text-xs font-bold">
                  <Gauge size={13} />
                  ETA {tracking.eta_minutes} min · {tracking.distance_remaining_km} km
                  {tracking.driver_lat != null && ' · live'}
                </span>
              )}
            </div>
            {markers.length > 0 ? (
              <MapView
                markers={markers}
                center={center}
                height="320px"
                zoom={13}
                polylines={polylines}
              />
            ) : (
              <div className="p-16 text-center text-muted">
                Location coordinates unavailable for this ride.
              </div>
            )}
          </div>

          {tracking?.stream_active ? (
            <div className="bg-card rounded-3xl border border-line overflow-hidden">
              <div className="px-6 py-4 border-b border-line flex items-center justify-between">
                <div>
                  <h3 className="font-extrabold text-ink">Driver camera</h3>
                  <p className="text-xs text-muted mt-0.5">
                    Live from {detail.driver_name || 'the driver'}'s phone
                  </p>
                </div>
                <span className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-danger/10 text-danger text-xs font-extrabold">
                  LIVE
                </span>
              </div>
              <div className="p-3">
                <LiveRideVideo rideId={detail.id} live height={300} />
              </div>
            </div>
          ) : null}

          {/* Fare breakdown */}
          <div className="bg-card rounded-3xl border border-line p-6">
            <h3 className="font-extrabold text-ink">Fare breakdown</h3>
            <p className="text-xs text-muted mt-0.5 mb-4">
              How the {isCompleted ? 'final' : 'estimated'} fare was computed
            </p>
            <div className="divide-y divide-line">
              {fareRows.map((row) => (
                <div key={row.label} className="flex items-center justify-between py-2.5">
                  <span className="text-sm text-muted">{row.label}</span>
                  <span className="text-sm font-semibold text-ink">
                    {typeof row.value === 'string' && String(row.value).startsWith('×')
                      ? row.value
                      : money(row.value)}
                  </span>
                </div>
              ))}
              <div className="flex items-center justify-between pt-4 mt-1 border-t border-line">
                <span className="text-sm font-extrabold text-ink">Total fare</span>
                <span className="text-lg font-extrabold text-brand tracking-tight">
                  {money(breakdown.total_fare ?? fare)}
                </span>
              </div>
            </div>
          </div>

          {/* Commission & earnings */}
          <div className="bg-card rounded-3xl border border-line p-6">
            <h3 className="font-extrabold text-ink">Commission & earnings</h3>
            <p className="text-xs text-muted mt-0.5 mb-4">
              Internal split for this ride
            </p>
            <div className="divide-y divide-line">
              <div className="flex items-center justify-between py-2.5">
                <span className="text-sm text-muted">Commission</span>
                <span className="text-sm font-bold text-ink">
                  {detail.assignment_type === 'manual'
                    ? 'None · manual assignment'
                    : detail.commission_type === 'fixed'
                    ? `₹${detail.commission_value} per ride (fixed)`
                    : detail.commission_type === 'none'
                    ? 'None'
                    : detail.commission_type === 'percent' || detail.commission_type == null
                    ? detail.commission_value != null
                      ? `${detail.commission_value}% of fare`
                      : '—'
                    : '—'}
                </span>
              </div>
              <div className="flex items-center justify-between py-2.5">
                <span className="text-sm text-muted">Commission source</span>
                <span className="text-sm font-semibold text-ink capitalize">
                  {detail.commission_source || '—'}
                </span>
              </div>
              <div className="flex items-center justify-between py-2.5">
                <span className="text-sm text-muted">Commission amount</span>
                <span className="text-sm font-semibold text-ink">
                  {detail.commission_amount != null
                    ? money(detail.commission_amount)
                    : 'Not applicable'}
                </span>
              </div>
              <div className="flex items-center justify-between py-2.5">
                <span className="text-sm text-muted">Driver earnings</span>
                <span className="text-sm font-bold text-success">
                  {detail.driver_earning != null ? money(detail.driver_earning) : '—'}
                </span>
              </div>
            </div>
          </div>
        </div>

        {/* Right rail */}
        <div className="space-y-6">
          {/* Customer */}
          <div className="bg-card rounded-3xl border border-line p-6">
            <div className="flex items-center justify-between mb-4">
              <h3 className="font-extrabold text-ink">Customer</h3>
              {!companyMode && (
                <button
                  onClick={() => navigate(`/customers/${detail.customer_id}`)}
                  className="inline-flex items-center gap-1 text-xs font-bold text-brand hover:text-ink"
                >
                  View profile <ChevronRight size={13} />
                </button>
              )}
            </div>
            <div className="flex items-center gap-4">
              <div className="w-14 h-14 rounded-2xl bg-gradient-brand text-white flex items-center justify-center font-extrabold text-lg overflow-hidden">
                {detail.customer_avatar ? (
                  <img
                    src={detail.customer_avatar}
                    alt={detail.customer_name}
                    className="h-full w-full object-cover"
                  />
                ) : (
                  (detail.customer_name || 'C')[0].toUpperCase()
                )}
              </div>
              <div className="min-w-0">
                <div className="font-extrabold text-ink">{detail.customer_name}</div>
                <div className="text-sm text-muted">{detail.customer_phone}</div>
              </div>
            </div>
            {detail.customer_rating_given != null && (
              <div className="flex items-center gap-2 mt-4 text-xs text-muted">
                <User size={12} className="text-brand" /> Rated the driver
                <span className="inline-flex items-center gap-1 font-bold text-warning">
                  {detail.customer_rating_given} <Star size={11} className="fill-warning" />
                </span>
              </div>
            )}
          </div>

          {/* Driver */}
          <div className="bg-card rounded-3xl border border-line p-6">
            <div className="flex items-center justify-between mb-4">
              <h3 className="font-extrabold text-ink">Driver</h3>
              {!companyMode && detail.driver_id && (
                <button
                  onClick={() => navigate(`/drivers/${detail.driver_id}`)}
                  className="inline-flex items-center gap-1 text-xs font-bold text-brand hover:text-ink"
                >
                  View profile <ChevronRight size={13} />
                </button>
              )}
            </div>
            {detail.driver_id ? (
              <>
                <div className="flex items-center gap-4">
                  <div className="w-14 h-14 rounded-2xl bg-gradient-brand text-white flex items-center justify-center font-extrabold text-lg overflow-hidden">
                    {detail.driver_avatar ? (
                      <img
                        src={detail.driver_avatar}
                        alt="Driver"
                        className="h-full w-full object-cover"
                      />
                    ) : (
                      (detail.driver_name || 'D')[0].toUpperCase()
                    )}
                  </div>
                  <div className="min-w-0">
                    <div className="font-extrabold text-ink">{detail.driver_name}</div>
                    <div className="text-sm text-muted">{detail.driver_phone}</div>
                    <div className="mt-1.5">
                      <span className="inline-flex items-center font-mono text-[10px] font-extrabold tracking-[0.14em] text-neutral-900 bg-white border border-neutral-300 rounded px-1.5 py-0.5">
                        {detail.driver_vehicle_number || '—'}
                      </span>
                    </div>
                  </div>
                </div>
                {detail.driver_rating != null && (
                  <div className="mt-4 text-xs text-muted">
                    Driver rating:{' '}
                    <span className="inline-flex items-center gap-1 font-bold text-ink">
                      <Star size={12} className="text-warning fill-warning" />
                      {detail.driver_rating}
                    </span>
                  </div>
                )}
                {detail.driver_rating_given != null && (
                  <div className="flex items-center gap-2 mt-4 text-xs text-muted">
                    <User size={12} className="text-brand" /> Rated the customer
                    <span className="inline-flex items-center gap-1 font-bold text-warning">
                      {detail.driver_rating_given} <Star size={11} className="fill-warning" />
                    </span>
                  </div>
                )}
                {detail.driver_review && (
                  <blockquote className="mt-4 text-xs text-muted italic border-l-2 border-line pl-3">
                    “{detail.driver_review}”
                  </blockquote>
                )}
              </>
            ) : (
              <div className="rounded-2xl border border-dashed border-line p-5 text-center text-sm text-muted">
                <div className="font-bold text-ink text-xs">
                  No driver assigned yet
                </div>
                <div className="text-[11px] mt-1">
                  Assign a driver below or wait for auto-dispatch.
                </div>
              </div>
            )}
          </div>

          {/* Timeline */}
          <div className="bg-card rounded-3xl border border-line p-6">
            <h3 className="font-extrabold text-ink mb-4">Timeline</h3>
            <ol className="space-y-3 text-xs">
              {[
                { label: 'Booked', value: detail.created_at, show: true },
                { label: 'Scheduled for', value: detail.scheduled_for, show: !!detail.scheduled_for },
                { label: 'Accepted', value: detail.accepted_at, show: !!detail.accepted_at },
                { label: 'Completed', value: detail.completed_at, show: !!detail.completed_at },
              ]
                .filter((item) => item.show)
                .map((item) => (
                  <li key={item.label} className="flex items-center justify-between gap-4">
                    <span className="font-semibold text-muted">{item.label}</span>
                    <span className="font-bold text-ink">{fmt(item.value)}</span>
                  </li>
                ))}
            </ol>
          </div>

          {/* Cancelled details */}
          {isCancelled && (
            <div className="bg-danger/5 rounded-3xl border border-danger/20 p-6">
              <h3 className="font-extrabold text-danger flex items-center gap-2 mb-3">
                <XCircle size={16} /> Cancellation
              </h3>
              <div className="text-xs text-muted space-y-2">
                <div className="flex items-center justify-between">
                  <span>Cancelled by</span>
                  <span className="font-bold text-ink capitalize">{detail.cancelled_by || '—'}</span>
                </div>
                <div className="flex items-center justify-between">
                  <span>Reason</span>
                  <span className="font-bold text-ink text-right">{detail.cancellation_reason || '—'}</span>
                </div>
                <div className="flex items-center justify-between">
                  <span>Cancellation fee</span>
                  <span className="font-bold text-ink">
                    {money(detail.cancellation_fee || 0)}
                    {detail.cancellation_fee_paid && (
                      <span className="text-success ml-1">paid</span>
                    )}
                  </span>
                </div>
              </div>
            </div>
          )}

          {/* Assign driver */}
          {detail.status === 'pending' && (
            <div className="bg-card rounded-3xl border border-line p-6">
              <div className="flex items-center gap-2 text-sm font-bold text-ink mb-3">
                <UserCheck size={16} className="text-accent" /> Assign a driver manually
              </div>
              <div className="flex gap-3">
                <select
                  value={assignDriverId}
                  onChange={(e) => setAssignDriverId(e.target.value)}
                  className="flex-1 min-w-0 rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                >
                  <option value="">Select driver...</option>
                  {assignDrivers.map((driver) => (
                    <option key={driver.id} value={driver.id}>
                      {driver.name} · {driver.vehicle_number} · {driver.phone}
                    </option>
                  ))}
                </select>
                <button
                  disabled={assigning || !assignDriverId}
                  onClick={assignRide}
                  className="px-4 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90 disabled:opacity-50"
                >
                  {assigning ? 'Assigning...' : 'Assign'}
                </button>
              </div>
              <p className="text-xs text-muted mt-2">
                Manual assignments are commission-free for the driver.
              </p>
            </div>
          )}

          {/* Cancel */}
          {!isCompleted && !isCancelled && (
            <button
              disabled={busy}
              onClick={cancelRide}
              className="w-full inline-flex items-center justify-center gap-2 bg-danger text-white font-bold py-3.5 rounded-2xl hover:opacity-90 transition disabled:opacity-50"
            >
              <XCircle size={18} /> {busy ? 'Cancelling...' : 'Cancel ride'}
            </button>
          )}

          {isCompleted && (
            <div className="bg-success/5 rounded-3xl border border-success/20 p-5 flex items-center gap-3 text-sm text-success font-bold">
              <CheckCircle2 size={18} /> Ride completed
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
