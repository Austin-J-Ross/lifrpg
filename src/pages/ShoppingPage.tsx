import { useRef, useState } from 'react';
import { Modal } from '../components/ui/Modal';
import { PageHeading } from '../components/ui/PageHeading';
import { createId } from '../domain/identity';
import { parseLifeStat } from '../domain/life';
import type { ShoppingItem } from '../domain/models';
import {
  findShoppingPrice,
  PriceLookupTimeout,
  priceSources,
  type ShoppingPrice,
} from '../domain/shoppingPrices';
import { errorMessage } from '../state/errorLog';
import { useApp } from '../state/AppProvider';
import styles from './ShoppingPage.module.css';
import { ShoppingSwipeRow } from './ShoppingSwipeRow';

const dollars = new Intl.NumberFormat('en-US', {
  style: 'currency',
  currency: 'USD',
});
const money = (cents: number) => dollars.format(cents / 100);
type LookupStatus = 'loading' | 'unmatched' | 'unavailable' | 'timeout';

function priceDescription(price: ShoppingPrice, itemName: string) {
  if (price.source === 'manual') return 'Your estimate';
  const date = new Date(
    price.date.length === 7
      ? price.date + '-01T12:00:00Z'
      : price.date + 'T12:00:00Z',
  );
  const month = date.toLocaleDateString(undefined, {
    month: 'short',
    year: 'numeric',
    timeZone: 'UTC',
  });
  const match =
    price.match.toLowerCase() === itemName.toLowerCase()
      ? ''
      : price.match + ' · ';
  const detail =
    price.source === 'bls'
      ? 'U.S. average'
      : price.samples === 1
        ? '1 reported price'
        : 'Avg. of ' + price.samples + ' prices';
  return match + detail + ' · ' + month;
}

function ItemEditor({
  item,
  onClose,
  lookup,
  cancelLookup,
}: {
  item: ShoppingItem;
  onClose: () => void;
  lookup: (item: ShoppingItem) => Promise<void>;
  cancelLookup: (id: string) => void;
}) {
  const { send } = useApp();
  const initialAmount = item.price ? (item.price.cents / 100).toFixed(2) : '';
  const [name, setName] = useState(item.name);
  const [amount, setAmount] = useState(initialAmount);
  const [error, setError] = useState('');
  const [confirmDelete, setConfirmDelete] = useState(false);

  if (confirmDelete) {
    return (
      <Modal title="Delete shopping item?" onClose={onClose}>
        <p className={styles.deleteName}>
          {item.name} will be removed from the list.
        </p>
        <div className="actions">
          <button
            type="button"
            autoFocus
            onClick={() => setConfirmDelete(false)}
          >
            Keep item
          </button>
          <button
            type="button"
            className={styles.deleteButton}
            onClick={() => {
              if (send({ type: 'shopping/delete', id: item.id })) {
                cancelLookup(item.id);
                onClose();
              }
            }}
          >
            Delete item
          </button>
        </div>
      </Modal>
    );
  }

  return (
    <Modal title="Edit shopping item" onClose={onClose}>
      <form
        onSubmit={(event) => {
          event.preventDefault();
          const nextName = name.trim();
          if (!nextName) {
            setError('Enter an item name.');
            return;
          }
          try {
            const cents = parseLifeStat('food', amount);
            const priceChanged = amount.trim() !== initialAmount;
            const price = priceChanged
              ? cents === undefined
                ? null
                : { source: 'manual' as const, cents }
              : undefined;
            if (
              !send({
                type: 'shopping/edit',
                id: item.id,
                name: nextName,
                price,
              })
            )
              return;
            if (nextName !== item.name || priceChanged) cancelLookup(item.id);
            if (
              price === null ||
              (nextName !== item.name && price === undefined)
            )
              void lookup({ ...item, name: nextName, price: undefined });
            onClose();
          } catch (reason) {
            setError(
              reason instanceof Error
                ? reason.message
                : 'Enter a valid dollar amount.',
            );
          }
        }}
      >
        <label>
          Item name
          <input
            value={name}
            onChange={(event) => setName(event.target.value)}
            maxLength={90}
            required
            autoFocus
          />
        </label>
        <label>
          Price (USD)
          <input
            value={amount}
            onChange={(event) => setAmount(event.target.value)}
            inputMode="decimal"
            maxLength={14}
          />
        </label>
        <p className="form-note">
          Leave the price blank to look it up when changing the item name or
          clearing an existing price.
        </p>
        {error && <p role="alert">{error}</p>}
        <div className="actions">
          <button type="button" onClick={onClose}>
            Cancel
          </button>
          <button type="submit" className="primary">
            Save changes
          </button>
        </div>
        <button
          type="button"
          className={styles.deleteLink}
          onClick={() => setConfirmDelete(true)}
        >
          Delete item
        </button>
      </form>
    </Modal>
  );
}

export function ShoppingPage() {
  const { state, send, reportError } = useApp();
  const [name, setName] = useState('');
  const [lookups, setLookups] = useState<
    Record<string, LookupStatus | undefined>
  >({});
  const [editing, setEditing] = useState<ShoppingItem>();
  const requests = useRef(new Map<string, symbol>());
  const items = state.shoppingItems ?? [];
  const pending = items.filter((item) => !item.purchased);
  const purchased = items.filter((item) => item.purchased);
  const estimated = pending.filter((item) => item.price);
  const total = estimated.reduce(
    (sum, item) => sum + (item.price?.cents ?? 0),
    0,
  );

  function cancelLookup(id: string) {
    requests.current.delete(id);
    setLookups((current) => ({ ...current, [id]: undefined }));
  }

  async function lookup(item: ShoppingItem) {
    const request = Symbol();
    requests.current.set(item.id, request);
    setLookups((current) => ({ ...current, [item.id]: 'loading' }));
    let status: LookupStatus | undefined;
    try {
      const price = await findShoppingPrice(item.name);
      if (requests.current.get(item.id) !== request) return;
      status = price
        ? send({
            type: 'shopping/set-price',
            id: item.id,
            name: item.name,
            price,
          })
          ? undefined
          : 'unavailable'
        : 'unmatched';
    } catch (error) {
      if (requests.current.get(item.id) !== request) return;
      reportError(
        'Shopping price lookup',
        errorMessage(error, 'Price service unavailable.'),
        error,
      );
      status = error instanceof PriceLookupTimeout ? 'timeout' : 'unavailable';
    }
    requests.current.delete(item.id);
    setLookups((current) => ({ ...current, [item.id]: status }));
  }

  function renderItems(list: ShoppingItem[]) {
    return list.map((item) => {
      const { id, name, price } = item;
      const lookupStatus = lookups[id];
      const loading = lookupStatus === 'loading';
      return (
        <ShoppingSwipeRow
          key={id}
          onEdit={() => setEditing(item)}
          onPurchase={
            item.purchased
              ? undefined
              : () =>
                  send({ type: 'shopping/set-purchased', id, purchased: true })
          }
        >
          <label className={styles.item}>
            <input
              type="checkbox"
              checked={item.purchased}
              onChange={(event) =>
                send({
                  type: 'shopping/set-purchased',
                  id,
                  purchased: event.target.checked,
                })
              }
            />
            <span>{name}</span>
          </label>
          {price ? (
            <div className={styles.price}>
              <button
                type="button"
                className={styles.amount}
                aria-label={'Edit price for ' + name}
                onClick={() => setEditing(item)}
              >
                {money(price.cents)}
              </button>
              {price.source !== 'manual' && <small>/ {price.unit}</small>}
              <small className={styles.note}>
                {priceDescription(price, name)}
              </small>
            </div>
          ) : (
            <div className={styles.price}>
              <small className={styles.note} role="status">
                {loading
                  ? 'Finding price…'
                  : lookupStatus === 'unmatched'
                    ? 'No match found'
                    : lookupStatus === 'timeout'
                      ? 'Lookup timed out'
                      : lookupStatus === 'unavailable'
                        ? 'Lookup unavailable'
                        : 'Unpriced'}
              </small>
              {!loading && lookupStatus !== 'unmatched' && (
                <button
                  type="button"
                  className={styles.priceAction}
                  aria-label={'Find price for ' + name}
                  onClick={() => void lookup(item)}
                >
                  {lookupStatus === 'unavailable' || lookupStatus === 'timeout'
                    ? 'Retry'
                    : 'Find price'}
                </button>
              )}
              <button
                type="button"
                className={styles.priceAction}
                aria-label={'Set price for ' + name}
                onClick={() => setEditing(item)}
              >
                Set price
              </button>
            </div>
          )}
        </ShoppingSwipeRow>
      );
    });
  }

  return (
    <section className={'page ' + styles.page}>
      <PageHeading title="Shopping List" showQuestBadge={false} />
      <div className={'surface ' + styles.summary}>
        <div>
          <p>Estimated subtotal</p>
          <strong aria-live="polite">
            {estimated.length ? money(total) : '—'}
          </strong>
        </div>
        <p className={styles.coverage}>
          {estimated.length} of {pending.length} priced
          <br />
          One listed unit per item
        </p>
      </div>
      <form
        className={styles.form}
        onSubmit={(event) => {
          event.preventDefault();
          const item = { id: createId(), name: name.trim(), purchased: false };
          if (
            !item.name ||
            !send({ type: 'shopping/add', id: item.id, name: item.name })
          )
            return;
          setName('');
          void lookup(item);
        }}
      >
        <label htmlFor="shopping-item">Item to purchase</label>
        <div className={styles.entry}>
          <input
            id="shopping-item"
            placeholder="e.g. Eggs or Cheerios"
            value={name}
            onChange={(event) => setName(event.target.value)}
            maxLength={90}
            required
          />
          <button type="submit" className="add-button" disabled={!name.trim()}>
            Add item
          </button>
        </div>
      </form>
      <section
        className={styles.listSection}
        aria-labelledby="shopping-pending"
      >
        <h2 id="shopping-pending">
          To buy <span>{pending.length}</span>
        </h2>
        {pending.length ? (
          <>
            <p className={styles.swipeHint}>
              Swipe right to mark purchased · left to edit
            </p>
            <ul className={styles.list}>{renderItems(pending)}</ul>
          </>
        ) : (
          <p className={styles.empty}>Add an item to start your list.</p>
        )}
      </section>
      {purchased.length > 0 && (
        <details className={styles.purchased}>
          <summary>
            Purchased <span>{purchased.length}</span>
          </summary>
          <ul className={styles.list}>{renderItems(purchased)}</ul>
        </details>
      )}
      <p className={styles.sources}>
        Price sources:{' '}
        <a href={priceSources.bls} target="_blank" rel="noreferrer">
          U.S. Bureau of Labor Statistics
        </a>{' '}
        ·{' '}
        <a href={priceSources['open-prices']} target="_blank" rel="noreferrer">
          Open Prices
        </a>
      </p>
      {editing && (
        <ItemEditor
          item={editing}
          lookup={lookup}
          cancelLookup={cancelLookup}
          onClose={() => setEditing(undefined)}
        />
      )}
    </section>
  );
}
