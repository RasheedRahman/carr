import { useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import axios from 'axios';
import {
  Mail,
  Phone,
  Wallet,
  Star,
  Car,
  IndianRupee,
  XCircle,
  Building2,
  ShieldCheck,
  ShieldAlert,
  CarFront,
  Hash,
} from 'lucide-react';
import { isCompanyAdmin } from '../lib/auth';
import RecentRidesTable from '../components/RecentRidesTable';

const API = 'http://localhost:8000';

const approvalStyles: Record<string, string> = {
  approved: 'bg-success/10 text-success',
  pending: 'bg-warning/10 text-warning',
  rejected: 'bg-danger/10 text-danger',
};

export default function DriverDetailPage() {
  const { driverId } = useParams();
  const navigate = useNavigate();
  const companyMode = isCompanyAdmin();
  const base = companyMode ? `${API}/company` : `${API}/admin`;
  const [driver, setDriver] = useState<any>(null);
  const [rates, setRates] = useState<any>(null);
  const [error, setError] = useState('');

  useEffect(() => {
    axios
      .get(`${base}/drivers/${driverId}`)
      .then((r) => setDriver(r.data))
      .catch(() => setError('Could not load driver.'));
    axios
      .get(`${base}/drivers/${driverId}/rates`)
      .then((r) => setRates(r.data))
      .catch(() => {});
  }, [driverId, base]);

  if (error || !driver) {
    return (
      <div className="space-y-6">
        <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          {error || 'Loading…'}
        </div>
      </div>
    );
  }

  const category = (rates?.vehicle_category || driver?.vehicle_category || 'sedan') as string;
  const isLocalOnly = category === 'bike' || category === 'auto';
  const rideTypes = isLocalOnly ? ['local'] : ['local', 'city_to_city'];
  const managedBy = rates?.managed_by || 'self';
  const localOnlyComplete = (() => {
    const card = rates?.rate_card || {};
    const key = `${category}_local`;
    const entry = card[key];
    if (entry && ['base_fare', 'per_km', 'per_minute', 'surge_max'].every((f) => Number(entry[f]) > 0)) {
      return true;
    }
    if ([
      Number(rates?.rate_base_fare_local || 0),
      Number(rates?.rate_per_km_local || 0),
      Number(rates?.rate_per_min_local || 0),
      Number(rates?.rate_surge_max_local || 0),
    ].every((v) => v > 0)) {
      return true;
    }
    if (!isLocalOnly) {
      const cityEntry = card[`${category}_city_to_city`];
      if (cityEntry && ['base_fare', 'per_km', 'per_minute', 'surge_max'].every((f) => Number(cityEntry[f]) > 0)) {
        return true;
      }
      if ([
        Number(rates?.rate_base_fare_city || 0),
        Number(rates?.rate_per_km_city || 0),
        Number(rates?.rate_per_min_city || 0),
        Number(rates?.rate_surge_max_city || 0),
      ].every((v) => v > 0)) {
        return true;
      }
    }
    return isLocalOnly ? false : false;
  })();
  const ratesIncomplete = managedBy === 'self' && rates != null && !localOnlyComplete;

  const effectiveEntry = (rideType: string) => {
    if (!rates) return null;
    if (isLocalOnly && rideType === 'city_to_city') return null;
    const key = `${category}_${rideType}`;
    const fromCard = managedBy === 'self' ? rates?.rate_card?.[key] : rates?.company_rate_card?.[key];
    if (fromCard) return { entry: fromCard, source: managedBy === 'self' ? 'driver' : 'company' } as const;
    const prefix = rideType === 'local' ? 'local' : 'city';
    const legacy: any = {
      base_fare: rates?.[`rate_base_fare_${prefix}`],
      per_km: rates?.[`rate_per_km_${prefix}`],
      per_minute: rates?.[`rate_per_min_${prefix}`],
      surge_max: rates?.[`rate_surge_max_${prefix}`],
    };
    if (Object.values(legacy).some((v) => Number(v) > 0)) {
      return { entry: legacy, source: managedBy === 'self' ? 'driver' : 'company' } as const;
    }
    return null;
  };

  const stats = [
    { icon: Car, label: 'Completed rides', value: driver.completed_rides ?? driver.total_rides ?? 0 },
    { icon: IndianRupee, label: 'Lifetime earnings', value: `₹${(driver.total_earnings ?? 0).toLocaleString()}` },
    { icon: XCircle, label: 'Cancelled rides', value: driver.total_cancelled ?? 0 },
    { icon: Star, label: 'Rating', value: driver.rating ?? '—' },
  ];

  return (
    <div className="space-y-6">

      <div className="bg-card rounded-3xl border border-line p-6 flex flex-wrap items-center gap-6">
        <div className="w-20 h-20 rounded-2xl bg-gradient-brand text-white flex items-center justify-center font-extrabold text-2xl overflow-hidden">
          {driver.profile_picture_url ? (
            <img
              src={driver.profile_picture_url}
              alt={driver.name}
              className="h-full w-full object-cover"
            />
          ) : (
            driver.name?.[0]?.toUpperCase() ?? '?'
          )}
        </div>
        <div className="flex-1 min-w-56">
          <h2 className="text-2xl font-extrabold text-ink tracking-tight">
            {driver.name}
          </h2>
          <div className="mt-2 space-y-1.5 text-sm text-muted">
            <div className="flex items-center gap-2">
              <Mail size={14} className="text-brand" /> {driver.email}
            </div>
            <div className="flex items-center gap-2">
              <Phone size={14} className="text-brand" /> {driver.phone}
            </div>
            <div className="flex items-center gap-2">
              <Wallet size={14} className="text-brand" /> ₹
              {(driver.wallet_balance ?? 0).toLocaleString()} wallet balance
            </div>
            <div className="flex items-center gap-2">
              <Building2 size={14} className="text-brand" />{' '}
              {driver.company_name || 'Independent'}
            </div>
          </div>
        </div>
        <div className="flex flex-col items-end gap-2">
          <span
            className={`inline-flex px-4 py-1.5 rounded-full text-[11px] font-extrabold uppercase tracking-wide ${
              approvalStyles[driver.approval_status] || 'bg-page text-muted'
            }`}
          >
            {driver.approval_status}
          </span>
          <div className="text-[11px] font-semibold text-muted">
            {driver.is_available ? 'Online' : 'Offline'} ·{' '}
            {driver.is_active ? 'Active account' : 'Suspended'}
          </div>
        </div>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        {stats.map((stat) => (
          <div
            key={stat.label}
            className="bg-card rounded-2xl border border-line p-5"
          >
            <stat.icon size={20} className="text-brand mb-2" />
            <div className="text-2xl font-extrabold text-ink tracking-tight">
              {stat.value}
            </div>
            <div className="text-xs font-semibold text-muted mt-1">
              {stat.label}
            </div>
          </div>
        ))}
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <div className="bg-card rounded-3xl border border-line p-6">
          <h3 className="font-extrabold text-ink mb-4">Vehicle</h3>
          <ul className="text-sm text-muted space-y-3">
            <li className="flex items-center gap-2">
              <CarFront size={14} className="text-brand" />
              <span className="capitalize font-semibold text-ink">
                {driver.vehicle_category}
              </span>{' '}
              — {driver.vehicle_type}
            </li>
            <li className="flex items-center gap-2">
              <Hash size={14} className="text-brand" /> {driver.vehicle_number}
            </li>
            <li className="flex items-center gap-2">
              <ShieldCheck size={14} className="text-brand" /> License:{' '}
              {driver.license_number}
            </li>
          </ul>
        </div>
        <div className="bg-card rounded-3xl border border-line p-6">
          <h3 className="font-extrabold text-ink mb-4">Commission</h3>
          <ul className="text-sm text-muted space-y-3">
            <li className="flex items-center gap-2">
              {driver.commission_type ? (
                <ShieldAlert size={14} className="text-warning" />
              ) : (
                <ShieldCheck size={14} className="text-success" />
              )}
              {driver.commission_type
                ? `Overrides: ${
                    driver.commission_type === 'fixed'
                      ? `₹${driver.commission_value} per ride`
                      : driver.commission_type === 'none'
                      ? 'No commission'
                      : `${driver.commission_value}% of fare`
                  }`
                : 'Inherits company / global commission rules'}
            </li>
            {driver.rejection_reason && (
              <li className="flex items-center gap-2 text-danger">
                <XCircle size={14} /> Rejection reason: {driver.rejection_reason}
              </li>
            )}
          </ul>
        </div>
      </div>

      {rates && (
        <div className="bg-card rounded-3xl border border-line p-6">
          <div className="flex items-center justify-between gap-3 mb-4 flex-wrap">
            <div>
              <h3 className="font-extrabold text-ink">Rate card</h3>
              <p className="text-xs text-muted mt-0.5">
                {rates.managed_by === 'self'
                  ? 'Rates this independent driver sets for themselves.'
                  : rates.company_name
                    ? `Rates set by ${rates.company_name}. The driver cannot edit these.`
                    : 'Managed by company. The driver cannot edit these.'}
              </p>
            </div>
            <span className="inline-flex px-3 py-1.5 rounded-full text-[10px] font-extrabold uppercase tracking-wide bg-page text-muted">
              {rates.managed_by === 'self' ? 'Independent driver' : 'Company managed'}
            </span>
          </div>
          {ratesIncomplete && (
            <div className="mb-4 flex items-center gap-2 rounded-2xl border border-warning/30 bg-warning/10 px-4 py-3 text-xs font-semibold text-warning">
              No rates saved yet — this driver receives no bookings until rates are complete.
            </div>
          )}
          <div className="overflow-x-auto">
            <table className="w-full text-sm min-w-[640px]">
              <thead className="text-muted text-xs uppercase tracking-wider">
                <tr>
                  <th className="text-left px-4 py-2">Ride type</th>
                  <th className="text-left px-4 py-2">Base</th>
                  <th className="text-left px-4 py-2">Per km</th>
                  <th className="text-left px-4 py-2">Per min</th>
                  <th className="text-left px-4 py-2">Surge max</th>
                  <th className="text-left px-4 py-2">Source</th>
                </tr>
              </thead>
              <tbody>
                {rideTypes.map((rideType) => {
                  const resolved = effectiveEntry(rideType);
                  const entry = resolved?.entry;
                  const cells = ['base_fare', 'per_km', 'per_minute', 'surge_max'].map((field) =>
                    entry && Number(entry[field]) > 0 ? `₹${Number(entry[field])}` : '—'
                  );
                  return (
                    <tr key={rideType} className="border-t border-line">
                      <td className="px-4 py-3 font-semibold text-ink capitalize">
                        {rideType.replace('_', ' ')}
                      </td>
                      {cells.map((value, index) => (
                        <td key={index} className="px-4 py-3 text-muted">{value}</td>
                      ))}
                      <td className="px-4 py-3 text-[11px] font-bold uppercase text-muted">
                        {resolved ? (resolved.source === 'driver' ? 'Driver card' : 'Company card') : 'Carr global'}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      )}

      <RecentRidesTable driverId={driver.id} />
    </div>
  );
}
