/** Keep the whole roster; availability only affects pairing and initial play order.
 * SQL puts the first entries through byes, so reserve those positions last.
 */
export function tournamentDrawOrder(
  ids: string[], teamGame: boolean, isAvailable: (id: string) => boolean,
  random: () => number = Math.random,
): string[] {
  const shuffled = [...ids];
  for (let i = shuffled.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [shuffled[i], shuffled[j]] = [shuffled[j], shuffled[i]];
  }
  const ordered = [...shuffled.filter(isAvailable), ...shuffled.filter(id => !isAvailable(id))];
  const size = teamGame ? 2 : 1;
  const entries = Array.from({length: Math.ceil(ordered.length / size)}, (_, i) => ordered.slice(i * size, (i + 1) * size));
  let bracketSize = 2;
  while (bracketSize < entries.length) bracketSize *= 2;
  const byes = Math.min(entries.length, bracketSize - entries.length);
  return [...entries.slice(entries.length - byes), ...entries.slice(0, entries.length - byes)].flat();
}

export function sameRoster(selected: string[], saved: string[]) {
  return selected.length === saved.length && selected.every(id => saved.includes(id));
}
