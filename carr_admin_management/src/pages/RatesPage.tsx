import { useEffect, useState } from 'react';
import axios from 'axios';
import { RefreshCw, Save } from 'lucide-react';
import RateCardEditor, { type RateCard } from '../components/RateCardEditor';

const API = 'http://localhost:8000';

export default function RatesPage() {
  const [companyRateCard, setCompanyRateCard] = useState<RateCard>({});
  const [companyName, setCompanyName] = useState('');
  const [saving, setSaving] = useState(false);
  const [loading, setLoading] = useState(true);

  const load = () => {
    setLoading(true);
    axios
      .get(`${API}/company/rates`)
      .then((r) => {
        setCompanyRateCard(r.data.rate_card || {});
        setCompanyName(r.data.company_name || 'Company');
      })
      .catch(() => {})
      .finally(() => setLoading(false));
  };

  useEffect(() => {
    load();
  }, []);

  const save = async () => {
    setSaving(true);
    try {
      await axios.patch(`${API}/company/rates`, { rate_card: companyRateCard });
      alert('Fleet rates saved.');
    } catch (err: any) {
      alert(err?.response?.data?.detail || 'Could not save company rates.');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="space-y-6">
      <div>
        <h2 className="text-3xl font-extrabold text-ink tracking-tight">Rates</h2>
        <p className="text-muted mt-1">
          Your fleet rate card. Empty cells fall back to Carr global rates.
        </p>
      </div>

      <div className="bg-card rounded-3xl border border-line p-6">
        <div className="flex items-center justify-between mb-5">
          <div>
            <h3 className="font-extrabold text-ink">{companyName} rate card</h3>
            <p className="text-xs text-muted mt-1">
              Every driver in your fleet lives off these rates.
            </p>
          </div>
          <div className="flex gap-2">
            <button
              onClick={load}
              className="inline-flex items-center gap-2 px-3 py-2 rounded-xl border border-line text-xs font-bold text-ink hover:border-accent"
            >
              <RefreshCw size={14} /> Refresh
            </button>
            <button
              disabled={saving}
              onClick={save}
              className="inline-flex items-center gap-2 px-4 py-2 rounded-xl bg-brand text-white text-xs font-bold hover:opacity-90 disabled:opacity-60"
            >
              <Save size={14} /> {saving ? 'Saving...' : 'Save'}
            </button>
          </div>
        </div>

        {loading ? (
          <div className="p-12 text-center text-muted">Loading rates…</div>
        ) : (
          <RateCardEditor value={companyRateCard} onChange={setCompanyRateCard} />
        )}
      </div>
    </div>
  );
}
