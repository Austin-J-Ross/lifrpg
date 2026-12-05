export function normalizeShoppingName(name: string) {
  return name
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();
}

type MatchMode = 'exact' | 'prefix' | 'fuzzy';

function oneEdit(a: string, b: string) {
  if (Math.abs(a.length - b.length) > 1) return false;
  let index = 0;
  while (index < a.length && a[index] === b[index]) index++;
  if (a.length === b.length) {
    return (
      a.slice(index + 1) === b.slice(index + 1) ||
      (a[index] === b[index + 1] &&
        a[index + 1] === b[index] &&
        a.slice(index + 2) === b.slice(index + 2))
    );
  }
  return a.length > b.length
    ? a.slice(index + 1) === b.slice(index)
    : a.slice(index) === b.slice(index + 1);
}

function score(words: string[], phrase: string, mode: MatchMode) {
  const query = words.join(' ');
  if (query === phrase) return 1000;
  if (mode === 'exact') return 0;
  const terms = phrase.split(' ');
  let points = 0;
  let typos = 0;
  for (const word of words) {
    if (terms.includes(word)) points += 12;
    else if (word.length >= 2 && terms.some((term) => term.startsWith(word)))
      points += 8;
    else if (
      mode === 'fuzzy' &&
      word.length >= 4 &&
      typos === 0 &&
      terms.some((term) => oneEdit(word, term))
    ) {
      points += 2;
      typos++;
    } else return 0;
  }
  return points + 1 / (terms.length + 1);
}

export function rankShoppingMatches<T>(
  query: string,
  candidates: readonly T[],
  phrasesFor: (candidate: T) => readonly string[],
  mode: MatchMode = 'fuzzy',
): T[] {
  const normalized = normalizeShoppingName(query);
  if (normalized.length < 2) return [];
  const words = normalized.split(' ');
  return candidates
    .map((item) => ({
      item,
      score: Math.max(
        0,
        ...phrasesFor(item).map((phrase) =>
          score(words, normalizeShoppingName(phrase), mode),
        ),
      ),
    }))
    .filter((entry) => entry.score > 0)
    .sort((a, b) => b.score - a.score)
    .map(({ item }) => item);
}
