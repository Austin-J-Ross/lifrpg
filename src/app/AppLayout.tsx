import { useEffect } from 'react';
import { NavLink, Link, Outlet, useLocation } from 'react-router';
import { HealthRings } from '../features/domains/HealthRings';
import { TaskTypeIcon } from '../features/quests/TaskTypeIcon';
import { useApp } from '../state/AppProvider';
const pages = [
  ['home', 'Home', '▦'],
  ['physical', 'Phys. Stats', '♙'],
  ['mental', 'Mntl. Stats', '◇'],
  ['life', 'Life Stats', '⌂'],
];
const pageTitles: Record<string, string> = {
  '/classes': 'Classes',
  '/about': 'About',
  '/backups': 'Backups',
  '/error-log': 'Error Log',
  '/quests': 'Quest Log',
  '/shopping': 'Shopping List',
  '/mental': 'Mental Stats',
  '/domain-health': 'Domain Health',
  '/completion-sound': 'Completion sound',
};
export function AppLayout() {
  const location = useLocation();
  const { notice, storageError } = useApp();
  const page =
    pageTitles[location.pathname] ??
    pages.find(([key]) => location.pathname === '/' + key)?.[1] ??
    'Home';
  useEffect(() => {
    document.title = 'Quest | ' + page;
    window.scrollTo(0, 0);
    document
      .querySelector<HTMLElement>('main h1')
      ?.focus({ preventScroll: true });
  }, [location.pathname, page]);

  return (
    <div className="app">
      <main id="top">
        {storageError && (
          <p className="storage-warning" role="alert">
            {storageError} <Link to="/backups">Manage backups</Link>
          </p>
        )}
        <Outlet />
      </main>
      <nav className="nav bottom-nav" aria-label="Main navigation">
        <NavLink className="home-nav-icon" to="/home" aria-label="Home">
          <TaskTypeIcon kind="quest" decorative />
        </NavLink>
        <HealthRings key={location.pathname} />
        <NavLink
          className="chest-nav-icon"
          to="/shopping"
          aria-label="Shopping List"
        >
          <svg
            viewBox="0 0 24 24"
            width="25"
            height="25"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.6"
            strokeLinejoin="round"
            aria-hidden="true"
          >
            <path d="M3 11h18v9H3zM3 11V9a4 4 0 0 1 4-4h10a4 4 0 0 1 4 4v2M6 14v6m12-6v6" />
            <path d="M10 10h4v5h-4z" fill="var(--surface)" />
          </svg>
        </NavLink>
      </nav>
      <div id="toast" role="status" aria-live="polite">
        {notice}
      </div>
    </div>
  );
}
