import { formBindingData, formProvider } from '@kit.FormKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';

export interface WidgetState {
  isConnected: boolean;
  mode: string;
  modeLabel: string;
  profileName: string;
  nodeName: string;
  isDark: boolean;
}

export function modeToLabel(mode: string): string {
  const lower = mode.toLowerCase();
  if (lower === 'global') {
    return '全局';
  }
  if (lower === 'direct') {
    return '直连';
  }
  return '规则';
}

export class WidgetBridge {
  private static readonly STATE_FILE = 'widget_state.json';
  private static readonly FORMS_FILE = 'widget_form_ids.json';

  static defaultState(): WidgetState {
    return {
      isConnected: false,
      mode: 'rule',
      modeLabel: '规则',
      profileName: 'Mihu',
      nodeName: '未选择节点',
      isDark: false
    };
  }

  static readState(filesDir: string): WidgetState {
    if (!filesDir) {
      return WidgetBridge.defaultState();
    }
    const path = `${filesDir}/${WidgetBridge.STATE_FILE}`;
    try {
      if (!fileIo.accessSync(path)) {
        return WidgetBridge.defaultState();
      }
      const stat = fileIo.statSync(path);
      if (stat.size <= 0) {
        return WidgetBridge.defaultState();
      }
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const decoder = new util.TextDecoder('utf-8');
      const parsed = JSON.parse(decoder.decodeToString(new Uint8Array(buf))) as WidgetState;
      return {
        isConnected: parsed.isConnected ?? false,
        mode: parsed.mode || 'rule',
        modeLabel: parsed.modeLabel || modeToLabel(parsed.mode || 'rule'),
        profileName: parsed.profileName || 'Mihu',
        nodeName: parsed.nodeName || '未选择节点',
        isDark: parsed.isDark ?? false
      };
    } catch {
      return WidgetBridge.defaultState();
    }
  }

  static writeState(filesDir: string, state: WidgetState): void {
    if (!filesDir) {
      return;
    }
    const path = `${filesDir}/${WidgetBridge.STATE_FILE}`;
    try {
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      const encoder = new util.TextEncoder();
      const bytes = encoder.encodeInto(JSON.stringify(state));
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Ignore write error
    }
  }

  static readFormIds(filesDir: string): string[] {
    if (!filesDir) {
      return [];
    }
    const path = `${filesDir}/${WidgetBridge.FORMS_FILE}`;
    try {
      if (!fileIo.accessSync(path)) {
        return [];
      }
      const stat = fileIo.statSync(path);
      if (stat.size <= 0) {
        return [];
      }
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const decoder = new util.TextDecoder('utf-8');
      const parsed = JSON.parse(decoder.decodeToString(new Uint8Array(buf))) as string[];
      return Array.isArray(parsed) ? parsed : [];
    } catch {
      return [];
    }
  }

  static writeFormIds(filesDir: string, ids: string[]): void {
    if (!filesDir) {
      return;
    }
    const path = `${filesDir}/${WidgetBridge.FORMS_FILE}`;
    try {
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      const encoder = new util.TextEncoder();
      const bytes = encoder.encodeInto(JSON.stringify(ids));
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Ignore write error
    }
  }

  static addFormId(filesDir: string, formId: string): void {
    if (!filesDir || !formId) {
      return;
    }
    const ids = WidgetBridge.readFormIds(filesDir);
    if (!ids.includes(formId)) {
      ids.push(formId);
      WidgetBridge.writeFormIds(filesDir, ids);
    }
  }

  static removeFormId(filesDir: string, formId: string): void {
    if (!filesDir || !formId) {
      return;
    }
    const ids = WidgetBridge.readFormIds(filesDir).filter((id: string) => id !== formId);
    WidgetBridge.writeFormIds(filesDir, ids);
  }

  static syncAndPushAll(filesDir: string, state: WidgetState): void {
    if (!filesDir) {
      return;
    }
    WidgetBridge.writeState(filesDir, state);
    const ids = WidgetBridge.readFormIds(filesDir);
    if (ids.length === 0) {
      return;
    }
    const bindingData = formBindingData.createFormBindingData(state);
    for (let i = 0; i < ids.length; i++) {
      const formId = ids[i];
      try {
        formProvider.updateForm(formId, bindingData).catch(() => {
          // Ignore stale formId
        });
      } catch {
        // Ignore
      }
    }
  }
}
