import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formInfo } from '@kit.FormKit';
import { ReadingWidgetBinding, ReadingWidgetStore } from './ReadingWidgetStore';
import { isReadingWidgetKind } from './ReadingWidgetData';

export default class ReadingFormAbility extends FormExtensionAbility {
  private initialImages: Map<string, ReadingWidgetBinding> = new Map();

  onAddForm(want: Want): formBindingData.FormBindingData {
    const store = new ReadingWidgetStore(this.context.filesDir);
    const id = `${want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? ''}`;
    const size = want.parameters?.[formInfo.FormParam.DIMENSION_KEY];
    const name = want.parameters?.[formInfo.FormParam.NAME_KEY];
    try {
      store.register(id, this.dimensionFromValue(size), this.kindFromName(name));
    } catch (_) {
      // Still return a binding so the system can show a placeholder card.
    }
    const binding = store.binding(id);
    this.initialImages.get(id)?.close();
    this.initialImages.set(id, binding);
    // Keep descriptors alive until the framework has consumed the return data.
    return binding.data;
  }

  private dimensionFromValue(size: Object | undefined): number {
    if (typeof size === 'number') return size;
    if (typeof size === 'string') {
      const parsed = Number(size);
      if (Number.isSafeInteger(parsed)) return parsed;
    }
    return 2;
  }

  private kindFromName(name: Object | undefined): string {
    if (typeof name === 'string') {
      if (isReadingWidgetKind(name)) return name;
      // Accept prefixed form names too, keeping compatibility with form profiles
      // such as reading_favorites or masiro_widget_favorites.
      let prefixed = name;
      if (name.startsWith('reading_')) {
        prefixed = name.slice('reading_'.length);
      } else if (name.startsWith('masiro_widget_')) {
        prefixed = name.slice('masiro_widget_'.length);
      }
      if (isReadingWidgetKind(prefixed)) return prefixed;
    }
    return 'favorites';
  }

  onUpdateForm(id: string): void {
    new ReadingWidgetStore(this.context.filesDir).update(id).then(() => {
      this.initialImages.get(id)?.close();
      this.initialImages.delete(id);
    }).catch(() => {});
  }

  onRemoveForm(id: string): void {
    this.initialImages.get(id)?.close();
    this.initialImages.delete(id);
    try {
      new ReadingWidgetStore(this.context.filesDir).remove(id);
    } catch (_) {
      // The form is being removed; a failed registration cleanup must not block it.
    }
  }

  onSizeChanged(id: string, dimension: formInfo.FormDimension, _rect: formInfo.Rect): void {
    try {
      new ReadingWidgetStore(this.context.filesDir).register(id, dimension);
    } catch (_) {
      // Keep the previous registration if persisting the new size fails.
    }
    this.onUpdateForm(id);
  }

  onStop(): void {
    this.initialImages.forEach((binding: ReadingWidgetBinding) => binding.close());
    this.initialImages.clear();
  }
}
