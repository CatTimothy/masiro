export class ReadingWidgetItem {
  id: string = '';
  type: number = 0;
  title: string = '';
  progress: string = '';
  compactProgress: string = '';
  sourceName: string = '';
  badge: string = '';
  pageProgress: number = -1;
  coverPath: string = '';
  uri: string = '';
  image: string = '';
}

export class ReadingWidgetData {
  kind: string = 'favorites';
  locked: boolean = false;
  title: string = '';
  subtitle: string = '';
  playing: boolean = false;
  active: boolean = false;
  style: string = 'mask';
  emptyText: string = '';
  uri: string = 'masiro://favorites';
  items: ReadingWidgetItem[] = [];
  dimension: number = 2;
  formImages: Record<string, number> = {};
}

export function isReadingWidgetKind(kind: string): boolean {
  return kind === 'favorites' || kind === 'updates' || kind === 'reading' ||
    kind === 'forumFavorites' || kind === 'postFavorites' || kind === 'tts' ||
    kind === 'ttsGradient';
}

export function readingWidgetHeaderUri(kind: string): string {
  switch (kind) {
    case 'updates':
      return 'masiro://home';
    case 'reading':
      return 'masiro://history';
    case 'tts':
    case 'ttsGradient':
      return 'masiro://tts/resume';
    case 'forumFavorites':
      return 'masiro://favorites?page=1';
    case 'postFavorites':
      return 'masiro://favorites?page=2';
    default:
      return 'masiro://favorites';
  }
}

export function readingWidgetItemUri(kind: string, id: string, type: number): string {
  const novelId = encodeURIComponent(id);
  if (kind === 'reading') {
    return `masiro://reader?novel_id=${novelId}&chapter_id=${type}`;
  }
  if (kind === 'forumFavorites') {
    return `masiro://forum?forum_id=${novelId}`;
  }
  if (kind === 'postFavorites') {
    return `masiro://post?post_id=${novelId}`;
  }
  return `masiro://novel?novel_id=${novelId}`;
}

export function parseReadingWidgetData(json: string): ReadingWidgetData {
  const parsed = JSON.parse(json) as ReadingWidgetData;
  if (parsed === null || typeof parsed !== 'object' || !Array.isArray(parsed.items)) {
    throw new Error('Invalid reading widget snapshot');
  }
  if (typeof parsed.kind !== 'string' || !isReadingWidgetKind(parsed.kind)) {
    throw new Error('Unknown reading widget kind');
  }
  const result = new ReadingWidgetData();
  result.kind = parsed.kind;
  result.locked = parsed.locked === true;
  result.uri = readingWidgetHeaderUri(result.kind);
  result.title = typeof parsed.title === 'string' ? parsed.title : '';
  result.subtitle = typeof parsed.subtitle === 'string' ? parsed.subtitle : '';
  result.playing = parsed.playing === true;
  result.active = parsed.active === true;
  result.style = typeof parsed.style === 'string' ? parsed.style : 'mask';
  result.emptyText = typeof parsed.emptyText === 'string' ? parsed.emptyText : '';
  // A locked snapshot deliberately carries no reading data.
  if (result.locked) return result;
  // The Flutter snapshot can contain up to six entries; a 4*4 card uses at most five.
  parsed.items.slice(0, 6).forEach((item: ReadingWidgetItem) => {
    if (item === null || typeof item !== 'object' || typeof item.id !== 'string' ||
      item.id.length === 0 || typeof item.type !== 'number' ||
      !Number.isSafeInteger(item.type) || typeof item.title !== 'string') return;
    const entry = new ReadingWidgetItem();
    entry.id = item.id;
    entry.type = item.type;
    entry.title = item.title;
    entry.progress = typeof item.progress === 'string' ? item.progress : '';
    entry.compactProgress = typeof item.compactProgress === 'string' ? item.compactProgress : '';
    entry.sourceName = typeof item.sourceName === 'string' ? item.sourceName : '';
    entry.badge = typeof item.badge === 'string' ? item.badge : '';
    entry.pageProgress = typeof item.pageProgress === 'number' &&
      Number.isFinite(item.pageProgress) && item.pageProgress >= 0
      ? Math.min(100, Math.round(item.pageProgress)) : -1;
    entry.coverPath = typeof item.coverPath === 'string' ? item.coverPath : '';
    entry.uri = readingWidgetItemUri(result.kind, item.id, item.type);
    result.items.push(entry);
  });
  return result;
}
