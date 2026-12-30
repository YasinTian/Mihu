import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { WidgetBridge } from '../service/WidgetBridge';

export default class MihuFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId = (want.parameters?.[formInfo.FormParam.IDENTITY_KEY] as string) ?? '';
    if (formId) {
      WidgetBridge.addFormId(this.context.filesDir, formId);
    }
    const state = WidgetBridge.readState(this.context.filesDir);
    return formBindingData.createFormBindingData(state);
  }

  onCastToNormalForm(_formId: string): void {
    // No-op
  }

  onUpdateForm(formId: string): void {
    const state = WidgetBridge.readState(this.context.filesDir);
    try {
      formProvider.updateForm(formId, formBindingData.createFormBindingData(state)).catch(() => {
        // Ignore
      });
    } catch {
      // Ignore
    }
  }

  onRemoveForm(formId: string): void {
    WidgetBridge.removeFormId(this.context.filesDir, formId);
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
