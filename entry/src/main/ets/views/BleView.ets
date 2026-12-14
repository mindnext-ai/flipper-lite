import { ble, access } from '@kit.ConnectivityKit';
import { abilityAccessCtrl, common, PermissionRequestResult } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Palette, palette } from '../common/Theme';
import { bufferToBytes, bytesToHex } from '../common/Bytes';

const DOMAIN: number = 0x0000;
const TAG: string = 'FlipperLiteBLE';

/** 一台 BLE 设备的展示模型 */
interface BleDevice {
  deviceId: string;
  name: string;
  rssi: number;
  connectable: boolean;
  advSummary: string;
  seenCount: number;
}

/**
 * BLE 扫描页：申请 ACCESS_BLUETOOTH 后用 ble.startBLEScan 扫描，
 * BLEDeviceFind 回调汇总设备（同 ID 更新 RSSI 与广播摘要），按信号强度排序。
 * 只扫描展示，不连接设备。
 */
@Component
export struct BleView {
  @StorageLink('sysDark') sysDark: boolean = false;
  @StorageLink('statusBarH') statusBarH: number = 38;
  @State scanning: boolean = false;
  @State statusText: string = '点击开始扫描周围的蓝牙低功耗设备';
  @State devices: BleDevice[] = [];

  private deviceMap: Map<string, BleDevice> = new Map<string, BleDevice>();

  private pal(): Palette {
    return palette(this.sysDark);
  }

  aboutToDisappear(): void {
    this.stopScan();
  }

  private onDeviceFind: (results: Array<ble.ScanResult>) => void = (results: Array<ble.ScanResult>): void => {
    for (let i = 0; i < results.length; i++) {
      const r: ble.ScanResult = results[i];
      const adv: number[] = bufferToBytes(r.data);
      const existing: BleDevice | undefined = this.deviceMap.get(r.deviceId);
      const device: BleDevice = {
        deviceId: r.deviceId,
        name: r.deviceName.length > 0 ? r.deviceName :
          (existing !== undefined && existing.name !== '未知设备' ? existing.name : '未知设备'),
        rssi: r.rssi,
        connectable: r.connectable,
        advSummary: adv.length > 0 ? `${adv.length} 字节 · ${bytesToHex(adv.slice(0, 16), ' ')}${adv.length > 16 ? ' …' : ''}` : '无广播数据',
        seenCount: existing !== undefined ? existing.seenCount + 1 : 1
      };
      this.deviceMap.set(r.deviceId, device);
    }
    const list: BleDevice[] = [];
    this.deviceMap.forEach((device: BleDevice): void => {
      list.push(device);
    });
    list.sort((a: BleDevice, b: BleDevice): number => b.rssi - a.rssi);
    this.devices = list;
    this.statusText = `扫描中，已发现 ${list.length} 台设备`;
  };

  private async startScan(): Promise<void> {
    if (this.scanning) {
      return;
    }
    if (!canIUse('SystemCapability.Communication.Bluetooth.Core')) {
      this.statusText = '此设备不支持蓝牙';
      return;
    }
    const ctx: common.UIAbilityContext | undefined =
      AppStorage.get<common.UIAbilityContext>('appContext');
    if (ctx === undefined) {
      this.statusText = '应用上下文未就绪，请重试';
      return;
    }
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const result: PermissionRequestResult = await atManager.requestPermissionsFromUser(
        ctx, ['ohos.permission.ACCESS_BLUETOOTH']);
      if (result.authResults.length === 0 || result.authResults[0] !== 0) {
        this.statusText = '蓝牙权限未授予，无法扫描。可在系统设置中为本应用开启蓝牙权限';
        return;
      }
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'requestPermissions failed: %{public}s', JSON.stringify(e));
      this.statusText = `蓝牙权限申请失败（错误码 ${e.code}）`;
      return;
    }
    try {
      if (access.getState() !== access.BluetoothState.STATE_ON) {
        this.statusText = '蓝牙未开启，请在系统设置中打开蓝牙后重试';
        return;
      }
    } catch (err) {
      // 状态查询失败不阻断扫描，交给 startBLEScan 报错
    }
    try {
      this.deviceMap.clear();
      this.devices = [];
      ble.on('BLEDeviceFind', this.onDeviceFind);
      // 官方规定：不用过滤器时 filters 必须传 null，传空数组 [] 会抛 401 Invalid parameter
      const filters: Array<ble.ScanFilter> | null = null;
      ble.startBLEScan(filters, {
        interval: 0,
        dutyMode: ble.ScanDuty.SCAN_MODE_LOW_POWER,
        matchMode: ble.MatchMode.MATCH_MODE_AGGRESSIVE
      });
      this.scanning = true;
      this.statusText = '扫描中，正在发现设备…';
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'startBLEScan failed: %{public}s', JSON.stringify(e));
      this.statusText = `扫描启动失败（错误码 ${e.code}），请确认蓝牙已开启`;
      try {
        ble.off('BLEDeviceFind', this.onDeviceFind);
      } catch (offErr) {
        // 忽略
      }
    }
  }

  private stopScan(): void {
    if (!this.scanning) {
      return;
    }
    try {
      ble.stopBLEScan();
    } catch (err) {
      // 忽略
    }
    try {
      ble.off('BLEDeviceFind', this.onDeviceFind);
    } catch (err) {
      // 忽略
    }
    this.scanning = false;
    this.statusText = `已停止，共发现 ${this.devices.length} 台设备`;
  }

  private rssiColor(rssi: number): string {
    if (rssi >= -60) {
      return this.pal().ok;
    }
    if (rssi >= -80) {
      return this.pal().primary;
    }
    return this.pal().textSub;
  }

  build() {
    Column() {
      Text('BLE 扫描')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.pal().text)
        .alignSelf(ItemAlign.Start)
        .margin({ top: this.statusBarH + 12, left: 20, right: 20 })

      Row() {
        SymbolGlyph($r('sys.symbol.bluetooth'))
          .fontSize(20)
          .fontColor([this.scanning ? this.pal().ok : this.pal().textSub])
        Text(this.statusText)
          .fontSize(15)
          .fontColor(this.pal().text)
          .margin({ left: 8 })
          .layoutWeight(1)
        Button(this.scanning ? '停止' : '开始扫描')
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(this.scanning ? this.pal().danger : this.pal().primary)
          .borderRadius(20)
          .padding({ left: 18, right: 18, top: 8, bottom: 8 })
          .onClick((): void => {
            if (this.scanning) {
              this.stopScan();
            } else {
              this.startScan();
            }
          })
      }
      .width('calc(100% - 40vp)')
      .padding(14)
      .backgroundColor(this.pal().surfaceAlt)
      .borderRadius(16)
      .margin({ top: 16, left: 20, right: 20 })

      List() {
        ForEach(this.devices, (device: BleDevice): void => {
          ListItem() {
            Column() {
              Row() {
                Text(device.name)
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.pal().text)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(`${device.rssi} dBm`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.rssiColor(device.rssi))
              }
              .width('100%')
              Text(`ID ${device.deviceId} · ${device.connectable ? '可连接' : '不可连接'} · 已见 ${device.seenCount} 次`)
                .fontSize(13)
                .fontColor(this.pal().textSub)
                .alignSelf(ItemAlign.Start)
                .margin({ top: 4 })
              Text(`广播 ${device.advSummary}`)
                .fontSize(12)
                .fontColor(this.pal().textSub)
                .alignSelf(ItemAlign.Start)
                .margin({ top: 2 })
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .backgroundColor(this.pal().surface)
            .borderRadius(16)
          }
          .margin({ bottom: 10 })
        }, (device: BleDevice): string => device.deviceId)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 120 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().bg)
  }
}
