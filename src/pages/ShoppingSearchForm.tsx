import { useId, useRef, useState } from 'react';
import {
  searchPriceCatalog,
  type PricedMatch,
} from '../domain/shoppingPriceCatalog';
import { searchOnlinePrices } from '../domain/shoppingPrices';
import { useApp } from '../state/AppProvider';
import { errorMessage } from '../state/errorLog';
import styles from './ShoppingPage.module.css';

interface OnlineResults {
  status: 'loading' | 'ready' | 'failed';
  matches: PricedMatch[];
}

export function ShoppingSearchForm({
  onAdd,
  formatPrice,
}: {
  onAdd: (name: string, price?: PricedMatch) => boolean;
  formatPrice: (cents: number) => string;
}) {
  const { reportError } = useApp();
  const [name, setName] = useState('');
  const [open, setOpen] = useState(false);
  const [online, setOnline] = useState<OnlineResults>();
  const request = useRef(0);
  const field = useRef<HTMLInputElement>(null);
  const firstMatch = useRef<HTMLButtonElement>(null);
  const id = useId();
  const query = name.trim();
  const catalog = searchPriceCatalog(query);
  const matches =
    online?.status === 'ready' && online.matches.length
      ? online.matches
      : catalog;
  const showingOnline = matches === online?.matches;
  const show = open && query.length >= 2;

  function resetOnline() {
    request.current++;
    setOnline(undefined);
  }

  function add(value: string, price?: PricedMatch) {
    if (!value || !onAdd(value, price)) return;
    resetOnline();
    setName('');
    setOpen(false);
    field.current?.focus();
  }

  async function searchOnline() {
    const active = ++request.current;
    setOnline({ status: 'loading', matches: [] });
    try {
      const results = await searchOnlinePrices(query);
      if (request.current === active)
        setOnline({ status: 'ready', matches: results });
    } catch (error) {
      if (request.current !== active) return;
      reportError(
        'Shopping product search',
        errorMessage(error, 'Could not search online prices.'),
        error,
      );
      setOnline({ status: 'failed', matches: [] });
    }
  }

  return (
    <form
      className={styles.form}
      onSubmit={(event) => {
        event.preventDefault();
        add(query);
      }}
      onKeyDown={(event) => {
        if (event.key === 'Escape' && show) {
          event.preventDefault();
          field.current?.focus();
          setOpen(false);
        }
      }}
    >
      <label htmlFor="shopping-item">Item to purchase</label>
      <div className={styles.entry}>
        <input
          id="shopping-item"
          ref={field}
          placeholder="e.g. Razor or eggs"
          value={name}
          onFocus={() => {
            if (query) setOpen(true);
          }}
          onChange={(event) => {
            resetOnline();
            setName(event.target.value);
            setOpen(true);
          }}
          onKeyDown={(event) => {
            if (event.key === 'ArrowDown' && show && firstMatch.current) {
              event.preventDefault();
              firstMatch.current.focus();
            }
          }}
          maxLength={90}
          required
          autoComplete="off"
        />
        <button type="submit" className="add-button" disabled={!query}>
          Add item
        </button>
      </div>
      {show && (
        <section className={styles.searchPicker} aria-labelledby={id}>
          <div className={styles.pickerHeading}>
            <h2 id={id}>
              {showingOnline ? 'Online matches' : 'Catalog matches'}
            </h2>
            <button
              type="button"
              className={styles.priceAction}
              disabled={online?.status === 'loading'}
              onClick={() => {
                if (showingOnline) resetOnline();
                else void searchOnline();
              }}
            >
              {showingOnline
                ? 'Back to catalog'
                : online?.status === 'failed'
                  ? 'Retry search'
                  : 'Search online'}
            </button>
          </div>
          {matches.length > 0 ? (
            <ul>
              {matches.map((match, index) => (
                <li key={match.match + ':' + match.unit + ':' + index}>
                  <button
                    type="button"
                    ref={index === 0 ? firstMatch : undefined}
                    onClick={() => add(match.match, match)}
                  >
                    <span>
                      {match.match}
                      <small>{match.unit}</small>
                    </span>
                    <strong>{formatPrice(match.cents)}</strong>
                  </button>
                </li>
              ))}
            </ul>
          ) : (
            !online && <p className={styles.searchStatus}>No catalog matches</p>
          )}
          {online?.status === 'loading' && (
            <p role="status" className={styles.searchStatus}>
              Searching online prices…
            </p>
          )}
          {online?.status === 'ready' && !online.matches.length && (
            <p role="status" className={styles.searchStatus}>
              No recent online prices found
            </p>
          )}
          {online?.status === 'failed' && (
            <p role="status" className={styles.searchStatus}>
              Online search unavailable
            </p>
          )}
        </section>
      )}
    </form>
  );
}
