import {
  ArrowLeft,
  ChevronRight,
  PanelLeftClose,
  PanelLeftOpen,
} from 'lucide-react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { getAdminUser, isCompanyAdmin } from '../lib/auth';

const TOP_LEVEL: Array<{ pattern: RegExp; label: string }> = [
  { pattern: /^\/dashboard/, label: 'Dashboard' },
  { pattern: /^\/rides/, label: 'Rides' },
  { pattern: /^\/customers/, label: 'Customers' },
  { pattern: /^\/drivers/, label: 'Drivers' },
  { pattern: /^\/companies/, label: 'Companies' },
  { pattern: /^\/rates/, label: 'Rates' },
  { pattern: /^\/commission/, label: 'Commission' },
  { pattern: /^\/live-map/, label: 'Live Map' },
  { pattern: /^\/incidents/, label: 'Incidents' },
  { pattern: /^\/banners/, label: 'Banners' },
  { pattern: /^\/wallet/, label: 'Wallet' },
  { pattern: /^\/promos/, label: 'Promos' },
];

const DETAIL_PAGES: Array<{ pattern: RegExp; parent: string; child: string }> = [
  { pattern: /^\/rides\/[^/]+/, parent: 'Rides', child: 'Ride details' },
  { pattern: /^\/customers\/[^/]+/, parent: 'Customers', child: 'Customer details' },
  { pattern: /^\/drivers\/[^/]+/, parent: 'Drivers', child: 'Driver details' },
  { pattern: /^\/companies\/[^/]+/, parent: 'Companies', child: 'Company details' },
];

export default function Breadcrumb({
  collapsed,
  onToggle,
}: {
  collapsed: boolean;
  onToggle: () => void;
}) {
  const { pathname, state } = useLocation();
  const navigate = useNavigate();
  const user = getAdminUser();
  const companyMode = isCompanyAdmin();
  const rootLabel = companyMode ? user?.company_name || 'Company' : 'Carr';
  const from = (state as any)?.from as string | undefined;

  const top = TOP_LEVEL.find((item) => item.pattern.test(pathname));
  const detail = DETAIL_PAGES.find((item) => item.pattern.test(pathname));
  const isDetail = !!detail;

  const goBack = () => {
    if (from) {
      navigate(from);
      return;
    }
    if (window.history.length > 1) navigate(-1);
    else navigate('/dashboard');
  };

  return (
    <nav className="flex flex-wrap items-center gap-3 text-sm text-muted mb-6">
      {isDetail && (
        <button
          onClick={goBack}
          className="w-8 h-8 flex items-center justify-center rounded-full bg-card border border-line shadow-sm text-ink hover:bg-ink hover:text-card transition-colors"
          aria-label="Go back"
        >
          <ArrowLeft size={16} />
        </button>
      )}
      <button
        onClick={onToggle}
        className="p-1.5 rounded-lg hover:bg-card hover:text-ink transition-colors"
        title={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
        aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}
      >
        {collapsed ? <PanelLeftOpen size={18} /> : <PanelLeftClose size={18} />}
      </button>
      <div className="w-px h-5 bg-line" />
      <Link
        to="/dashboard"
        className="font-medium text-muted hover:text-ink transition-colors"
      >
        {rootLabel}
      </Link>
      {detail ? (
        <>
          <ChevronRight size={14} />
          <Link
            to={`/${detail.parent.toLowerCase()}`}
            className="hover:text-ink transition-colors"
          >
            {detail.parent}
          </Link>
          <ChevronRight size={14} />
          <span className="text-ink font-semibold">{detail.child}</span>
        </>
      ) : (
        <>
          <ChevronRight size={14} />
          <span className="text-ink font-semibold">{top?.label ?? 'Dashboard'}</span>
        </>
      )}
    </nav>
  );
}
