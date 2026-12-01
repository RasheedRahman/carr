import { useEffect, useRef, useState } from 'react';
import axios from 'axios';
import { Room, RoomEvent, Track, type RemoteTrack } from 'livekit-client';

const API = 'http://localhost:8000';

type Props = {
  rideId?: string;
  shareToken?: string;
  live: boolean;
  height?: number;
  rounded?: string;
};

function wsUrlFor(raw: string) {
  const withScheme = raw.replace(/^http/, 'ws');
  if (
    typeof window !== 'undefined' &&
    window.location.hostname &&
    window.location.hostname !== 'localhost' &&
    window.location.hostname !== '127.0.0.1'
  ) {
    return withScheme
      .replace('//localhost', `//${window.location.hostname}`)
      .replace('//127.0.0.1', `//${window.location.hostname}`);
  }
  return withScheme;
}

export default function LiveRideVideo({
  rideId,
  shareToken,
  live,
  height = 240,
  rounded = 'rounded-2xl',
}: Props) {
  const videoRef = useRef<HTMLVideoElement>(null);
  const [state, setState] = useState<'idle' | 'connecting' | 'live' | 'error'>(
    'idle'
  );

  useEffect(() => {
    if (!live || (!rideId && !shareToken)) {
      setState('idle');
      return;
    }
    let cancelled = false;
    let room: Room | null = null;
    setState('connecting');

    const attach = (track: RemoteTrack) => {
      if (track.kind !== Track.Kind.Video || !videoRef.current) return;
      track.attach(videoRef.current);
      setState('live');
    };

    const connect = async () => {
      try {
        const url = shareToken
          ? `${API}/rides/shared/${shareToken}/stream`
          : `${API}/rides/${rideId}/stream`;
        const headers = shareToken
          ? {}
          : { Authorization: `Bearer ${localStorage.getItem('token')}` };
        const { data } = await axios.get(url, { headers });
        if (cancelled) return;
        const next = new Room({ adaptiveStream: true, dynacast: true });
        room = next;
        next.on(RoomEvent.TrackSubscribed, (track) => {
          if (!cancelled) attach(track);
        });
        next.on(RoomEvent.Disconnected, () => {
          if (!cancelled) setState('idle');
        });
        await next.connect(wsUrlFor(String(data.url || '')), data.token);
        if (cancelled) {
          await next.disconnect();
          return;
        }
        next.remoteParticipants.forEach((participant) => {
          participant.trackPublications.forEach((publication) => {
            if (publication.track) attach(publication.track);
          });
        });
      } catch (e) {
        const message = e instanceof Error ? e.message : String(e);
        console.error('LiveRideVideo failed', message);
        if (!cancelled) setState('error');
      }
    };

    connect();
    return () => {
      cancelled = true;
      room?.disconnect();
      room = null;
    };
  }, [live, rideId, shareToken]);

  return (
    <div
      className={`relative bg-black overflow-hidden ${rounded}`}
      style={{ height }}
    >
      <video
        ref={videoRef}
        autoPlay
        playsInline
        muted
        className="w-full h-full object-cover"
      />
      {state !== 'live' && (
        <div className="absolute inset-0 grid place-items-center px-6 text-center text-xs font-semibold text-white/70">
          {state === 'error'
            ? 'Driver camera unavailable'
            : state === 'connecting'
              ? 'Connecting to driver camera…'
              : 'Camera offline'}
        </div>
      )}
      <span className="absolute top-3 left-3 inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-danger text-white text-[10px] font-extrabold tracking-wider">
        <span className="h-1.5 w-1.5 rounded-full bg-white animate-pulse" />
        LIVE
      </span>
    </div>
  );
}
