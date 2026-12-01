import { useEffect, useState } from 'react';
import axios from 'axios';
import {
  TrendingUp,
  Users,
  Car,
  DollarSign,
  Clock,
  CheckCircle,
  XCircle,
  Building2,
} from 'lucide-react';
import {
  BarChart,
  Bar,
  XAxis,
  YAxis,
  Tooltip,
  ResponsiveContainer,
  Cell,
} from 'recharts';
import { isCompanyAdmin } from '../lib/auth';

export default function DashboardPage() {
  const companyMode = isCompanyAdmin();
  const [stats, setStats] = useState<any>(null);
  const [daily, setDaily] = useState<any>(null);

  useEffect(() => {
    if (companyMode) {
      axios.get('http://localhost:8000/company/stats').then((r) => setStats(r.data)).catch(() => {});
    } else {
      axios.get('http://localhost:8000/admin/stats').then((r) => setStats(r.data)).catch(() => {});
      axios.get('http://localhost:8000/admin/stats/daily').then((r) => setDaily(r.data)).catch(() => {});
    }
  }, [companyMode]);

  if (!stats)
    return <div className="text-muted text-center py-20">Loading dashboard...</div>;

  const series = companyMode ? stats.series ?? [] : daily?.series ?? [];
  const chartData = series.map((d: any) => ({
    name: d.label,
    rides: d.rides,
  }));

  const cards = companyMode
    ? [
        {
          label: 'Fleet drivers',
          value: stats.total_drivers,
          icon: Car,
          color: 'bg-success/10 text-success',
          tag: `${stats.available_drivers} online`,
        },
        {
          label: 'Completed rides',
          value: stats.completed_rides,
          icon: CheckCircle,
          color: 'bg-brand/10 text-brand',
          tag: `${stats.pending_rides} pending`,
        },
        {
          label: 'Fleet revenue',
          value: `₹${(stats.total_revenue || 0).toLocaleString()}`,
          icon: DollarSign,
          color: 'bg-warning/10 text-warning',
          tag: `₹${(stats.total_commission || 0).toLocaleString()} commission`,
        },
        {
          label: 'Active drivers',
          value: stats.active_drivers,
          icon: Users,
          color: 'bg-accent/15 text-brand',
          tag: `${stats.total_rides} total rides`,
        },
      ]
    : [
        {
          label: 'Customers',
          value: stats.total_customers,
          icon: Users,
          color: 'bg-accent/15 text-brand',
          tag: `${stats.total_companies ?? 0} companies`,
        },
        {
          label: 'Drivers',
          value: stats.total_drivers,
          icon: Car,
          color: 'bg-success/10 text-success',
          tag: `${stats.pending_approvals ?? 0} pending approval`,
        },
        {
          label: 'Total Rides',
          value: stats.total_rides,
          icon: TrendingUp,
          color: 'bg-brand/10 text-brand',
          tag: `${stats.completed_rides} completed`,
        },
        {
          label: 'Revenue',
          value: `₹${(stats.total_revenue || 0).toLocaleString()}`,
          icon: DollarSign,
          color: 'bg-warning/10 text-warning',
          tag: `₹${(stats.total_commission ?? 0).toLocaleString()} commission`,
        },
      ];

  const totalRides = chartData.reduce((sum: number, d: any) => sum + d.rides, 0);
  const growth =
    totalRides > 0
      ? `${chartData.filter((d: any) => d.rides > 0).length} active days`
      : 'No rides yet';

  const sevenDayRevenue = companyMode
    ? (stats.series ?? []).reduce((sum: number, d: any) => sum + (d.revenue || 0), 0)
    : daily?.revenue ?? 0;

  return (
    <div className="space-y-8">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-4xl font-extrabold text-ink tracking-tight">Dashboard</h2>
          <p className="text-muted mt-2">
            {companyMode
              ? `${stats.company_name} fleet operations overview`
              : 'Real-time taxi operations overview'}
          </p>
        </div>
        <div className="flex gap-3">
          <span className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full text-xs font-semibold bg-success/10 text-success">
            <CheckCircle size={14} /> {stats.completed_rides} Completed
          </span>
          <span className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full text-xs font-semibold bg-accent-soft text-brand">
            <Clock size={14} /> {stats.pending_rides} Pending
          </span>
          {(stats.cancelled_rides ?? 0) > 0 && (
            <span className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full text-xs font-semibold bg-danger/10 text-danger">
              <XCircle size={14} /> {stats.cancelled_rides} Cancelled
            </span>
          )}
          {companyMode && (
            <span className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full text-xs font-semibold bg-brand/10 text-brand">
              <Building2 size={14} /> {stats.company_id.slice(-6).toUpperCase()}
            </span>
          )}
        </div>
      </div>

      <div className="grid grid-cols-4 gap-6">
        {cards.map((c) => {
          const Icon = c.icon;
          return (
            <div
              key={c.label}
              className="bg-card rounded-3xl p-6 shadow-sm border border-line hover:shadow-lg hover:-translate-y-0.5 transition-all duration-300"
            >
              <div className="flex items-start justify-between mb-5">
                <div className={`p-3 rounded-2xl ${c.color}`}>
                  <Icon size={22} />
                </div>
                <span className="text-[10px] font-bold text-muted bg-page px-2 py-1 rounded-full text-right max-w-[110px] leading-tight">
                  {c.tag}
                </span>
              </div>
              <div className="text-3xl font-extrabold text-ink mb-1">{c.value}</div>
              <div className="text-sm text-muted font-medium">{c.label}</div>
            </div>
          );
        })}
      </div>

      <div className="grid grid-cols-3 gap-6">
        <div className="col-span-2 bg-card rounded-3xl p-6 shadow-sm border border-line">
          <h3 className="font-extrabold text-ink mb-6">Ride Activity (Last 7 Days)</h3>
          <div className="h-72">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={chartData}>
                <XAxis
                  dataKey="name"
                  axisLine={false}
                  tickLine={false}
                  tick={{ fill: 'var(--color-muted)', fontSize: 12 }}
                />
                <YAxis hide />
                <Tooltip
                  cursor={{ fill: 'rgba(16,185,129,0.08)' }}
                  contentStyle={{
                    borderRadius: '12px',
                    border: '1px solid var(--color-line)',
                    background: 'var(--color-card)',
                    color: 'var(--color-ink)',
                    boxShadow: '0 4px 20px rgba(0,0,0,0.12)',
                  }}
                />
                <Bar dataKey="rides" radius={[8, 8, 0, 0]}>
                  {chartData.map(
                    (_: { name: string; rides: number }, index: number) => (
                      <Cell
                        key={index}
                        fill={
                          index % 2 === 0
                            ? 'var(--color-accent)'
                            : 'var(--color-brand)'
                        }
                      />
                    )
                  )}
                </Bar>
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>

        <div className="bg-card rounded-3xl shadow-sm border border-line p-6 text-black dark:text-white">
          <h3 className="font-extrabold text-xl mb-6 insight-text">Quick Insights</h3>
          <div className="space-y-5">
            <div className="flex items-center gap-4">
              <div className="w-10 h-10 rounded-xl bg-accent/20 flex items-center justify-center text-accent">
                <TrendingUp size={18} />
              </div>
              <div>
                <div className="text-xs font-medium insight-text">Rides (7 days)</div>
                <div className="font-extrabold text-lg insight-text">
                  {companyMode
                    ? series.reduce((sum: number, d: any) => sum + (d.rides || 0), 0)
                    : daily?.total_rides ?? 0}
                </div>
              </div>
            </div>
            <div className="flex items-center gap-4">
              <div className="w-10 h-10 rounded-xl bg-success/20 flex items-center justify-center text-success">
                <Users size={18} />
              </div>
              <div>
                <div className="text-xs font-medium insight-text">Completed</div>
                <div className="font-extrabold text-lg insight-text">
                  {companyMode
                    ? series.reduce(
                        (sum: number, d: any) => sum + (d.completed_rides || 0),
                        0
                      )
                    : daily?.completed_rides ?? 0}
                </div>
              </div>
            </div>
            <div className="flex items-center gap-4">
              <div className="w-10 h-10 rounded-xl bg-accent/20 flex items-center justify-center text-accent">
                <Car size={18} />
              </div>
              <div>
                <div className="text-xs font-medium insight-text">
                  {companyMode ? 'Available now' : 'Active Drivers'}
                </div>
                <div className="font-extrabold text-lg insight-text">
                  {companyMode ? stats.available_drivers : stats.total_drivers}
                </div>
              </div>
            </div>
            <div className="pt-4 border-t border-line">
              <p className="text-sm insight-text leading-relaxed">
                {growth}. Revenue in the last 7 days is ₹
                {sevenDayRevenue.toLocaleString()}.
              </p>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
