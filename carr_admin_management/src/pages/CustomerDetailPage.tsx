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
} from 'lucide-react';
import { formatDateTime } from '../lib/datetime';
import RecentRidesTable from '../components/RecentRidesTable';

const API = 'http://localhost:8000';

export default function CustomerDetailPage() {
  const { customerId } = useParams();
  const navigate = useNavigate();
  const [customer, setCustomer] = useState<any>(null);
  const [error, setError] = useState('');

  useEffect(() => {
    axios
      .get(`${API}/admin/customers/${customerId}`)
      .then((r) => setCustomer(r.data))
      .catch(() => setError('Could not load customer.'));
  }, [customerId]);

  if (error) {
    return (
      <div className="space-y-6">
        <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          {error}
        </div>
      </div>
    );
  }

  if (!customer) {
    return (
      <div className="space-y-6">
        <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          Loading…
        </div>
      </div>
    );
  }

  const stats = [
    { icon: Car, label: 'Completed rides', value: customer.total_rides ?? 0 },
    { icon: IndianRupee, label: 'Total spent', value: `₹${(customer.total_spent ?? 0).toLocaleString()}` },
    { icon: XCircle, label: 'Cancelled rides', value: customer.total_cancelled ?? 0 },
    { icon: Star, label: 'Rating', value: customer.rating ?? '—' },
  ];

  return (
    <div className="space-y-6">
      <div className="bg-card rounded-3xl border border-line p-6 flex flex-wrap items-center gap-6">
        <div className="w-20 h-20 rounded-2xl bg-gradient-brand text-white flex items-center justify-center font-extrabold text-2xl overflow-hidden">
          {customer.profile_picture_url ? (
            <img
              src={customer.profile_picture_url}
              alt={customer.name}
              className="h-full w-full object-cover"
            />
          ) : (
            customer.name?.[0]?.toUpperCase() ?? '?'
          )}
        </div>
        <div className="flex-1 min-w-56">
          <h2 className="text-2xl font-extrabold text-ink tracking-tight">
            {customer.name}
          </h2>
          <div className="mt-2 space-y-1.5 text-sm text-muted">
            <div className="flex items-center gap-2">
              <Mail size={14} className="text-brand" /> {customer.email}
            </div>
            <div className="flex items-center gap-2">
              <Phone size={14} className="text-brand" /> {customer.phone}
            </div>
            <div className="flex items-center gap-2">
              <Wallet size={14} className="text-brand" /> ₹
              {(customer.wallet_balance ?? 0).toLocaleString()} wallet balance
            </div>
          </div>
        </div>
        <div className="flex flex-col items-end gap-2">
          <span
            className={`inline-flex px-4 py-1.5 rounded-full text-xs font-extrabold ${
              customer.is_active
                ? 'bg-success/10 text-success'
                : 'bg-muted/10 text-muted'
            }`}
          >
            {customer.is_active ? 'Active' : 'Inactive'}
          </span>
          <p className="text-[11px] text-muted">
            Customer since{' '}
            {formatDateTime(
              customer.created_at,
              { month: 'short', year: 'numeric', hour: undefined, minute: undefined },
              'en-IN'
            )}
          </p>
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

      <RecentRidesTable customerId={customer.id} />
    </div>
  );
}

