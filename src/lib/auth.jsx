import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { supabase } from './supabase.js';
import { getProfile, toUser, touchLastSeen } from './db.js';
import { myAccess } from './offerings.js';

const AuthContext = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [loading, setLoading] = useState(true);
  const [notice, setNotice] = useState('');
  const [recovery, setRecovery] = useState(false);
  // Why the last sign-in attempt ended without a user (read right after refresh()).
  const lastReason = useRef('');
  const say = (text) => { lastReason.current = text; setNotice(text); };

  const load = useCallback(async (session) => {
    if (!session?.user) { setUser(null); return null; }
    try {
      let profile;
      try {
        profile = await getProfile(session.user.id);
      } catch (err) {
        await supabase.auth.signOut();
        say(err.code === 'PGRST116'
          ? 'This login has no portal profile yet. Ask the Superadmin to run the Supabase schema file again, which adds missing profiles.'
          : `Could not load your profile: ${err.message}`);
        setUser(null);
        return null;
      }
      if (!profile.active) {
        await supabase.auth.signOut();
        say('This account is deactivated. Contact the Jaipur Technology Superadmin.');
        setUser(null);
        return null;
      }
      const u = toUser(profile, session.user);
      // Which sections this login may open (Rules R17). Null until the v0.7 schema has run: then nothing is hidden.
      u.access = await myAccess().catch(() => null);
      setUser(u);
      touchLastSeen();
      return u;
    } catch (err) {
      lastReason.current = `Could not load your account: ${err.message}`;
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
    lastReason.current = '';
    const { data } = await supabase.auth.getSession();
    return load(data.session);
  }, [load]);

  const whyNoUser = useCallback(() => lastReason.current, []);

  const logout = useCallback(async () => {
    await supabase.auth.signOut().catch(() => {});
    setUser(null);
  }, []);

  return (
    <AuthContext.Provider value={{ user, setUser, loading, refresh, whyNoUser, logout, notice, setNotice, recovery }}>
      {children}
    </AuthContext.Provider>
  );
}

export const useAuth = () => useContext(AuthContext);

export function homeFor(user) {
  if (!user) return '/';
  // Members always open My Dashboard (v0.14.3, R28.1): after signing in and from Open the Portal. A member whose company
  // profile is not filled in sees the card that asks for it there. The team opens the Operations Center, banks their portal.
  if (user.role === 'superadmin' || user.role === 'staff') return '/admin';
  if (user.role === 'partner') return '/partner';
  return '/dashboard';
}
