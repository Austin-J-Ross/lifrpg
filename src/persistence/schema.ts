import type { ShoppingPrice } from '../domain/shoppingPrices';
import { lookupRetailCatalogPrice } from '../domain/shoppingPriceCatalog';
import {
  categories,
  domainNames,
  questKinds,
  type AppState,
  type CharacterClass,
  type Profile,
  emptyState,
} from '../domain/models';
import { questSizeKeys } from '../domain/definitions';
import { maxDomainHp, type DomainHealth } from '../domain/domainHealth';
import {
  isMonthlyCost,
  lifeStatKeys,
  maxCostCents,
  type LifeStats,
} from '../domain/life';
import {
  mentalStatKeys,
  sentiments,
  type MentalProfile,
  type MentalStats,
} from '../domain/mental';
import {
  bodySections,
  physicalStatKeys,
  unitSystems,
  type PhysicalProfile,
  type PhysicalStats,
} from '../domain/physical';
import {
  measurementKinds,
  validMeasurementDate,
  validMeasurementValue,
  type Measurement,
} from '../domain/measurements';
type RecordValue = Record<string, unknown>;
export function record(value: unknown): RecordValue {
  if (!value || typeof value !== 'object' || Array.isArray(value))
    throw Error('Invalid saved object.');
  return value as RecordValue;
}
function text(value: unknown, max: number, required = false): string {
  if (
    typeof value !== 'string' ||
    value.length > max ||
    (required && !value.trim())
  )
    throw Error('Invalid saved text.');
  return value;
}
function number(value: unknown, min = 0): number {
  if (!Number.isSafeInteger(value) || Number(value) < min)
    throw Error('Invalid saved number.');
  return value as number;
}
function array(value: unknown): unknown[] {
  if (!Array.isArray(value)) throw Error('Invalid saved list.');
  return value;
}
function oneOf<T extends string>(value: unknown, values: readonly T[]): T {
  if (!values.includes(value as T)) throw Error('Invalid saved option.');
  return value as T;
}
function unique(ids: string[]) {
  if (new Set(ids).size !== ids.length)
    throw Error('Duplicate saved identifiers or names.');
}
function profile(value: unknown): Profile {
  const p = record(value);
  const portrait =
    p.portrait === undefined ? undefined : text(p.portrait, 1398140);
  if (
    portrait &&
    !/^data:image\/(?:jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(
      portrait,
    )
  )
    throw Error('Invalid saved portrait.');
  return {
    firstName: text(p.firstName, 40),
    lastName: text(p.lastName, 40),
    pronouns: text(p.pronouns, 40),
    location: text(p.location, 80),
    bio: text(p.bio, 300),
    ...(portrait ? { portrait } : {}),
  };
}
function physicalProfile(value: unknown): PhysicalProfile {
  const raw = record(value);
  const fields = record(raw.stats);
  const stats: PhysicalStats = {};
  for (const key of physicalStatKeys) {
    if (fields[key] === undefined) continue;
    const field = text(fields[key], 80).trim();
    if (field) stats[key] = field;
  }
  const statuses = array(raw.statuses).map((value) => {
    const status = record(value);
    const at = number(status.at);
    if (!Number.isFinite(new Date(at).getTime()))
      throw Error('Invalid body status date.');
    return {
      id: text(status.id, 160, true),
      at,
      section: oneOf(status.section, bodySections),
      message: text(status.message, 500, true).trim(),
    };
  });
  unique(statuses.map(({ id }) => id));
  return {
    stats,
    statuses,
    ...(raw.units === undefined
      ? {}
      : { units: oneOf(raw.units, unitSystems) }),
  };
}

function mentalProfile(value: unknown): MentalProfile {
  const raw = record(value);
  const fields = record(raw.stats);
  const stats: MentalStats = {};
  for (const key of mentalStatKeys) {
    if (fields[key] === undefined) continue;
    const field = text(fields[key], 80).trim();
    if (field) stats[key] = field;
  }
  const logs = array(raw.logs).map((value) => {
    const entry = record(value);
    const at = number(entry.at);
    if (!Number.isFinite(new Date(at).getTime()))
      throw Error('Invalid mental log date.');
    return {
      id: text(entry.id, 160, true),
      at,
      title: text(entry.title, 90, true).trim(),
      description: text(entry.description, 500).trim(),
      sentiment: oneOf(entry.sentiment, sentiments),
    };
  });
  unique(logs.map(({ id }) => id));
  return { stats, logs };
}

function lifeStats(value: unknown): LifeStats {
  const raw = record(value);
  const stats: LifeStats = {};
  for (const key of lifeStatKeys) {
    if (raw[key] === undefined) continue;
    const amount = number(raw[key]);
    if (isMonthlyCost(key) && amount > maxCostCents)
      throw Error('Invalid saved Life Stats value.');
    stats[key] = amount;
  }
  return stats;
}

function shoppingPrice(value: unknown): ShoppingPrice {
  const price = record(value);
  const cents = number(price.cents);
  if (cents > maxCostCents) throw Error('Invalid shopping price.');
  if (price.source === 'manual') return { source: 'manual', cents };
  const date = text(price.date, 10, true);
  if (!/^\d{4}-\d{2}(-\d{2})?$/.test(date))
    throw Error('Invalid shopping price date.');
  const unit = text(price.unit, 100, true);
  const match = text(price.match, 180, true);
  if (price.source === 'bls')
    return { source: 'bls', cents, date, unit, match };
  if (price.source === 'retail-catalog')
    return {
      source: 'retail-catalog',
      cents,
      date,
      unit,
      match,
      samples: number(price.samples, 1),
      catalogId: text(price.catalogId, 80, true),
    };
  if (price.source === 'open-prices') {
    return {
      source: 'open-prices',
      cents,
      date,
      unit,
      match,
      samples: number(price.samples, 1),
    };
  }
  throw Error('Invalid shopping price source.');
}

function domainHealth(value: unknown): DomainHealth {
  const raw = record(value);
  const at = number(raw.at);
  if (!Number.isFinite(new Date(at).getTime()))
    throw Error('Invalid saved health date.');
  const domains = record(raw.domains);
  const readings = domainNames.map((name) => {
    const domain = record(
      domains[name] ??
        (name === 'Financial'
          ? (domains.Shelter ?? domains.Monetary)
          : undefined),
    );
    const hp = number(domain.hp);
    const healing = number(domain.healing);
    if (hp > maxDomainHp || healing > maxDomainHp)
      throw Error('Invalid saved domain HP.');
    return [name, { hp, healing }];
  });
  return {
    at,
    domains: Object.fromEntries(readings) as DomainHealth['domains'],
  };
}

export function validateState(value: unknown): AppState {
  const saved = record(value);
  if (saved.version !== 2)
    throw Error('Unsupported save version. Original data has been retained.');
  const classes = array(saved.classes).map((value): CharacterClass => {
    const c = record(value);
    const skills = array(c.skills).map((value) => {
      const s = record(value);
      return {
        id: text(s.id, 160, true),
        name: text(s.name, 50, true),
        xp: number(s.xp),
      };
    });
    unique(skills.map((s) => s.id));
    unique(skills.map((s) => s.name.toLowerCase()));
    if (!skills.some((s) => s.name === 'General'))
      throw Error('A class must include General.');
    const xp = number(c.xp),
      max = number(c.max, 1);
    if (xp >= max) throw Error('Invalid class progress.');
    const color = text(c.color, 7),
      tint = text(c.tint, 7);
    if (!/^#[0-9a-f]{6}$/i.test(color) || !/^#[0-9a-f]{6}$/i.test(tint))
      throw Error('Invalid class colors.');
    return {
      id: text(c.id, 160, true),
      name: text(c.name, 50, true),
      category: oneOf(c.category, categories),
      domain: oneOf(
        c.domain === 'Shelter' || c.domain === 'Monetary'
          ? 'Financial'
          : c.domain,
        domainNames,
      ),
      summary: text(c.summary, 180),
      level: number(c.level, 1),
      xp,
      max,
      color,
      tint,
      skills,
    };
  });
  unique(classes.map((c) => c.id));
  unique(classes.map((c) => c.name.toLowerCase()));
  const quests = array(saved.quests).map((value) => {
    const q = record(value);
    const classId = text(q.classId, 160, true),
      skillId = text(q.skillId, 160, true);
    const c = classes.find((c) => c.id === classId);
    if (!c?.skills.some((s) => s.id === skillId))
      throw Error('Quest refers to a missing class or skill.');
    const deadline = number(q.deadline, -8640000000000000);
    if (Number.isNaN(new Date(deadline).getTime()))
      throw Error('Invalid quest deadline.');
    const completedAt =
      q.completedAt === undefined ? undefined : number(q.completedAt);
    if (
      completedAt !== undefined &&
      !Number.isFinite(new Date(completedAt).getTime())
    )
      throw Error('Invalid quest completion date.');
    if (typeof q.noDamage !== 'boolean') throw Error('Invalid damage setting.');
    const rate = number(q.rate);
    if (q.noDamage && rate !== 0)
      throw Error('No-damage quests must have zero damage.');
    const damageTargets =
      q.damageTargets === undefined
        ? q.noDamage
          ? []
          : [c.domain]
        : array(q.damageTargets).map((target) => oneOf(target, domainNames));
    unique(damageTargets);
    if (q.noDamage !== (damageTargets.length === 0))
      throw Error('Invalid quest damage targets.');
    const damageDealt =
      q.damageDealt === undefined ? undefined : number(q.damageDealt);
    const damageByDomain =
      q.damageByDomain === undefined
        ? damageDealt === undefined
          ? undefined
          : { [c.domain]: damageDealt }
        : Object.fromEntries(
            Object.entries(record(q.damageByDomain)).map(([domain, amount]) => [
              oneOf(domain, domainNames),
              number(amount),
            ]),
          );
    return {
      id: text(q.id, 160, true),
      title: text(q.title, 90, true),
      classId,
      skillId,
      deadline,
      xp: number(q.xp),
      rate,
      noDamage: q.noDamage,
      damageTargets,
      ...(damageByDomain === undefined ? {} : { damageByDomain }),
      ...(q.kind === undefined ? {} : { kind: oneOf(q.kind, questKinds) }),
      ...(q.size === undefined ? {} : { size: oneOf(q.size, questSizeKeys) }),
      ...(completedAt === undefined ? {} : { completedAt }),
      ...(damageDealt === undefined ? {} : { damageDealt }),
    };
  });
  unique(quests.map((q) => q.id));
  const measurements =
    saved.measurements === undefined
      ? undefined
      : array(saved.measurements).map((value): Measurement => {
          const entry = record(value);
          const date = text(entry.date, 10);
          if (!validMeasurementDate(date) || typeof entry.value !== 'number')
            throw Error('Invalid saved measurement.');
          const measurement = {
            kind: oneOf(entry.kind, measurementKinds),
            date,
            value: entry.value,
            unit: oneOf(entry.unit, ['h', 'lb', 'kg', 'kcal'] as const),
          };
          if (!validMeasurementValue(measurement))
            throw Error('Invalid saved measurement.');
          return measurement;
        });
  if (measurements) unique(measurements.map(({ kind, date }) => kind + date));
  const shoppingItems =
    saved.shoppingItems === undefined
      ? undefined
      : array(saved.shoppingItems).map((value) => {
          const item = record(value);
          if (typeof item.purchased !== 'boolean')
            throw Error('Invalid shopping item status.');
          const name = text(item.name, 90, true);
          const price =
            item.price === undefined
              ? lookupRetailCatalogPrice(name)
              : shoppingPrice(item.price);
          const purchasedAt =
            item.purchased && item.purchasedAt !== undefined
              ? number(item.purchasedAt)
              : undefined;
          if (
            purchasedAt !== undefined &&
            !Number.isFinite(new Date(purchasedAt).getTime())
          )
            throw Error('Invalid shopping purchase date.');
          return {
            id: text(item.id, 160, true),
            name,
            purchased: item.purchased,
            ...(purchasedAt === undefined ? {} : { purchasedAt }),
            ...(price ? { price } : {}),
          };
        });
  if (shoppingItems) unique(shoppingItems.map(({ id }) => id));
  return {
    version: 2,
    ...(shoppingItems === undefined ? {} : { shoppingItems }),
    profile: profile(saved.profile),
    classes,
    quests,
    ...(measurements ? { measurements } : {}),
    ...(saved.physical === undefined
      ? {}
      : { physical: physicalProfile(saved.physical) }),
    ...(saved.mental === undefined
      ? {}
      : { mental: mentalProfile(saved.mental) }),
    ...(saved.life === undefined ? {} : { life: lifeStats(saved.life) }),
    ...(saved.domainHealth === undefined
      ? {}
      : { domainHealth: domainHealth(saved.domainHealth) }),
  };
}
export function decodeState(value: unknown): AppState {
  const raw = record(value);
  if (raw.version === 2) return validateState(raw);
  if (raw.version !== 1)
    throw Error('Unsupported save version. Original data has been retained.');
  const classes = array(raw.classes).map((value, i) => {
    const c = record(value);
    return {
      ...c,
      id: 'legacy-class-' + i,
      category: c.category || 'general',
      summary: c.summary || '',
      skills: array(c.skills).map((value, j) => ({
        ...record(value),
        id: 'legacy-skill-' + i + '-' + j,
      })),
    };
  });
  const quests = array(raw.quests).map((value, i) => {
    const q = record(value);
    const c = classes[number(q.classId)];
    const s = c?.skills.find((s) => record(s).name === q.skill);
    if (!c || !s)
      throw Error('Legacy quest refers to a missing class or skill.');
    return {
      ...q,
      id: 'legacy-quest-' + i,
      classId: c.id,
      skillId: s.id,
      noDamage: q.noDamage === true,
      rate: q.noDamage === true ? 0 : q.rate,
    };
  });
  return validateState({
    version: 2,
    profile: { ...emptyState().profile, ...record(raw.profile ?? {}) },
    classes,
    quests,
  });
}
