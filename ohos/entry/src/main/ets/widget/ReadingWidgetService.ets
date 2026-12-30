import { MethodCall, MethodCallHandler, MethodResult } from '@ohos/flutter_ohos';
import { ReadingWidgetStore } from './ReadingWidgetStore';

export class ReadingWidgetService implements MethodCallHandler {
  private store: ReadingWidgetStore;
  private updates: Promise<void> = Promise.resolve();

  constructor(filesDir: string) {
    this.store = new ReadingWidgetStore(filesDir);
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'hasWidgets') {
      const kind = typeof call.args === 'string' ? call.args : undefined;
      result.success(this.store.hasWidgets(kind));
      return;
    }
    if (call.method === 'coverDirectory') {
      result.success(this.store.coverDirectory());
      return;
    }
    if (call.method === 'ttsCoverDirectory') {
      result.success(this.store.ttsCoverDirectory());
      return;
    }
    if (call.method !== 'update') {
      result.notImplemented();
      return;
    }
    try {
      const json: string = call.args as string;
      if (typeof json !== 'string') throw new Error('Invalid snapshot');
      const kind = this.store.save(json);
      // Updates are serialized so a later snapshot is the last one every form sees.
      this.updates = this.updates.catch(() => {}).then(() => this.store.updateAll(kind));
      this.updates.then(() => result.success(null)).catch(() => {
        result.error('WIDGET_UPDATE_FAILED', 'Unable to update reading widgets.', null);
      });
    } catch (_) {
      result.error('WIDGET_UPDATE_FAILED', 'Unable to save reading widget data.', null);
    }
  }
}
