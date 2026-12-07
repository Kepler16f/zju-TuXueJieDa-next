import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tuxuejieda_next/data/curriculum_repository.dart';
import 'package:tuxuejieda_next/pages/app_shell.dart';
import 'package:tuxuejieda_next/pages/problem_workspace_page.dart';
import 'package:tuxuejieda_next/pages/settings_page.dart';
import 'package:tuxuejieda_next/services/update_service.dart';

void main() {
  Future<CurriculumRepository> makeRepo(
    WidgetTester tester,
    Map<String, Object> prefs,
  ) async {
    SharedPreferences.setMockInitialValues(prefs);
    final repo = CurriculumRepository();
    await tester.runAsync(() => repo.initialize());
    return repo;
  }

  group('Floating bar & immersive material preferences', () {
    testWidgets('persists floating, immersive light, and material level with invariants',
        (tester) async {
      final repo = await makeRepo(tester, <String, Object>{});
      expect(repo.bottomBarFloating, isFalse);
      expect(repo.bottomBarImmersiveLight, isFalse);
      expect(repo.bottomBarMaterialLevel, 10);

      // Turning on immersive light automatically enables floating bar.
      await repo.setBottomBarImmersiveLight(true);
      expect(repo.bottomBarFloating, isTrue);
      expect(repo.bottomBarImmersiveLight, isTrue);

      await repo.setBottomBarMaterialLevel(0);
      expect(repo.bottomBarMaterialLevel, 0);

      // Turning off floating bar automatically turns off immersive light.
      await repo.setBottomBarFloating(false);
      expect(repo.bottomBarFloating, isFalse);
      expect(repo.bottomBarImmersiveLight, isFalse);

      // Simulated restart restores stored values cleanly.
      final restored = await makeRepo(tester, <String, Object>{
        'ui_bottom_bar_floating': true,
        'ui_bottom_bar_immersive_light': true,
        'ui_bottom_bar_material_level': 1,
      });
      expect(restored.bottomBarFloating, isTrue);
      expect(restored.bottomBarImmersiveLight, isTrue);
      expect(restored.bottomBarMaterialLevel, 1);
    });
  });

  group('SettingsPage navigation & immersive light controls', () {
    testWidgets('shows 悬浮底栏, 沉浸光感, and 光感强度 and toggles state interactively',
        (tester) async {
      final repo = await makeRepo(tester, <String, Object>{});
      final updateService = UpdateService();
      addTearDown(updateService.close);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: SettingsPage(repo: repo, updateService: updateService),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('导航与沉浸光感'), findsOneWidget);
      expect(find.text('悬浮底栏'), findsOneWidget);
      expect(find.text('沉浸光感'), findsOneWidget);
      expect(find.text('光感强度'), findsOneWidget);

      // Enable 悬浮底栏 first, then enable 沉浸光感, then select 精致 (0).
      await tester.tap(find.text('悬浮底栏'));
      await tester.pumpAndSettle();
      expect(repo.bottomBarFloating, isTrue);

      await tester.tap(find.text('沉浸光感'));
      await tester.pumpAndSettle();
      expect(repo.bottomBarImmersiveLight, isTrue);

      await tester.tap(find.text('精致'));
      await tester.pumpAndSettle();
      expect(repo.bottomBarMaterialLevel, 0);
    });
  });

  group('Tablet & 2in1 landscape responsive layout', () {
    testWidgets('AppShell uses bottom bar on narrow phone and side rail on tablet/2in1',
        (tester) async {
      final repo = await makeRepo(tester, <String, Object>{
        'ui_bottom_bar_floating': true,
        'ui_bottom_bar_immersive_light': true,
      });

      // Narrow portrait phone (390x844): floating bottom bar, no NavigationRail.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(MaterialApp(home: AppShell(repo: repo)));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);

      // Tablet / 2in1 landscape (1280x800): floating side rail with BackdropFilter.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);

      // Disable floating -> docked M3 NavigationRail on 1280x800.
      await repo.setBottomBarFloating(false);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
    });

    testWidgets('ProblemWorkspacePage uses 2-pane on 800px tablet split and 3-pane on 1280px landscape',
        (tester) async {
      final repo = await makeRepo(tester, <String, Object>{});
      final curriculum = repo.curriculum!;
      final problem = curriculum.problems.first;

      // Medium 800x600 (split-screen / small tablet): left nav defaults collapsed
      // so the blueprint stage stays wide; right detail panel is visible.
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ProblemWorkspacePage(
            repo: repo,
            curriculum: curriculum,
            initialProblem: problem,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('显示左侧题单栏'), findsOneWidget);
      expect(find.byTooltip('收起右侧详情栏'), findsOneWidget);

      // Expanded 1280x800 (tablet landscape / 2in1): all 3 panes open by default.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(find.byTooltip('收起左侧题单栏'), findsOneWidget);
      expect(find.byTooltip('收起右侧详情栏'), findsOneWidget);
    });
  });
}
