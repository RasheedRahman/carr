import { useEffect, useState } from 'react';
import axios from 'axios';
import { Building2, Mail, Pencil, Plus, RefreshCw, X, Eye } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';

const API = 'http://localhost:8000';

const emptyForm = {
  name: '',
  code: '',
  contact_email: '',
  contact_phone: '',
  address: '',
  admin_name: '',
  admin_email: '',
  admin_password: '',
  is_active: true,
  commission_type: 'percent',
  commission_value: 10,
};

export default function CompaniesPage() {
  const navigate = useNavigate();
  const [companies, setCompanies] = useState<any[]>([]);
  const [search, setSearch] = useState('');
  const [form, setForm] = useState<any>(null);
  const [saving, setSaving] = useState(false);
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [loading, setLoading] = useState(true);

  const load = () => {
    setLoading(true);
    axios
      .get(`${API}/admin/companies`, {
        params: { search: search || undefined, page, limit: 15 },
      })
      .then((r) => {
        const d = r.data;
        if (Array.isArray(d)) {
          setCompanies(d); setTotal(d.length); setPages(1);
        } else {
          setCompanies(d.items || []); setTotal(d.total ?? 0); setPages(d.pages ?? 1); setPage(d.page ?? page);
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

  const openCreate = () => setForm({ ...emptyForm });
  const openEdit = (company: any) =>
    setForm({
      ...emptyForm,
      ...company,
      admin_email: company.admin_email || '',
      admin_password: '',
      contact_email: company.contact_email || '',
      contact_phone: company.contact_phone || '',
      address: company.address || '',
    });

  const save = async () => {
    if (!form.name.trim() || !form.code.trim()) {
      alert('Company name and code are required.');
      return;
    }
    if (!form.id && (!form.admin_email || !form.admin_password)) {
      alert('Company admin email and password are required.');
      return;
    }
    setSaving(true);
    try {
      const payload = {
        name: form.name,
        code: form.code,
        contact_email: form.contact_email || null,
        contact_phone: form.contact_phone || null,
        address: form.address || null,
        admin_name: form.admin_name || null,
        admin_email: form.admin_email || null,
        admin_password: form.admin_password || null,
        is_active: form.is_active,
        commission_type: form.commission_type,
        commission_value: form.commission_value,
      };
      if (form.id) {
        await axios.patch(`${API}/admin/companies/${form.id}`, payload);
      } else {
        await axios.post(`${API}/admin/companies`, payload);
      }
      setForm(null);
      if (page !== 1 && !form.id) setPage(1); else load();
    } catch (err: any) {
      alert(err?.response?.data?.detail || 'Could not save company.');
    } finally {
      setSaving(false);
    }
  };


  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Companies</h2>
          <p className="text-muted mt-1">
            Agencies with their own company admin, drivers and rate card.
          </p>
        </div>
        <div className="flex gap-3">
          <input
            value={search}
            onChange={(e) => { setSearch(e.target.value); setPage(1); }}
            placeholder="Search companies..."
            className="px-4 py-2.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent w-64"
          />
          <button
            onClick={load}
            className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl border border-line bg-card text-sm font-bold text-ink hover:border-accent"
          >
            <RefreshCw size={15} /> Refresh
          </button>
          <button
            onClick={openCreate}
            className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90"
          >
            <Plus size={16} /> New company
          </button>
        </div>
      </div>

      {!loading && companies.length === 0 ? (
        <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          No companies yet. Create one to onboard a fleet partner.
        </div>
      ) : (
        <div
          className={`bg-card rounded-3xl shadow-sm border border-line overflow-hidden overflow-x-auto transition-opacity duration-150 ${
            loading && companies.length > 0 ? 'opacity-60 pointer-events-none' : ''
          }`}
        >
          <table className="w-full text-sm min-w-[900px]">
            <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
              <tr>
                <th className="text-left px-6 py-4">Company</th>
                <th className="text-left px-6 py-4">Admin</th>
                <th className="text-left px-6 py-4">Contact</th>
                <th className="text-left px-6 py-4">Drivers</th>
                <th className="text-left px-6 py-4">Commission</th>
                <th className="text-left px-6 py-4">Status</th>
                <th className="text-left px-6 py-4">View</th>
                <th className="text-left px-6 py-4">Edit</th>
              </tr>
            </thead>
            <tbody>
              {loading && companies.length === 0 && <SkeletonRows rows={5} cols={8} />}
              {companies.map((company) => (
                <tr
                  key={company.id}
                  className="border-t border-line hover:bg-page/40 transition-colors"
                >
                  <td className="px-6 py-5">
                    <div className="flex items-center gap-3">
                      <div className="w-10 h-10 rounded-xl bg-gradient-brand text-white flex items-center justify-center">
                        <Building2 size={18} />
                      </div>
                      <div>
                        <div className="font-bold text-ink">{company.name}</div>
                        <div className="text-xs text-muted font-semibold uppercase tracking-wider">
                          {company.code}
                        </div>
                      </div>
                    </div>
                  </td>
                  <td className="px-6 py-5 text-muted">
                    <div className="flex items-center gap-2">
                      <Mail size={14} className="text-brand" />
                      {company.admin_email || 'No admin account'}
                    </div>
                  </td>
                  <td className="px-6 py-5 text-muted">
                    {company.contact_phone || company.contact_email || '—'}
                  </td>
                  <td className="px-6 py-5 font-extrabold text-ink">
                    {company.drivers_count}
                  </td>
                  <td className="px-6 py-5 font-extrabold text-ink">
                    {company.commission_type === 'none'
                      ? 'None'
                      : company.commission_type === 'fixed'
                      ? `₹${company.commission_value}/ride`
                      : `${company.commission_value}%`}
                  </td>
                  <td className="px-6 py-5">
                    <span
                      className={`inline-flex px-3 py-1 rounded-full text-xs font-extrabold ${
                        company.is_active
                          ? 'bg-success/10 text-success'
                          : 'bg-danger/10 text-danger'
                      }`}
                    >
                      {company.is_active ? 'Active' : 'Inactive'}
                    </span>
                  </td>
                  <td className="px-6 py-5">
                    <button
                      onClick={() => navigate(`/companies/${company.id}`)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover transition-colors"
                    >
                      <Eye size={13} /> View
                    </button>
                  </td>
                  <td className="px-6 py-5">
                    <button
                      onClick={() => openEdit(company)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-line text-xs font-bold text-ink hover:border-accent"
                    >
                      <Pencil size={12} /> Edit
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <Pagination page={page} pages={pages} total={total} limit={15} onChange={setPage} />
        </div>
      )}

      {form && (
        <div
          className="fixed inset-0 bg-black/50 backdrop-blur-sm z-50 flex items-center justify-center p-6"
          onClick={() => setForm(null)}
        >
          <div
            className="bg-card rounded-3xl shadow-2xl w-full max-w-2xl p-8 max-h-[90vh] overflow-y-auto no-scrollbar"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="flex items-start justify-between mb-6">
              <div>
                <h3 className="text-2xl font-extrabold text-ink">
                  {form.id ? 'Edit company' : 'New company'}
                </h3>
                <p className="text-xs text-muted mt-1">
                  Company admins manage only their own fleet.
                </p>
              </div>
              <button onClick={() => setForm(null)} className="text-muted hover:text-ink">
                <X size={20} />
              </button>
            </div>

            <div className="grid grid-cols-2 gap-4">
              {[
                { key: 'name', label: 'Company name' },
                { key: 'code', label: 'Company code' },
                { key: 'contact_email', label: 'Contact email' },
                { key: 'contact_phone', label: 'Contact phone' },
                { key: 'address', label: 'Address' },
                { key: 'admin_name', label: 'Company admin name' },
                { key: 'admin_email', label: 'Company admin email' },
              ].map((field) => (
                <label key={field.key} className="text-sm font-medium text-ink">
                  {field.label}
                  <input
                    value={form[field.key] || ''}
                    onChange={(e) => setForm({ ...form, [field.key]: e.target.value })}
                    className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                  />
                </label>
              ))}
              <label className="text-sm font-medium text-ink">
                {form.id ? 'New admin password (optional)' : 'Admin password'}
                <input
                  type="password"
                  value={form.admin_password || ''}
                  onChange={(e) => setForm({ ...form, admin_password: e.target.value })}
                  className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                />
              </label>
              <label className="text-sm font-medium text-ink">
                Commission type
                <select
                  value={form.commission_type}
                  onChange={(e) =>
                    setForm({ ...form, commission_type: e.target.value })
                  }
                  className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                >
                  <option value="percent">Percent of fare</option>
                  <option value="fixed">Fixed ₹ per ride</option>
                  <option value="none">None</option>
                </select>
              </label>
              <label className="text-sm font-medium text-ink">
                Commission value
                <input
                  type="number"
                  min="0"
                  step="0.01"
                  value={form.commission_value}
                  onChange={(e) =>
                    setForm({ ...form, commission_value: parseFloat(e.target.value) || 0 })
                  }
                  className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                />
              </label>
            </div>

            <div className="flex items-center gap-6 mt-5">
              <label className="flex items-center gap-2 text-sm font-semibold text-ink">
                <input
                  type="checkbox"
                  checked={form.is_active}
                  onChange={(e) => setForm({ ...form, is_active: e.target.checked })}
                  className="w-4 h-4 accent-[var(--color-accent)]"
                />
                Company active
              </label>
            </div>

            <div className="flex gap-3 mt-8">
              <button
                onClick={() => setForm(null)}
                className="px-4 py-2.5 rounded-xl border border-line text-sm font-bold text-muted hover:text-ink"
              >
                Cancel
              </button>
              <button
                disabled={saving}
                onClick={save}
                className="px-5 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90 disabled:opacity-60"
              >
                {saving ? 'Saving...' : form.id ? 'Save changes' : 'Create company'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
