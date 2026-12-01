import { useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import axios from 'axios';
import { Car, Mail, Lock, ArrowRight } from 'lucide-react';
import ThemeToggle from '../components/ThemeToggle';
import { setAdminSession } from '../lib/auth';

const API = 'http://localhost:8000';

export default function LoginPage() {
  const [email, setEmail] = useState('admin@sopzy.local');
  const [password, setPassword] = useState('admin123');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const navigate = useNavigate();

  const handleLogin = async (e: FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError('');
    try {
      const res = await axios.post(`${API}/auth/login/admin`, { email, password });
      const data = res.data;
      setAdminSession(data.access_token, {
        id: data.admin_id || '',
        name: data.name || 'Admin',
        email,
        role: data.role || 'super_admin',
        company_id: data.company_id || null,
        company_name: data.company_name || null,
      });
      navigate('/dashboard');
    } catch (err: any) {
      setError(
        err?.response?.data?.detail ||
          'Login failed. Check credentials and that the backend is running.'
      );
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex bg-page relative">
      <div className="absolute top-5 right-6 z-20">
        <ThemeToggle />
      </div>
      <div className="hidden lg:flex flex-col justify-between w-1/2 p-16 bg-gradient-to-br from-sidebar via-sidebar-soft to-sidebar relative overflow-hidden">
        <div className="absolute -top-24 -right-24 w-96 h-96 rounded-full bg-accent/20 blur-3xl" />
        <div className="absolute bottom-0 -left-24 w-96 h-96 rounded-full bg-accent/10 blur-3xl" />
        <div className="relative z-10">
          <div className="flex items-center gap-3">
            <div className="w-12 h-12 rounded-2xl bg-gradient-brand flex items-center justify-center shadow-lg shadow-accent/30">
              <Car size={24} className="text-white" />
            </div>
            <span className="text-3xl font-extrabold text-white tracking-tight">Carr</span>
          </div>
        </div>
        <div className="relative z-10">
          <h1 className="text-5xl font-extrabold text-white leading-tight mb-6">
            Run your taxi<br />
            <span className="text-accent">business smarter.</span>
          </h1>
          <p className="text-white/60 text-lg leading-relaxed max-w-md">
            Comfortable at rides and rate. Real-time ride management, driver tracking,
            customer insights and revenue analytics — all in one dashboard.
          </p>
        </div>
        <div className="relative z-10 flex gap-8 text-white/50 text-sm">
          <span>Local rides</span>
          <span>City to city</span>
          <span>Cash & UPI</span>
        </div>
      </div>

      <div className="flex-1 flex items-center justify-center p-6 lg:p-16 bg-page">
        <form
          onSubmit={handleLogin}
          className="bg-card rounded-3xl shadow-2xl shadow-black/10 p-10 w-full max-w-md border border-line"
        >
          <h2 className="text-3xl font-extrabold text-ink mb-1">Welcome back</h2>
          <p className="text-muted text-sm mb-8">Sign in to your admin dashboard</p>

          {error && (
            <div className="mb-5 px-4 py-3 rounded-xl bg-danger/10 text-danger text-sm font-medium border border-danger/20">
              {error}
            </div>
          )}

          <div className="space-y-5">
            <div>
              <label className="block text-xs font-bold text-muted uppercase tracking-wider mb-2">
                Email
              </label>
              <div className="relative">
                <Mail
                  className="absolute left-4 top-1/2 -translate-y-1/2 text-muted"
                  size={18}
                />
                <input
                  type="email"
                  placeholder="admin@sopzy.local"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  className="w-full pl-11 pr-4 py-3.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent focus:ring-4 focus:ring-accent/15 transition-all"
                  required
                />
              </div>
            </div>
            <div>
              <label className="block text-xs font-bold text-muted uppercase tracking-wider mb-2">
                Password
              </label>
              <div className="relative">
                <Lock
                  className="absolute left-4 top-1/2 -translate-y-1/2 text-muted"
                  size={18}
                />
                <input
                  type="password"
                  placeholder="Enter password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  className="w-full pl-11 pr-4 py-3.5 rounded-xl border border-line text-sm focus:outline-none focus:border-accent focus:ring-4 focus:ring-accent/15 transition-all"
                  required
                />
              </div>
            </div>
            <button
              type="submit"
              disabled={loading}
              className="w-full bg-primary text-white font-bold py-3.5 rounded-xl shadow-lg shadow-primary/25 hover:bg-primary-hover hover:shadow-xl hover:-translate-y-0.5 transition-all disabled:opacity-60 flex items-center justify-center gap-2"
            >
              {loading ? 'Signing in...' : 'Sign In'}
              {!loading && <ArrowRight size={18} />}
            </button>
          </div>

          <p className="text-xs text-muted mt-6 text-center">
            Local test: <span className="font-semibold text-ink">admin@sopzy.local</span> /{' '}
            <span className="font-semibold text-ink">admin123</span>
          </p>
        </form>
      </div>
    </div>
  );
}
