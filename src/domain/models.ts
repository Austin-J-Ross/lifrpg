import type { ShoppingPrice } from './shoppingPrices';
import type { Measurement } from './measurements';
import type { QuestSize } from './definitions';
import type { PhysicalProfile } from './physical';
import type { MentalProfile } from './mental';
import type { LifeStats } from './life';
import type { DomainHealth } from './domainHealth';

export const domainNames = ['Physical', 'Mental', 'Financial'] as const;
export type Domain = (typeof domainNames)[number];
export const categories = [
  'personal',
  'artistic',
  'professional',
  'general',
] as const;
export type Category = (typeof categories)[number];
export interface Profile {
  firstName: string;
  lastName: string;
  pronouns: string;
  location: string;
  bio: string;
  portrait?: string;
}
export interface Skill {
  id: string;
  name: string;
  xp: number;
}
export interface CharacterClass {
  id: string;
  name: string;
  category: Category;
  domain: Domain;
  summary: string;
  level: number;
  xp: number;
  max: number;
  color: string;
  tint: string;
  skills: Skill[];
}
export const questKinds = ['quest', 'habit'] as const;
export type QuestKind = (typeof questKinds)[number];
export interface Quest {
  id: string;
  title: string;
  classId: string;
  skillId: string;
  deadline: number;
  xp: number;
  rate: number;
  noDamage: boolean;
  kind?: QuestKind;
  size?: QuestSize;
  completedAt?: number;
  damageTargets?: Domain[];
  damageDealt?: number;
  damageByDomain?: Partial<Record<Domain, number>>;
}
export interface ShoppingItem {
  id: string;
  name: string;
  purchased: boolean;
  purchasedAt?: number;
  price?: ShoppingPrice;
}

export interface AppState {
  version: 2;
  profile: Profile;
  classes: CharacterClass[];
  quests: Quest[];
  shoppingItems?: ShoppingItem[];
  measurements?: Measurement[];
  physical?: PhysicalProfile;
  mental?: MentalProfile;
  life?: LifeStats;
  domainHealth?: DomainHealth;
}
export function emptyState(): AppState {
  return {
    version: 2,
    profile: {
      firstName: '',
      lastName: '',
      pronouns: '',
      location: '',
      bio: '',
    },
    classes: [],
    quests: [],
  };
}
