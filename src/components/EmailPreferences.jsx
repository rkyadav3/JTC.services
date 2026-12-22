// Rules R7.3: people choose which emails they get. Account, security and
// support ticket emails always go.
import { useEffect, useState } from 'react';
import { FormError } from './Field.jsx';
import { useToast } from './Toast.jsx';
import { myEmailPreferences, saveEmailPreferences } from '../lib/platform.js';

export function EmailPreferencesCard() {
  const toast = useToast();
  const [p, setP] = useState(null);
  const [error, setError] = useState('');
  useEffect(() => { myEmailPreferences().then(setP).catch((e) => setError(e.message)); }, []);
  async function change(next) {
    setP(next);
    try { setP(await saveEmailPreferences(next.chatEmails, next.updateEmails)); toast('Email choices saved.'); } catch (e) { setError(e.message); }
  }
  const rows = [
    ['updateEmails', 'Updates on my work', 'Status changes on enquiries, applications, orders, projects and deliveries.'],
    ['chatEmails', 'New chat messages', 'At most one email per chat every 30 minutes, only when you have not read it yet.'],
  ];
  return (
    <section className="jt-section-card" aria-labelledby="email-prefs-heading">
      <div className="border-b border-light-outline-variant pb-gutter-sm">
        <h2 id="email-prefs-heading" className="font-title text-title-lg text-light-on-surface">Email Notifications</h2>
        <p className="font-body text-body-sm text-light-on-surface-variant">Account, security and support ticket emails always go to you.</p>
      </div>
      <FormError error={error} />
      {p && (
        <ul className="divide-y divide-light-outline-variant">
          {rows.map(([k, title, desc]) => (
            <li key={k} className="py-gutter-md flex items-center justify-between gap-gutter-md">
              <div className="flex flex-col gap-0.5">
                <span className="font-label text-label-lg text-light-on-surface">{title}</span>
                <span className="font-body text-body-sm text-light-on-surface-variant">{desc}</span>
              </div>
              <button type="button" role="switch" aria-checked={p[k]} aria-label={title} onClick={() => change({ ...p, [k]: !p[k] })}
                className={`relative w-11 h-6 rounded-full transition-colors duration-state-change shrink-0 ${p[k] ? 'bg-light-primary' : 'bg-light-surface-container-highest'}`}>
                <span className={`absolute top-0.5 left-0.5 w-5 h-5 rounded-full bg-white shadow transition-transform duration-state-change ${p[k] ? 'translate-x-5' : ''}`} />
              </button>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
