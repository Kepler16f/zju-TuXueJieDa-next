import { FlutterAbility, FlutterEngine, MethodChannel, MethodCall, MethodResult } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import hilog from '@ohos.hilog';
import preferences from '@ohos.data.preferences';

const DOMAIN = 0x0000;
const TAG = 'TuxueOhosUI';
const CHANNEL_NAME = 'com.kepler16f.tuxuejieda/ohos_ui';
const PREFS_NAME = 'tuxuejieda_ui_prefs';

interface TabChangedPayload {
  index: number;
}

export default class EntryAbility extends FlutterAbility {
  private uiChannel: MethodChannel | null = null;

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine);
    GeneratedPluginRegistrant.registerWith(flutterEngine);

    this.uiChannel = new MethodChannel(
      flutterEngine.getDartExecutor().getBinaryMessenger(),
      CHANNEL_NAME
    );

    this.uiChannel.setMethodCallHandler({
      onMethodCall: (call: MethodCall, result: MethodResult) => {
        this.handleUiMethodCall(call, result);
      }
    });

    this.initAppStorageFromPrefs();

    try {
      this.context.eventHub.on('navBarTabChanged', (data: Object) => {
        const index = typeof data === 'number' ? data : 0;
        const payload: TabChangedPayload = { index: index };
        this.uiChannel?.invokeMethod('onNativeTabChanged', payload);
      });
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `eventHub.on navBarTabChanged failed: ${JSON.stringify(e)}`);
    }
  }

  private async getUiPrefs(): Promise<preferences.Preferences> {
    return await preferences.getPreferences(this.context, PREFS_NAME);
  }

  private async initAppStorageFromPrefs(): Promise<void> {
    try {
      const prefs = await this.getUiPrefs();
      const floatingRaw = (await prefs.get('navBarFloating', '0')) as string;
      const immersiveRaw = (await prefs.get('navBarImmersiveLight', '0')) as string;
      const levelRaw = (await prefs.get('navBarMaterialLevel', 10)) as number;
      const showNotesRaw = (await prefs.get('navShowNotesTab', '0')) as string;
      const primaryHexRaw = (await prefs.get('themePrimaryHex', '#1F4E8C')) as string;

      const floating = floatingRaw === '1';
      const immersiveLight = floating && immersiveRaw === '1';
      const materialLevel = typeof levelRaw === 'number' ? levelRaw : 10;
      const showNotesTab = showNotesRaw === '1';
      const themePrimaryHex = typeof primaryHexRaw === 'string' ? primaryHexRaw : '#1F4E8C';

      AppStorage.setOrCreate('navBarFloating', floating);
      AppStorage.setOrCreate('navBarImmersiveLight', immersiveLight);
      AppStorage.setOrCreate('navBarMaterialLevel', materialLevel);
      AppStorage.setOrCreate('navShowNotesTab', showNotesTab);
      AppStorage.setOrCreate('themePrimaryHex', themePrimaryHex);
      AppStorage.setOrCreate('navBarCurrentTab', 0);
      // Hidden until Flutter finishes startup / consent check and reveals AppShell.
      AppStorage.setOrCreate('navBarHidden', true);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `initAppStorageFromPrefs failed: ${JSON.stringify(e)}`);
      AppStorage.setOrCreate('navBarFloating', false);
      AppStorage.setOrCreate('navBarImmersiveLight', false);
      AppStorage.setOrCreate('navBarMaterialLevel', 10);
      AppStorage.setOrCreate('navShowNotesTab', false);
      AppStorage.setOrCreate('themePrimaryHex', '#1F4E8C');
      AppStorage.setOrCreate('navBarCurrentTab', 0);
      AppStorage.setOrCreate('navBarHidden', true);
    }
  }

  private handleUiMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'setNavBarConfig':
        this.setNavBarConfig(call, result);
        break;
      case 'setCurrentTab':
        this.setCurrentTab(call, result);
        break;
      case 'setNavBarVisible':
        this.setNavBarVisible(call, result);
        break;
      default:
        result.notImplemented();
        break;
    }
  }

  private async setNavBarConfig(call: MethodCall, result: MethodResult): Promise<void> {
    try {
      const floating = call.argument('floating') === true;
      const immersiveLight = floating && (call.argument('immersiveLight') === true);
      const levelArg: Object = call.argument('materialLevel') as Object;
      const materialLevel = typeof levelArg === 'number' ? Math.floor(levelArg) : 10;
      const showNotesTab = call.argument('showNotesTab') === true;
      const primaryArg: Object = call.argument('primaryColorHex') as Object;
      const primaryColorHex = typeof primaryArg === 'string' ? primaryArg : '';

      AppStorage.setOrCreate('navBarFloating', floating);
      AppStorage.setOrCreate('navBarImmersiveLight', immersiveLight);
      AppStorage.setOrCreate('navBarMaterialLevel', materialLevel);
      AppStorage.setOrCreate('navShowNotesTab', showNotesTab);
      if (primaryColorHex.length > 0) {
        AppStorage.setOrCreate('themePrimaryHex', primaryColorHex);
      }

      const prefs = await this.getUiPrefs();
      await prefs.put('navBarFloating', floating ? '1' : '0');
      await prefs.put('navBarImmersiveLight', immersiveLight ? '1' : '0');
      await prefs.put('navBarMaterialLevel', materialLevel);
      await prefs.put('navShowNotesTab', showNotesTab ? '1' : '0');
      if (primaryColorHex.length > 0) {
        await prefs.put('themePrimaryHex', primaryColorHex);
      }
      await prefs.flush();

      hilog.info(
        DOMAIN,
        TAG,
        `setNavBarConfig: floating=${floating}, immersive=${immersiveLight}, level=${materialLevel}, notes=${showNotesTab}`
      );
      result.success(true);
    } catch (e) {
      hilog.error(DOMAIN, TAG, `setNavBarConfig failed: ${JSON.stringify(e)}`);
      result.success(false);
    }
  }

  private setCurrentTab(call: MethodCall, result: MethodResult): void {
    try {
      const showNotes = AppStorage.get<boolean>('navShowNotesTab') === true;
      const maxIndex = showNotes ? 2 : 1;
      const idxArg: Object = call.argument('index') as Object;
      const index = typeof idxArg === 'number'
        ? Math.max(0, Math.min(maxIndex, Math.floor(idxArg)))
        : 0;
      AppStorage.setOrCreate('navBarCurrentTab', index);
      result.success(true);
    } catch (e) {
      hilog.error(DOMAIN, TAG, `setCurrentTab failed: ${JSON.stringify(e)}`);
      result.success(false);
    }
  }

  private setNavBarVisible(call: MethodCall, result: MethodResult): void {
    try {
      const visible = call.argument('visible') === true;
      AppStorage.setOrCreate('navBarHidden', !visible);
      result.success(true);
    } catch (e) {
      hilog.error(DOMAIN, TAG, `setNavBarVisible failed: ${JSON.stringify(e)}`);
      result.success(false);
    }
  }
}
