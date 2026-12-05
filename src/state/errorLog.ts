import { useCallback, useEffect, useRef, useState } from 'react';
import { createId } from '../domain/identity';
import type { StorageAdapter } from '../persistence/storage';

const storageKey = 'quest-error-log-v1';
const maxEntries = 50;

interface ErrorEntry {
  id: string;
  at: number;
  source: string;
  message: string;
  details?: string;
}

export function errorMessage(reason: unknown, fallback: string): string {
  if (reason instanceof Error && reason.message) return reason.message;
  return typeof reason === 'string' && reason ? reason : fallback;
}

function describeError(reason: unknown): string | undefined {
  const parts: string[] = [];
  const seen = new Set<Error>();
  while (reason instanceof Error && !seen.has(reason)) {
    seen.add(reason);
    const heading = reason.name + ': ' + reason.message;
    parts.push(
      reason.stack?.startsWith(heading)
        ? reason.stack
        : [heading, reason.stack].filter(Boolean).join('\n'),
    );
    reason = reason.cause;
  }
  if (typeof reason === 'string' && reason) parts.push(reason);
  return parts.length ? parts.join('\n\nCaused by:\n') : undefined;
}

function readLog(storage: StorageAdapter) {
  try {
    const entries: unknown = JSON.parse(storage.getItem(storageKey) ?? '[]');
    return {
      entries: Array.isArray(entries)
        ? entries
            .filter(
              (entry): entry is ErrorEntry =>
                entry !== null &&
                typeof entry === 'object' &&
                typeof entry.id === 'string' &&
                typeof entry.at === 'number' &&
                Number.isFinite(new Date(entry.at).getTime()) &&
                typeof entry.source === 'string' &&
                typeof entry.message === 'string' &&
                (entry.details === undefined ||
                  typeof entry.details === 'string'),
            )
            .slice(0, maxEntries)
        : [],
      persistent: true,
    };
  } catch {
    return { entries: [], persistent: false };
  }
}

export function useErrorLog(storage: StorageAdapter, demo: boolean) {
  const [initial] = useState(() =>
    demo ? { entries: [], persistent: false } : readLog(storage),
  );
  const [entries, setEntries] = useState<ErrorEntry[]>(initial.entries);
  const [persistent, setPersistent] = useState(initial.persistent);
  const lastSaved = useRef(initial.entries);

  const reportError = useCallback(
    (source: string, message: string, reason?: unknown) => {
      const entry = {
        id: createId(),
        at: Date.now(),
        source: source.slice(0, 80),
        message,
        details: describeError(reason),
      };
      setEntries((previous) => {
        const last = previous[0];
        if (
          last?.source === entry.source &&
          last.message === entry.message &&
          last.details === entry.details &&
          entry.at >= last.at &&
          entry.at - last.at <= 3000
        )
          return previous;
        return [entry, ...previous].slice(0, maxEntries);
      });
    },
    [],
  );

  useEffect(() => {
    if (demo || entries === lastSaved.current) return;
    try {
      storage.setItem(storageKey, JSON.stringify(entries));
      lastSaved.current = entries;
      setPersistent(true);
    } catch {
      // The existing entries remain readable for this session.
      setPersistent(false);
    }
  }, [demo, entries, storage]);

  useEffect(() => {
    function onError(event: ErrorEvent) {
      reportError(
        'App runtime',
        event.message || 'An unexpected error occurred.',
        event.error,
      );
    }
    function onRejection(event: PromiseRejectionEvent) {
      reportError(
        'App runtime',
        errorMessage(event.reason, 'An asynchronous operation failed.'),
        event.reason,
      );
    }
    window.addEventListener('error', onError);
    window.addEventListener('unhandledrejection', onRejection);
    return () => {
      window.removeEventListener('error', onError);
      window.removeEventListener('unhandledrejection', onRejection);
    };
  }, [reportError]);

  return {
    errorEntries: entries,
    errorLogPersistent: persistent,
    reportError,
    clearErrorLog: () => setEntries([]),
  };
}
