import { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { supabase } from './supabase.js';
import { getProfile, toUser, touchLastSeen } from './db.js';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [loading, setLoading] = useState(true);
  const [notice, setNotice] = useState('');
  const [recovery, setRecovery] = useState(false);

  const load = useCallback(async (session) => {
    if (!session?.user) { setUser(null); return null; }
    try {
      const profile = await getProfile(session.user.id);
      if (!profile.active) {
        await supabase.auth.signOut();
        setNotice('This account is deactivated. Contact the Jaipur Technology Superadmin.');
        setUser(null);
        return null;
      }
      const u = toUser(profile, session.user);
      setUser(u);
      touchLastSeen();
      return u;
    } catch {
      setUser(null);
      return null;
    }
  }, []);

  useEffect(() => {
    let alive = true;
    supabase.auth.getSession().then(async ({ data }) => {
      if (!alive) return;
      await load(data.session);
      setLoading(false);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((event, session) => {
      if (event === 'PASSWORD_RECOVERY') setRecovery(true);
      if (event === 'SIGNED_OUT') setUser(null);
      // Avoid calling Supabase inside the callback itself (it can deadlock)
      if (event === 'SIGNED_IN' || event === 'USER_UPDATED') setTimeout(() => load(session), 0);
    });
    return () => { alive = false; sub.subscription.unsubscribe(); };
  }, [load]);

  const refresh = useCallback(async () => {
    const { data } = await supabase.auth.getSession();
    return load(data.session);
  }, [load]);

  const logout = useCallback(async () => {
    await supabase.auth.signOut().catch(() => {});
    setUser(null);
  }, []);

  return (
    <AuthContext.Provider value={{ user, setUser, loading, refresh, logout, notice, setNotice, recovery }}>
      {children}
    </AuthContext.Provider>
  );
}

export const useAuth = () => useContext(AuthContext);

export function homeFor(user) {
  if (!user) return '/';
  if (user.role === 'superadmin') return '/admin';
  if (user.role === 'partner') return '/partner';
  const landing = { grow: '/grow', run: '/run', visibility: '/visibility', finance: '/finance' };
  return landing[user.defaultLanding] || '/my-requests';
}
