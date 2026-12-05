import { maxCostCents } from './life';

interface SourcedPrice {
  cents: number;
  date: string;
  unit: string;
  match: string;
}

export type ShoppingPrice =
  | { source: 'manual'; cents: number }
  | (SourcedPrice & { source: 'bls' })
  | (SourcedPrice & { source: 'open-prices'; samples: number });

export const priceSources = {
  bls: 'https://www.bls.gov/charts/consumer-price-index/consumer-price-index-average-price-data.htm',
  'open-prices': 'https://prices.openfoodfacts.org/',
};

const stapleGroups = [
  {
    aliases: ['milk', 'whole milk'],
    code: '709112',
    match: 'Whole milk',
    unit: 'gallon',
  },
  {
    aliases: ['eggs', 'egg', 'large eggs', 'dozen eggs'],
    code: '708111',
    match: 'Large grade A eggs',
    unit: 'dozen',
  },
  {
    aliases: ['banana', 'bananas'],
    code: '711211',
    match: 'Bananas',
    unit: 'lb',
  },
  {
    aliases: ['bread', 'white bread'],
    code: '702111',
    match: 'White bread',
    unit: 'lb',
  },
  {
    aliases: ['rice', 'white rice'],
    code: '701312',
    match: 'Long-grain white rice',
    unit: 'lb',
  },
  {
    aliases: ['ground beef'],
    code: '703112',
    match: 'Ground beef',
    unit: 'lb',
  },
  {
    aliases: ['chicken', 'whole chicken'],
    code: '706111',
    match: 'Whole chicken',
    unit: 'lb',
  },
  {
    aliases: ['potato', 'potatoes', 'white potatoes'],
    code: '712112',
    match: 'White potatoes',
    unit: 'lb',
  },
  {
    aliases: ['orange', 'oranges', 'navel oranges'],
    code: '711311',
    match: 'Navel oranges',
    unit: 'lb',
  },
  {
    aliases: ['tomato', 'tomatoes'],
    code: '712311',
    match: 'Field-grown tomatoes',
    unit: 'lb',
  },
];

function normalize(name: string) {
  return name
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();
}

function asCents(value: number) {
  const cents = Math.round(value * 100);
  return Number.isSafeInteger(cents) && cents > 0 && cents <= maxCostCents
    ? cents
    : undefined;
}

export class PriceLookupTimeout extends Error {}

async function getJson<T>(
  url: string,
  step: string,
  timeout: number,
): Promise<T> {
  const controller = new AbortController();
  const endpoint = url.split('?', 1)[0];
  const timer = setTimeout(() => controller.abort(), timeout);
  try {
    const response = await fetch(url, {
      signal: controller.signal,
      credentials: 'omit',
    });
    if (!response.ok)
      throw Error(step + ' returned HTTP ' + response.status + '.', {
        cause:
          'GET ' +
          endpoint +
          '\nHTTP ' +
          response.status +
          ' ' +
          response.statusText,
      });
    return (await response.json()) as T;
  } catch (error) {
    if (controller.signal.aborted)
      throw new PriceLookupTimeout(
        step +
          ' timed out.\nGET ' +
          endpoint +
          ' exceeded ' +
          timeout / 1000 +
          ' seconds.',
        { cause: error },
      );
    if (error instanceof TypeError)
      throw new Error(
        step + ' could not reach the price service.\nGET ' + endpoint,
        {
          cause: error,
        },
      );
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

interface BlsResponse {
  status: string;
  Results?: {
    series?: { data: { year: string; period: string; value: string }[] }[];
  };
}

async function findStaplePrice(
  staple: (typeof stapleGroups)[number],
): Promise<ShoppingPrice | null> {
  const result = await getJson<BlsResponse>(
    'https://api.bls.gov/publicAPI/v2/timeseries/data/APU0000' +
      staple.code +
      '?latest=true',
    'BLS average price',
    4500,
  );
  if (result.status !== 'REQUEST_SUCCEEDED')
    throw Error('Price service unavailable.');
  const reading = result.Results?.series?.[0]?.data?.[0];
  if (
    !reading ||
    !/^\d{4}$/.test(reading.year) ||
    !/^M(0[1-9]|1[0-2])$/.test(reading.period)
  )
    return null;
  const cents = asCents(Number(reading.value));
  if (cents === undefined) return null;
  return {
    source: 'bls',
    cents,
    date: reading.year + '-' + reading.period.slice(1),
    match: staple.match,
    unit: staple.unit,
  };
}

interface Product {
  code: string;
  product_name: string | null;
  quantity: string | null;
}

interface Observation {
  product_code: string;
  price: number;
  price_per: string | null;
  currency: string;
  date: string;
  duplicate_of: number | null;
}

const openApi = 'https://prices.openfoodfacts.org/api/v1/';

async function findProductPrice(name: string): Promise<ShoppingPrice | null> {
  const productsQuery = new URLSearchParams({
    product_name__like: name,
    size: '30',
  });
  const products = await getJson<{ items: Product[] }>(
    openApi + 'products?' + productsQuery,
    'Open Prices product search',
    25000,
  );
  const query = normalize(name);
  const candidates = products.items.filter(({ code, product_name }) => {
    if (!/^\d{6,20}$/.test(code) || !product_name) return false;
    const words = normalize(product_name).split(' ');
    return query.split(' ').every((word) => words.includes(word));
  });
  if (!candidates.length) return null;

  const oldest = new Date(Date.now() - 365 * 86_400_000)
    .toISOString()
    .slice(0, 10);
  const latest = new Date().toISOString().slice(0, 10);
  const pricesQuery = new URLSearchParams({
    product_code__in: candidates.map(({ code }) => code).join(','),
    currency: 'USD',
    location__osm_address_country_code: 'US',
    duplicate_of__isnull: 'true',
    type: 'PRODUCT',
    date__gte: oldest,
    date__lte: latest,
    order_by: '-date',
    size: '100',
  });
  const observations = await getJson<{ items: Observation[] }>(
    openApi + 'prices?' + pricesQuery,
    'Open Prices price lookup',
    15000,
  );
  const byCode = new Map<string, { prices: number[]; date: string }>();
  for (const observation of observations.items) {
    if (
      observation.currency !== 'USD' ||
      observation.price_per !== null ||
      observation.duplicate_of !== null ||
      !/^\d{4}-\d{2}-\d{2}$/.test(observation.date) ||
      observation.date < oldest ||
      observation.date > latest ||
      asCents(observation.price) === undefined
    )
      continue;
    const existing = byCode.get(observation.product_code);
    if (existing) {
      existing.prices.push(observation.price);
      if (observation.date > existing.date) existing.date = observation.date;
    } else {
      byCode.set(observation.product_code, {
        prices: [observation.price],
        date: observation.date,
      });
    }
  }

  // A barcode identifies one package, so different package sizes are never averaged together.
  const ranked = candidates
    .flatMap((product) => {
      const group = byCode.get(product.code);
      return group ? [{ product, ...group }] : [];
    })
    .sort((a, b) => {
      const exact = (product: Product) =>
        Number(normalize(product.product_name ?? '') === query);
      return (
        exact(b.product) - exact(a.product) ||
        b.prices.length - a.prices.length ||
        b.date.localeCompare(a.date)
      );
    });
  const best = ranked[0];
  if (!best) return null;
  const cents = asCents(
    best.prices.reduce((sum, price) => sum + price, 0) / best.prices.length,
  );
  if (cents === undefined) return null;
  return {
    source: 'open-prices',
    cents,
    date: best.date,
    match: (best.product.product_name ?? name).trim().slice(0, 180),
    unit: best.product.quantity?.trim().slice(0, 100) || 'package',
    samples: best.prices.length,
  };
}

export async function findShoppingPrice(
  name: string,
): Promise<ShoppingPrice | null> {
  const query = normalize(name);
  if (!query) return null;
  const staple = stapleGroups.find(({ aliases }) => aliases.includes(query));
  if (staple) {
    let stapleError: unknown;
    try {
      const price = await findStaplePrice(staple);
      if (price) return price;
    } catch (error) {
      stapleError = error;
    }
    const price = await findProductPrice(name);
    if (!price && stapleError) throw stapleError;
    return price;
  }
  return findProductPrice(name);
}
