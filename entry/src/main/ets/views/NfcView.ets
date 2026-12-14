import { tag, nfcController } from '@kit.ConnectivityKit';
import { bundleManager, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Palette, palette } from '../common/Theme';
import { bytesToHex, decodeNdefRecord, NdefRecordView } from '../common/Bytes';

const DOMAIN: number = 0x0000;
const TAG: string = 'FlipperLiteNFC';

/** 一次读卡结果的展示模型 */
interface TagResult {
  uid: string;
  uidBytes: number;
  techNames: string[];
  cardType: string;
  ndefRecords: NdefRecordView[];
  ndefNote: string;
  readAt: string;
}

/**
 * NFC 读卡页：应用在前台时用 registerForegroundDispatch 监听贴卡，
 * 读取 UID、技术列表，并尝试解析 NDEF 内容；应用未启动时贴卡拉起的
 * Want（EntryAbility 转存 AppStorage）也在此解析。只读，不写卡、不模拟。
 */
@Component
export struct NfcView {
  @StorageLink('sysDark') sysDark: boolean = false;
  @StorageLink('statusBarH') statusBarH: number = 38;
  @StorageLink('tagWantSeq') @Watch('onTagWant') tagWantSeq: number = 0;
  @State listening: boolean = false;
  @State nfcOpen: boolean = true;
  @State supported: boolean = true;
  @State statusText: string = '把卡贴近手机背面 NFC 区域';
  @State result: TagResult | null = null;
  @State history: TagResult[] = [];

  private elementName: bundleManager.ElementName = {
    bundleName: 'com.littletech.flipperlite',
    abilityName: 'EntryAbility'
  };

  private pal(): Palette {
    return palette(this.sysDark);
  }

  aboutToAppear(): void {
    this.supported = canIUse('SystemCapability.Communication.NFC.Tag');
    if (!this.supported) {
      this.statusText = '此设备不支持 NFC 标签读取';
      return;
    }
    this.refreshNfcState();
    this.startListening();
    // 冷启动贴卡拉起时，Want 已在 AppStorage 里，补解析一次
    this.consumeTagWant();
  }

  aboutToDisappear(): void {
    this.stopListening();
  }

  private refreshNfcState(): void {
    try {
      this.nfcOpen = nfcController.isNfcOpen();
    } catch (err) {
      this.nfcOpen = true;
    }
    if (!this.nfcOpen) {
      this.statusText = 'NFC 未开启，请在系统设置中打开 NFC 后贴卡';
    }
  }

  private startListening(): void {
    if (this.listening || !this.supported) {
      return;
    }
    try {
      // discTech 只能组合 NFC_A / NFC_B / NFC_F / NFC_V（官方约束）
      tag.registerForegroundDispatch(
        this.elementName,
        [tag.NFC_A, tag.NFC_B, tag.NFC_F, tag.NFC_V],
        (err: BusinessError, tagInfo: tag.TagInfo): void => {
          if (err) {
            hilog.error(DOMAIN, TAG, 'foreground dispatch error: %{public}s', JSON.stringify(err));
            this.statusText = `读卡失败（错误码 ${err.code}），请重新贴卡`;
            return;
          }
          this.handleTag(tagInfo);
        }
      );
      this.listening = true;
      if (this.nfcOpen) {
        this.statusText = '把卡贴近手机背面 NFC 区域';
      }
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'registerForegroundDispatch failed: %{public}s', JSON.stringify(e));
      this.statusText = `NFC 监听启动失败（错误码 ${e.code}）`;
    }
  }

  private stopListening(): void {
    if (!this.listening) {
      return;
    }
    try {
      tag.unregisterForegroundDispatch(this.elementName);
    } catch (err) {
      // 注销失败无副作用，忽略
    }
    this.listening = false;
  }

  private onTagWant(): void {
    this.consumeTagWant();
  }

  private consumeTagWant(): void {
    const want: Want | undefined = AppStorage.get<Want>('tagWant');
    if (want === undefined || !this.supported) {
      return;
    }
    AppStorage.delete('tagWant');
    try {
      const tagInfo: tag.TagInfo = tag.getTagInfo(want);
      this.handleTag(tagInfo);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'getTagInfo failed: %{public}s', JSON.stringify(e));
      this.statusText = '贴卡信息解析失败，请保持应用在前台重新贴卡';
    }
  }

  private techName(code: number): string {
    switch (code) {
      case tag.NFC_A:
        return 'NFC-A (ISO 14443-3A)';
      case tag.NFC_B:
        return 'NFC-B (ISO 14443-3B)';
      case tag.ISO_DEP:
        return 'ISO-DEP (ISO 14443-4)';
      case tag.NFC_F:
        return 'NFC-F (FeliCa)';
      case tag.NFC_V:
        return 'NFC-V (ISO 15693)';
      case tag.NDEF:
        return 'NDEF';
      case tag.NDEF_FORMATABLE:
        return 'NDEF Formatable';
      case tag.MIFARE_CLASSIC:
        return 'MIFARE Classic';
      case tag.MIFARE_ULTRALIGHT:
        return 'MIFARE Ultralight';
      default:
        return `未知技术 (${code})`;
    }
  }

  private cardTypeOf(tech: number[]): string {
    if (tech.includes(tag.MIFARE_CLASSIC)) {
      return 'MIFARE Classic 卡';
    }
    if (tech.includes(tag.MIFARE_ULTRALIGHT)) {
      return 'MIFARE Ultralight / NTAG 类标签';
    }
    if (tech.includes(tag.ISO_DEP)) {
      return 'ISO-DEP 智能卡（交通卡 / 银行卡 / 身份证类）';
    }
    if (tech.includes(tag.NFC_F)) {
      return 'FeliCa 卡';
    }
    if (tech.includes(tag.NFC_V)) {
      return 'ISO 15693 标签';
    }
    if (tech.includes(tag.NDEF)) {
      return 'NDEF 标签';
    }
    return 'NFC 标签';
  }

  private handleTag(tagInfo: tag.TagInfo): void {
    const uid: string = bytesToHex(tagInfo.uid, ':');
    const techNames: string[] = tagInfo.technology.map((code: number): string => this.techName(code));
    const records: NdefRecordView[] = [];
    let ndefNote: string = '此卡不含 NDEF 内容';
    if (tagInfo.technology.includes(tag.NDEF)) {
      try {
        const ndefTag: tag.NdefTag = tag.getNdef(tagInfo);
        if (!ndefTag.isTagConnected()) {
          ndefTag.connectTag();
        }
        const message: tag.NdefMessage = ndefTag.getNdefMessage();
        const raw: tag.NdefRecord[] = message.getNdefRecords();
        for (let i = 0; i < raw.length; i++) {
          records.push(decodeNdefRecord(raw[i].tnf, raw[i].rtdType, raw[i].payload));
        }
        ndefNote = records.length > 0 ? '' : 'NDEF 消息为空';
      } catch (err) {
        const e: BusinessError = err as BusinessError;
        hilog.warn(DOMAIN, TAG, 'read NDEF failed: %{public}s', JSON.stringify(e));
        ndefNote = `NDEF 读取失败（错误码 ${e.code}），卡可能已移开`;
      }
    }
    const now: Date = new Date();
    const result: TagResult = {
      uid: uid.length > 0 ? uid : '(无 UID)',
      uidBytes: tagInfo.uid.length,
      techNames: techNames,
      cardType: this.cardTypeOf(tagInfo.technology),
      ndefRecords: records,
      ndefNote: ndefNote,
      readAt: `${now.getHours().toString().padStart(2, '0')}:${now.getMinutes().toString().padStart(2, '0')}:${now.getSeconds().toString().padStart(2, '0')}`
    };
    this.result = result;
    const next: TagResult[] = [result];
    for (let i = 0; i < this.history.length && next.length < 10; i++) {
      next.push(this.history[i]);
    }
    this.history = next;
    this.statusText = '读卡成功，继续贴卡可读取下一张';
  }

  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(this.pal().textSub)
        .width(88)
      Text(value)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.pal().text)
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
  }

  @Builder
  resultCard(item: TagResult) {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.nfc_fill'))
          .fontSize(22)
          .fontColor([this.pal().primary])
        Text(item.cardType)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.pal().text)
          .margin({ left: 8 })
          .layoutWeight(1)
        Text(item.readAt)
          .fontSize(13)
          .fontColor(this.pal().textSub)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      this.infoRow('UID', `${item.uid}（${item.uidBytes} 字节）`)
      this.infoRow('技术列表', item.techNames.join('、'))

      if (item.ndefRecords.length > 0) {
        Divider().color(this.pal().line).margin({ top: 6, bottom: 6 })
        Text('NDEF 内容')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.pal().text)
          .alignSelf(ItemAlign.Start)
        ForEach(item.ndefRecords, (record: NdefRecordView): void => {
          Column() {
            Text(`${record.kind}：${record.content}`)
              .fontSize(15)
              .fontColor(this.pal().text)
              .alignSelf(ItemAlign.Start)
            Text(record.detail)
              .fontSize(12)
              .fontColor(this.pal().textSub)
              .alignSelf(ItemAlign.Start)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 4, bottom: 4 })
        }, (record: NdefRecordView, index: number): string => `${item.uid}-${index}`)
      } else {
        Text(item.ndefNote)
          .fontSize(13)
          .fontColor(this.pal().textSub)
          .alignSelf(ItemAlign.Start)
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor(this.pal().surface)
    .borderRadius(20)
  }

  build() {
    Column() {
      Text('NFC 读卡')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.pal().text)
        .alignSelf(ItemAlign.Start)
        .margin({ top: this.statusBarH + 12, left: 20, right: 20 })

      Row() {
        SymbolGlyph($r('sys.symbol.nfc'))
          .fontSize(20)
          .fontColor([this.listening && this.nfcOpen ? this.pal().ok : this.pal().danger])
        Text(this.statusText)
          .fontSize(15)
          .fontColor(this.pal().text)
          .margin({ left: 8 })
          .layoutWeight(1)
      }
      .width('calc(100% - 40vp)')
      .padding(14)
      .backgroundColor(this.pal().surfaceAlt)
      .borderRadius(16)
      .margin({ top: 16, left: 20, right: 20 })

      Scroll() {
        Column() {
          if (this.result !== null) {
            this.resultCard(this.result as TagResult)
          } else {
            Text('尚未读到卡。门禁卡、交通卡、NFC 标签都可以贴。')
              .fontSize(14)
              .fontColor(this.pal().textSub)
              .margin({ top: 24 })
          }
          if (this.history.length > 1) {
            Text('最近读取')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pal().text)
              .alignSelf(ItemAlign.Start)
              .margin({ top: 20, bottom: 10 })
            ForEach(this.history.slice(1), (item: TagResult): void => {
              Column() {
                this.resultCard(item)
              }
              .width('100%')
              .margin({ bottom: 12 })
            }, (item: TagResult, index: number): string => `${item.uid}-${item.readAt}-${index}`)
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 16, bottom: 120 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().bg)
  }
}
