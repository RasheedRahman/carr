import { useEffect, useMemo, useState } from 'react';
import axios from 'axios';
import { MapPin, Clock, User, Car } from 'lucide-react';
import MapView, { type MapMarker, type MapPolyline } from '../components/MapView';
import LiveRideVideo from '../components/LiveRideVideo';

const API = 'http://localhost:8000';
const WS_API = API.replace(/^http/, 'ws');

export default function ShareTripPage() {
  const token = window.location.pathname.split('/').pop() || '';
  const [data, setData] = useState<any>(null);
  const [failed, setFailed] = useState(false);
  const [route, setRoute] = useState<{
    points: [number, number][];
    travelled: [number, number][];
    approach: [number, number][];
  }>({ points: [], travelled: [], approach: [] });

  const center = useMemo<[number, number]>(() => {
    const pts: [number, number][] = [];
    if (data?.pickup_lat != null && data?.pickup_lng != null)
      pts.push([data.pickup_lat, data.pickup_lng]);
    if (data?.drop_lat != null && data?.drop_lng != null)
      pts.push([data.drop_lat, data.drop_lng]);
    if (data?.driver_lat != null && data?.driver_lng != null)
      pts.push([data.driver_lat, data.driver_lng]);
    if (pts.length === 0) return [12.9716, 77.5946];
    const lat = pts.reduce((a, p) => a + p[0], 0) / pts.length;
    const lng = pts.reduce((a, p) => a + p[1], 0) / pts.length;
    return [lat, lng];
  }, [data]);

  useEffect(() => {
    let cancelled = false;
    let ws: WebSocket | null = null;
    let pingTimer: number | undefined;

    const fetchOnce = async () => {
      try {
        const r = await axios.get(`${API}/rides/shared/${token}`);
        if (!cancelled) setData(r.data);
      } catch (e: any) {
        const status = e?.response?.status;
        if (!cancelled && (status === 404 || status === 410)) setFailed(true);
      }
    };

    fetchOnce();
    try {
      ws = new WebSocket(`${WS_API}/ws/share/${token}`);
      ws.onopen = () => {
        pingTimer = window.setInterval(() => ws?.send('ping'), 25000);
      };
      ws.onmessage = (ev) => {
        try {
          const msg = JSON.parse(ev.data);
          if (msg && msg.event === 'ride_update' && msg.data) setData(msg.data);
        } catch {}
      };
    } catch {
      ws = null;
    }

    const fallback = window.setInterval(() => {
      if (!ws || ws.readyState !== WebSocket.OPEN) fetchOnce();
    }, 10000);

    return () => {
      cancelled = true;
      window.clearInterval(fallback);
      if (pingTimer) window.clearInterval(pingTimer);
      ws?.close();
    };
  }, [token]);

  useEffect(() => {
    let cancelled = false;
    const toPairs = (raw: unknown): [number, number][] =>
      Array.isArray(raw)
        ? (raw as unknown[])
            .filter((p): p is number[] => Array.isArray(p) && p.length >= 2)
            .map((p) => [Number(p[0]), Number(p[1])] as [number, number])
        : [];
    const fetchRoute = async () => {
      try {
        const r = await axios.get(`${API}/rides/shared/${token}/route`);
        if (cancelled || !r.data) return;
        setRoute({
          points: toPairs(r.data.points),
          travelled: toPairs(r.data.travelled),
          approach: toPairs(r.data.approach),
        });
      } catch {}
    };
    fetchRoute();
    const t = window.setInterval(fetchRoute, 10000);
    return () => {
      cancelled = true;
      window.clearInterval(t);
    };
  }, [token]);

  const polylines = useMemo<MapPolyline[]>(() => {
    const list: MapPolyline[] = [];
    if (route.travelled.length >= 2) {
      list.push({ id: 'travelled-casing', points: route.travelled, color: '#ffffff', weight: 9 });
      list.push({ id: 'travelled', points: route.travelled, color: '#16a34a', weight: 5 });
    }
    if (route.approach.length >= 2) {
      list.push({ id: 'approach', points: route.approach, color: '#3B82F6', dashed: true, weight: 4 });
    }
    if (route.points.length >= 2) {
      list.push({ id: 'remaining', points: route.points, color: '#ef4444', dashed: true, weight: 4 });
    }
    return list;
  }, [route]);

  const hasPolyline = (id: string) => polylines.some((p) => p.id === id);

  if (failed) {
    return (
      <div className="min-h-screen bg-page flex items-center justify-center text-muted">
        <div className="text-center max-w-sm px-6">
          <Clock className="mx-auto mb-3 text-brand" size={48} />
          <p className="font-bold text-ink">This share link has expired</p>
          <p className="text-sm mt-1">Share links last 24 hours. Ask the rider to tap “Share” again inside the app to send you a fresh link.</p>
        </div>
      </div>
    );
  }

  if (!data) {
    return (
      <div className="min-h-screen bg-page flex items-center justify-center text-muted">
        <div className="text-center">
          <Clock className="mx-auto mb-3 text-brand" size={48} />
          <p className="font-bold text-ink">Loading trip details...</p>
          <p className="text-sm">If this link is invalid or expired, it will not load.</p>
        </div>
      </div>
    );
  }

  const markers: MapMarker[] = [
    { id: 'pickup', lat: data.pickup_lat ?? 12.9716, lng: data.pickup_lng ?? 77.5946, label: 'Pickup · ' + (data.pickup_location || ''), kind: 'pickup' as const },
    { id: 'drop', lat: data.drop_lat ?? 12.9716, lng: data.drop_lng ?? 77.5946, label: 'Drop · ' + (data.drop_location || ''), kind: 'drop' as const },
  ];
  if (data.driver_lat != null && data.driver_lng != null) {
    markers.push({ id: 'driver', lat: data.driver_lat, lng: data.driver_lng, label: 'Driver · ' + (data.driver?.name || 'Assigned'), detail: data.driver?.vehicle_type ? `${data.driver.vehicle_type} • ${data.driver.vehicle_number ?? ''}` : '', kind: 'driver' as const });
  }

  return (
    <div className="min-h-screen bg-page p-6 max-w-4xl mx-auto">
      <div className="bg-card rounded-3xl shadow-sm border border-line p-8 space-y-6">
        <div className="flex items-start justify-between gap-4">
          <div>
            <h1 className="text-2xl font-extrabold text-ink tracking-tight">Shared Trip</h1>
            <p className="text-xs text-muted mt-1">Link shared by rider · {data.status?.replace('_', ' ')}</p>
            <span className="inline-flex items-center gap-1.5 mt-2 text-xs font-bold text-success">
              <span className="h-2 w-2 rounded-full bg-success animate-pulse" />
              Live
            </span>
          </div>
          <span className={`inline-flex px-3 py-1 rounded-full text-xs font-extrabold uppercase tracking-wide whitespace-nowrap ${data.status === 'completed' ? 'bg-success/10 text-success' : data.status === 'cancelled' ? 'bg-danger/10 text-danger' : 'bg-brand/10 text-brand'}`}>
            {data.status?.replace('_', ' ')}
          </span>
        </div>
        <div className="grid grid-cols-2 gap-4 text-sm">
          <div className="p-3 rounded-xl bg-page border border-line"><div className="text-muted text-xs flex items-center gap-1"><MapPin size={12} />Pickup</div><div className="font-bold text-ink">{data.pickup_location}</div></div>
          <div className="p-3 rounded-xl bg-page border border-line"><div className="text-muted text-xs flex items-center gap-1"><MapPin size={12} />Drop</div><div className="font-bold text-ink">{data.drop_location}</div></div>
        </div>
        {data.driver && (
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-full bg-gradient-brand text-white flex items-center justify-center font-extrabold text-sm shadow-md shadow-accent/20">{(data.driver.name || 'D')[0]}</div>
            <div>
              <div className="font-bold text-ink flex items-center gap-2"><User size={14} />{data.driver.name}</div>
              <div className="text-xs text-muted flex items-center gap-1"><Car size={12} />{data.driver.vehicle_type} • {data.driver.vehicle_number}</div>
            </div>
          </div>
        )}
        <MapView markers={markers} center={center} height="420px" zoom={13} polylines={polylines} />
        {data.stream_active && (
          <LiveRideVideo shareToken={token} live height={300} />
        )}
        <div className="flex gap-3 text-xs text-muted items-center">
          <span>ETA {data.eta_minutes ?? '--'} min</span>
          <span>•</span>
          <span>{data.distance_remaining_km ?? '--'} km remaining</span>
        </div>
        {polylines.length > 0 && (
          <div className="flex flex-wrap items-center gap-4 text-xs text-muted pt-1 -mt-2">
            {hasPolyline('approach') && (
              <span className="flex items-center gap-1.5">
                <span className="h-1.5 w-6 rounded-full border-b-2 border-dotted border-[#3B82F6]" />
                Driver to pickup
              </span>
            )}
            {hasPolyline('travelled') && (
              <span className="flex items-center gap-1.5">
                <span className="h-1.5 w-6 rounded-full bg-[#16a34a]" />
                Travelled
              </span>
            )}
            {hasPolyline('remaining') && (
              <span className="flex items-center gap-1.5">
                <span className="h-1.5 w-6 rounded-full border-b-2 border-dotted border-[#ef4444]" />
                Remaining
              </span>
            )}
          </div>
        )}
      </div>
    </div>
  );
}
