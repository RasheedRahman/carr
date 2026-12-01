import axios from 'axios';
import { Routes, Route } from 'react-router-dom';
import LoginPage from './pages/LoginPage';
import DashboardPage from './pages/DashboardPage';
import RidesPage from './pages/RidesPage';
import RideDetailPage from './pages/RideDetailPage';
import DriversPage from './pages/DriversPage';
import CustomersPage from './pages/CustomersPage';
import LiveMapPage from './pages/LiveMapPage';
import RatesPage from './pages/RatesPage';
import CompaniesPage from './pages/CompaniesPage';
import CompanyDetailPage from './pages/CompanyDetailPage';
import CustomerDetailPage from './pages/CustomerDetailPage';
import DriverDetailPage from './pages/DriverDetailPage';
import CommissionPage from './pages/CommissionPage';
import IncidentsPage from './pages/IncidentsPage';
import BannersPage from './pages/BannersPage';
import ShareTripPage from './pages/ShareTripPage';
import PromosPage from './pages/PromosPage';
import NotFoundPage from './pages/NotFoundPage';
import Layout from './components/Layout';
import ProtectedRoute from './components/ProtectedRoute';

axios.defaults.baseURL = 'http://localhost:8000';
axios.interceptors.request.use((config) => {
  const token = localStorage.getItem('token');
  if (token) config.headers = config.headers || {};
  if (token && config.headers) config.headers['Authorization'] = 'Bearer ' + token;
  return config;
});

export default function App() {
  return (
    <Routes>
      <Route path="/" element={<LoginPage />} />
      <Route
        element={
          <ProtectedRoute>
            <Layout />
          </ProtectedRoute>
        }
      >
        <Route path="/dashboard" element={<DashboardPage />} />
        <Route path="/rides" element={<RidesPage />} />
        <Route path="/rides/:rideId" element={<RideDetailPage />} />
        <Route path="/companies" element={<ProtectedRoute role="super_admin"><CompaniesPage /></ProtectedRoute>} />
        <Route path="/companies/:companyId" element={<ProtectedRoute role="super_admin"><CompanyDetailPage /></ProtectedRoute>} />
        <Route path="/live-map" element={<ProtectedRoute role="super_admin"><LiveMapPage /></ProtectedRoute>} />
        <Route path="/drivers" element={<DriversPage />} />
        <Route path="/drivers/:driverId" element={<DriverDetailPage />} />
        <Route path="/customers" element={<ProtectedRoute role="super_admin"><CustomersPage /></ProtectedRoute>} />
        <Route path="/customers/:customerId" element={<ProtectedRoute role="super_admin"><CustomerDetailPage /></ProtectedRoute>} />
        <Route path="/rates" element={<ProtectedRoute role="company_admin"><RatesPage /></ProtectedRoute>} />
        <Route path="/commission" element={<CommissionPage />} />
        <Route path="/incidents" element={<ProtectedRoute role="super_admin"><IncidentsPage /></ProtectedRoute>} />
        <Route path="/promos" element={<ProtectedRoute role="super_admin"><PromosPage /></ProtectedRoute>} />
        <Route path="/banners" element={<ProtectedRoute role="super_admin"><BannersPage /></ProtectedRoute>} />
      </Route>
      <Route path="/share/:token" element={<ShareTripPage />} />
      <Route path="*" element={<NotFoundPage />} />
    </Routes>
  );
}
