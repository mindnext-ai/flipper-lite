# Flipper-lite

A Flipper Zero-inspired hardware toolkit for HarmonyOS NEXT — NFC tag reading, BLE scanning and infrared remote, built with ArkTS and official HDS components.

鸿蒙版 Flipper-lite：NFC 读卡、BLE 扫描、红外遥控，ArkTS 原生开发，官方 HDS 组件与沉浸光感材质。

Bundle name / 包名：`com.littletech.flipperlite`

## Features / 功能

| Tab / 页签 | What it does / 功能 | Official API / 官方 API |
| --- | --- | --- |
| NFC | Tap a card to read its UID, card type and technology list; parses NDEF text/URI records; tapping a tag also launches the app when it is not running. 贴卡读 UID、卡类型、技术列表，解析 NDEF 文本/URI 记录；应用未启动时贴卡也能拉起并显示 | `@kit.ConnectivityKit` `tag.registerForegroundDispatch` / `tag.getTagInfo` / `tag.getNdef`, `nfcController.isNfcOpen` |
| BLE | Scans nearby Bluetooth Low Energy devices and lists name (unknown devices are labeled as such), device ID, RSSI, connectable state and an advertising-data summary, sorted by signal strength; start/stop supported. 扫描周围蓝牙低功耗设备，列表显示名称（无名显示未知设备）、设备 ID、RSSI、可连接状态、广播数据摘要，按信号强度排序，可开始/停止 | `@kit.ConnectivityKit` `ble.startBLEScan` / `ble.stopBLEScan` / `ble.on('BLEDeviceFind')`, `access.getState` |
| Infrared / 红外 | NEC-protocol sample keys (power / volume / mute / channel, address 0x00 sample codes); tap to transmit and see the result; when the device has no IR emitter the page says so and shows no keys. NEC 协议示例按键（电源/音量/静音/频道，地址 0x00 示例码），点击发射并显示结果；无发射器时如实提示、按键不显示 | `@kit.InputKit` `infraredEmitter.hasIrEmitter` / `getInfraredFrequencies` / `transmitInfrared` |

Read, scan and transmit only. No card emulation or cloning, no tag writing. Sub-GHz radio and 125 kHz RFID need hardware phones do not have, so they are out of scope and there are no placeholder entries in the UI. IR sample codes differ per brand, so a successful transmission does not guarantee the target device responds; air conditioners mostly use long-code protocols and are not covered by the samples.

只做读取、扫描、发射。不做卡模拟/克隆、写卡。Sub-GHz 射频与 125kHz RFID 需要手机没有的硬件，不在范围内，界面无假入口。红外示例码不同品牌编码不同，发射成功不保证目标设备响应；空调多为长码协议，不在示例范围。

## Tech stack / 技术栈

- HarmonyOS NEXT, ArkTS, API 26
- Official HDS components (floating `HdsTabs`), `SymbolGlyph` system symbols, immersive-light materials
- 华为官方 HDS 组件（浮动页签）、`SymbolGlyph` 系统符号、沉浸光感材质

## Permissions / 权限

Declared in `entry/src/main/module.json5` / 声明于 `entry/src/main/module.json5`：

- `ohos.permission.NFC_TAG` (system-grant / 系统授权，声明即用）
- `ohos.permission.ACCESS_BLUETOOTH` (user-grant, requested on first scan / 用户授权，首次扫描时弹窗申请，含 reason 与 usedScene）
- `ohos.permission.MANAGE_INPUT_INFRARED_EMITTER` (system-grant / 系统授权，声明即用）
- EntryAbility skills declare `ohos.nfc.tag.action.TAG_FOUND` with tag-tech filters (NfcA/NfcB/NfcF/NfcV/IsoDep/Ndef/MifareClassic/MifareUL/NdefFormatable) so a tag tap can launch the app. EntryAbility skills 声明 `ohos.nfc.tag.action.TAG_FOUND` + tag-tech 静态过滤，支撑未启动贴卡拉起。

## Build / 构建

With the HarmonyOS command-line tools (API 26) installed / 装好鸿蒙命令行工具（API 26）后：

```bash
export DEVECO_SDK_HOME=<command-line-tools>/sdk
export OHOS_SDK_HOME=$DEVECO_SDK_HOME
export JAVA_HOME=<jre>
export PATH=$JAVA_HOME/bin:$PATH
<command-line-tools>/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
```

Output / 产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`（unsigned / 未签名）。
The ArkTS build passes with only SysCap advisory warnings (NFC/IR are not present on every device; the code guards with `canIUse` and `hasIrEmitter`). Not yet verified on a real device: NFC tapping, BLE scanning and IR transmission all need on-device testing.

ArkTS 编译只有 SysCap 提示类警告（NFC/红外能力非所有设备支持，代码里已用 canIUse 与 hasIrEmitter 兜底），无错误。尚未真机验证：NFC 贴卡、BLE 扫描、红外发射都需装机实测。

## Sign and install / 签名装机

1. Clone the project to a pure-ASCII path (hvigor is sensitive to non-ASCII paths). 把工程放到纯英文路径（hvigor 对中文路径敏感）。
2. In AppGallery Connect, create the app for bundle name `com.littletech.flipperlite` and request a debug Profile with the phone UDID registered as a debug device. Keep signing materials (`.p12` / `.cer` / `.p7b`) outside the repository — they are gitignored and must never be committed. 在 AGC 为包名 `com.littletech.flipperlite` 建应用、申请调试 Profile（把手机 UDID 加进调试设备）。签名材料（`.p12` / `.cer` / `.p7b`）放仓库外，已被 .gitignore 排除，绝不入库。
3. Build, sign with hap-sign-tool, then `hdc install` (for wireless debugging, `hdc tconn <phone-ip>:<port>` first). 构建后用 hap-sign-tool 签名，再 `hdc install`（无线调试先 `hdc tconn <手机IP>:<端口>`）。
4. On-device checks: tap an access/transit card for UID and technology list, tap an NDEF tag for text/URI parsing; grant Bluetooth permission and scan; confirm the IR emitter is detected and try the power key on a TV (swap in the brand's NEC address/command if the sample code does not respond). 装机后实测：贴门禁卡/交通卡看 UID 与技术列表、贴 NDEF 标签看文本/URI 解析；BLE 页授权后扫描看列表与 RSSI；红外页确认检测到发射器，对电视试电源键（示例码不对时换该品牌 NEC 地址/命令再试）。

## Development workflow / 开发流程

Issue → branch → pull request → CI and bot review comments → merge. No direct feature work on `main`.

先提 Issue，再切分支开发，提 PR，看完 CI 与 bot 评论后合并；不在 main 上直接改功能。

## License / 许可证

MIT — see [LICENSE](LICENSE).


本仓库仅供学习研究，未经作者许可不得复制、商用或用于参赛。
