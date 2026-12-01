export type AdminUser = {
  id: string;
  name: string;
  email: string;
  role: string;
  company_id?: string | null;
  company_name?: string | null;
};

const USER_KEY = 'carr_admin_user';

export function getAdminUser(): AdminUser | null {
  try {
    const raw = localStorage.getItem(USER_KEY);
    return raw ? (JSON.parse(raw) as AdminUser) : null;
  } catch {
    return null;
  }
}

export function setAdminSession(token: string, user: AdminUser) {
  localStorage.setItem('token', token);
  localStorage.setItem(USER_KEY, JSON.stringify(user));
}

export function clearAdminSession() {
  localStorage.removeItem('token');
  localStorage.removeItem(USER_KEY);
}

export function isCompanyAdmin(user = getAdminUser()) {
  return user?.role === 'company_admin';
}

export function isSuperAdmin(user = getAdminUser()) {
  return !user || user.role === 'super_admin';
}
