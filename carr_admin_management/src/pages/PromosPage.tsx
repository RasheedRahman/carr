import { useEffect, useState } from 'react';
import axios from 'axios';
import { Search, Plus, Trash2 } from 'lucide-react';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';
import { formatDateTime } from '../lib/datetime';

const emptyForm = { code: '', type: 'percent', value: 10, min_fare: 0, max_discount: 0, usage_limit: 0, per_user_limit: 1, expires_at: '', active: true };

export default function PromosPage() {
  const [promos, setPromos] = useState<any[]>([]);
  const [form, setForm] = useState(emptyForm);
  const [search, setSearch] = useState('');
  const [error, setError] = useState('');
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [loading, setLoading] = useState(true);

  const load = () => {
    setLoading(true);
    return axios
      .get('/admin/promos', { params: { search: search || undefined, page, limit: 15 } })
      .then((r) => {
        const d = r.data;
        if (Array.isArray(d)) {
          setPromos(d); setTotal(d.length); setPages(1);
        } else {
          setPromos(d.items || []); setTotal(d.total ?? 0); setPages(d.pages ?? 1); setPage(d.page ?? page);
        }
      })
      .catch(() => {})
      .finally(() => setLoading(false));
  };

  useEffect(() => {
    const t = setTimeout(() => { load(); }, 250);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [search, page]);

  const save = async () => {
    setError('');
    if (!form.code.trim()) {
      setError('Promo code is required');
      return;
    }
    try {
      await axios.post('/admin/promos', {
        ...form,
        code: form.code.trim().toUpperCase(),
        expires_at: form.expires_at ? new Date(form.expires_at).toISOString() : null,
      });
      setForm(emptyForm);
      load();
    } catch (e: any) {
      setError(e?.response?.data?.detail || 'Could not save promo code');
    }
  };

  const remove = async (id: string) => {
    await axios.delete(`/admin/promos/${id}`).catch(() => {});
    load();
  };

  return (
    <div className="space-y-6">
      <div>
        <h2 className="text-3xl font-extrabold text-ink tracking-tight">Promo Codes</h2>
        <p className="text-muted mt-1">Create and manage discount codes with editable fields</p>
      </div>
      <div className="bg-card rounded-3xl shadow-sm border border-line p-6 space-y-4">
        <div className="grid grid-cols-1 md:grid-cols-4 gap-3">
          <input placeholder="Code" value={form.code} onChange={e => setForm({...form, code: e.target.value})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <select value={form.type} onChange={e => setForm({...form, type: e.target.value})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm"><option>percent</option><option>flat</option></select>
          <input type="number" placeholder="Value" value={form.value} onChange={e => setForm({...form, value: Number(e.target.value)})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <button onClick={save} className="px-4 py-2 rounded-xl bg-brand text-white font-extrabold shadow-lg shadow-brand/20"><Plus size={16} className="inline mr-1"/> Save</button>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-6 gap-3">
          <input type="number" placeholder="Min fare" value={form.min_fare} onChange={e => setForm({...form, min_fare: Number(e.target.value)})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <input type="number" placeholder="Max discount" value={form.max_discount} onChange={e => setForm({...form, max_discount: Number(e.target.value)})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <input type="number" placeholder="Usage limit" value={form.usage_limit} onChange={e => setForm({...form, usage_limit: Number(e.target.value)})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <input type="number" placeholder="Per user limit" value={form.per_user_limit} onChange={e => setForm({...form, per_user_limit: Number(e.target.value)})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <input type="date" placeholder="Expires" value={form.expires_at} onChange={e => setForm({...form, expires_at: e.target.value})} className="px-3 py-2 rounded-xl border border-line bg-page text-sm" />
          <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={form.active} onChange={e => setForm({...form, active: e.target.checked})} /> Active</label>
        </div>
        {error && <p className="text-sm text-red-500">{error}</p>}
      </div>
      <div
        className={`bg-card rounded-3xl shadow-sm border border-line overflow-hidden transition-opacity duration-150 ${
          loading && promos.length > 0 ? 'opacity-60 pointer-events-none' : ''
        }`}
      >
        <div className="px-6 py-4 border-b border-line">
          <div className="flex items-center gap-2 max-w-sm px-3 py-2 rounded-xl border border-line bg-page">
            <Search size={16} className="text-muted" />
            <input value={search} onChange={e => { setSearch(e.target.value); setPage(1); }} placeholder="Search codes" className="bg-transparent outline-none text-sm w-full" />
          </div>
        </div>
        <table className="w-full text-sm"><thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase"><tr><th className="px-6 py-3 text-left">Code</th><th>Type</th><th>Value</th><th>Active</th><th>Expires</th><th className="text-right px-6">Actions</th></tr></thead><tbody>
          {loading && promos.length === 0 && <SkeletonRows rows={5} cols={6} />}
          {promos.map((p: any) => (
            <tr key={p.id} className="border-t border-line"><td className="px-6 py-3 font-bold">{p.code}</td><td>{p.type}</td><td>₹{p.value}</td><td>{p.active ? 'Yes' : 'No'}</td><td>{formatDateTime(p.expires_at, { year: 'numeric', month: 'short', day: 'numeric', hour: undefined, minute: undefined })}</td><td className="text-right px-6"><button onClick={() => remove(p.id)} className="p-2 rounded-lg hover:bg-red-50 text-red-500"><Trash2 size={16} /></button></td></tr>
          ))}
        </tbody></table>
        <Pagination page={page} pages={pages} total={total} limit={15} onChange={setPage} />
      </div>
    </div>
  );
}
