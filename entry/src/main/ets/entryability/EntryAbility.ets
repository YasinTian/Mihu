import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { ThemePreference } from '../model/Models';
import { ProfileStore } from '../service/ProfileStore';
import { DiagLogger } from '../service/DiagLogger';
import { VpnController } from '../vpn/VpnController';

export const STORAGE_SYSTEM_DARK = 'mihu_system_dark';
export const STORAGE_TOP_AVOID_VP = 'mihu_top_avoid_vp';
export const STORAGE_BOTTOM_AVOID_VP = 'mihu_bottom_avoid_vp';
export const STORAGE_WIDGET_ACTION = 'mihu_widget_action';
export const STORAGE_WIDGET_ACTION_SEQ = 'mihu_widget_action_seq';

export default class EntryAbility extends UIAbility {
  private static mainWindow: window.Window | undefined = undefined;

  static syncSystemBar(isDark: boolean): void {
    const win = EntryAbility.mainWindow;
    if (!win) {
      return;
    }
    try {
      win.setWindowBackgroundColor(isDark ? '#171615' : '#F6F4EF');
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: isDark ? '#F3F1EC' : '#151413',
        navigationBarContentColor: isDark ? '#F3F1EC' : '#151413'
      });
    } catch {
      // Ignore transient window errors
    }
  }

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const isDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate(STORAGE_SYSTEM_DARK, isDark);
    AppStorage.setOrCreate(STORAGE_TOP_AVOID_VP, 0);
    AppStorage.setOrCreate(STORAGE_BOTTOM_AVOID_VP, 0);
    AppStorage.setOrCreate(STORAGE_WIDGET_ACTION, '');
    AppStorage.setOrCreate(STORAGE_WIDGET_ACTION_SEQ, 0);
    ProfileStore.getInstance().init(this.context);
    VpnController.getInstance().init(this.context);
    DiagLogger.info(this.context.filesDir, 'ABILITY', 'EntryAbility onCreate');
    this.captureWidgetAction(want);
  }

  onForeground(): void {
    DiagLogger.info(this.context.filesDir, 'ABILITY', 'EntryAbility onForeground');
  }

  onBackground(): void {
    DiagLogger.info(this.context.filesDir, 'ABILITY', 'EntryAbility onBackground');
  }

  onMemoryLevel(level: AbilityConstant.MemoryLevel): void {
    DiagLogger.warn(this.context.filesDir, 'ABILITY', `EntryAbility onMemoryLevel level=${level}`);
    VpnController.getInstance().forceLocalGC();
  }

  onDestroy(): void {
    DiagLogger.info(this.context.filesDir, 'ABILITY', 'EntryAbility onDestroy');
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.captureWidgetAction(want);
  }

  private captureWidgetAction(want: Want): void {
    const action = (want.parameters?.['widgetAction'] as string) ?? '';
    if (action) {
      AppStorage.setOrCreate(STORAGE_WIDGET_ACTION, action);
      const seq = AppStorage.get<number>(STORAGE_WIDGET_ACTION_SEQ) ?? 0;
      AppStorage.setOrCreate(STORAGE_WIDGET_ACTION_SEQ, seq + 1);
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    if (newConfig.colorMode !== undefined) {
      AppStorage.setOrCreate(STORAGE_SYSTEM_DARK, newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err && err.code) {
        return;
      }
      this.setupImmersiveWindow(windowStage);
    });
  }

  private setupImmersiveWindow(windowStage: window.WindowStage): void {
    try {
      const win = windowStage.getMainWindowSync();
      EntryAbility.mainWindow = win;
      win.setWindowLayoutFullScreen(true);

      const uiCtx = win.getUIContext();
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      AppStorage.setOrCreate(STORAGE_TOP_AVOID_VP, uiCtx.px2vp(sysArea.topRect.height));
      AppStorage.setOrCreate(STORAGE_BOTTOM_AVOID_VP, uiCtx.px2vp(navArea.bottomRect.height));

      win.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
        if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
          AppStorage.setOrCreate(STORAGE_TOP_AVOID_VP, uiCtx.px2vp(data.area.topRect.height));
        } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
          AppStorage.setOrCreate(STORAGE_BOTTOM_AVOID_VP, uiCtx.px2vp(data.area.bottomRect.height));
        }
      });

      const themePref = ProfileStore.getInstance().getSettings().theme;
      let isDark = AppStorage.get<boolean>(STORAGE_SYSTEM_DARK) ?? false;
      if (themePref === ThemePreference.DARK) {
        isDark = true;
      } else if (themePref === ThemePreference.LIGHT) {
        isDark = false;
      }
      EntryAbility.syncSystemBar(isDark);
    } catch {
      // Ignore window setup errors
    }
  }
}
