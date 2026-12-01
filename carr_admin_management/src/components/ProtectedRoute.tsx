import { Navigate } from 'react-router-dom';
import { getAdminUser } from '../lib/auth';

export default function ProtectedRoute({
  children,
  role,
}: {
  children: React.ReactNode;
  role?: string;
}) {
  const token = localStorage.getItem('token');
  const user = getAdminUser();
  if (!token || !user) return <Navigate to="/" replace />;
  if (role && user.role !== role) return <Navigate to="/dashboard" replace />;
  return <>{children}</>;
}
