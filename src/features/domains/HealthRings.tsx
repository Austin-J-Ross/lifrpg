import styles from './HealthRings.module.css';
import { useEffect, useId, useRef, useState, type CSSProperties } from 'react';
import { domains } from '../../domain/definitions';
import type { Domain } from '../../domain/models';
import { maxDomainHp } from '../../domain/domainHealth';
import { NavLink } from 'react-router';
import { useApp } from '../../state/AppProvider';
function Icon({ name }: { name: Domain }) {
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true">
      {name === 'Financial' ? (
        <>
          <rect x="3" y="5" width="18" height="15" rx="3" />
          <path d="M3 9h18M16 13h5v4h-5a2 2 0 0 1 0-4Z" />
        </>
      ) : name === 'Mental' ? (
        <>
          <path d="M9 18v3h8v-5a7 7 0 1 0-12-5l-2 4h4v3h2Z" />
          <path d="m10 10 2 2 4-4" />
        </>
      ) : (
        <>
          <path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8L12 21l8.8-8.6a5.5 5.5 0 0 0 0-7.8Z" />
          <path d="M3 12h5l2-4 3 8 2-4h6" />
        </>
      )}
    </svg>
  );
}

const statsRoutes = {
  Physical: { path: '/physical', label: 'Phys. Stats' },
  Mental: { path: '/mental', label: 'Mntl. Stats' },
  Financial: { path: '/life', label: 'Life Stats' },
};

export function HealthRings() {
  const {
    state: { domainHealth },
  } = useApp();
  const [stats, setStats] = useState<Domain | null>(null);
  const statsLink = useRef<HTMLAnchorElement>(null);
  const shortcutId = useId();

  useEffect(() => {
    if (stats) statsLink.current?.focus({ preventScroll: true });
  }, [stats]);
  const readings = domains.map((domain) => ({
    ...domain,
    value: domainHealth?.domains[domain.name].hp ?? maxDomainHp,
  }));

  return (
    <>
      {stats && (
        <div
          className={styles.scrim}
          aria-hidden="true"
          onClick={() => setStats(null)}
        />
      )}
      {readings.map((domain) => (
        <div
          key={domain.name}
          className={styles.slot}
          data-open={stats === domain.name}
          onKeyDown={(event) => {
            if (event.key !== 'Escape') return;
            setStats(null);
            event.currentTarget.querySelector('button')?.focus();
          }}
        >
          <button
            type="button"
            aria-label={domain.name + ' health'}
            aria-expanded={stats === domain.name}
            aria-controls={stats === domain.name ? shortcutId : undefined}
            className={styles['health-domain']}
            style={{ '--health': domain.value } as CSSProperties}
            aria-description={domain.value + ' of ' + maxDomainHp + ' HP'}
            onClick={() => setStats(stats === domain.name ? null : domain.name)}
          >
            <span className={styles['health-ring']}>
              <span className={styles['health-domain-icon']}>
                <Icon name={domain.name} />
              </span>
            </span>
          </button>
          {stats === domain.name && (
            <NavLink
              ref={statsLink}
              id={shortcutId}
              className={styles.stats}
              to={statsRoutes[domain.name].path}
              aria-label={statsRoutes[domain.name].label}
              onClick={() => setStats(null)}
            >
              Stats
            </NavLink>
          )}
        </div>
      ))}
    </>
  );
}
