import { useState } from 'react';
import axios from 'axios';
import { Upload, Loader2 } from 'lucide-react';

const API = 'http://localhost:8000';

export default function BannerDialog({ open, onClose, onSave, initial }: { open: boolean; onClose: () => void; onSave: (data: any) => void; initial?: any }) {
  const [form, setForm] = useState({ title: initial?.title || '', subtitle: initial?.subtitle || '', image_url: initial?.image_url || '', show_to_customers: initial?.show_to_customers ?? true, show_to_drivers: initial?.show_to_drivers ?? true, order: initial?.order ?? 0 });
  const [uploading, setUploading] = useState(false);

  if (!open) return null;

  const canSave = form.title.trim().length > 0 || (form.subtitle ?? '').trim().length > 0 || !!form.image_url;

  const handleFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setUploading(true);
    try {
      const fd = new FormData();
      fd.append('file', file);
      const res = await axios.post(`${API}/admin/upload`, fd, { headers: { 'Content-Type': 'multipart/form-data' } });
      setForm((f) => ({ ...f, image_url: res.data.url }));
    } catch {
      alert('Image upload failed');
    } finally {
      setUploading(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-sm flex items-center justify-center p-4" onClick={onClose}>
      <div className="bg-card rounded-3xl shadow-2xl w-full max-w-md max-h-[90vh] overflow-y-auto p-6 border border-line" onClick={e => e.stopPropagation()}>
        <div className="flex items-center justify-between mb-4">
          <h3 className="font-extrabold text-xl text-ink">{initial ? 'Edit Banner' : 'Add Banner'}</h3>
          <button onClick={onClose} className="text-muted hover:text-ink text-xl">×</button>
        </div>
        <div className="space-y-4">
          <div>
            <label className="block text-sm font-semibold text-ink mb-1.5">Title</label>
            <input value={form.title} onChange={e => setForm({ ...form, title: e.target.value })} placeholder="Flat 20% off your next ride" className="w-full rounded-xl border border-line px-3 py-2.5 bg-page text-sm focus:outline-none focus:border-accent" />
          </div>
          <div>
            <label className="block text-sm font-semibold text-ink mb-1.5">Subtitle</label>
            <input value={form.subtitle || ''} onChange={e => setForm({ ...form, subtitle: e.target.value })} placeholder="Valid this weekend only" className="w-full rounded-xl border border-line px-3 py-2.5 bg-page text-sm focus:outline-none focus:border-accent" />
          </div>
          <div>
            <label className="block text-sm font-semibold text-ink mb-1.5">Banner image</label>
            <label className="flex items-center gap-2 px-3 py-2.5 rounded-xl border border-line bg-page cursor-pointer hover:bg-card text-sm text-muted">
              {uploading ? <Loader2 size={16} className="animate-spin" /> : <Upload size={16} />}
              <span>{uploading ? 'Uploading...' : form.image_url ? 'Change image' : 'Upload image'}</span>
              <input type="file" accept="image/*" onChange={handleFile} className="hidden" />
            </label>
            {form.image_url && <img src={form.image_url} alt="Preview" className="mt-2 w-full h-32 rounded-xl object-cover border border-line" />}
          </div>
          {[
            { key: 'show_to_customers', label: 'Show in Customer app', hint: 'Visible on the customer home screen' },
            { key: 'show_to_drivers', label: 'Show in Driver app', hint: 'Visible on the driver home screen' },
          ].map((item) => (
            <div key={item.key} className="flex items-center justify-between rounded-2xl border border-line bg-page px-4 py-3">
              <div>
                <p className="text-sm font-semibold text-ink">{item.label}</p>
                <p className="text-[11px] text-muted">{item.hint}</p>
              </div>
              <button
                type="button"
                role="switch"
                aria-checked={(form as any)[item.key]}
                onClick={() => setForm({ ...form, [item.key]: !(form as any)[item.key] } as any)}
                className={`relative inline-flex h-6 w-11 shrink-0 rounded-full transition-colors ${(form as any)[item.key] ? 'bg-success' : 'bg-muted/40'}`}
              >
                <span className={`inline-block h-5 w-5 rounded-full bg-white shadow transform transition-transform mt-0.5 ${(form as any)[item.key] ? 'translate-x-5' : 'translate-x-0.5'}`} />
              </button>
            </div>
          ))}
        </div>
        <button onClick={() => { onSave(form); onClose(); }} disabled={uploading || !canSave} className="mt-6 w-full rounded-xl bg-brand text-white font-bold py-2.5 hover:opacity-90 disabled:opacity-50">
          {initial ? 'Save changes' : 'Add Banner'}
        </button>
      </div>
    </div>
  );
}
