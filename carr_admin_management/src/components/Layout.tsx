import { Outlet, Link, useLocation } from 'react-router-dom';
import {
  LayoutDashboard,
  Car,
  Users,
  User,
  LogOut,
  Map as MapIcon,
  Gauge,
  AlertTriangle,
  Building2,
  Megaphone,
  Tag,
  Percent,
  ChevronUp,
  Sun,
  Moon,
} from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import AccidentAlert from './AccidentAlert';
import Breadcrumb from './Breadcrumb';
import { clearAdminSession, getAdminUser, isCompanyAdmin } from '../lib/auth';
import { useTheme } from '../lib/theme';

const superNav = [
  { label: 'Dashboard', path: '/dashboard', icon: LayoutDashboard },
  { label: 'Rides', path: '/rides', icon: Car },
  { label: 'Companies', path: '/companies', icon: Building2 },
  { label: 'Drivers', path: '/drivers', icon: User },
  { label: 'Customers', path: '/customers', icon: Users },
  { label: 'Commission', path: '/commission', icon: Percent },
  { label: 'Live Map', path: '/live-map', icon: MapIcon },
  { label: 'Incidents', path: '/incidents', icon: AlertTriangle },
  { label: 'Banners', path: '/banners', icon: Megaphone },
  { label: 'Promos', path: '/promos', icon: Tag },
];

const companyNav = [
  { label: 'Dashboard', path: '/dashboard', icon: LayoutDashboard },
  { label: 'Rides', path: '/rides', icon: Car },
  { label: 'Drivers', path: '/drivers', icon: User },
  { label: 'Rates', path: '/rates', icon: Gauge },
  { label: 'Commission', path: '/commission', icon: Percent },
];

export default function Layout() {
  const { pathname, state } = useLocation();
  const [sidebarOpen, setSidebarOpen] = useState(true);
  const user = getAdminUser();
  const nav = isCompanyAdmin(user) ? companyNav : superNav;
  const [showUserMenu, setShowUserMenu] = useState(false);
  const [theme, setTheme] = useTheme();
  const userMenuRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const onClickOutside = (event: MouseEvent) => {
      if (userMenuRef.current && !userMenuRef.current.contains(event.target as Node)) {
        setShowUserMenu(false);
      }
    };
    document.addEventListener('mousedown', onClickOutside);
    return () => document.removeEventListener('mousedown', onClickOutside);
  }, []);

  const isDark = theme === 'dark';
  const initials = (user?.name ?? 'Admin')
    .split(' ')
    .map((part) => part[0])
    .slice(0, 2)
    .join('')
    .toUpperCase();
  const isCompany = isCompanyAdmin(user);
  const displayLine1 = isCompany
    ? user?.company_name || user?.name || 'Company Admin'
    : user?.name ?? 'Super Admin';
  const displayLine2 = user?.email ?? (isCompany ? 'Company Admin' : 'Super Admin');

  const handleLogout = () => {
    clearAdminSession();
    setShowUserMenu(false);
  };

  return (
    <div className="min-h-screen bg-page font-sans text-ink flex">
      {!isCompany && <AccidentAlert />}
      <aside
        className={`fixed top-0 left-0 h-full bg-gradient-to-b from-sidebar to-sidebar-soft shadow-2xl z-50 transition-all duration-300 text-[var(--color-sidebar-text)] ${
          sidebarOpen ? 'w-72' : 'w-20'
        }`}
      >
        <div
          className={`flex items-center px-6 py-6 ${
            sidebarOpen ? 'justify-start' : 'justify-center'
          }`}
        >
          <Link
            to="/dashboard"
            className={`font-extrabold tracking-tight text-accent transition-all ${
              sidebarOpen ? 'text-2xl' : 'text-xl'
            }`}
          >
            {sidebarOpen ? 'Carr' : 'C'}
          </Link>
        </div>
        <nav className="px-4 pt-4 space-y-1.5">
          {nav.map((item) => {
            const from = (state as any)?.from as string | undefined;
            const basePath = from && pathname.startsWith('/rides') ? from : pathname;
            const active = basePath === item.path || basePath.startsWith(`${item.path}/`);
            const Icon = item.icon;
            return (
              <Link
                key={item.path}
                to={item.path}
                className={`flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium transition-all duration-200 ${
                  active
                    ? 'bg-gradient-brand text-[var(--color-sidebar-text)] shadow-lg shadow-accent/20'
                    : 'text-[var(--color-sidebar-text)]/70 hover:bg-[var(--color-sidebar-text)]/10 hover:text-[var(--color-sidebar-text)]'
                }`}
                title={!sidebarOpen ? item.label : ''}
              >
                <Icon
                  size={18}
                  className={active ? 'text-[var(--color-sidebar-text)]' : 'text-accent'}
                />
                {sidebarOpen && <span>{item.label}</span>}
              </Link>
            );
          })}
        </nav>
        <div className="absolute bottom-0 left-0 w-full border-t border-line" ref={userMenuRef}>
          <button
            onClick={() => setShowUserMenu((v) => !v)}
            className={`w-full flex items-center gap-3 px-3 py-3 hover:bg-page/70 transition-colors ${
              !sidebarOpen ? 'justify-center' : ''
            }`}
            aria-label="Account menu"
          >
            <div className="w-9 h-9 rounded-full bg-gradient-brand shadow-md shadow-accent/20 flex items-center justify-center text-white text-[11px] font-extrabold shrink-0">
              {initials}
            </div>
            {sidebarOpen && (
              <>
                <div className="flex-1 text-left min-w-0">
                  <p className="text-sm font-semibold text-ink truncate">
                    {displayLine1}
                  </p>
                  <p className="text-[11px] text-muted truncate">{displayLine2}</p>
                </div>
                <ChevronUp
                  size={16}
                  className={`text-muted transition-transform duration-200 ${showUserMenu ? '' : 'rotate-180'}`}
                />
              </>
            )}
          </button>

          {showUserMenu && (
            <div className="absolute left-2 right-2 bottom-full mb-2 bg-card rounded-2xl border border-line shadow-2xl overflow-hidden z-50">
              <div className="px-4 py-3 border-b border-line">
                <p className="text-sm font-semibold text-ink truncate">
                  {user?.name ?? 'Admin'}
                </p>
                <p className="text-[11px] text-muted truncate">{user?.email}</p>
              </div>
              <div className="py-1">
                <button
                  onClick={() => setTheme(isDark ? 'light' : 'dark')}
                  className="w-full flex items-center gap-3 px-4 py-2.5 text-sm text-ink hover:bg-page transition-colors"
                >
                  {isDark ? (
                    <Sun size={16} className="text-warning" />
                  ) : (
                    <Moon size={16} className="text-muted" />
                  )}
                  <span>{isDark ? 'Light mode' : 'Dark mode'}</span>
                  <span className="ml-auto text-[10px] font-bold uppercase tracking-wider text-muted">
                    Theme
                  </span>
                </button>
                <Link
                  to="/"
                  onClick={handleLogout}
                  className="w-full flex items-center gap-3 px-4 py-2.5 text-sm text-danger hover:bg-danger/10 transition-colors"
                >
                  <LogOut size={16} />
                  <span>Log out</span>
                </Link>
              </div>
            </div>
          )}
        </div>
      </aside>
      <main
        className={`flex-1 transition-all duration-300 ${
          sidebarOpen ? 'ml-72' : 'ml-20'
        }`}
      >
        <div className="px-8 pt-6">
          <Breadcrumb collapsed={!sidebarOpen} onToggle={() => setSidebarOpen((v) => !v)} />
        </div>
        <div className="p-8 pt-0">
          <Outlet />
        </div>
      </main>
    </div>
  );
}
