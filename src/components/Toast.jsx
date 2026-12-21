import { createContext, useCallback, useContext, useRef, useState } from 'react';
import Icon from './Icon.jsx';

const ToastContext = createContext(() => {});

export function ToastProvider({ children }) {
  const [toast, setToast] = useState(null);
  const timer = useRef(null);
  const show = useCallback((text, tone = 'ok') => {
    clearTimeout(timer.current);
    setToast({ text, tone, key: Date.now() });
    timer.current = setTimeout(() => setToast(null), 3200);
  }, []);
  return (
    <ToastContext.Provider value={show}>
      {children}
      {toast && (
        <div key={toast.key} role="status" aria-live="polite"
          className="fixed bottom-gutter-lg right-gutter-lg left-gutter-lg sm:left-auto z-50 bg-light-inverse-surface text-light-inverse-on-surface px-gutter-lg py-gutter-md rounded-DEFAULT soft-card-shadow flex items-center gap-gutter-md animate-fade-up max-w-md">
          <Icon name={toast.tone === 'error' ? 'error' : 'check_circle'} className={`text-[20px] ${toast.tone === 'error' ? 'text-light-inverse-primary' : ''}`} />
          <span className="font-body text-body-md">{toast.text}</span>
        </div>
      )}
    </ToastContext.Provider>
  );
}

export const useToast = () => useContext(ToastContext);
