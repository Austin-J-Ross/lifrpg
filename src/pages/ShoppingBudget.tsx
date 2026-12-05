import { useId } from 'react';
import { Link } from 'react-router';
import { useClock } from '../components/ui/useClock';
import type { ShoppingItem } from '../domain/models';
import styles from './ShoppingPage.module.css';

function TreasureChest({ fraction }: { fraction: number }) {
  const id = useId();
  return (
    <svg
      className={styles.treasureChest}
      viewBox="0 0 174 106"
      aria-hidden="true"
    >
      <defs>
        <linearGradient
          id={id + '-gold'}
          x2="0"
          y2="1"
          gradientUnits="objectBoundingBox"
        >
          <stop stopColor="#ffdd83" />
          <stop offset="1" stopColor="#a26931" />
        </linearGradient>
        <linearGradient
          id={id + '-wood'}
          x2="0"
          y2="1"
          gradientUnits="objectBoundingBox"
        >
          <stop stopColor="#945834" />
          <stop offset="1" stopColor="#4c2c24" />
        </linearGradient>
        <clipPath id={id + '-coins'}>
          <rect x="30" y="30" width="113" height="27" />
        </clipPath>
      </defs>
      <ellipse cx="87" cy="98" rx="76" ry="6" fill="#171215" opacity=".72" />
      <path
        d="M24 53 19 31Q20 14 38 10h98q18 6 19 21l-4 22Z"
        fill={'url(#' + id + '-wood)'}
        stroke="#dfa65d"
        strokeWidth="2.5"
      />
      <path
        d="M30 42l-5-11q3-12 14-15h96q12 4 14 14l-5 12Z"
        fill="#3c2623"
        stroke="#70452e"
      />
      <path d="M42 12l-4 28m94-28 4 28" stroke="#b67f43" strokeWidth="5" />
      <path
        d="M18 56l15-15h108l15 15-12 13H31z"
        fill="#20181b"
        stroke="#cc8e4a"
        strokeWidth="2.5"
      />
      <g clipPath={'url(#' + id + '-coins)'}>
        <g
          className={styles.coinPile}
          style={{ transform: 'translateY(' + 24 * (1 - fraction) + 'px)' }}
          fill={'url(#' + id + '-gold)'}
          stroke="#6e4426"
          strokeWidth="1.4"
        >
          <ellipse cx="80" cy="48" rx="12" ry="10" />
          <ellipse cx="97" cy="44" rx="11" ry="10" />
          <ellipse cx="105" cy="53" rx="13" ry="8" />
          <ellipse cx="64" cy="49" rx="10" ry="8" />
          <ellipse cx="52" cy="57" rx="12" ry="7" />
          <ellipse cx="119" cy="54" rx="11" ry="8" />
          <ellipse cx="132" cy="60" rx="9" ry="6" />
          <ellipse cx="83" cy="59" rx="23" ry="7" />
          <path
            d="m93 41 6 5m-28 3 6 2m39 2 5 2"
            fill="none"
            stroke="#f8cf73"
            strokeLinecap="round"
          />
        </g>
      </g>
      <path
        d="M18 57h138l-4 31q-1 7-8 7H29q-7-1-8-7Z"
        fill={'url(#' + id + '-wood)'}
        stroke="#cf9954"
        strokeWidth="2.5"
      />
      <path
        d="M21 69h132M23 83h128"
        stroke="#3e2623"
        strokeWidth="2"
        opacity=".65"
      />
      <path
        d="M24 59h12l2 33H28q-4 0-4-5Zm113 0h13l-2 28q-1 5-5 5h-8Z"
        fill={'url(#' + id + '-gold)'}
        stroke="#8f5c34"
        strokeWidth="1.2"
      />
      <path
        d="M23 59h129"
        stroke="#f2be68"
        strokeWidth="3"
        strokeLinecap="round"
      />
      <rect
        x="77"
        y="57"
        width="20"
        height="23"
        rx="4"
        fill={'url(#' + id + '-gold)'}
        stroke="#533124"
        strokeWidth="1.7"
      />
      <path d="M87 64a3 3 0 0 1 2 5l1 5h-6l1-5a3 3 0 0 1 2-5Z" fill="#4d3026" />
      <g fill="#6d4328">
        <circle cx="30" cy="67" r="1.5" />
        <circle cx="32" cy="86" r="1.5" />
        <circle cx="143" cy="67" r="1.5" />
        <circle cx="141" cy="86" r="1.5" />
      </g>
    </svg>
  );
}

function spending(items: ShoppingItem[]) {
  return items.reduce(
    (totals, item) => {
      if (item.price) totals.cents += item.price.cents;
      else totals.unpriced++;
      return totals;
    },
    { cents: 0, unpriced: 0 },
  );
}

export function ShoppingBudget({
  pending,
  purchased,
  target,
  formatPrice,
}: {
  pending: ShoppingItem[];
  purchased: ShoppingItem[];
  target?: number;
  formatPrice: (cents: number) => string;
}) {
  const now = new Date(useClock());
  const start = new Date(now.getFullYear(), now.getMonth(), 1).getTime();
  const end = new Date(now.getFullYear(), now.getMonth() + 1, 1).getTime();
  const planned = spending(pending);
  const spent = spending(
    purchased.filter(
      ({ purchasedAt }) =>
        purchasedAt !== undefined && purchasedAt >= start && purchasedAt < end,
    ),
  );
  const remaining = target === undefined ? undefined : target - spent.cents;
  const fraction =
    target && remaining !== undefined ? Math.max(0, remaining / target) : 0;

  return (
    <section
      aria-label="Shopping budget"
      className={'surface ' + styles.summary}
    >
      <dl className={styles.budgetStats}>
        <div>
          <dt>Planned</dt>
          <dd>{formatPrice(planned.cents)}</dd>
          {planned.unpriced > 0 && (
            <dd className={styles.unpriced}>{planned.unpriced} unpriced</dd>
          )}
        </div>
        <div>
          <dt>Purchased this month</dt>
          <dd>{formatPrice(spent.cents)}</dd>
          {spent.unpriced > 0 && (
            <dd className={styles.unpriced}>{spent.unpriced} unpriced</dd>
          )}
        </div>
        <div>
          <dt>Target</dt>
          <dd>
            <Link to="/life" title="Shopping target in Life Stats">
              {target === undefined ? 'Set target' : formatPrice(target)}
            </Link>
          </dd>
        </div>
      </dl>
      <div className={styles.chestRow}>
        <TreasureChest fraction={fraction} />
        {remaining !== undefined && (
          <div className={styles.remaining} role="status">
            <strong>{formatPrice(Math.abs(remaining))}</strong>
            <span>
              {remaining < 0 ? 'Over target' : 'Remaining this month'}
            </span>
          </div>
        )}
      </div>
    </section>
  );
}
