import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'platform_caps.dart';

/// Applies the user's screen-rotation preference (Android and HarmonyOS).
class OrientationService {
  OrientationService._();

  /// Minimum shortest side (logical px / vp) considered a tablet or 2in1/PC
  /// form factor where portrait-only locking must never be enforced.
  static const double largeScreenShortestSide = 600.0;

  /// Returns whether the primary display is currently tablet / 2in1 sized.
  static bool isLargeScreenDevice() {
    final views = ui.PlatformDispatcher.instance.views;
    if (views.isEmpty) return false;
    final view = views.first;
    final dpr = view.devicePixelRatio;
    if (dpr <= 0) return false;
    final logicalSize = view.physicalSize / dpr;
    return logicalSize.shortestSide >= largeScreenShortestSide;
  }

  /// [followSensor] true → follow the gravity sensor (all orientations);
  /// false → lock to portrait on phones only. Tablets and 2in1/PC devices
  /// always allow all orientations so landscape layouts work seamlessly.
  static Future<void> apply({
    required bool followSensor,
    bool? isLargeScreen,
  }) async {
    if (!PlatformCaps.isAndroid && !PlatformCaps.isOhos) return;
    final allowAll = followSensor || (isLargeScreen ?? isLargeScreenDevice());
    await SystemChrome.setPreferredOrientations(
      allowAll
          ? const [
              DeviceOrientation.portraitUp,
              DeviceOrientation.portraitDown,
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
  }
}
