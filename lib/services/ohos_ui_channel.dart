import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform_caps.dart';

/// Bridge between Flutter and HarmonyOS native ArkTS UI layer (`Index.ets` /
/// `EntryAbility.ets`), driving Huawei's official `@kit.UIDesignKit` (`HdsTabs`
/// + `hdsMaterial`) floating bar, side rail, and system immersive material.
class OhosUiChannel {
  OhosUiChannel._();

  static final OhosUiChannel instance = OhosUiChannel._();

  static const MethodChannel _channel = MethodChannel(
    'com.kepler16f.tuxuejieda/ohos_ui',
  );

  /// Current visibility of the floating/native navigation bar. Non-OHOS
  /// platforms also listen to this so modals/sub-routes smoothly hide the bar.
  final ValueNotifier<bool> barVisibleNotifier = ValueNotifier<bool>(true);

  void Function(int index)? _nativeTabHandler;
  bool _incomingInstalled = false;

  /// Registers a callback invoked when the user taps a tab on the native
  /// HarmonyOS `HdsTabs` bar or side rail.
  void installNativeTabHandler(void Function(int index)? handler) {
    _nativeTabHandler = handler;
    _ensureIncomingInstalled();
  }

  void _ensureIncomingInstalled() {
    if (_incomingInstalled) return;
    _incomingInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onNativeTabChanged') {
        final args = call.arguments;
        if (args is Map && args['index'] is int) {
          _nativeTabHandler?.call(args['index'] as int);
        }
      }
      return null;
    });
  }

  /// Syncs navigation bar appearance, dark/light theme mode, tab layout, and
  /// official HarmonyOS `hdsMaterial` level (`10=ADAPTIVE`, `0=EXQUISITE`,
  /// `1=GENTLE`, `2=SMOOTH`).
  Future<void> setNavBarConfig({
    required bool floating,
    required bool immersiveLight,
    required int materialLevel,
    required bool showNotesTab,
    required String themeMode,
    required bool isDark,
    required String primaryColorHex,
    required String surfaceColorHex,
    required String inactiveColorHex,
  }) async {
    if (!PlatformCaps.isOhos) return;
    try {
      await _channel.invokeMethod<bool>('setNavBarConfig', {
        'floating': floating,
        'immersiveLight': immersiveLight && floating,
        'materialLevel': materialLevel,
        'showNotesTab': showNotesTab,
        'themeMode': themeMode,
        'isDark': isDark,
        'primaryColorHex': primaryColorHex,
        'surfaceColorHex': surfaceColorHex,
        'inactiveColorHex': inactiveColorHex,
      });
    } on PlatformException catch (e) {
      debugPrint('OhosUiChannel.setNavBarConfig failed: $e');
    } on MissingPluginException {
      // Running in tests or host without native channel.
    }
  }

  /// Syncs the currently selected tab index to the native HarmonyOS bar.
  Future<void> setCurrentTab(int index) async {
    if (!PlatformCaps.isOhos) return;
    try {
      await _channel.invokeMethod<bool>('setCurrentTab', {'index': index});
    } on PlatformException catch (e) {
      debugPrint('OhosUiChannel.setCurrentTab failed: $e');
    } on MissingPluginException {
      // ignore
    }
  }

  /// Shows or hides the native HarmonyOS bar (hidden on sub-routes, consent
  /// screen, and modal dialogs so it never overlaps Flutter overlays).
  Future<void> setNavBarVisible(bool visible) async {
    if (barVisibleNotifier.value != visible) {
      barVisibleNotifier.value = visible;
    }
    if (!PlatformCaps.isOhos) return;
    try {
      await _channel.invokeMethod<bool>('setNavBarVisible', {
        'visible': visible,
      });
    } on PlatformException catch (e) {
      debugPrint('OhosUiChannel.setNavBarVisible failed: $e');
    } on MissingPluginException {
      // ignore
    }
  }
}
