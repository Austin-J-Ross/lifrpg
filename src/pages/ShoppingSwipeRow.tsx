import { useRef, useState, type PointerEvent, type ReactNode } from 'react';
import styles from './ShoppingPage.module.css';

const swipeThreshold = 0.3;
const dragSlop = 8;

export function ShoppingSwipeRow({
  children,
  onPurchase,
  onEdit,
}: {
  children: ReactNode;
  onPurchase?: () => void;
  onEdit: () => void;
}) {
  const gesture = useRef<{
    id: number;
    x: number;
    y: number;
    width: number;
    swiping: boolean;
  } | null>(null);
  const suppressClick = useRef(false);
  const [offset, setOffset] = useState(0);
  const [dragging, setDragging] = useState(false);
  const [direction, setDirection] = useState<'left' | 'right'>('right');
  const [ready, setReady] = useState(false);

  function start(event: PointerEvent<HTMLLIElement>) {
    if (!event.isPrimary || event.button !== 0) return;
    suppressClick.current = false;
    gesture.current = {
      id: event.pointerId,
      x: event.clientX,
      y: event.clientY,
      width: event.currentTarget.getBoundingClientRect().width,
      swiping: false,
    };
  }

  function move(event: PointerEvent<HTMLLIElement>) {
    const current = gesture.current;
    if (!current || current.id !== event.pointerId) return;
    const x = event.clientX - current.x;
    const y = event.clientY - current.y;
    if (!current.swiping) {
      if (Math.abs(y) > dragSlop && Math.abs(y) >= Math.abs(x)) {
        gesture.current = null;
        return;
      }
      if (Math.abs(x) <= dragSlop || Math.abs(y) >= Math.abs(x)) return;
      current.swiping = true;
      suppressClick.current = true;
      // Capture after identifying a swipe so taps still reach the row controls.
      event.currentTarget.setPointerCapture(event.pointerId);
      setDragging(true);
    }
    if (x !== 0) setDirection(x < 0 ? 'left' : 'right');
    setOffset(
      Math.max(-current.width, Math.min(x, onPurchase ? current.width : 0)),
    );
    setReady(
      (x < 0 || Boolean(onPurchase)) &&
        Math.abs(x) >= current.width * swipeThreshold,
    );
  }

  function finish(event: PointerEvent<HTMLLIElement>) {
    const current = gesture.current;
    if (!current || current.id !== event.pointerId) return;
    gesture.current = null;
    setDragging(false);
    setOffset(0);
    setReady(false);
    if (event.type !== 'pointerup' || !current.swiping) return;
    const offset = event.clientX - current.x;
    const threshold = current.width * swipeThreshold;
    if (offset <= -threshold) onEdit();
    if (offset >= threshold) onPurchase?.();
  }

  return (
    <li
      className={styles.row}
      onPointerDown={start}
      onPointerMove={move}
      onPointerUp={finish}
      onPointerCancel={finish}
      onLostPointerCapture={(event) => {
        if (event.target === event.currentTarget) finish(event);
      }}
      onPointerLeave={(event) => {
        if (!gesture.current?.swiping) finish(event);
      }}
      onClickCapture={(event) => {
        if (event.detail === 0 || !suppressClick.current) return;
        event.preventDefault();
        event.stopPropagation();
      }}
    >
      <div
        className={styles.swipeAction}
        data-direction={direction}
        data-ready={ready}
        aria-hidden="true"
      >
        {direction === 'left' ? 'Edit' : 'Purchased'}
      </div>
      <div
        className={styles.rowFace}
        data-dragging={dragging}
        style={
          offset ? { transform: 'translateX(' + offset + 'px)' } : undefined
        }
      >
        {children}
      </div>
    </li>
  );
}
