import { createId } from '../../domain/identity';
import styles from './QuestForm.module.css';
import { useState, type FormEvent } from 'react';
import { Link } from 'react-router';
import { useApp } from '../../state/AppProvider';
import {
  questSizeFor,
  questSizes,
  questSizeKeys,
  type QuestSize,
} from '../../domain/definitions';
import {
  domainNames,
  type Domain,
  type Quest,
  type QuestKind,
} from '../../domain/models';
import { questDamageTargets } from '../../domain/domainHealth';
import { localDateValue, deadlineForDate } from '../../domain/deadlines';
import { Modal } from '../../components/ui/Modal';
export function QuestForm({
  onClose,
  quest,
}: {
  onClose: () => void;
  quest?: Quest;
}) {
  const { state, send, notify, notice } = useApp();
  const previousDate = quest && localDateValue(new Date(quest.deadline));
  const previousSize = quest && (quest.size ?? questSizeFor(quest.xp));
  const [title, setTitle] = useState(quest?.title ?? ''),
    [classId, setClassId] = useState(
      quest?.classId ?? state.classes[0]?.id ?? '',
    ),
    [skillId, setSkillId] = useState(
      quest?.skillId ?? state.classes[0]?.skills[0]?.id ?? '',
    ),
    [date, setDate] = useState(
      () => previousDate ?? localDateValue(new Date()),
    ),
    [size, setSize] = useState<QuestSize>(previousSize ?? 'medium'),
    [kind, setKind] = useState<QuestKind>(quest?.kind ?? 'quest'),
    [chosenTargets, setChosenTargets] = useState<Domain[] | null>(null),
    [showError, setShowError] = useState(false);
  const entry = state.classes.find((c) => c.id === classId);
  const targets =
    chosenTargets ??
    (entry
      ? quest
        ? questDamageTargets(quest, entry.domain)
        : [entry.domain]
      : []);
  const selectedSkill = entry?.skills.find((skill) => skill.id === skillId);
  const xp = quest && size === previousSize ? quest.xp : questSizes[size].xp;
  const rate =
    quest && size === previousSize && !quest.noDamage
      ? quest.rate
      : questSizes[size].rate;
  const isHabit = kind === 'habit';
  const dateLabel =
    date === localDateValue(new Date())
      ? 'Today'
      : date
        ? new Date(date + 'T12:00').toLocaleDateString(undefined, {
            month: 'short',
            day: 'numeric',
            year: 'numeric',
          })
        : 'Choose a date';
  function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const deadline =
      quest && date === previousDate ? quest.deadline : deadlineForDate(date);
    if (!Number.isFinite(deadline)) {
      notify('Enter a valid deadline.');
      setShowError(true);
      return;
    }
    if (
      send({
        type: quest ? 'quest/edit' : 'quest/create',
        id: quest?.id ?? createId(),
        title,
        classId,
        skillId,
        deadline,
        size,
        kind,
        noDamage: targets.length === 0,
        damageTargets: targets,
      })
    ) {
      notify(
        quest
          ? 'Changes saved.'
          : kind === 'habit'
            ? 'Habit added.'
            : 'Quest added.',
      );
      onClose();
    } else {
      setShowError(true);
    }
  }
  if (!state.classes.length) {
    return (
      <Modal title="New quest" onClose={onClose}>
        <p>Quests need a class and skill. Create a class to get started.</p>
        <div className="actions">
          <button type="button" onClick={onClose}>
            Cancel
          </button>
          <Link className="add-button" to="/classes">
            Go to Classes
          </Link>
        </div>
      </Modal>
    );
  }
  return (
    <Modal
      title={
        quest
          ? isHabit
            ? 'Edit habit'
            : 'Edit quest'
          : isHabit
            ? 'New habit'
            : 'New quest'
      }
      onClose={onClose}
      className={styles.dialog}
    >
      <button
        type="button"
        className={styles.close}
        onClick={onClose}
        aria-label="Close"
      >
        ×
      </button>
      <form
        onSubmit={submit}
        className={styles.form}
        onInvalid={(event) => {
          const section = (event.target as HTMLElement).closest('details');
          if (section) section.open = true;
        }}
      >
        <div className={styles.body}>
          <label>
            Title
            <input
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              required
              maxLength={90}
            />
          </label>
          <fieldset className={styles.type}>
            <legend>Type</legend>
            <div className={styles.choices}>
              <label>
                <input
                  type="radio"
                  name="kind"
                  checked={!isHabit}
                  onChange={() => setKind('quest')}
                />
                Quest
              </label>
              <label>
                <input
                  type="radio"
                  name="kind"
                  checked={isHabit}
                  onChange={() => setKind('habit')}
                />
                Habit
              </label>
            </div>
          </fieldset>
          <details>
            <summary>
              <strong>Class and skill</strong>
              <span>
                {[entry?.name, selectedSkill?.name].filter(Boolean).join(' · ')}
              </span>
            </summary>
            <label>
              Class
              <select
                value={classId}
                onChange={(e) => {
                  const next = state.classes.find(
                    (c) => c.id === e.target.value,
                  );
                  if (quest && chosenTargets === null)
                    setChosenTargets(targets);
                  setClassId(e.target.value);
                  setSkillId(
                    next?.skills.find((skill) => skill.name === 'General')
                      ?.id ?? '',
                  );
                }}
                required
              >
                {state.classes.map((c) => (
                  <option value={c.id} key={c.id}>
                    {c.name}
                  </option>
                ))}
              </select>
            </label>
            <label>
              Skill
              <select
                value={skillId}
                onChange={(e) => setSkillId(e.target.value)}
                required
              >
                {entry?.skills.map((skill) => (
                  <option value={skill.id} key={skill.id}>
                    {skill.name}
                  </option>
                ))}
              </select>
            </label>
          </details>
          <details>
            <summary>
              <strong>Due date</strong>
              <span>{dateLabel}</span>
            </summary>
            <label>
              Deadline
              <input
                type="date"
                value={date}
                onChange={(e) => setDate(e.target.value)}
                min="1900-01-01"
                max="9999-12-31"
                required
                aria-describedby="deadline-help"
              />
            </label>
            <p id="deadline-help" className="form-note">
              Due at 11:59 PM local time.
            </p>
          </details>
          <details>
            <summary>
              <strong>Size, reward, and damage</strong>
              <span>
                {questSizes[size].label} · {xp} XP ·{' '}
                {targets.length
                  ? `−${rate} HP/day ${targets.length > 1 ? 'each ·' : 'to'} ${targets.join(', ')}`
                  : 'No damage'}
              </span>
            </summary>
            <label>
              Quest size
              <input
                type="range"
                className={styles.slider}
                min={0}
                max={questSizeKeys.length - 1}
                step={1}
                value={questSizeKeys.indexOf(size)}
                aria-valuetext={
                  questSizes[size].label +
                  ' · ' +
                  xp +
                  ' XP · ' +
                  (targets.length
                    ? rate + ' HP per day per selected health bar'
                    : 'No damage')
                }
                onChange={(e) => setSize(questSizeKeys[e.target.valueAsNumber])}
              />
            </label>
            <div className={styles.sizeLabels} aria-hidden="true">
              {questSizeKeys.map((key) => (
                <span key={key} data-selected={key === size}>
                  {questSizes[key].label}
                </span>
              ))}
            </div>
            <fieldset className={styles.health}>
              <legend>Damage applies to</legend>
              {domainNames.map((domain) => (
                <label key={domain}>
                  <input
                    type="checkbox"
                    checked={targets.includes(domain)}
                    onChange={(e) =>
                      setChosenTargets(
                        e.target.checked
                          ? domainNames.filter(
                              (name) =>
                                name === domain || targets.includes(name),
                            )
                          : targets.filter((name) => name !== domain),
                      )
                    }
                  />
                  {domain} health
                </label>
              ))}
            </fieldset>
            <p className="form-note">
              Each selected health bar takes the full daily damage after the
              deadline.
            </p>
          </details>
          <details>
            <summary>
              <strong>Info</strong>
            </summary>
            <ul className={styles.info}>
              <li>
                A quest is a one-time task. Completing a habit creates a new one
                for the next day.
              </li>
              <li>Completing either awards XP to its class and skill.</li>
              <li>
                Class sets the default damage target. You can change it or clear
                every target to skip damage.
              </li>
              <li>
                Daily damage starts at midnight after the deadline and applies
                in full to each selected health bar.
              </li>
            </ul>
          </details>
        </div>
        <footer className={styles.footer}>
          {showError && notice && <p role="alert">{notice}</p>}
          <button className={styles.primary} disabled={!entry}>
            {quest ? 'Save changes' : isHabit ? 'Create Habit' : 'Create Quest'}
          </button>
        </footer>
      </form>
    </Modal>
  );
}
