import { useEffect, useMemo, useState } from 'react';
import axios from 'axios';
import { Car, Clock, MapPin, RefreshCw, Users } from 'lucide-react';
import MapView, { type MapMarker } from '../components/MapView';

const API = 'http://localhost:8000';
const ACTIVE_STATUSES = ['pending', 'accepted', 'picked_up', 'in_progress'];

export default function LiveMapPage() {
  const [drivers, setDrivers] = useState<any[]>([]);
  const [rides, setRides] = useState<any[]>([]);
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null);

  const load = () => {
    Promise.all([axios.get(`${API}/drivers/`), axios.get(`${API}/rides/`)])
      .then(([driverRes, rideRes]) => {
        setDrivers(driverRes.data);
        setRides(rideRes.data);
        setUpdatedAt(new Date());
      })
      .catch(() => {});
  };

  useEffect(() => {
    load();
    const timer = setInterval(load, 5000);
    return () => clearInterval(timer);
  }, []);

  const activeRides = useMemo(
    () => rides.filter((r) => ACTIVE_STATUSES.includes(r.status)),
    [rides]
  );

  const onlineDrivers = drivers.filter((d) => d.is_available);
  const locatedDrivers = drivers.filter(
    (d) => d.last_lat != null && d.last_lng != null
  );

  const markers: MapMarker[] = [
    ...locatedDrivers.map((d) => ({
      id: `driver-${d.id}`,
      lat: d.last_lat,
      lng: d.last_lng,
      label: d.name,
      detail: `${d.is_available ? 'Online' : 'Offline'} · ${d.vehicle_type} · ${d.vehicle_number}`,
      kind: 'driver' as const,
      vehicleCategory: d.vehicle_category,
    })),
    ...activeRides.flatMap((r) => {
      const points: MapMarker[] = [];
      if (r.pickup_lat != null && r.pickup_lng != null) {
        points.push({
          id: `pickup-${r.id}`,
          lat: r.pickup_lat,
          lng: r.pickup_lng,
          label: `Pickup · ${r.pickup_location}`,
          detail: `${r.customer_name || 'Customer'} · ${r.status.replace('_', ' ')}`,
          kind: 'pickup',
        });
      }
      if (r.drop_lat != null && r.drop_lng != null) {
        points.push({
          id: `drop-${r.id}`,
          lat: r.drop_lat,
          lng: r.drop_lng,
          label: `Drop · ${r.drop_location}`,
          detail: `Ride ${r.id.slice(-6).toUpperCase()}`,
          kind: 'drop',
        });
      }
      return points;
    }),
  ];

  const stats = [
    { label: 'Online drivers', value: onlineDrivers.length, icon: Users },
    { label: 'Active rides', value: activeRides.length, icon: Car },
    { label: 'Mapped drivers', value: locatedDrivers.length, icon: MapPin },
  ];

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Live Map</h2>
          <p className="text-muted mt-1">
            Driver positions and active rides, refreshed every 5 seconds
          </p>
        </div>
        <div className="flex items-center gap-3">
          <span className="text-xs text-muted flex items-center gap-1.5">
            <Clock size={13} />
            {updatedAt ? `Updated ${updatedAt.toLocaleTimeString()}` : 'Loading...'}
          </span>
          <button
            onClick={load}
            className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl border border-line bg-card text-sm font-bold text-ink hover:border-accent transition-colors"
          >
            <RefreshCw size={15} /> Refresh
          </button>
        </div>
      </div>

      <div className="grid grid-cols-3 gap-6">
        {stats.map((s) => {
          const Icon = s.icon;
          return (
            <div
              key={s.label}
              className="bg-card rounded-2xl p-5 shadow-sm border border-line flex items-center gap-4"
            >
              <div className="p-3 rounded-xl bg-accent/15 text-brand">
                <Icon size={20} />
              </div>
              <div>
                <div className="text-2xl font-extrabold text-ink">{s.value}</div>
                <div className="text-xs font-medium text-muted">{s.label}</div>
              </div>
            </div>
          );
        })}
      </div>

      <MapView markers={markers} height="520px" />

      <div className="grid grid-cols-2 gap-6">
        <div className="bg-card rounded-2xl border border-line p-5">
          <h3 className="font-extrabold text-ink mb-4">Active Rides</h3>
          {activeRides.length === 0 && (
            <p className="text-sm text-muted">No active rides right now.</p>
          )}
          <div className="space-y-3">
            {activeRides.map((r) => (
              <div key={r.id} className="flex items-center justify-between text-sm">
                <div>
                  <div className="font-semibold text-ink">
                    {r.pickup_location} → {r.drop_location}
                  </div>
                  <div className="text-xs text-muted mt-0.5">
                    {r.customer_name || 'Customer'} · {r.ride_type.replace('_', ' ')}
                  </div>
                </div>
                <span className="inline-flex px-2.5 py-1 rounded-full text-xs font-bold bg-accent/15 text-brand capitalize">
                  {r.status.replace('_', ' ')}
                </span>
              </div>
            ))}
          </div>
        </div>

        <div className="bg-card rounded-2xl border border-line p-5">
          <h3 className="font-extrabold text-ink mb-4">Driver Positions</h3>
          <div className="space-y-3">
            {locatedDrivers.map((d) => (
              <div key={d.id} className="flex items-center justify-between text-sm">
                <div>
                  <div className="font-semibold text-ink">{d.name}</div>
                  <div className="text-xs text-muted mt-0.5">
                    {d.vehicle_type} · {d.vehicle_number}
                  </div>
                </div>
                <span
                  className={`inline-flex items-center px-2.5 py-1 rounded-full text-xs font-bold ${
                    d.is_available
                      ? 'bg-success/10 text-success'
                      : 'bg-muted/10 text-muted'
                  }`}
                >
                  {d.is_available ? 'Online' : 'Offline'}
                </span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
