import { Link } from 'react-router-dom';
import { Car } from 'lucide-react';

export default function NotFoundPage() {
  return (
    <div className="min-h-screen flex flex-col items-center justify-center bg-page px-6">
      <div className="w-16 h-16 rounded-2xl bg-gradient-brand flex items-center justify-center shadow-lg shadow-accent/25 mb-6">
        <Car size={30} className="text-white" />
      </div>
      <h1 className="text-6xl font-extrabold text-ink mb-2">404</h1>
      <p className="text-muted mb-8">This page does not exist.</p>
      <Link
        to="/dashboard"
        className="bg-primary text-white font-bold px-6 py-3 rounded-xl shadow-lg shadow-primary/25 hover:bg-primary-hover hover:shadow-xl transition-all"
      >
        Back to Dashboard
      </Link>
    </div>
  );
}
