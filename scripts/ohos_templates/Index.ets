import common from '@ohos.app.ability.common';
import { FlutterPage } from '@ohos/flutter_ohos';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';

let storage = LocalStorage.getShared();
const EVENT_BACK_PRESS = 'EVENT_BACK_PRESS';
const DOMAIN = 0x0000;
const TAG = 'TuxueIndex';
/// 官方系统沉浸材质（HdsTabs + hdsMaterial）需 HarmonyOS 6.0 (API 23) 及以上。
const MIN_API_FOR_SYSTEM_MATERIAL = 23;
const TWO_TAB_INDICES: number[] = [0, 1];
const THREE_TAB_INDICES: number[] = [0, 1, 2];

function tabSymbol(index: number, showNotes: boolean): Resource {
  if (index === 0) {
    return $r('sys.symbol.book');
  }
  if (showNotes && index === 1) {
    return $r('sys.symbol.square_and_pencil');
  }
  return $r('sys.symbol.gearshape');
}

function tabTitle(index: number, showNotes: boolean): string {
  if (index === 0) {
    return '题库';
  }
  if (showNotes && index === 1) {
    return '笔记';
  }
  return '设置';
}

function resolveApiLevel(): number {
  try {
    const api = deviceInfo.sdkApiVersion;
    if (typeof api === 'number' && api > 0) {
      return api;
    }
  } catch (_) {
    // ignore
  }
  try {
    const match = deviceInfo.versionId.match(/\((\d+)\)/);
    if (match !== null) {
      return Number(match[1]);
    }
  } catch (_) {
    // ignore
  }
  return 12;
}

@Entry(storage)
@Component
struct Index {
  private context = getContext(this) as common.UIAbilityContext;
  @LocalStorageLink('viewId') viewId: string = '';

  @StorageLink('navBarFloating') navBarFloating: boolean = false;
  @StorageLink('navBarImmersiveLight') navBarImmersiveLight: boolean = false;
  /// 沉浸光感强度档位：10=跟随系统(ADAPTIVE) 0=精致 1=柔和 2=流畅
  @StorageLink('navBarMaterialLevel') navBarMaterialLevel: number = 10;
  @StorageLink('navShowNotesTab') navShowNotesTab: boolean = false;
  @StorageLink('themePrimaryHex') themePrimaryHex: string = '#1F4E8C';
  @StorageLink('navBarHidden') navBarHidden: boolean = true;
  @StorageLink('navBarCurrentTab') @Watch('onCurrentTabChanged') navBarCurrentTab: number = 0;

  @State private safeBottom: number = 24;
  @State private safeTop: number = 36;
  @State private safeLeft: number = 0;
  @State private safeRight: number = 0;
  @State private winWidthVp: number = 0;
  @State private winHeightVp: number = 0;
  @State private isFloatingWindow: boolean = false;
  @State private isSplitWindow: boolean = false;
  @State private apiLevel: number = 12;
  @State private immersiveSupported: boolean = true;

  private mainWindow: window.Window | undefined = undefined;
  private tabsController: HdsTabsController = new HdsTabsController();

  aboutToAppear(): void {
    this.loadWindowInfo();
    this.resolveMaterialCapability();
  }

  aboutToDisappear(): void {
    this.unregisterWindowListeners();
  }

  private tabIndices(): number[] {
    return this.navShowNotesTab ? THREE_TAB_INDICES : TWO_TAB_INDICES;
  }

  private resolveMaterialCapability(): void {
    try {
      const types = hdsMaterial.getSystemMaterialTypes();
      this.immersiveSupported = types.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0;
      hilog.info(DOMAIN, TAG, `materialTypes=[${types.join(',')}], immersiveSupported=${this.immersiveSupported}`);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `resolveMaterialCapability failed: ${JSON.stringify(e)}`);
    }
  }

  private currentMaterialLevel(): hdsMaterial.MaterialLevel {
    if (!this.immersiveSupported) {
      return hdsMaterial.MaterialLevel.SMOOTH;
    }
    switch (this.navBarMaterialLevel) {
      case 0:
        return hdsMaterial.MaterialLevel.EXQUISITE;
      case 1:
        return hdsMaterial.MaterialLevel.GENTLE;
      case 2:
        return hdsMaterial.MaterialLevel.SMOOTH;
      default:
        return hdsMaterial.MaterialLevel.ADAPTIVE;
    }
  }

  private fallbackBlurRadius(): number {
    switch (this.navBarMaterialLevel) {
      case 0:
        return 42;
      case 1:
        return 30;
      case 2:
        return 18;
      default:
        return this.apiLevel >= MIN_API_FOR_SYSTEM_MATERIAL ? 38 : 28;
    }
  }

  onCurrentTabChanged(): void {
    try {
      this.tabsController.changeIndex(this.navBarCurrentTab);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `changeIndex failed: ${JSON.stringify(e)}`);
    }
  }

  private unregisterWindowListeners(): void {
    const win = this.mainWindow;
    if (win === undefined) {
      return;
    }
    try {
      win.off('avoidAreaChange');
    } catch (_) {
    }
    try {
      win.off('windowSizeChange');
    } catch (_) {
    }
    try {
      win.off('windowStatusChange');
    } catch (_) {
    }
    this.mainWindow = undefined;
  }

  private isSystemMultiWindow(): boolean {
    return this.isFloatingWindow || this.isSplitWindow;
  }

  /// 平板、二合一/PC 或横屏宽窗（>= 600vp）切换为左侧竖排导航栏，与 Flutter 断点一致。
  private isSideRailMode(): boolean {
    return this.winWidthVp >= 600;
  }

  private useSystemMaterial(): boolean {
    return this.navBarFloating && this.navBarImmersiveLight &&
      this.apiLevel >= MIN_API_FOR_SYSTEM_MATERIAL;
  }

  private activeTabColor(): ResourceColor {
    return this.themePrimaryHex.length > 0
      ? this.themePrimaryHex
      : $r('sys.color.ohos_id_color_emphasize');
  }

  private activeTabPillBgColor(): ResourceColor {
    if (this.themePrimaryHex.length === 7 && this.themePrimaryHex.startsWith('#')) {
      return `#24${this.themePrimaryHex.substring(1)}`;
    }
    if (this.themePrimaryHex.length === 9 && this.themePrimaryHex.startsWith('#')) {
      return `#24${this.themePrimaryHex.substring(3)}`;
    }
    return '#241F4E8C';
  }

  private refreshWindowMetrics(win: window.Window): void {
    try {
      const props = win.getWindowProperties();
      const rect = props.windowRect;
      if (rect.width > 0 && rect.height > 0) {
        this.winWidthVp = px2vp(rect.width);
        this.winHeightVp = px2vp(rect.height);
      }
    } catch (_) {
    }
  }

  private refreshAvoidAreas(win: window.Window): void {
    try {
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutoutArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const b = Math.max(
        px2vp(navArea.bottomRect.height),
        px2vp(sysArea.bottomRect.height),
        px2vp(cutoutArea.bottomRect.height)
      );
      const t = Math.max(px2vp(sysArea.topRect.height), px2vp(cutoutArea.topRect.height));
      const l = Math.max(px2vp(sysArea.leftRect.width), px2vp(cutoutArea.leftRect.width));
      const r = Math.max(px2vp(sysArea.rightRect.width), px2vp(cutoutArea.rightRect.width));
      const inMulti = this.isSystemMultiWindow();
      this.safeBottom = b > 0 ? b : (inMulti ? 0 : 24);
      this.safeTop = t > 0 ? t : (inMulti ? 0 : 16);
      this.safeLeft = l;
      this.safeRight = r;
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `refreshAvoidAreas failed: ${JSON.stringify(e)}`);
    }
  }

  private async loadWindowInfo(): Promise<void> {
    try {
      const win = await window.getLastWindow(this.context);
      this.mainWindow = win;
      this.apiLevel = resolveApiLevel();
      this.refreshWindowMetrics(win);
      this.refreshAvoidAreas(win);
      win.on('avoidAreaChange', () => {
        this.refreshAvoidAreas(win);
      });
      try {
        win.on('windowSizeChange', (size: window.Size) => {
          if (size.width > 0 && size.height > 0) {
            this.winWidthVp = px2vp(size.width);
            this.winHeightVp = px2vp(size.height);
          }
          this.refreshWindowMetrics(win);
          this.refreshAvoidAreas(win);
        });
      } catch (_) {
      }
      try {
        win.on('windowStatusChange', (status: window.WindowStatusType) => {
          this.isFloatingWindow = status === window.WindowStatusType.FLOATING;
          this.isSplitWindow = status === window.WindowStatusType.SPLIT_SCREEN;
          this.refreshWindowMetrics(win);
          this.refreshAvoidAreas(win);
        });
      } catch (_) {
      }
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `loadWindowInfo failed: ${JSON.stringify(e)}`);
    }
  }

  private switchTab(index: number): void {
    const maxIndex = this.navShowNotesTab ? 2 : 1;
    const clamped = Math.max(0, Math.min(maxIndex, index));
    if (clamped === this.navBarCurrentTab) {
      return;
    }
    this.navBarCurrentTab = clamped;
    try {
      this.context.eventHub.emit('navBarTabChanged', clamped);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, `emit navBarTabChanged failed: ${JSON.stringify(e)}`);
    }
  }

  @Builder
  HdsBarItem(index: number) {
    Column() {
      SymbolGlyph(tabSymbol(index, this.navShowNotesTab))
        .fontSize(22)
        .fontColor([this.navBarCurrentTab === index
          ? this.activeTabColor()
          : $r('sys.color.ohos_id_color_text_secondary')])
      Text(tabTitle(index, this.navShowNotesTab))
        .fontSize(10.5)
        .fontWeight(this.navBarCurrentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .margin({ top: 2 })
        .fontColor(this.navBarCurrentTab === index
          ? this.activeTabColor()
          : $r('sys.color.ohos_id_color_text_secondary'))
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  HdsSideBarItem(index: number) {
    Column() {
      Column() {
        SymbolGlyph(tabSymbol(index, this.navShowNotesTab))
          .fontSize(22)
          .fontColor([this.navBarCurrentTab === index
            ? this.activeTabColor()
            : $r('sys.color.ohos_id_color_text_secondary')])
        Text(tabTitle(index, this.navShowNotesTab))
          .fontSize(10.5)
          .fontWeight(this.navBarCurrentTab === index ? FontWeight.Bold : FontWeight.Normal)
          .margin({ top: 3 })
          .fontColor(this.navBarCurrentTab === index
            ? this.activeTabColor()
            : $r('sys.color.ohos_id_color_text_secondary'))
      }
      .width(56)
      .height(54)
      .borderRadius(16)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.navBarCurrentTab === index ? this.activeTabPillBgColor() : Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  BottomBarItem(index: number) {
    Column() {
      SymbolGlyph(tabSymbol(index, this.navShowNotesTab))
        .fontSize(this.navBarFloating ? 20 : 22)
        .fontColor([this.navBarCurrentTab === index
          ? this.activeTabColor()
          : $r('sys.color.ohos_id_color_text_secondary')])
      Text(tabTitle(index, this.navShowNotesTab))
        .fontSize(this.navBarFloating ? 9.5 : 10.5)
        .fontWeight(this.navBarCurrentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .margin({ top: this.navBarFloating ? 1 : 2 })
        .fontColor(this.navBarCurrentTab === index
          ? this.activeTabColor()
          : $r('sys.color.ohos_id_color_text_secondary'))
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.switchTab(index);
    })
  }

  /// 平板、二合一/PC 及横屏左侧原生 HdsTabs 竖排导航栏
  @Builder
  SideRailNavigation() {
    HdsTabs({ controller: this.tabsController }) {
      ForEach(this.tabIndices(), (index: number) => {
        TabContent() {
        }
        .tabBar(this.HdsSideBarItem(index))
      }, (index: number) => `${this.navShowNotesTab}_${index}`)
    }
    .onTabBarClick((index: number) => {
      this.switchTab(index);
    })
    .scrollable(false)
    .barOverlap(false)
    .barPosition(BarPosition.Start)
    .vertical(true)
    .barWidth(this.navBarFloating ? 66 : 80)
    .backgroundColor(Color.Transparent)
    .width(this.navBarFloating ? 66 : 80)
    .height('100%')
  }

  @Builder
  SideRailContainer() {
    if (this.navBarFloating) {
      if (this.navBarImmersiveLight) {
        Column() {
          this.SideRailNavigation()
        }
        .width(66)
        .height(this.navShowNotesTab ? 256 : 188)
        .margin({ left: this.safeLeft + 7, right: 7 })
        .padding({ top: 10, bottom: 10 })
        .borderRadius(28)
        .clip(true)
        .backgroundColor(Color.Transparent)
        .backgroundEffect({
          radius: this.fallbackBlurRadius(),
          saturation: 2.0,
          brightness: 1.1
        })
        .border({ width: 0.5, color: '#26FFFFFF' })
        .shadow({ radius: 18, color: '#1A000000', offsetX: 0, offsetY: 6 })
      } else {
        Column() {
          this.SideRailNavigation()
        }
        .width(66)
        .height(this.navShowNotesTab ? 256 : 188)
        .margin({ left: this.safeLeft + 7, right: 7 })
        .padding({ top: 10, bottom: 10 })
        .borderRadius(28)
        .clip(true)
        .backgroundColor($r('sys.color.ohos_id_color_bottom_tab_bg'))
        .shadow({ radius: 18, color: '#1A000000', offsetX: 0, offsetY: 6 })
      }
    } else {
      Column() {
        this.SideRailNavigation()
      }
      .width(80 + this.safeLeft)
      .height('100%')
      .padding({
        left: this.safeLeft,
        top: Math.max(this.safeTop, 16) + 20,
        bottom: Math.max(this.safeBottom, 16) + 20
      })
      .backgroundColor($r('sys.color.ohos_id_color_bottom_tab_bg'))
      .border({ width: { right: 0.5 }, color: '#1F808080' })
    }
  }

  /// 官方系统沉浸材质底栏：HdsTabs + barFloatingStyle + systemMaterialEffect
  @Builder
  SystemMaterialBar() {
    HdsTabs({ controller: this.tabsController }) {
      ForEach(this.tabIndices(), (index: number) => {
        TabContent() {
        }
        .tabBar(this.HdsBarItem(index))
      }, (index: number) => `${this.navShowNotesTab}_${index}`)
    }
    .onTabBarClick((index: number) => {
      this.switchTab(index);
    })
    .scrollable(false)
    .barOverlap(true)
    .barPosition(BarPosition.End)
    .vertical(false)
    .barHeight(56)
    .barFloatingStyle({
      barBottomMargin: this.safeBottom + 8,
      adaptToHandedness: true,
      // 关闭默认浅灰蒙层，避免遮挡沉浸光感液态玻璃通透质感
      gradientMask: { maskColor: '#00000000', maskHeight: 1 },
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: this.currentMaterialLevel()
      }
    })
    .align(Alignment.Bottom)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  /// 低版本系统（API < 23）的沉浸光感平滑回退胶囊底栏
  @Builder
  ImmersiveFallbackBar() {
    Row() {
      ForEach(this.tabIndices(), (index: number) => {
        this.BottomBarItem(index)
      }, (index: number) => `${this.navShowNotesTab}_${index}`)
    }
    .width('86%')
    .constraintSize({ maxWidth: 380 })
    .height(56)
    .borderRadius(28)
    .clip(true)
    .margin({ bottom: this.safeBottom + 8 })
    .backgroundColor(Color.Transparent)
    .backgroundEffect({
      radius: this.fallbackBlurRadius(),
      saturation: 2.0,
      brightness: 1.1
    })
    .border({ width: 0.5, color: '#26FFFFFF' })
    .shadow({ radius: 20, color: '#1A000000', offsetX: 0, offsetY: 6 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        FlutterPage({ viewId: this.viewId })
      }
      .width('100%')
      .height('100%')

      if (!this.navBarHidden) {
        if (this.isSideRailMode()) {
          Row() {
            this.SideRailContainer()
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Center)
          .hitTestBehavior(HitTestMode.Transparent)
        } else if (this.useSystemMaterial()) {
          this.SystemMaterialBar()
        } else if (this.navBarFloating) {
          if (this.navBarImmersiveLight) {
            this.ImmersiveFallbackBar()
          } else {
            Row() {
              ForEach(this.tabIndices(), (index: number) => {
                this.BottomBarItem(index)
              }, (index: number) => `${this.navShowNotesTab}_${index}`)
            }
            .width('86%')
            .constraintSize({ maxWidth: 380 })
            .height(56)
            .borderRadius(28)
            .clip(true)
            .margin({ bottom: this.safeBottom + 8 })
            .backgroundColor($r('sys.color.ohos_id_color_bottom_tab_bg'))
            .shadow({ radius: 16, color: '#1F000000', offsetX: 0, offsetY: 6 })
          }
        } else {
          Row() {
            ForEach(this.tabIndices(), (index: number) => {
              this.BottomBarItem(index)
            }, (index: number) => `${this.navShowNotesTab}_${index}`)
          }
          .width('100%')
          .height(56 + this.safeBottom)
          .padding({ bottom: this.safeBottom })
          .backgroundColor($r('sys.color.ohos_id_color_bottom_tab_bg'))
        }
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const w = Number(newArea.width);
      const h = Number(newArea.height);
      if (w > 0 && h > 0 && (Math.abs(w - this.winWidthVp) > 0.5 || Math.abs(h - this.winHeightVp) > 0.5)) {
        this.winWidthVp = w;
        this.winHeightVp = h;
      }
    })
  }

  onBackPress(): boolean {
    this.context.eventHub.emit(EVENT_BACK_PRESS);
    return true;
  }
}
