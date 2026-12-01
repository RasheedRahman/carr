import { useEffect, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import axios from 'axios';
import {
  Building2,
  Mail,
  Phone,
  MapPin,
  Users,
  Car,
  Percent,
} from 'lucide-react';

const API = 'http://localhost:8000';

const categories = ['bike', 'auto', 'mini', 'sedan', 'suv'];
const rideTypes: Record<string, string> = { local: 'Local', city_to_city: 'City to city' };

export default function CompanyDetailPage() {
  const { companyId } = useParams();
  const navigate = useNavigate();
  const [company, setCompany] = useState<any>(null);
  const [error, setError] = useState('');

  useEffect(() => {
    axios
      .get(`${API}/admin/companies/${companyId}`)
      .then((r) => setCompany(r.data))
      .catch(() => setError('Could not load company.'));
  }, [companyId]);

  if (error || !company) {
    return (
      <div className="space-y-6">
        <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          {error || 'Loading…'}
        </div>
      </div>
    );
  }

  const commissionLabel =
    company.commission_type === 'none'
      ? 'None'
      : company.commission_type === 'fixed'
      ? `₹${company.commission_value}/ride`
      : `${company.commission_value}%`;

  return (
    <div className="space-y-6">

      <div className="bg-card rounded-3xl border border-line p-6 flex flex-wrap items-center gap-6">
        <div className="w-20 h-20 rounded-2xl bg-gradient-brand text-white flex items-center justify-center">
          <Building2 size={34} />
        </div>
        <div className="flex-1 min-w-56">
          <h2 className="text-2xl font-extrabold text-ink tracking-tight">
            {company.name}
          </h2>
          <p className="text-xs font-bold uppercase tracking-widest text-muted mt-0.5">
            {company.code}
          </p>
          <div className="mt-3 space-y-1.5 text-sm text-muted">
            <div className="flex items-center gap-2">
              <Mail size={14} className="text-brand" />{' '}
              {company.contact_email || company.admin_email || 'No contact email'}
            </div>
            {company.contact_phone && (
              <div className="flex items-center gap-2">
                <Phone size={14} className="text-brand" /> {company.contact_phone}
              </div>
            )}
            {company.address && (
              <div className="flex items-center gap-2">
                <MapPin size={14} className="text-brand" /> {company.address}
              </div>
            )}
          </div>
        </div>
        <div className="flex flex-col items-end gap-2">
          <span
            className={`inline-flex px-4 py-1.5 rounded-full text-xs font-extrabold ${
              company.is_active
                ? 'bg-success/10 text-success'
                : 'bg-danger/10 text-danger'
            }`}
          >
            {company.is_active ? 'Active' : 'Inactive'}
          </span>
          <div className="text-[11px] font-semibold text-muted">
            Driver rates: Set by company card
          </div>
        </div>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        {[
          { icon: Users, label: 'Drivers', value: company.drivers_count ?? 0 },
          { icon: Car, label: 'Company rides', value: company.total_rides ?? 0 },
          { icon: Percent, label: 'App ride commission', value: commissionLabel },
          { icon: Building2, label: 'Company admin', value: company.admin_email || '—' },
        ].map((stat) => (
          <div
            key={stat.label}
            className="bg-card rounded-2xl border border-line p-5"
          >
            <stat.icon size={20} className="text-brand mb-2" />
            <div className="text-lg font-extrabold text-ink tracking-tight truncate">
              {stat.value}
            </div>
            <div className="text-xs font-semibold text-muted mt-1">{stat.label}</div>
          </div>
        ))}
      </div>

      <div className="bg-card rounded-3xl border border-line overflow-hidden">
        <div className="px-6 py-4 border-b border-line flex items-center justify-between">
          <div>
            <h3 className="font-extrabold text-ink">Fleet drivers</h3>
            <p className="text-xs text-muted mt-0.5">
              {company.drivers_count} total · showing latest {Math.min(15, (company.drivers || []).length)}
            </p>
          </div>
        </div>
        {(company.drivers || []).length === 0 ? (
          <div className="p-10 text-center text-muted">
            No drivers in this fleet yet.
          </div>
        ) : (
          <table className="w-full text-sm">
            <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
              <tr>
                <th className="text-left px-6 py-3">Driver</th>
                <th className="text-left px-6 py-3">Vehicle</th>
                <th className="text-left px-6 py-3">Rating</th>
                <th className="text-left px-6 py-3">Status</th>
              </tr>
            </thead>
            <tbody>
              {company.drivers.map((driver: any) => (
                <tr
                  key={driver.id}
                  onClick={() => navigate(`/drivers/${driver.id}`)}
                  className="border-t border-line hover:bg-page/40 transition-colors cursor-pointer"
                >
                  <td className="px-6 py-4">
                    <div className="font-bold text-ink">{driver.name}</div>
                    <div className="text-xs text-muted">{driver.email}</div>
                  </td>
                  <td className="px-6 py-4 text-muted">
                    <span className="capitalize font-semibold text-ink">
                      {driver.vehicle_category}
                    </span>
                    <span className="text-xs text-muted ml-2">{driver.vehicle_number}</span>
                  </td>
                  <td className="px-6 py-4 font-extrabold text-ink">
                    ★ {driver.rating ?? '—'}
                    <span className="text-xs font-medium text-muted ml-1">
                      ({driver.total_rides ?? 0})
                    </span>
                  </td>
                  <td className="px-6 py-4">
                    <span
                      className={`inline-flex px-2.5 py-1 rounded-full text-[10px] font-extrabold uppercase ${
                        driver.approval_status === 'approved'
                          ? 'bg-success/10 text-success'
                          : driver.approval_status === 'pending'
                          ? 'bg-warning/10 text-warning'
                          : 'bg-danger/10 text-danger'
                      }`}
                    >
                      {driver.approval_status}
                    </span>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>

      <RateCardPreview card={company.rate_card || {}} />
    </div>
  );
}

function RateCardPreview({ card }: { card: Record<string, any> }) {
  const entries = categories.flatMap((category) =>
    Object.keys(rideTypes)
      .map((rideType) => ({ category, rideType, entry: card[`${category}_${rideType}`] }))
      .filter((item) => item.entry)
  );
  return (
    <div className="bg-card rounded-3xl border border-line overflow-hidden">
      <div className="px-6 py-4 border-b border-line">
        <h3 className="font-extrabold text-ink">Company rate card</h3>
        <p className="text-xs text-muted mt-0.5">
          Pricing applied to this fleet. Categories without an override inherit
          the global defaults.
        </p>
      </div>
      {entries.length === 0 ? (
        <div className="p-10 text-center text-muted">
          No company-specific rates — this fleet uses the global rate card.
        </div>
      ) : (
        <table className="w-full text-sm">
          <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
            <tr>
              <th className="text-left px-6 py-3">Category</th>
              <th className="text-left px-6 py-3">Ride type</th>
              <th className="text-left px-6 py-3">Base ₹</th>
              <th className="text-left px-6 py-3">Per km ₹</th>
              <th className="text-left px-6 py-3">Per min ₹</th>
              <th className="text-left px-6 py-3">Surge max</th>
            </tr>
          </thead>
          <tbody>
            {entries.map(({ category, rideType, entry }) => (
              <tr key={`${category}_${rideType}`} className="border-t border-line">
                <td className="px-6 py-4 font-bold text-ink capitalize">{category}</td>
                <td className="px-6 py-4 text-muted">{rideTypes[rideType]}</td>
                <td className="px-6 py-4 text-ink">{entry.base_fare}</td>
                <td className="px-6 py-4 text-muted">{entry.per_km}</td>
                <td className="px-6 py-4 text-muted">{entry.per_minute}</td>
                <td className="px-6 py-4 text-muted">{entry.surge_max}x</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  );
}
