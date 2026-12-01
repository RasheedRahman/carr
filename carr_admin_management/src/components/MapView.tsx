import { MapContainer, Marker, Popup, Polyline, TileLayer } from 'react-leaflet';
import L, { type LatLngExpression } from 'leaflet';
import 'leaflet/dist/leaflet.css';
import { useTheme } from '../lib/theme';

export type MapMarker = {
  id: string;
  lat: number;
  lng: number;
  label: string;
  detail?: string;
  kind: 'driver' | 'pickup' | 'drop';
  vehicleCategory?: 'bike' | 'auto' | 'mini' | 'sedan' | 'suv';
};

const driverIcon = (iconUrl: string) =>
  L.icon({ iconUrl, iconSize: [46, 46], iconAnchor: [23, 23] });

const DRIVER_ICONS: Record<'bike' | 'auto' | 'mini' | 'sedan' | 'suv', L.Icon> = {
  bike: driverIcon('/assets/bike_from_top.png'),
  auto: driverIcon('/assets/auto_from_top.png'),
  mini: driverIcon('/assets/mini_from_top.png'),
  sedan: driverIcon('/assets/sedan_from_top.png'),
  suv: driverIcon('/assets/suv_from_top.png'),
};

const ICONS: Record<MapMarker['kind'], L.Icon> = {
  pickup: L.icon({
    iconUrl: '/assets/my_location.png',
    iconSize: [36, 36],
    iconAnchor: [18, 18],
  }),
  drop: L.icon({
    iconUrl: '/assets/destination_location_pin.png',
    iconSize: [28, 45],
    iconAnchor: [14, 45],
  }),
  driver: L.icon({
    iconUrl: '/assets/taxi_from_top.png',
    iconSize: [46, 46],
    iconAnchor: [23, 23],
  }),
};

const Z_OFFSET: Record<MapMarker['kind'], number> = {
  driver: 1000,
  pickup: 500,
  drop: 700,
};

const markerIcon = (marker: MapMarker): L.Icon =>
  marker.kind === 'driver' && marker.vehicleCategory
    ? DRIVER_ICONS[marker.vehicleCategory]
    : ICONS[marker.kind];

export type MapPolyline = {
  id: string;
  points: [number, number][];
  color: string;
  dashed?: boolean;
  weight?: number;
};

type Props = {
  markers: MapMarker[];
  center?: LatLngExpression;
  zoom?: number;
  height?: string;
  polylines?: MapPolyline[];
};

export default function MapView({
  markers,
  center = [12.9716, 77.5946],
  zoom = 12,
  height = '460px',
  polylines = [],
}: Props) {
  return (
    <div className="carr-map rounded-2xl overflow-hidden border border-line">
      <MapContainer
        center={center}
        zoom={zoom}
        scrollWheelZoom
        maxZoom={19}
        style={{ height, width: '100%' }}
      >
        <TileLayer
          url="https://tile.openstreetmap.org/{z}/{x}/{y}.png"
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
          maxNativeZoom={19}
          maxZoom={19}
        />
        {polylines.map((line) => (
          <Polyline
            key={line.id}
            positions={line.points}
            pathOptions={{
              color: line.color,
              weight: line.weight ?? 4,
              lineCap: 'round',
              dashArray: line.dashed ? '0.1 10' : undefined,
            }}
          />
        ))}
        {markers.map((marker) => (
          <Marker
            key={marker.id}
            position={[marker.lat, marker.lng]}
            icon={markerIcon(marker)}
            zIndexOffset={Z_OFFSET[marker.kind]}
          >
            <Popup>
              <div className="text-sm">
                <div className="font-bold">{marker.label}</div>
                {marker.detail && (
                  <div className="text-xs opacity-70 mt-0.5">{marker.detail}</div>
                )}
              </div>
            </Popup>
          </Marker>
        ))}
      </MapContainer>
    </div>
  );
}
