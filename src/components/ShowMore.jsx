import { useEffect, useState } from 'react';

export const PAGE_SIZE = 10;

// Shows the first 10 items of a list, then a "Show more" button that adds 10 at a time.
// Lists of 10 or fewer show in full with no button.
// Use as: <ShowMore items={rows}>{(shown) => <ul>{shown.map(...)}</ul>}</ShowMore>
// resetKey: pass a filter or search value so the list goes back to 10 when it changes.
export function ShowMore({ items, step = PAGE_SIZE, resetKey, label = 'items', children }) {
  const list = items || [];
  const [limit, setLimit] = useState(step);
  useEffect(() => { setLimit(step); }, [resetKey, step]);
  const shown = list.length > limit ? list.slice(0, limit) : list;
  return (
    <>
      {children(shown)}
      {list.length > step && (
        <div className="flex flex-wrap items-center justify-between gap-gutter-sm pt-gutter-sm" data-show-more>
          <p className="font-body text-body-sm text-light-on-surface-variant" aria-live="polite">
            Showing {shown.length} of {list.length} {label}
          </p>
          <div className="flex gap-gutter-xs">
            {shown.length < list.length && (
              <button type="button" className="jt-btn-soft" onClick={() => setLimit((l) => l + step)}>
                Show more
              </button>
            )}
            {limit > step && (
              <button type="button" className="jt-btn-soft" onClick={() => setLimit(step)}>
                Show less
              </button>
            )}
          </div>
        </div>
      )}
    </>
  );
}
