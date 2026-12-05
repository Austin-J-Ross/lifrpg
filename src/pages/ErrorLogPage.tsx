import { useState } from 'react';
import { Modal } from '../components/ui/Modal';
import { PageHeading } from '../components/ui/PageHeading';
import { useApp } from '../state/AppProvider';
import styles from './ErrorLogPage.module.css';

const formatDate = new Intl.DateTimeFormat(undefined, {
  dateStyle: 'medium',
  timeStyle: 'short',
});

function summarize(message: string) {
  const firstLine = message.split('\n', 1)[0];
  return firstLine.length > 160 || firstLine.length < message.length
    ? firstLine.slice(0, 160) + '…'
    : firstLine;
}

export function ErrorLogPage() {
  const { errorEntries, errorLogPersistent, clearErrorLog } = useApp();
  const [confirmClear, setConfirmClear] = useState(false);

  return (
    <section className={'page ' + styles.page}>
      <PageHeading title="Error Log" showQuestBadge={false} />
      <div className={styles.toolbar}>
        <p>
          {errorLogPersistent
            ? 'Recent errors saved on this device.'
            : 'Recent errors are available for this session.'}
        </p>
        {errorEntries.length > 0 && (
          <button
            type="button"
            className="small-button"
            onClick={() => setConfirmClear(true)}
          >
            Clear log
          </button>
        )}
      </div>
      {errorEntries.length ? (
        <ol className={styles.entries} aria-label="Recent errors">
          {errorEntries.map(({ id, at, source, message, details }) => (
            <li key={id} className={'surface ' + styles.entry}>
              <div className={styles.heading}>
                <h2>{source}</h2>
                <time dateTime={new Date(at).toISOString()}>
                  {formatDate.format(at)}
                </time>
              </div>
              <p>{summarize(message)}</p>
              <details className={styles.details}>
                <summary>Full error details</summary>
                <pre>
                  {details && !details.includes(message)
                    ? message + '\n\n' + details
                    : (details ?? message)}
                </pre>
              </details>
            </li>
          ))}
        </ol>
      ) : (
        <p className={'surface ' + styles.empty}>No errors logged.</p>
      )}
      {confirmClear && (
        <Modal title="Clear error log?" onClose={() => setConfirmClear(false)}>
          <p>This removes all recorded error entries.</p>
          <div className="actions">
            <button
              type="button"
              autoFocus
              onClick={() => setConfirmClear(false)}
            >
              Cancel
            </button>
            <button
              type="button"
              className="primary"
              onClick={() => {
                clearErrorLog();
                setConfirmClear(false);
              }}
            >
              Clear log
            </button>
          </div>
        </Modal>
      )}
    </section>
  );
}
