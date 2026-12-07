import 'dart:async';

import 'package:flutter/material.dart';

import 'data/curriculum_repository.dart';
import 'pages/app_shell.dart';
import 'pages/consent_page.dart';
import 'services/consent_service.dart';
import 'services/notification_service.dart';
import 'services/ohos_ui_channel.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(NotificationService.instance.init());
  runApp(const TuxueJiedaApp());
}

/// Automatically hides the HarmonyOS native navigation bar (and non-OHOS
/// floating bar) whenever a sub-route (e.g. ProblemWorkspacePage), modal dialog,
/// or consent screen is active, then restores it upon returning to [AppShell].
class _NativeBarVisibilityObserver extends NavigatorObserver {
  final Set<Route<dynamic>> _popupRoutes = <Route<dynamic>>{};
  final Set<Route<dynamic>> _pageRoutes = <Route<dynamic>>{};
  bool _shellActive = false;

  void setShellActive(bool active) {
    if (_shellActive == active) return;
    _shellActive = active;
    _sync();
  }

  void _sync() {
    final hasSubRoute = _pageRoutes.any((r) => !r.isFirst);
    final shouldShow = _shellActive &&
        !hasSubRoute &&
        _pageRoutes.length <= 1 &&
        _popupRoutes.isEmpty;
    unawaited(OhosUiChannel.instance.setNavBarVisible(shouldShow));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (previousRoute != null && previousRoute is! PopupRoute) {
      _pageRoutes.add(previousRoute);
    }
    if (route is PopupRoute) {
      _popupRoutes.add(route);
    } else {
      _pageRoutes.add(route);
    }
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _popupRoutes.remove(route);
    _pageRoutes.remove(route);
    if (previousRoute != null && previousRoute is! PopupRoute) {
      _pageRoutes.add(previousRoute);
    }
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _popupRoutes.remove(route);
    _pageRoutes.remove(route);
    _sync();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute != null) {
      _popupRoutes.remove(oldRoute);
      _pageRoutes.remove(oldRoute);
    }
    if (newRoute != null) {
      if (newRoute is PopupRoute) {
        _popupRoutes.add(newRoute);
      } else {
        _pageRoutes.add(newRoute);
      }
    }
    _sync();
  }
}

class TuxueJiedaApp extends StatefulWidget {
  const TuxueJiedaApp({super.key});

  @override
  State<TuxueJiedaApp> createState() => _TuxueJiedaAppState();
}

class _TuxueJiedaAppState extends State<TuxueJiedaApp> {
  final CurriculumRepository _repo = CurriculumRepository();
  final _NativeBarVisibilityObserver _barVisibilityObserver =
      _NativeBarVisibilityObserver();

  /// 授权状态检查是否完成（未完成前显示启动页）。
  bool _consentResolved = false;
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    unawaited(OhosUiChannel.instance.setNavBarVisible(false));
    _repo.initialize();
    _resolveConsent();
  }

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  Future<void> _resolveConsent() async {
    final agreed = await ConsentService().hasAgreed();
    if (!mounted) return;
    setState(() {
      _agreed = agreed;
      _consentResolved = true;
    });
    _barVisibilityObserver.setShellActive(agreed);
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1F4E8C);
    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        return MaterialApp(
          title: '图学习题解答',
          debugShowCheckedModeBanner: false,
          navigatorObservers: [_barVisibilityObserver],
          themeMode: _repo.themeMode,
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: 'AppSansCJK',
            colorScheme: ColorScheme.fromSeed(
              seedColor: seed,
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            fontFamily: 'AppSansCJK',
            colorScheme: ColorScheme.fromSeed(
              seedColor: seed,
              brightness: Brightness.dark,
            ),
          ),
          home: !_consentResolved
              ? const _StartupScreen()
              : (_agreed
                  ? AppShell(repo: _repo)
                  : ConsentPage(onAgreed: _onConsentAgreed)),
        );
      },
    );
  }

  Future<void> _onConsentAgreed() async {
    if (!mounted) return;
    setState(() => _agreed = true);
    _barVisibilityObserver.setShellActive(true);
  }
}

/// 授权状态检查期间的启动页（极简，避免闪白）。
class _StartupScreen extends StatelessWidget {
  const _StartupScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.architecture_rounded,
                size: 36,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            const CircularProgressIndicator(strokeWidth: 2.5),
          ],
        ),
      ),
    );
  }
}
