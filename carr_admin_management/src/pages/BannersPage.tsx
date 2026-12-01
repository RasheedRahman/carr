import { useEffect, useState } from 'react';
import axios from 'axios';
import { Plus, Trash2, Pencil } from 'lucide-react';
import BannerDialog from '../components/BannerDialog';

const API = 'http://localhost:8000';

export default function BannersPage() {
  const [banners, setBanners] = useState<any[]>([]);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editing, setEditing] = useState<any>(null);

  const load = () => axios.get(`${API}/admin/banners`).then((r) => setBanners(r.data)).catch(() => {});
  useEffect(() => { load(); }, []);

  const handleSave = async (data: any) => {
    try {
      if (editing) {
        await axios.patch(`${API}/admin/banners/${editing.id}`, data);
      } else {
        await axios.post(`${API}/admin/banners`, data);
      }
      load();
    } catch (err: any) {
      alert(err?.response?.data?.detail || 'Could not save banner.');
    }
  };

  const handleDelete = async (id: string) => {
    if (!confirm('Delete this banner?')) return;
    try {
      await axios.delete(`${API}/admin/banners/${id}`);
      load();
    } catch {}
  };

  const handleToggle = async (
    id: string,
    field: 'show_to_customers' | 'show_to_drivers',
    current: boolean,
  ) => {
    try {
      await axios.patch(`${API}/admin/banners/${id}`, { [field]: !current });
      load();
    } catch {
      alert('Could not update banner visibility.');
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Banners</h2>
          <p className="text-muted mt-1">Promo banners shown on the home screen in both apps</p>
        </div>
        <button onClick={() => setDialogOpen(true)} className="flex items-center gap-2 px-4 py-2.5 bg-brand text-white text-sm font-bold rounded-xl hover:opacity-90">
          <Plus size={16} /> Add Banner
        </button>
      </div>

      {banners.length === 0 ? (
        <p className="text-sm text-muted text-center py-16">No banners yet. Add your first offer banner.</p>
      ) : (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
          {banners.map((b: any) => (
            <div key={b.id} className="bg-card rounded-3xl border border-line overflow-hidden shadow-sm flex flex-col">
              {b.image_url && <img src={b.image_url} alt={b.title} className="w-full h-36 object-cover" />}
              <div className="px-4 pt-2 pb-3">
                <p className="text-sm font-bold text-ink truncate leading-tight">{b.title}</p>
                {b.subtitle && <p className="text-xs text-muted mt-0.5 truncate leading-tight">{b.subtitle}</p>}
                <div className="mt-2.5 flex items-center gap-2">
                  {[
                    { key: 'show_to_customers', label: 'Customer App' },
                    { key: 'show_to_drivers', label: 'Driver App' },
                  ].map((item, index) => (
                    <div key={item.key} className="flex items-center gap-1.5">
                      {index > 0 && <span className="h-4 w-px bg-line shrink-0 mx-1" />}
                      <span className="text-[11px] font-semibold text-ink">{item.label}</span>
                      <button
                        onClick={() => handleToggle(b.id, item.key as any, (b as any)[item.key] ?? false)}
                        className={`relative inline-flex h-5 w-9 shrink-0 rounded-full transition-colors ${(b as any)[item.key] ?? false ? 'bg-success' : 'bg-muted/40'}`}
                        aria-label={`Toggle ${item.label}`}
                      >
                        <span className={`inline-block h-4 w-4 rounded-full bg-white shadow transform transition-transform translate-y-0.5 ${(b as any)[item.key] ?? false ? 'translate-x-4' : 'translate-x-0.5'}`} />
                      </button>
                    </div>
                  ))}
                  <div className="ml-auto flex items-center gap-1">
                    <button
                      onClick={() => setEditing(b)}
                      className="p-2 text-muted hover:text-ink hover:bg-page rounded-lg transition-colors"
                      aria-label="Edit banner"
                    >
                      <Pencil size={15} />
                    </button>
                    <button
                      onClick={() => handleDelete(b.id)}
                      className="p-2 text-danger hover:bg-danger/10 rounded-lg transition-colors"
                      aria-label="Delete banner"
                    >
                      <Trash2 size={15} />
                    </button>
                  </div>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}

      {(dialogOpen || editing) && (
        <BannerDialog
          open={dialogOpen || !!editing}
          onClose={() => { setDialogOpen(false); setEditing(null); }}
          onSave={handleSave}
          initial={editing ?? undefined}
        />
      )}
    </div>
  );
}
