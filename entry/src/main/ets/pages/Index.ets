import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { window, SymbolGlyphModifier } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Palette, palette } from '../common/Theme';
import { NfcView } from '../views/NfcView';
import { BleView } from '../views/BleView';
import { IrView } from '../views/IrView';

/**
 * 根页面：沉浸光感浮动页签（HdsTabs + BottomTabBarStyle + SymbolGlyph，
 * 与空间重建应用同一口径）。三页：NFC 读卡 / BLE 扫描 / 红外遥控。
 */
@Entry
@Component
struct Index {
  @StorageLink('sysDark') sysDark: boolean = false;
  @State naviH: number = 0;
  private tabsController: HdsTabsController = new HdsTabsController();
  private tabsBar: BottomTabBarStyle[] = [
    new BottomTabBarStyle({
      normal: new SymbolGlyphModifier($r('sys.symbol.nfc'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('sys.color.icon_primary')]),
      selected: new SymbolGlyphModifier($r('sys.symbol.nfc_fill'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('sys.color.icon_emphasize')])
    }, 'NFC')
      .labelStyle({
        unselectedColor: $r('sys.color.font_primary'),
        selectedColor: $r('sys.color.font_emphasize')
      }),
    new BottomTabBarStyle({
      normal: new SymbolGlyphModifier($r('sys.symbol.bluetooth'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('sys.color.icon_primary')]),
      selected: new SymbolGlyphModifier($r('sys.symbol.bluetooth'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('sys.color.icon_emphasize')])
    }, 'BLE')
      .labelStyle({
        unselectedColor: $r('sys.color.font_primary'),
        selectedColor: $r('sys.color.font_emphasize')
      }),
    new BottomTabBarStyle({
      normal: new SymbolGlyphModifier($r('sys.symbol.remote_control_component'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('sys.color.icon_primary')]),
      selected: new SymbolGlyphModifier($r('sys.symbol.remote_control_component'))
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('sys.color.icon_emphasize')])
    }, '红外')
      .labelStyle({
        unselectedColor: $r('sys.color.font_primary'),
        selectedColor: $r('sys.color.font_emphasize')
      })
  ];

  private pal(): Palette {
    return palette(this.sysDark);
  }

  aboutToAppear(): void {
    const ctx = AppStorage.get<common.UIAbilityContext>('appContext');
    if (ctx !== undefined) {
      window.getLastWindow(ctx)
        .then((win: window.Window): void => {
          const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          const h: number = px2vp(sysArea.topRect.height);
          if (h > 0) {
            AppStorage.setOrCreate('statusBarH', h);
          }
          const naviArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          const nh: number = px2vp(naviArea.bottomRect.height);
          if (nh > 0) {
            this.naviH = nh;
          }
        })
        .catch((): void => {});
    }
  }

  build() {
    HdsTabs({ controller: this.tabsController }) {
      TabContent() {
        NfcView()
      }
      .tabBar(this.tabsBar[0])

      TabContent() {
        BleView()
      }
      .tabBar(this.tabsBar[1])

      TabContent() {
        IrView()
      }
      .tabBar(this.tabsBar[2])
    }
    .width('100%')
    .height('100%')
    .barOverlap(true)
    .vertical(false)
    .barPosition(BarPosition.End)
    .scrollable(false)
    .barFloatingStyle({
      barBottomMargin: this.naviH > 0 ? this.naviH : $r('sys.float.padding_level8'),
      adaptToHandedness: true,
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      }
    })
    .backgroundColor(this.pal().bg)
  }
}
