import { useEffect, useState } from 'react';
import axios from 'axios';
import { Building2, Percent, Save } from 'lucide-react';
import { isCompanyAdmin } from '../lib/auth';
import Pagination from '../components/Pagination';
import SkeletonRows from '../components/SkeletonRows';

const API = 'http://localhost:8000';

const types = [
  { value: 'percent', label: 'Percent of fare' },
  { value: 'fixed', label: 'Fixed ₹ per ride' },
  { value: 'none', label: 'No commission' },
];

function CommissionInputs({
  type,
  value,
  onType,
  onValue,
}: {
  type: string;
  value: number;
  onType: (value: string) => void;
  onValue: (value: number) => void;
}) {
  return (
    <div className="flex items-center gap-2">
      <select
        value={type}
        onChange={(e) => onType(e.target.value)}
        className="rounded-xl border border-line bg-page px-3 py-2 text-sm text-ink focus:outline-none focus:border-accent"
      >
        {types.map((item) => (
          <option key={item.value} value={item.value}>
            {item.label}
          </option>
        ))}
      </select>
      {type !== 'none' && (
        <input
          type="number"
          min="0"
          step="0.01"
          value={value}
          onChange={(e) => onValue(parseFloat(e.target.value) || 0)}
          className="w-24 rounded-xl border border-line bg-page px-3 py-2 text-sm text-ink focus:outline-none focus:border-accent"
        />
      )}
    </div>
  );
}

export default function CommissionPage() {
  const companyMode = isCompanyAdmin();
  const [global, setGlobal] = useState<any>(null);
  const [companies, setCompanies] = useState<any[]>([]);
  const [own, setOwn] = useState<any>(null);
  const [drivers, setDrivers] = useState<any[]>([]);
  const [saving, setSaving] = useState(false);
  const [loading, setLoading] = useState(true);
  const [companiesPage, setCompaniesPage] = useState(1);
  const [companiesTotal, setCompaniesTotal] = useState(0);
  const [companiesPages, setCompaniesPages] = useState(1);
  const [driversPage, setDriversPage] = useState(1);
  const [driversTotal, setDriversTotal] = useState(0);
  const [driversPages, setDriversPages] = useState(1);

  const load = () => {
    setLoading(true);
    const done = () => setLoading(false);
    let pending = 0;
    const track = (promise: Promise<any>) => {
      pending += 1;
      promise.finally(() => {
        pending -= 1;
        if (pending === 0) done();
      });
    };
    if (companyMode) {
      track(
        axios
          .get(`${API}/company/commission`)
          .then((r) => setOwn(r.data))
          .catch(() => {}),
      );
      track(
        axios
          .get(`${API}/company/drivers`, { params: { page: driversPage, limit: 15 } })
        .then((r) => {
          const d = r.data;
          if (Array.isArray(d)) {
            setDrivers(d); setDriversTotal(d.length); setDriversPages(1);
          } else {
            setDrivers(d.items || []); setDriversTotal(d.total ?? 0); setDriversPages(d.pages ?? 1); setDriversPage(d.page ?? driversPage);
          }
        })
          .catch(() => {}),
      );
    } else {
      track(
        axios.get(`${API}/admin/commission`).then((r) => setGlobal(r.data)).catch(() => {}),
      );
      track(
        axios
          .get(`${API}/admin/companies`, { params: { page: companiesPage, limit: 15 } })
        .then((r) => {
          const d = r.data;
          if (Array.isArray(d)) {
            setCompanies(d); setCompaniesTotal(d.length); setCompaniesPages(1);
          } else {
            setCompanies(d.items || []); setCompaniesTotal(d.total ?? 0); setCompaniesPages(d.pages ?? 1); setCompaniesPage(d.page ?? companiesPage);
          }
        })
          .catch(() => {}),
      );
    }
  };

  useEffect(() => {
    load();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [companyMode, companiesPage, driversPage]);

  const saveGlobal = async () => {
    setSaving(true);
    try {
      await axios.patch(`${API}/admin/commission`, {
        commission_type: global.commission_type,
        commission_value: global.commission_value,
        city_distance_threshold_km: global.city_distance_threshold_km,
      });
      alert('Global commission settings saved.');
    } catch {
      alert('Could not save commission settings.');
    } finally {
      setSaving(false);
    }
  };

  const saveCompany = async (company: any) => {
    setSaving(true);
    try {
      await axios.patch(`${API}/admin/companies/${company.id}`, {
        commission_type: company.commission_type,
        commission_value: company.commission_value,
      });
      alert(`${company.name} commission saved.`);
    } catch {
      alert('Could not save company commission.');
    } finally {
      setSaving(false);
    }
  };

  const saveOwn = async () => {
    setSaving(true);
    try {
      await axios.patch(`${API}/company/commission`, {
        commission_type: own.commission_type,
        commission_value: own.commission_value,
      });
      alert('Commission settings saved.');
    } catch {
      alert('Could not save commission settings.');
    } finally {
      setSaving(false);
    }
  };

  const saveDriverOverride = async (driver: any) => {
    setSaving(true);
    try {
      await axios.patch(`${API}/company/drivers/${driver.id}`, {
        commission_type: driver.commission_type || '',
        commission_value:
          driver.commission_type && driver.commission_type !== 'none'
            ? driver.commission_value
            : null,
      });
      alert(`Commission override saved for ${driver.name}.`);
    } catch {
      alert('Could not save driver commission.');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="space-y-6">
      <div>
        <h2 className="text-3xl font-extrabold text-ink tracking-tight">Commission</h2>
        <p className="text-muted mt-1">
          Commission is paid by drivers on Carr app rides. Company manual assignments
          are free. Base excludes taxes and tips.
        </p>
      </div>

      {companyMode && own && (
        <div className="bg-card rounded-3xl border border-line p-6 max-w-3xl">
          <div className="flex items-center gap-2 mb-4">
            <Percent size={18} className="text-accent" />
            <h3 className="font-extrabold text-ink">Company driver commission</h3>
          </div>
          <CommissionInputs
            type={own.commission_type}
            value={own.commission_value}
            onType={(value) => setOwn({ ...own, commission_type: value })}
            onValue={(value) => setOwn({ ...own, commission_value: value })}
          />
          <p className="text-xs text-muted mt-3">
            Global fallback: {own.global_commission_type} {own.global_commission_value}
            {own.global_commission_type === 'percent' ? '%' : '₹'}
          </p>
          <button
            disabled={saving}
            onClick={saveOwn}
            className="mt-4 inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90 disabled:opacity-60"
          >
            <Save size={15} /> Save
          </button>
        </div>
      )}

      {!companyMode && global && (
        <div className="bg-card rounded-3xl border border-line p-6 max-w-4xl">
          <div className="flex items-center gap-2 mb-4">
            <Percent size={18} className="text-accent" />
            <h3 className="font-extrabold text-ink">Global defaults</h3>
          </div>
          <div className="flex flex-wrap items-end gap-6">
            <div>
              <div className="text-xs font-bold uppercase tracking-wider text-muted mb-2">
                Commission
              </div>
              <CommissionInputs
                type={global.commission_type}
                value={global.commission_value}
                onType={(value) => setGlobal({ ...global, commission_type: value })}
                onValue={(value) => setGlobal({ ...global, commission_value: value })}
              />
            </div>
            <label className="text-xs font-bold uppercase tracking-wider text-muted">
              City-to-city distance (km)
              <input
                type="number"
                min="1"
                value={global.city_distance_threshold_km}
                onChange={(e) =>
                  setGlobal({
                    ...global,
                    city_distance_threshold_km: parseFloat(e.target.value) || 25,
                  })
                }
                className="mt-2 block w-36 rounded-xl border border-line bg-page px-3 py-2 text-sm text-ink focus:outline-none focus:border-accent"
              />
            </label>
            <button
              disabled={saving}
              onClick={saveGlobal}
              className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-brand text-white text-sm font-bold hover:opacity-90 disabled:opacity-60"
            >
              <Save size={15} /> Save defaults
            </button>
          </div>
          <p className="text-xs text-muted mt-4">
            Rides over the threshold are automatically classified as City to City.
            Drivers can never be charged more than the fare.
          </p>
        </div>
      )}

      {!companyMode && (
        <div className="bg-card rounded-3xl border border-line overflow-hidden">
          <div className="flex items-center gap-2 px-6 py-4 border-b border-line">
            <Building2 size={18} className="text-accent" />
            <h3 className="font-extrabold text-ink">Company commission</h3>
          </div>
          <table className="w-full text-sm">
            <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
              <tr>
                <th className="text-left px-6 py-4">Company</th>
                <th className="text-left px-6 py-4">Drivers</th>
                <th className="text-left px-6 py-4">App ride commission</th>
                <th className="text-left px-6 py-4">Action</th>
              </tr>
            </thead>
            <tbody>
              {loading && companies.length === 0 && <SkeletonRows rows={4} cols={4} />}
              {!loading && companies.length === 0 && (
                <tr>
                  <td colSpan={4} className="px-6 py-10 text-center text-muted">
                    No companies yet. Create one from the Companies page.
                  </td>
                </tr>
              )}
              {companies.map((company) => (
                <tr key={company.id} className="border-t border-line">
                  <td className="px-6 py-4">
                    <div className="font-bold text-ink">{company.name}</div>
                    <div className="text-xs text-muted">{company.code}</div>
                  </td>
                  <td className="px-6 py-4 text-muted">{company.drivers_count}</td>
                  <td className="px-6 py-4">
                    <CommissionInputs
                      type={company.commission_type}
                      value={company.commission_value}
                      onType={(value) =>
                        setCompanies((items) =>
                          items.map((item) =>
                            item.id === company.id
                              ? { ...item, commission_type: value }
                              : item
                          )
                        )
                      }
                      onValue={(value) =>
                        setCompanies((items) =>
                          items.map((item) =>
                            item.id === company.id
                              ? { ...item, commission_value: value }
                              : item
                          )
                        )
                      }
                    />
                  </td>
                  <td className="px-6 py-4">
                    <button
                      disabled={saving}
                      onClick={() => saveCompany(company)}
                      className="inline-flex items-center gap-1.5 px-3 py-2 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover disabled:opacity-60"
                    >
                      <Save size={13} /> Save
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <Pagination page={companiesPage} pages={companiesPages} total={companiesTotal} limit={15} onChange={setCompaniesPage} />
        </div>
      )}

      {companyMode && (
        <div className="bg-card rounded-3xl border border-line overflow-hidden">
          <div className="px-6 py-4 border-b border-line">
            <h3 className="font-extrabold text-ink">Driver overrides</h3>
            <p className="text-xs text-muted mt-1">
              Optional per-driver rules. Leave inherit to use the company rate.
            </p>
          </div>
          <table className="w-full text-sm">
            <thead className="bg-gradient-to-r from-page to-card text-muted font-semibold text-xs uppercase tracking-wider">
              <tr>
                <th className="text-left px-6 py-4">Driver</th>
                <th className="text-left px-6 py-4">Vehicle</th>
                <th className="text-left px-6 py-4">Override</th>
                <th className="text-left px-6 py-4">Action</th>
              </tr>
            </thead>
            <tbody>
              {loading && drivers.length === 0 && <SkeletonRows rows={4} cols={4} />}
              {!loading && drivers.length === 0 && (
                <tr>
                  <td colSpan={4} className="px-6 py-10 text-center text-muted">
                    No drivers in your fleet yet.
                  </td>
                </tr>
              )}
              {drivers.map((driver) => (
                <tr key={driver.id} className="border-t border-line">
                  <td className="px-6 py-4">
                    <div className="font-bold text-ink">{driver.name}</div>
                    <div className="text-xs text-muted">{driver.email}</div>
                  </td>
                  <td className="px-6 py-4 capitalize text-muted">
                    {driver.vehicle_category}
                  </td>
                  <td className="px-6 py-4">
                    <div className="flex items-center gap-2">
                      <select
                        value={driver.commission_type || ''}
                        onChange={(e) =>
                          setDrivers((items) =>
                            items.map((item) =>
                              item.id === driver.id
                                ? { ...item, commission_type: e.target.value }
                                : item
                            )
                          )
                        }
                        className="rounded-xl border border-line bg-page px-3 py-2 text-sm text-ink focus:outline-none focus:border-accent"
                      >
                        <option value="">Inherit</option>
                        {types.map((item) => (
                          <option key={item.value} value={item.value}>
                            {item.label}
                          </option>
                        ))}
                      </select>
                      {driver.commission_type && driver.commission_type !== 'none' && (
                        <input
                          type="number"
                          min="0"
                          value={driver.commission_value ?? 0}
                          onChange={(e) =>
                            setDrivers((items) =>
                              items.map((item) =>
                                item.id === driver.id
                                  ? {
                                      ...item,
                                      commission_value:
                                        parseFloat(e.target.value) || 0,
                                    }
                                  : item
                              )
                            )
                          }
                          className="w-24 rounded-xl border border-line bg-page px-3 py-2 text-sm text-ink focus:outline-none focus:border-accent"
                        />
                      )}
                    </div>
                  </td>
                  <td className="px-6 py-4">
                    <button
                      disabled={saving}
                      onClick={() => saveDriverOverride(driver)}
                      className="inline-flex items-center gap-1.5 px-3 py-2 rounded-lg bg-primary text-white text-xs font-bold hover:bg-primary-hover disabled:opacity-60"
                    >
                      <Save size={13} /> Save
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <Pagination page={driversPage} pages={driversPages} total={driversTotal} limit={15} onChange={setDriversPage} />
        </div>
      )}
    </div>
  );
}
