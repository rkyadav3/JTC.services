import { Navigate, useLocation } from 'react-router-dom';
import { useAuth } from '../lib/auth.jsx';

export function Loading() {
  return (
    <div className="min-h-screen flex items-center justify-center text-light-on-surface-variant font-label text-label-md" role="status">
      <span className="material-symbols-outlined animate-spin mr-2" aria-hidden="true">progress_activity</span>Loading…
    </div>
  );
}

export default function RequireRole({ roles, children }) {
  const { user, loading } = useAuth();
  const location = useLocation();
  if (loading) return <Loading />;
  if (!user) {
    const to = roles.length === 1 && roles[0] === 'partner' ? '/partner/login' : '/login';
    return <Navigate to={to} replace state={{ from: location.pathname }} />;
  }
  if (!roles.includes(user.role)) return <Navigate to="/" replace />;
  return children;
}
