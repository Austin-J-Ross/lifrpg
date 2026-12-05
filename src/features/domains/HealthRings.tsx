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
  const [selected, setSelected] = useState<Domain | null>(null);
  const [stats, setStats] = useState<Domain | null>(null);
  const press = useRef<{
    timer: ReturnType<typeof setTimeout>;
    x: number;
    y: number;
  } | null>(null);
  const held = useRef(false);
  const statsLink = useRef<HTMLAnchorElement>(null);
  const trayId = useId();

  function cancelPress() {
    if (press.current) clearTimeout(press.current.timer);
    press.current = null;
  }

  useEffect(() => cancelPress, []);

  function showStats(domain: Domain) {
    setSelected(null);
    setStats(domain);
  }

  useEffect(() => {
    if (stats) statsLink.current?.focus({ preventScroll: true });
  }, [stats]);
  const readings = domains.map((domain) => ({
    ...domain,
    value: domainHealth?.domains[domain.name].hp ?? maxDomainHp,
  }));
  const active = readings.find(({ name }) => name === selected);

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
            setSelected(null);
            event.currentTarget.querySelector('button')?.focus();
          }}
        >
          <button
            type="button"
            aria-label={domain.name + ' health'}
            aria-expanded={selected === domain.name}
            aria-controls={trayId}
            className={styles['health-domain']}
            style={{ '--health': domain.value } as CSSProperties}
            aria-description="Press and hold or press Arrow Up for stats."
            title="Hold for stats"
            onPointerDown={(event) => {
              if (!event.isPrimary || event.button !== 0) return;
              cancelPress();
              held.current = false;
              event.currentTarget.setPointerCapture(event.pointerId);
              press.current = {
                x: event.clientX,
                y: event.clientY,
                timer: setTimeout(() => {
                  held.current = true;
                  showStats(domain.name);
                }, 500),
              };
            }}
            onPointerMove={(event) => {
              const start = press.current;
              if (
                start &&
                Math.hypot(event.clientX - start.x, event.clientY - start.y) >
                  10
              )
                cancelPress();
            }}
            onPointerUp={cancelPress}
            onPointerCancel={cancelPress}
            onLostPointerCapture={cancelPress}
            onContextMenu={(event) => event.preventDefault()}
            onKeyDown={(event) => {
              if (
                event.key === 'ArrowUp' ||
                event.key === 'ContextMenu' ||
                (event.shiftKey && event.key === 'F10')
              ) {
                event.preventDefault();
                showStats(domain.name);
              }
            }}
            onClick={(event) => {
              if (event.detail && held.current) {
                held.current = false;
                return;
              }
              setStats(null);
              setSelected(selected === domain.name ? null : domain.name);
            }}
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
      <div id={trayId} hidden={!active} className={styles.tray}>
        {active && (
          <section
            aria-label={active.name + ' health'}
            style={{ '--health': active.value } as CSSProperties}
          >
            <div className={styles.heading}>
              <h3>{active.name} health</h3>
              <span>
                {active.value} / {maxDomainHp} HP
              </span>
            </div>
            <div
              className={styles.meter}
              role="meter"
              aria-label={active.name + ' health'}
              aria-valuemin={0}
              aria-valuemax={maxDomainHp}
              aria-valuenow={active.value}
            >
              <span />
            </div>
            {active.metrics.length > 0 && (
              <ul className={styles.metrics}>
                {active.metrics.map((metric) => (
                  <li key={metric}>{metric}</li>
                ))}
              </ul>
            )}
          </section>
        )}
      </div>
    </>
  );
}
