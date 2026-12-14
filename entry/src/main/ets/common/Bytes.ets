/**
 * 字节格式化与 NDEF 记录解码工具。
 * NDEF 结构按 NFC Forum RTD 规范解码：文本记录（T）首字节为状态字节
 * （bit7 编码标志 + 低 6 位语言码长度），URI 记录（U）首字节为前缀码。
 */

/** 字节数组转大写十六进制字符串，可选分隔符，如 "04:A3:1F" */
export function bytesToHex(bytes: number[], separator: string = ''): string {
  const parts: string[] = [];
  for (let i = 0; i < bytes.length; i++) {
    const v: number = bytes[i] & 0xFF;
    parts.push(v.toString(16).toUpperCase().padStart(2, '0'));
  }
  return parts.join(separator);
}

/** ArrayBuffer 转字节数组 */
export function bufferToBytes(buffer: ArrayBuffer): number[] {
  const view: Uint8Array = new Uint8Array(buffer);
  const bytes: number[] = [];
  for (let i = 0; i < view.length; i++) {
    bytes.push(view[i]);
  }
  return bytes;
}

/**
 * UTF-8 解码（ArkTS 无 TextDecoder 的通用口径时手写，避免依赖不确定的全局）。
 * 遇到非法序列以 � 占位，不抛错。
 */
export function utf8Decode(bytes: number[]): string {
  let result: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i] & 0xFF;
    if (b0 < 0x80) {
      result += String.fromCharCode(b0);
      i += 1;
    } else if ((b0 & 0xE0) === 0xC0 && i + 1 < bytes.length) {
      const cp: number = ((b0 & 0x1F) << 6) | (bytes[i + 1] & 0x3F);
      result += String.fromCharCode(cp);
      i += 2;
    } else if ((b0 & 0xF0) === 0xE0 && i + 2 < bytes.length) {
      const cp: number = ((b0 & 0x0F) << 12) | ((bytes[i + 1] & 0x3F) << 6) | (bytes[i + 2] & 0x3F);
      result += String.fromCharCode(cp);
      i += 3;
    } else if ((b0 & 0xF8) === 0xF0 && i + 3 < bytes.length) {
      let cp: number = ((b0 & 0x07) << 18) | ((bytes[i + 1] & 0x3F) << 12) |
        ((bytes[i + 2] & 0x3F) << 6) | (bytes[i + 3] & 0x3F);
      cp -= 0x10000;
      result += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
      i += 4;
    } else {
      result += '�';
      i += 1;
    }
  }
  return result;
}

/** URI 记录前缀码表（NFC Forum RTD URI，0x00–0x23） */
const URI_PREFIXES: string[] = [
  '', 'http://www.', 'https://www.', 'http://', 'https://', 'tel:', 'mailto:',
  'ftp://anonymous:anonymous@', 'ftp://ftp.', 'ftps://', 'sftp://', 'smb://',
  'nfs://', 'ftp://', 'dav://', 'news:', 'telnet://', 'imap:', 'rtsp://',
  'urn:', 'pop:', 'sip:', 'sips:', 'tftp:', 'btspp://', 'btl2cap://',
  'btgoep://', 'tcpobex://', 'irdaobex://', 'file://', 'urn:epc:id:',
  'urn:epc:tag:', 'urn:epc:pat:', 'urn:epc:raw:', 'urn:epc:', 'urn:nfc:'
];

/** 一条 NDEF 记录的展示模型 */
export interface NdefRecordView {
  /** 记录类型名，如 文本 / URI / MIME / 外部类型 */
  kind: string;
  /** 解码后的内容（文本或 URI）；无法解码时为十六进制摘要 */
  content: string;
  /** 原始信息行：TNF、类型字节、载荷长度 */
  detail: string;
}

/** 解码一条 NDEF 记录（tnf / rtdType / payload 均为官方 NdefRecord 字段） */
export function decodeNdefRecord(tnf: number, rtdType: number[], payload: number[]): NdefRecordView {
  const typeText: string = utf8Decode(rtdType);
  const detail: string = `TNF ${tnf} · 类型 ${typeText.length > 0 ? typeText : bytesToHex(rtdType)} · 载荷 ${payload.length} 字节`;
  // TNF 0x01 = NFC Forum Well-Known 类型
  if (tnf === 0x01 && rtdType.length === 1 && rtdType[0] === 0x54) {
    // 文本记录：状态字节 + 语言码 + 文本（UTF-8 / UTF-16）
    if (payload.length > 0) {
      const status: number = payload[0] & 0xFF;
      const langLen: number = status & 0x3F;
      const isUtf16: boolean = (status & 0x80) !== 0;
      const textBytes: number[] = payload.slice(1 + langLen);
      let text: string;
      if (isUtf16) {
        text = '';
        for (let i = 0; i + 1 < textBytes.length; i += 2) {
          text += String.fromCharCode(((textBytes[i] & 0xFF) << 8) | (textBytes[i + 1] & 0xFF));
        }
      } else {
        text = utf8Decode(textBytes);
      }
      return { kind: '文本', content: text, detail: detail };
    }
    return { kind: '文本', content: '(空)', detail: detail };
  }
  if (tnf === 0x01 && rtdType.length === 1 && rtdType[0] === 0x55) {
    // URI 记录：前缀码 + URI 主体
    if (payload.length > 0) {
      const code: number = payload[0] & 0xFF;
      const prefix: string = code < URI_PREFIXES.length ? URI_PREFIXES[code] : '';
      return { kind: 'URI', content: prefix + utf8Decode(payload.slice(1)), detail: detail };
    }
    return { kind: 'URI', content: '(空)', detail: detail };
  }
  if (tnf === 0x02) {
    return { kind: 'MIME', content: bytesToHex(payload.slice(0, 32), ' '), detail: detail };
  }
  if (tnf === 0x04) {
    return { kind: '外部类型', content: bytesToHex(payload.slice(0, 32), ' '), detail: detail };
  }
  if (tnf === 0x00) {
    return { kind: '空记录', content: '(无内容)', detail: detail };
  }
  return { kind: '其他', content: bytesToHex(payload.slice(0, 32), ' '), detail: detail };
}
