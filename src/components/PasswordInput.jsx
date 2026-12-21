import { useState } from 'react';
import Icon from './Icon.jsx';

export default function PasswordInput({ id, value, onChange, placeholder, autoComplete = 'current-password', required = true, minLength }) {
  const [show, setShow] = useState(false);
  return (
    <div className="relative">
      <input id={id} type={show ? 'text' : 'password'} required={required} minLength={minLength} placeholder={placeholder}
        autoComplete={autoComplete} value={value} onChange={(e) => onChange(e.target.value)} className="jt-input pr-10" />
      <button type="button" onClick={() => setShow((s) => !s)} aria-label={show ? 'Hide password' : 'Show password'}
        className="absolute right-2 top-1/2 -translate-y-1/2 p-1 text-light-on-surface-variant hover:text-light-on-surface transition-colors duration-state-change">
        <Icon name={show ? 'visibility_off' : 'visibility'} />
      </button>
    </div>
  );
}
