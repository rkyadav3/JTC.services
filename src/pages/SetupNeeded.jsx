// Shown when the Supabase keys are missing, instead of a blank page
export default function SetupNeeded() {
  return (
    <div className="min-h-screen flex items-center justify-center p-gutter-lg">
      <main className="max-w-lg w-full jt-card p-gutter-xl flex flex-col gap-gutter-md">
        <img src="/logo.png" alt="Jaipur Technology logo" className="w-10 h-10 rounded-sm" />
        <h1 className="font-headline text-headline-md text-light-on-surface">Connect Supabase to start</h1>
        <p className="font-body text-body-md text-light-on-surface-variant">
          The app needs your Supabase project URL and anon key. Copy <code className="font-mono">.env.example</code> to{' '}
          <code className="font-mono">.env.local</code>, fill in <code className="font-mono">VITE_SUPABASE_URL</code> and{' '}
          <code className="font-mono">VITE_SUPABASE_ANON_KEY</code>, then restart <code className="font-mono">npm run dev</code>.
        </p>
        <p className="font-body text-body-sm text-light-on-surface-variant">On Vercel, add the same names under Project Settings → Environment Variables and redeploy.</p>
      </main>
    </div>
  );
}
