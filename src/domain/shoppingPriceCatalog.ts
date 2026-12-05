import catalog from './shoppingPriceCatalog.json';
import type { ShoppingPrice } from './shoppingPrices';
import { normalizeShoppingName, rankShoppingMatches } from './shoppingSearch';

export function findStaple(query: string) {
  return catalog.staples.find(({ aliases }) => aliases.includes(query));
}

export function catalogSources(id: string) {
  return catalog.retail.find((entry) => entry.id === id)?.observations ?? [];
}

function retailPrice(retail: (typeof catalog.retail)[number]): PricedMatch {
  const { observations } = retail;
  return {
    source: 'retail-catalog',
    catalogId: retail.id,
    cents: Math.round(
      observations.reduce((sum, item) => sum + item.cents, 0) /
        observations.length,
    ),
    date: retail.checkedOn,
    unit: retail.unit,
    match: retail.match,
    samples: observations.length,
  };
}

export type PricedMatch = Exclude<ShoppingPrice, { source: 'manual' }>;

export function lookupRetailCatalogPrice(
  name: string,
): PricedMatch | undefined {
  const query = normalizeShoppingName(name);
  const retail = catalog.retail.find(({ aliases }) => aliases.includes(query));
  return retail ? retailPrice(retail) : undefined;
}

const catalogOptions = [
  ...catalog.retail.map((entry) => ({
    keywords: [
      entry.match,
      ...entry.aliases,
      ...(entry.category
        ? [entry.category, entry.category + ' ' + entry.match]
        : []),
    ],
    price: retailPrice(entry),
  })),
  ...catalog.staples.map(({ aliases, match, unit, date, cents }) => ({
    keywords: [match, ...aliases],
    price: { source: 'bls' as const, match, unit, date, cents },
  })),
];

export function searchPriceCatalog(query: string): PricedMatch[] {
  return rankShoppingMatches(query, catalogOptions, ({ keywords }) => keywords)
    .slice(0, 5)
    .map(({ price }) => price);
}
