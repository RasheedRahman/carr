import { useEffect, useState } from 'react';
import axios from 'axios';
import {
  Star,
  Car,
  Eye,
  CheckCircle,
  XCircle,
  RefreshCw,
  Plus,
  Pencil,
  X,
} from 'lucide-react';
import { isCompanyAdmin } from '../lib/auth';
import { useNavigate } from 'react-router-dom';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';
import RateCardEditor, { type RateCard } from '../components/RateCardEditor';
import { ChevronLeft, AlertTriangle } from 'lucide-react';

const API = 'http://localhost:8000';

const categories = [
  { value: 'bike', label: 'Bike' },
  { value: 'auto', label: 'Auto' },
  { value: 'mini', label: 'Mini' },
  { value: 'sedan', label: 'Sedan' },
  { value: 'suv', label: 'SUV' },
];

const emptyForm = {
  name: '',
  email: '',
  phone: '',
  password: '',
  vehicle_category: 'sedan',
  vehicle_number: '',
  license_number: '',
  company_id: '',
  is_active: true,
  approval_status: 'approved',
  commission_type: '',
  commission_value: 0,
};

export default function DriversPage() {
  const companyMode = isCompanyAdmin();
  const navigate = useNavigate();
  const [drivers, setDrivers] = useState<any[]>([]);
  const [companies, setCompanies] = useState<any[]>([]);
  const [search, setSearch] = useState('');
  const [category, setCategory] = useState('');
  const [approval, setApproval] = useState('');
  const [companyFilter, setCompanyFilter] = useState('');
  const [form, setForm] = useState<any>(null);
  const [busy, setBusy] = useState(false);
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [pages, setPages] = useState(1);
  const [pendingCount, setPendingCount] = useState(0);
  const [loading, setLoading] = useState(true);
  const [rates, setRates] = useState<RateCard | null>(null);
  const [ratesLoading, setRatesLoading] = useState(false);
  const [gateView, setGateView] = useState(false);
  const [photoUploading, setPhotoUploading] = useState(false);

  const load = () => {
    const url = companyMode ? `${API}/company/drivers` : `${API}/admin/drivers`;
    setLoading(true);
    const params: any = { page, limit: 15 };
    if (search) params.search = search;
    if (category) params.vehicle_category = category;
    if (!companyMode) {
      if (approval) params.approval_status = approval;
      if (companyFilter) params.company_id = companyFilter;
    }
    axios.get(url, { params }).then((r) => {
      const d = r.data;
      if (Array.isArray(d)) {
        setDrivers(d); setTotal(d.length); setPages(1);
      } else {
        setDrivers(d.items || []); setTotal(d.total ?? 0); setPages(d.pages ?? 1); setPage(d.page ?? page);
      }
    }).catch(() => {}).finally(() => setLoading(false));
    if (!companyMode) {
      axios.get(`${API}/admin/drivers`, { params: { approval_status: 'pending', limit: 1 } })
        .then((r) => setPendingCount(r.data?.total ?? 0))
        .catch(() => {});
      axios.get(`${API}/admin/companies`).then((r) => setCompanies(r.data)).catch(() => {});
    }
  };

  useEffect(() => {
    const t = setTimeout(() => { load(); }, 250);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [companyMode, page, search, category, approval, companyFilter]);

  const isEntryComplete = (card: any, key: string) => {
    const entry = card?.[key];
    return !!entry && ['base_fare', 'per_km', 'per_minute', 'surge_max'].every(
      (field) => Number(entry[field]) > 0
    );
  };

  const neededRateKeys = (category: string) =>
    category === 'bike' || category === 'auto'
      ? [`${category}_local`]
      : [`${category}_local`, `${category}_city_to_city`];

  const ratesCompleteFor = (category: string) => {
    if (!rates) return true;
    return neededRateKeys(category).every((key) => isEntryComplete(rates, key));
  };

  const categoryLabelFor = (category: string) =>
    categories.find((item) => item.value === category)?.label || category;

  const fetchRates = () => {
    setRatesLoading(true);
    axios
      .get(`${API}/company/rates`)
      .then((r) => setRates(r.data.rate_card || {}))
      .catch(() => {})
      .finally(() => setRatesLoading(false));
  };

  const openCreate = () => {
    setForm({ ...emptyForm });
    setGateView(false);
    if (companyMode && rates === null) fetchRates();
  };
  const openEdit = (driver: any) => {
    setGateView(false);
    setForm({
      ...emptyForm,
      ...driver,
      password: '',
      company_id: driver.company_id || '',
      commission_type: driver.commission_type || '',
      commission_value: driver.commission_value ?? 0,
    });
  };

  const pickPhoto = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setPhotoUploading(true);
    try {
      const fd = new FormData();
      fd.append('file', file);
      const res = await axios.post(`${API}/files/image`, fd, {
        headers: { 'Content-Type': 'multipart/form-data' },
      });
      setForm({ ...form, profile_picture_url: res.data.url });
    } catch {
      alert('Photo upload failed.');
    } finally {
      setPhotoUploading(false);
    }
  };

  const save = async () => {
    if (companyMode && !form.id && form.vehicle_category && !ratesCompleteFor(form.vehicle_category)) {
      setGateView(true);
      return;
    }
    if (!form.id && !form.profile_picture_url) {
      alert('Profile photo is required.');
      return;
    }
    if (!form.name || !form.email || !form.phone) {
      alert('Name, email and phone are required.');
      return;
    }
    if (!form.id && !form.password) {
      alert('A temporary password is required.');
      return;
    }
    setBusy(true);
    try {
      if (companyMode) {
        const payload = {
          name: form.name,
          email: form.email,
          phone: form.phone,
          password: form.password || undefined,
          vehicle_category: form.vehicle_category,
          vehicle_number: form.vehicle_number,
          license_number: form.license_number,
          is_active: form.is_active,
          profile_picture_url: form.profile_picture_url || undefined,
          commission_type: form.commission_type || '',
          commission_value:
            form.commission_type && form.commission_type !== 'none'
              ? form.commission_value
              : null,
        };
        if (form.id) {
          await axios.patch(`${API}/company/drivers/${form.id}`, payload);
        } else {
          await axios.post(`${API}/company/drivers`, payload);
        }
      } else {
        const payload = {
          ...form,
          company_id: form.company_id || null,
          password: form.password || undefined,
          commission_type: form.commission_type || '',
          commission_value:
            form.commission_type && form.commission_type !== 'none'
              ? form.commission_value
              : null,
        };
        if (form.id) {
          await axios.patch(`${API}/admin/drivers/${form.id}`, payload);
        } else {
          await axios.post(`${API}/admin/drivers`, payload);
        }
      }
      setForm(null);
      load();
    } catch (err: any) {
      alert(err?.response?.data?.detail || 'Could not save driver.');
    } finally {
      setBusy(false);
    }
  };

  const saveGateRates = async () => {
    if (!rates) return;
    setBusy(true);
    try {
      await axios.patch(`${API}/company/rates`, { rate_card: rates });
      setGateView(false);
    } catch (err: any) {
      alert(err?.response?.data?.detail || 'Could not save company rates.');
    } finally {
      setBusy(false);
    }
  };

  const setApprovalStatus = async (driver: any, status: 'approved' | 'rejected') => {
    setBusy(true);
    try {
      await axios.post(`${API}/admin/drivers/${driver.id}/approval`, {
        status,
        reason: status === 'rejected' ? 'Rejected by admin' : null,
      });
      load();
    } catch {
      alert('Could not update approval.');
    } finally {
      setBusy(false);
    }
  };

  const toggleActive = async (driver: any) => {
    setBusy(true);
    try {
      const url = companyMode
        ? `${API}/company/drivers/${driver.id}`
        : `${API}/admin/drivers/${driver.id}`;
      await axios.patch(url, { is_active: !driver.is_active });
      load();
    } catch {
      alert('Could not update driver status.');
    } finally {
      setBusy(false);
    }
  };


  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-3xl font-extrabold text-ink tracking-tight">Drivers</h2>
          <p className="text-muted mt-1">
            {companyMode
              ? 'Create driver credentials and manage your fleet.'
              : 'Manage company and independent drivers, approvals and commission.'}
          </p>
        </div>
        <div className="flex gap-3">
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
            <Plus size={16} /> Add driver
          </button>
        </div>
      </div>

      {!companyMode && pendingCount > 0 && (
        <div className="bg-warning/10 border border-warning/30 rounded-2xl px-5 py-4 text-sm font-semibold text-warning">
          {pendingCount} independent driver{pendingCount > 1 ? 's' : ''} waiting for approval.
        </div>
      )}

      <div className="flex flex-wrap gap-3">
        <input
          value={search}
          onChange={(e) => { setSearch(e.target.value); setPage(1); }}
          placeholder="Search drivers..."
          className="px-4 py-2.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent w-64"
        />
        <select
          value={category}
          onChange={(e) => { setCategory(e.target.value); setPage(1); }}
          className="px-4 py-2.5 rounded-xl border border-line bg-card text-sm text-ink focus:outline-none focus:border-accent"
        >
          <option value="">All categories</option>
          {categories.map((item) => (
            <option key={item.value} value={item.value}>
              {item.label}
            </option>
          ))}
        </select>
        {!companyMode && (
          <>
            <select
              value={approval}
              onChange={(e) => { setApproval(e.target.value); setPage(1); }}
              className="px-4 py-2.5 rounded-xl border border-line bg-card text-sm text-ink focus:outline-none focus:border-accent"
            >
              <option value="">All approvals</option>
              <option value="pending">Pending</option>
              <option value="approved">Approved</option>
              <option value="rejected">Rejected</option>
            </select>
            <select
              value={companyFilter}
              onChange={(e) => { setCompanyFilter(e.target.value); setPage(1); }}
              className="px-4 py-2.5 rounded-xl border border-line bg-card text-sm text-ink focus:outline-none focus:border-accent"
            >
              <option value="">All companies</option>
              {companies.map((company) => (
                <option key={company.id} value={company.id}>
                  {company.name}
                </option>
              ))}
            </select>
          </>
        )}
      </div>

      {!loading && drivers.length === 0 && (
        <div className="bg-card rounded-3xl p-12 text-center text-muted border border-line">
          No drivers found.
        </div>
      )}

      <div
        className={`bg-card rounded-3xl shadow-sm border border-line overflow-hidden overflow-x-auto transition-opacity duration-150 ${
          loading && drivers.length > 0 ? 'opacity-60 pointer-events-none' : ''
        }`}
      >
        <table className="w-full text-sm min-w-[1000px]">
          <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
            <tr>
              <th className="text-left px-6 py-4">Driver</th>
              <th className="text-left px-6 py-4">Contact</th>
              <th className="text-left px-6 py-4">Vehicle</th>
              {!companyMode && <th className="text-left px-6 py-4">Company</th>}
              <th className="text-left px-6 py-4">Rating</th>
              <th className="text-left px-6 py-4">Earnings</th>
              <th className="text-left px-6 py-4">Status</th>
              <th className="text-left px-6 py-4">Actions</th>
            </tr>
          </thead>
          <tbody>
            {loading && drivers.length === 0 && <SkeletonRows rows={6} cols={7} />}
            {drivers.map((driver) => (
              <tr
                key={driver.id}
                className="border-t border-line hover:bg-page/40 transition-colors align-top"
              >
                <td className="px-6 py-5">
                  <div className="flex items-center gap-3">
                    <div className="w-10 h-10 rounded-full bg-gradient-brand text-white flex items-center justify-center font-extrabold text-sm overflow-hidden">
                      {driver.profile_picture_url ? (
                        <img
                          src={driver.profile_picture_url}
                          alt={driver.name}
                          className="h-full w-full object-cover"
                        />
                      ) : (
                        driver.name[0]
                      )}
                    </div>
                    <div>
                      <div className="font-bold text-ink">{driver.name}</div>
                      <div className="text-xs text-muted">ID: …{driver.id.slice(-6)}</div>
                    </div>
                  </div>
                </td>
                <td className="px-6 py-5">
                  <div className="text-muted">{driver.email}</div>
                  <div className="text-xs text-muted mt-1">{driver.phone}</div>
                </td>
                <td className="px-6 py-5">
                  <div className="flex items-center gap-2 text-ink font-semibold">
                    <Car size={14} className="text-brand" />
                    <span className="capitalize">{driver.vehicle_category}</span>
                  </div>
                  <div className="text-xs text-muted mt-1">{driver.vehicle_number}</div>
                </td>
                {!companyMode && (
                  <td className="px-6 py-5 text-muted">
                    {driver.company_name || 'Independent'}
                  </td>
                )}
                <td className="px-6 py-5">
                  <span className="flex items-center gap-1.5 font-extrabold text-ink">
                    <Star size={13} className="text-warning fill-warning" />
                    {driver.rating}
                    <span className="text-xs font-medium text-muted">
                      ({driver.total_rides || 0})
                    </span>
                  </span>
                </td>
                <td className="px-6 py-5 font-extrabold text-ink">
                  ₹{(driver.total_earnings || 0).toLocaleString()}
                </td>
                <td className="px-6 py-5">
                  <span
                    className={`inline-flex px-3 py-1 rounded-full text-[10px] font-extrabold uppercase tracking-wide ${
                      driver.approval_status === 'approved'
                        ? 'bg-success/10 text-success'
                        : driver.approval_status === 'pending'
                        ? 'bg-warning/10 text-warning'
                        : 'bg-danger/10 text-danger'
                    }`}
                  >
                    {driver.approval_status}
                  </span>
                  <div className="text-[11px] text-muted mt-1.5">
                    {driver.is_available ? 'Online' : 'Offline'} ·{' '}
                    {driver.is_active ? 'Active' : 'Suspended'}
                  </div>
                </td>
                <td className="px-6 py-5">
                  <div className="flex flex-wrap gap-1.5">
                    <button
                      onClick={() => navigate(`/drivers/${driver.id}`)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover transition-colors"
                    >
                      <Eye size={13} /> View
                    </button>
                    <button
                      onClick={() => openEdit(driver)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-line text-xs font-bold text-ink hover:border-accent"
                    >
                      <Pencil size={12} /> Edit
                    </button>
                    {!companyMode && driver.approval_status !== 'approved' && (
                      <button
                        disabled={busy}
                        onClick={() => setApprovalStatus(driver, 'approved')}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-success text-white text-xs font-bold hover:opacity-90 disabled:opacity-50"
                      >
                        <CheckCircle size={12} /> Approve
                      </button>
                    )}
                    {!companyMode && driver.approval_status === 'pending' && (
                      <button
                        disabled={busy}
                        onClick={() => setApprovalStatus(driver, 'rejected')}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-danger text-white text-xs font-bold hover:opacity-90 disabled:opacity-50"
                      >
                        <XCircle size={12} /> Reject
                      </button>
                    )}
                    <button
                      disabled={busy}
                      onClick={() => toggleActive(driver)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-page text-ink text-xs font-bold hover:bg-line disabled:opacity-50"
                    >
                      {driver.is_active ? 'Suspend' : 'Activate'}
                    </button>
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        <Pagination page={page} pages={pages} total={total} limit={15} onChange={setPage} />
      </div>

      {form && (
        <div
          className="fixed inset-0 bg-black/50 backdrop-blur-sm z-50 flex items-center justify-center p-6"
          onClick={() => setForm(null)}
        >
          <div
            className="bg-card rounded-3xl shadow-2xl w-full max-w-2xl p-8 max-h-[90vh] overflow-y-auto no-scrollbar"
            onClick={(e) => e.stopPropagation()}
          >
            {gateView ? (
              <>
                <div className="flex items-start justify-between mb-6">
                  <div>
                    <button
                      onClick={() => setGateView(false)}
                      className="inline-flex items-center gap-1 text-xs font-bold text-muted hover:text-ink"
                    >
                      <ChevronLeft size={14} /> Back to driver form
                    </button>
                    <h3 className="text-2xl font-extrabold text-ink mt-3">
                      Set {categoryLabelFor(form.vehicle_category)} rates first
                    </h3>
                    <p className="text-xs text-muted mt-1">
                      {form.vehicle_category === 'bike' ||
                      form.vehicle_category === 'auto'
                        ? 'Bike and auto are local-only. Complete the Local card to continue.'
                        : 'Both Local and City to City entries are required for car categories.'}
                    </p>
                  </div>
                  <button onClick={() => setForm(null)} className="text-muted hover:text-ink">
                    <X size={20} />
                  </button>
                </div>
                <RateCardEditor
                  value={rates || {}}
                  onChange={(next) => setRates(next)}
                  onlyCategories={[form.vehicle_category]}
                />
                <div className="flex gap-3 mt-8">
                  <button
                    onClick={() => setGateView(false)}
                    className="px-4 py-2.5 rounded-xl border border-line text-sm font-bold text-muted hover:text-ink"
                  >
                    Back
                  </button>
                  <button
                    disabled={busy}
                    onClick={saveGateRates}
                    className="px-5 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90 disabled:opacity-60"
                  >
                    {busy ? 'Saving...' : 'Save rates'}
                  </button>
                </div>
              </>
            ) : (
              <>
            <div className="flex items-start justify-between mb-6">
              <div>
                <h3 className="text-2xl font-extrabold text-ink">
                  {form.id ? 'Edit driver' : 'Add driver'}
                </h3>
                <p className="text-xs text-muted mt-1">
                  {companyMode
                    ? 'New drivers need Carr approval before they can receive bookings.'
                    : 'Drivers created here need Carr approval before they can receive bookings.'}
                </p>
              </div>
              <button onClick={() => setForm(null)} className="text-muted hover:text-ink">
                <X size={20} />
              </button>
            </div>

            <div className="flex items-center gap-5 mb-6 rounded-2xl border border-line bg-page p-4">
              <div className="w-20 h-20 rounded-2xl overflow-hidden bg-gradient-brand flex items-center justify-center text-white text-2xl font-extrabold shrink-0">
                {form.profile_picture_url ? (
                  <img
                    src={form.profile_picture_url}
                    alt={form.name || 'Driver'}
                    className="w-full h-full object-cover"
                  />
                ) : (
                  ((form.name || '').trim()[0] || 'D').toUpperCase()
                )}
              </div>
              <div className="min-w-0">
                <label className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-line bg-card text-xs font-bold text-ink hover:border-accent cursor-pointer transition-colors">
                  {photoUploading ? 'Uploading…' : 'Upload photo'}
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={pickPhoto}
                    disabled={photoUploading}
                  />
                </label>
                <p className="text-[11px] text-muted mt-1.5">
                  Required for new drivers. A clear face photo helps passengers and ops verify drivers.
                </p>
              </div>
            </div>

            <div className="grid grid-cols-2 gap-4">
              {[
                { key: 'name', label: 'Name' },
                { key: 'email', label: 'Email' },
                { key: 'phone', label: 'Phone' },
                { key: 'vehicle_number', label: 'Vehicle number' },
                { key: 'license_number', label: 'License number' },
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
                {form.id ? 'New password (optional)' : 'Temporary password'}
                <input
                  type="password"
                  value={form.password || ''}
                  onChange={(e) => setForm({ ...form, password: e.target.value })}
                  className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                />
              </label>
              <label className="text-sm font-medium text-ink">
                Vehicle category
                <select
                  value={form.vehicle_category}
                  onChange={(e) =>
                    setForm({ ...form, vehicle_category: e.target.value })
                  }
                  className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                >
                  {categories.map((item) => (
                    <option key={item.value} value={item.value}>
                      {item.label}
                    </option>
                  ))}
                </select>
              </label>
              {companyMode &&
                !form.id &&
                form.vehicle_category &&
                rates !== null &&
                !ratesCompleteFor(form.vehicle_category) && (
                  <div className="col-span-2">
                    <div className="rounded-2xl border border-warning/30 bg-warning/10 px-4 py-3 text-xs text-warning font-semibold flex items-start gap-2">
                      <AlertTriangle size={15} className="mt-0.5 shrink-0" />
                      <div>
                        Your company hasn’t saved{' '}
                        <span className="font-extrabold">
                          {categoryLabelFor(form.vehicle_category)}
                        </span>{' '}
                        rates yet — drivers on this category can’t be booked.
                        <button
                          onClick={() => setGateView(true)}
                          className="mt-1.5 block font-extrabold text-brand underline underline-offset-2 hover:text-ink"
                        >
                          Set {categoryLabelFor(form.vehicle_category)} rates now
                        </button>
                      </div>
                    </div>
                  </div>
                )}
              {!companyMode && (
                <>
                  <label className="text-sm font-medium text-ink">
                    Company
                    <select
                      value={form.company_id || ''}
                      onChange={(e) =>
                        setForm({ ...form, company_id: e.target.value })
                      }
                      className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                    >
                      <option value="">Independent</option>
                      {companies.map((company) => (
                        <option key={company.id} value={company.id}>
                          {company.name}
                        </option>
                      ))}
                    </select>
                  </label>
                  <label className="text-sm font-medium text-ink">
                    Approval status
                    <select
                      value={form.approval_status}
                      onChange={(e) =>
                        setForm({ ...form, approval_status: e.target.value })
                      }
                      className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                    >
                      <option value="approved">Approved</option>
                      <option value="pending">Pending</option>
                      <option value="rejected">Rejected</option>
                    </select>
                  </label>
                </>
              )}
              <label className="text-sm font-medium text-ink">
                Commission override
                <select
                  value={form.commission_type || ''}
                  onChange={(e) =>
                    setForm({ ...form, commission_type: e.target.value })
                  }
                  className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                >
                  <option value="">Inherit</option>
                  <option value="percent">Percent</option>
                  <option value="fixed">Fixed ₹/ride</option>
                  <option value="none">None</option>
                </select>
              </label>
              {form.commission_type && form.commission_type !== 'none' && (
                <label className="text-sm font-medium text-ink">
                  Commission value
                  <input
                    type="number"
                    min="0"
                    step="0.01"
                    value={form.commission_value ?? 0}
                    onChange={(e) =>
                      setForm({
                        ...form,
                        commission_value: parseFloat(e.target.value) || 0,
                      })
                    }
                    className="mt-1 w-full rounded-xl border border-line bg-page px-3 py-2.5 text-sm focus:outline-none focus:border-accent"
                  />
                </label>
              )}
            </div>

            <label className="flex items-center gap-2 text-sm font-semibold text-ink mt-5">
              <input
                type="checkbox"
                checked={form.is_active}
                onChange={(e) => setForm({ ...form, is_active: e.target.checked })}
                className="w-4 h-4 accent-[var(--color-accent)]"
              />
              Account active (suspended drivers cannot log in)
            </label>

            <div className="flex gap-3 mt-8">
              <button
                onClick={() => setForm(null)}
                className="px-4 py-2.5 rounded-xl border border-line text-sm font-bold text-muted hover:text-ink"
              >
                Cancel
              </button>
              <button
                disabled={busy}
                onClick={save}
                className="px-5 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90 disabled:opacity-60"
              >
                {busy ? 'Saving...' : form.id ? 'Save changes' : 'Create driver'}
              </button>
            </div>
              </>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
