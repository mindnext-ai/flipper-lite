import { infraredEmitter } from '@kit.InputKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Palette, palette } from '../common/Theme';

const DOMAIN: number = 0x0000;
const TAG: string = 'FlipperLiteIR';
/** NEC 协议常用载波频率 */
const NEC_CARRIER_HZ: number = 38000;

/** 一个红外示例按键 */
interface IrKey {
  label: string;
  symbol: Resource;
  address: number;
  command: number;
}

/**
 * 生成 NEC 协议发射波形（微秒，高低电平交替）：
 * 引导码 9000/4500，随后地址、地址反码、命令、命令反码各 8 位（低位先发），
 * 位 0 为 560/560、位 1 为 560/1690，结尾 560 高电平 + 帧间隔。
 * 官方 transmitInfrared 要求 pattern 长度为偶数，故末尾补帧间隔凑偶。
 */
function buildNecPattern(address: number, command: number): number[] {
  const pattern: number[] = [9000, 4500];
  const bytes: number[] = [address & 0xFF, (~address) & 0xFF, command & 0xFF, (~command) & 0xFF];
  for (let b = 0; b < bytes.length; b++) {
    for (let bit = 0; bit < 8; bit++) {
      pattern.push(560);
      pattern.push(((bytes[b] >> bit) & 0x01) === 1 ? 1690 : 560);
    }
  }
  pattern.push(560);
  pattern.push(45000);
  return pattern;
}

/**
 * 红外遥控页：官方 infraredEmitter API（@kit.InputKit）发射 NEC 示例码。
 * 示例码为常见电视 NEC 地址 0x00 的按键码，不同品牌/型号编码不同，
 * 发射成功只代表波形已发出，不保证目标设备响应。
 */
@Component
export struct IrView {
  @StorageLink('sysDark') sysDark: boolean = false;
  @StorageLink('statusBarH') statusBarH: number = 38;
  @State hasEmitter: boolean = false;
  @State checked: boolean = false;
  @State freqText: string = '';
  @State statusText: string = '正在检测红外发射器…';
  @State lastSent: string = '';

  private keys: IrKey[] = [
    { label: '电源', symbol: $r('sys.symbol.power'), address: 0x00, command: 0x40 },
    { label: '音量 +', symbol: $r('sys.symbol.speaker_plus'), address: 0x00, command: 0x41 },
    { label: '音量 −', symbol: $r('sys.symbol.speaker_minus'), address: 0x00, command: 0x42 },
    { label: '静音', symbol: $r('sys.symbol.speaker_slash'), address: 0x00, command: 0x43 },
    { label: '频道 +', symbol: $r('sys.symbol.chevron_up'), address: 0x00, command: 0x44 },
    { label: '频道 −', symbol: $r('sys.symbol.chevron_down'), address: 0x00, command: 0x45 }
  ];

  private pal(): Palette {
    return palette(this.sysDark);
  }

  aboutToAppear(): void {
    this.detectEmitter();
  }

  private async detectEmitter(): Promise<void> {
    if (!canIUse('SystemCapability.MultimodalInput.Input.InfraredEmitter')) {
      this.checked = true;
      this.hasEmitter = false;
      this.statusText = '此设备不支持红外发射（系统能力不可用）';
      return;
    }
    try {
      this.hasEmitter = await infraredEmitter.hasIrEmitter();
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'hasIrEmitter failed: %{public}s', JSON.stringify(e));
      this.hasEmitter = false;
    }
    this.checked = true;
    if (!this.hasEmitter) {
      this.statusText = '未检测到红外发射器，此页功能不可用';
      return;
    }
    try {
      const freqs: infraredEmitter.InfraredFrequency[] = infraredEmitter.getInfraredFrequencies();
      if (freqs.length > 0 && freqs[0].max > 0) {
        this.freqText = `支持载波 ${freqs[0].min}–${freqs[0].max} Hz`;
      }
    } catch (err) {
      // 频率查询失败不阻断发射
    }
    this.statusText = '把手机红外发射口对准电视等设备，点击按键发射';
  }

  private sendKey(key: IrKey): void {
    if (!this.hasEmitter) {
      this.statusText = '未检测到红外发射器，无法发射';
      return;
    }
    try {
      const pattern: number[] = buildNecPattern(key.address, key.command);
      infraredEmitter.transmitInfrared(NEC_CARRIER_HZ, pattern);
      const now: Date = new Date();
      const time: string =
        `${now.getHours().toString().padStart(2, '0')}:${now.getMinutes().toString().padStart(2, '0')}:${now.getSeconds().toString().padStart(2, '0')}`;
      this.lastSent =
        `${time} 已发射「${key.label}」NEC 地址 0x${key.address.toString(16).toUpperCase().padStart(2, '0')} 命令 0x${key.command.toString(16).toUpperCase().padStart(2, '0')}，载波 ${NEC_CARRIER_HZ} Hz`;
      this.statusText = '发射完成。设备无反应时，多半是该品牌编码与示例码不同';
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'transmitInfrared failed: %{public}s', JSON.stringify(e));
      this.statusText = `发射失败（错误码 ${e.code}）`;
    }
  }

  build() {
    Column() {
      Text('红外遥控')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.pal().text)
        .alignSelf(ItemAlign.Start)
        .margin({ top: this.statusBarH + 12, left: 20, right: 20 })

      Row() {
        SymbolGlyph($r('sys.symbol.remote_control_component'))
          .fontSize(20)
          .fontColor([this.hasEmitter ? this.pal().ok : this.pal().danger])
        Column() {
          Text(this.statusText)
            .fontSize(15)
            .fontColor(this.pal().text)
            .alignSelf(ItemAlign.Start)
          if (this.freqText.length > 0) {
            Text(this.freqText)
              .fontSize(13)
              .fontColor(this.pal().textSub)
              .alignSelf(ItemAlign.Start)
              .margin({ top: 2 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 8 })
        .layoutWeight(1)
      }
      .width('calc(100% - 40vp)')
      .padding(14)
      .backgroundColor(this.pal().surfaceAlt)
      .borderRadius(16)
      .margin({ top: 16, left: 20, right: 20 })

      if (this.checked && this.hasEmitter) {
        Grid() {
          ForEach(this.keys, (key: IrKey): void => {
            GridItem() {
              Column() {
                SymbolGlyph(key.symbol)
                  .fontSize(30)
                  .fontColor([this.pal().primary])
                Text(key.label)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.pal().text)
                  .margin({ top: 8 })
              }
              .width('100%')
              .height(104)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.pal().surface)
              .borderRadius(20)
              .onClick((): void => {
                this.sendKey(key);
              })
            }
          }, (key: IrKey): string => key.label)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(12)
        .rowsGap(12)
        .width('100%')
        .height(220)
        .padding({ left: 20, right: 20, top: 16 })
      }

      if (this.lastSent.length > 0) {
        Text(this.lastSent)
          .fontSize(13)
          .fontColor(this.pal().textSub)
          .alignSelf(ItemAlign.Start)
          .margin({ top: 16, left: 20, right: 20 })
      }

      Text('按键为 NEC 协议示例码（地址 0x00），不同品牌电视、空调的编码各不相同；空调多为长码协议，不在此示例范围。')
        .fontSize(13)
        .fontColor(this.pal().textSub)
        .alignSelf(ItemAlign.Start)
        .margin({ top: 12, left: 20, right: 20 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().bg)
  }
}
