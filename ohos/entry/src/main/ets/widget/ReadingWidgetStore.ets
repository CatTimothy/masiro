import { fileIo as fs } from '@kit.CoreFileKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import {
  ReadingWidgetData,
  ReadingWidgetItem,
  isReadingWidgetKind,
  parseReadingWidgetData,
  readingWidgetHeaderUri,
} from './ReadingWidgetData';

class ReadingForm {
  id: string;
  dimension: number;
  kind: string;

  constructor(id: string, dimension: number, kind: string) {
    this.id = id;
    this.dimension = dimension;
    this.kind = kind;
  }
}

export class ReadingWidgetBinding {
  data: formBindingData.FormBindingData;
  hasContent: boolean;
  private files: fs.File[];

  constructor(data: ReadingWidgetData, files: fs.File[]) {
    this.files = files;
    this.hasContent = data.items.length > 0;
    this.data = formBindingData.createFormBindingData(data);
  }

  close(): void {
    this.files.forEach((file: fs.File) => {
      try {
        fs.closeSync(file);
      } catch (_) {
        // The framework may already have consumed and closed the descriptor.
      }
    });
    this.files = [];
  }
}

export class ReadingWidgetStore {
  private filesDir: string;

  constructor(filesDir: string) {
    this.filesDir = filesDir;
  }

  private coverDir(): string {
    return `${this.filesDir}/reading_widget_covers`;
  }

  private ttsCoverDir(): string {
    return `${this.filesDir}/tts_widget_covers`;
  }

  coverDirectory(): string {
    return this.coverDir();
  }

  ttsCoverDirectory(): string {
    return this.ttsCoverDir();
  }

  private coverDirFor(kind: string): string {
    return kind === 'tts' || kind === 'ttsGradient' ? this.ttsCoverDir() : this.coverDir();
  }

  private write(name: string, value: string): void {
    const target = `${this.filesDir}/${name}`;
    const file = fs.openSync(`${target}.tmp`,
      fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, value);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(`${target}.tmp`, target);
  }

  private normalizeDimension(dimension: number): number {
    return dimension === 3 || dimension === 4 ? dimension : 2;
  }

  private normalizeCoverPath(path: string, kind: string = ''): string {
    const prefix = `${this.coverDirFor(kind)}/`;
    if (!path.startsWith(prefix)) return '';
    const name = path.slice(prefix.length);
    // Only a generated PNG directly inside the app's own cover directory is accepted.
    if (!/^[a-zA-Z0-9-]+\.png$/.test(name)) return '';
    return name;
  }

  save(json: string): string {
    const data = parseReadingWidgetData(json);
    data.items.forEach((item: ReadingWidgetItem) => {
      if (item.coverPath.length > 0 && this.normalizeCoverPath(item.coverPath, data.kind).length === 0) {
        item.coverPath = '';
      }
    });
    this.write(`reading_widget_${data.kind}.json`, JSON.stringify(data));
    return data.kind;
  }

  private forms(): ReadingForm[] {
    try {
      const forms = JSON.parse(
        fs.readTextSync(`${this.filesDir}/reading_widget_forms.json`)) as ReadingForm[];
      if (!Array.isArray(forms)) return [];
      const valid: ReadingForm[] = [];
      forms.forEach((form: ReadingForm) => {
        if (form === null || typeof form !== 'object' || typeof form.id !== 'string' ||
          !/^-?\d+$/.test(form.id) || !isReadingWidgetKind(form.kind)) return;
        valid.push(new ReadingForm(form.id, this.normalizeDimension(form.dimension), form.kind));
      });
      return valid;
    } catch (_) {
      return [];
    }
  }

  hasWidgets(kind?: string): boolean {
    return this.forms().some((form: ReadingForm) =>
      kind === undefined || form.kind === kind);
  }

  register(id: string, dimension: number, kind?: string): void {
    if (!/^-?\d+$/.test(id)) return;
    if (kind !== undefined && !isReadingWidgetKind(kind)) return;
    const forms = this.forms();
    const existing = forms.find((form: ReadingForm) => form.id === id);
    const selected = kind ?? existing?.kind ?? 'favorites';
    const retained = forms.filter((form: ReadingForm) => form.id !== id);
    retained.push(new ReadingForm(id, this.normalizeDimension(dimension), selected));
    this.write('reading_widget_forms.json', JSON.stringify(retained));
  }

  remove(id: string): void {
    this.write('reading_widget_forms.json', JSON.stringify(
      this.forms().filter((form: ReadingForm) => form.id !== id)));
  }

  private itemLimit(dimension: number): number {
    return dimension === 4 ? 5 : dimension === 3 ? 3 : 1;
  }

  binding(id: string): ReadingWidgetBinding {
    let snapshot = new ReadingWidgetData();
    const form = this.forms().find((item: ReadingForm) => item.id === id);
    const kind = form?.kind ?? 'favorites';
    snapshot.kind = kind;
    snapshot.uri = readingWidgetHeaderUri(kind);
    snapshot.dimension = form?.dimension ?? 2;
    if (form === undefined) return new ReadingWidgetBinding(snapshot, []);
    try {
      snapshot = parseReadingWidgetData(
        fs.readTextSync(`${this.filesDir}/reading_widget_${kind}.json`));
    } catch (_) {
      // No snapshot yet: show the card's empty state.
    }
    snapshot.kind = kind;
    snapshot.uri = readingWidgetHeaderUri(kind);
    snapshot.dimension = form.dimension;
    snapshot.items = snapshot.items.slice(0, this.itemLimit(snapshot.dimension));

    const files: fs.File[] = [];
    snapshot.items.forEach((item: ReadingWidgetItem) => {
      const name = this.normalizeCoverPath(item.coverPath, snapshot.kind);
      if (name.length === 0) return;
      const existing = snapshot.formImages[name];
      if (existing !== undefined) {
        item.image = `memory://${name}`;
        return;
      }
      try {
        const file = fs.openSync(`${this.coverDirFor(snapshot.kind)}/${name}`, fs.OpenMode.READ_ONLY);
        if (fs.statSync(file.fd).size > 2 * 1024 * 1024) {
          fs.closeSync(file);
          return;
        }
        files.push(file);
        // ArkUI refreshes a transferred image when its memory name changes.
        snapshot.formImages[name] = file.fd;
        item.image = `memory://${name}`;
      } catch (_) {
        // Missing or unreadable covers fall back to the bundled placeholder.
      }
    });
    try {
      return new ReadingWidgetBinding(snapshot, files);
    } catch (_) {
      files.forEach((file: fs.File) => {
        try {
          fs.closeSync(file);
        } catch (_) {
          // Ignore close failures while cleaning up a failed binding.
        }
      });
      throw new Error('Unable to bind reading widget images');
    }
  }

  async update(id: string): Promise<void> {
    const binding = this.binding(id);
    try {
      await formProvider.updateForm(id, binding.data);
    } finally {
      binding.close();
    }
  }

  async updateAll(kind?: string): Promise<void> {
    for (const form of this.forms()) {
      if (kind !== undefined && form.kind !== kind) continue;
      try {
        await this.update(form.id);
      } catch (_) {
        // One removed or temporarily unavailable form must not block the rest.
      }
    }
  }
}
