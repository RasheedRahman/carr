import { useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import axios from 'axios';
import { CarFront, ExternalLink, X } from 'lucide-react';

const API = 'http://localhost:8000';
const SEEN_KEY = 'carr_seen_accidents';
const POLL_MS = 15000;

type Incident = {
  id: string;
  type: string;
  status: string;
  ride_id?: string;
  customer_name?: string;
  driver_name?: string;
  description?: string;
  created_at?: string;
};

function loadSeen(): Set<string> {
  try {
    return new Set(JSON.parse(sessionStorage.getItem(SEEN_KEY) || '[]'));
  } catch {
    return new Set();
  }
}

function saveSeen(ids: Set<string>) {
  try {
    sessionStorage.setItem(SEEN_KEY, JSON.stringify(Array.from(ids).slice(-100)));
  } catch {}
}

/** Loud multi-beep alarm. No audio assets needed; browsers may block it until
 *  the user has interacted with the page, which admins always have. */
function playAlarm() {
  try {
    const Ctx =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext: typeof AudioContext })
        .webkitAudioContext;
    const ctx = new Ctx();
    let t = ctx.currentTime;
    for (let i = 0; i < 8; i++) {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.value = i % 2 === 0 ? 960 : 720;
      gain.gain.setValueAtTime(0.0001, t);
      gain.gain.exponentialRampToValueAtTime(0.35, t + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0001, t + 0.32);
      osc.connect(gain).connect(ctx.destination);
      osc.start(t);
      osc.stop(t + 0.36);
      t += 0.5;
    }
    setTimeout(() => ctx.close().catch(() => {}), 5200);
  } catch {}
  try {
    navigator.vibrate?.([250, 120, 250, 120, 500]);
  } catch {}
}

/** Polls for newly reported accident incidents and alerts every logged-in
 *  admin — including super admins — with a banner, sound and OS notification. */
export default function AccidentAlert() {
  const navigate = useNavigate();
  const [alert, setAlert] = useState<Incident | null>(null);
  const primed = useRef(false);

  useEffect(() => {
    let cancelled = false;

    const poll = async () => {
      try {
        const res = await axios.get(`${API}/admin/incidents`, {
          params: { status: 'open', limit: 20 },
        });
        const data = res.data;
        const items: Incident[] = Array.isArray(data)
          ? data
          : data.items || [];
        const seen = loadSeen();
        const fresh = items.filter((i) => i.type === 'accident' && !seen.has(i.id));

        if (!primed.current) {
          // First poll after login: remember existing incidents instead of
          // screaming about something that was already handled.
          primed.current = true;
          if (fresh.length) {
            fresh.forEach((i) => seen.add(i.id));
            saveSeen(seen);
          }
          return;
        }

        if (fresh.length && !cancelled) {
          fresh.forEach((i) => seen.add(i.id));
          saveSeen(seen);
          const newest = fresh[0];
          setAlert(newest);
          playAlarm();
          try {
            if ('Notification' in window) {
              if (Notification.permission === 'granted') {
                new Notification('Possible accident — Carr', {
                  body: `${
                    newest.customer_name || 'Rider'
                  }: ${newest.description || 'Crash detected'}`,
                  tag: newest.id,
                });
              } else if (Notification.permission === 'default') {
                Notification.requestPermission().catch(() => {});
              }
            }
          } catch {}
        }
      } catch {
        // Backend down or not logged in yet — try again next tick.
      }
    };

    poll();
    const timer = setInterval(poll, POLL_MS);
    return () => {
      cancelled = true;
      clearInterval(timer);
    };
  }, []);

  if (!alert) return null;

  return (
    <div className="fixed top-4 left-1/2 -translate-x-1/2 z-[100] w-[min(92vw,560px)]">
      <div className="flex items-start gap-3 rounded-2xl border-2 border-danger bg-danger text-white shadow-2xl px-4 py-3">
        <CarFront size={22} className="mt-0.5 shrink-0" />
        <div className="min-w-0 flex-1">
          <p className="font-extrabold text-sm tracking-tight">
            Possible accident reported
          </p>
          <p className="text-xs text-white/85 mt-0.5 line-clamp-2">
            {alert.customer_name || 'Rider'}
            {alert.driver_name ? ` · ${alert.driver_name}` : ''} —{' '}
            {alert.description || 'Crash detected, check the ride'}
          </p>
        </div>
        <button
          onClick={() => {
            setAlert(null);
            navigate('/incidents');
          }}
          className="shrink-0 inline-flex items-center gap-1 rounded-lg bg-white/15 hover:bg-white/25 px-2.5 py-1.5 text-xs font-bold"
        >
          <ExternalLink size={13} /> View
        </button>
        <button
          onClick={() => setAlert(null)}
          aria-label="Dismiss"
          className="shrink-0 rounded-lg p-1.5 hover:bg-white/15"
        >
          <X size={16} />
        </button>
      </div>
    </div>
  );
}
