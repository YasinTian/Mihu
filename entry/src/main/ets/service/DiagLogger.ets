import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';

export interface VpnSessionMarker {
  startedAt: string;
  lastHeartbeat: string;
  lastMemMB: number;
  mtu: number;
  ipv6: boolean;
}

export interface DiagLogItem {
  id: number;
  raw: string;
  level: string; // 'INFO' | 'WARN' | 'ERROR'
}

const LOG_FILE = 'mihu_diag.log';
const BACKUP_FILE = 'mihu_diag.log.1';
const SESSION_FILE = 'vpn_session.json';
const MAX_BYTES = 262144; // 256 KB

export class DiagLogger {
  private static decoder: util.TextDecoder = new util.TextDecoder('utf-8');
  private static encoder: util.TextEncoder = new util.TextEncoder();

  static formatNow(): string {
    const d = new Date();
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ` +
      `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
  }

  static append(filesDir: string, level: string, tag: string, message: string): void {
    if (!filesDir) {
      return;
    }
    try {
      const logPath = `${filesDir}/${LOG_FILE}`;
      const backupPath = `${filesDir}/${BACKUP_FILE}`;
      try {
        if (fileIo.accessSync(logPath)) {
          const stat = fileIo.statSync(logPath);
          if (stat.size >= MAX_BYTES) {
            try {
              if (fileIo.accessSync(backupPath)) {
                fileIo.unlinkSync(backupPath);
              }
            } catch {
              // Ignore unlink error
            }
            fileIo.renameSync(logPath, backupPath);
          }
        }
      } catch {
        // Ignore rotation error
      }

      const cleanMsg = message.replace(/[\r\n]+/g, ' ').trim();
      const line = `${DiagLogger.formatNow()} [${level}] [${tag}] ${cleanMsg}\n`;
      const bytes = DiagLogger.encoder.encodeInto(line);
      const file = fileIo.openSync(
        logPath,
        fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.APPEND
      );
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Never throw from logger
    }
  }

  static info(filesDir: string, tag: string, message: string): void {
    DiagLogger.append(filesDir, 'INFO', tag, message);
  }

  static warn(filesDir: string, tag: string, message: string): void {
    DiagLogger.append(filesDir, 'WARN', tag, message);
  }

  static error(filesDir: string, tag: string, message: string): void {
    DiagLogger.append(filesDir, 'ERROR', tag, message);
  }

  static writeSessionMarker(filesDir: string, marker: VpnSessionMarker): void {
    if (!filesDir) {
      return;
    }
    try {
      const path = `${filesDir}/${SESSION_FILE}`;
      const file = fileIo.openSync(
        path,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      const bytes = DiagLogger.encoder.encodeInto(JSON.stringify(marker));
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Ignore write error
    }
  }

  static readSessionMarker(filesDir: string): VpnSessionMarker | undefined {
    if (!filesDir) {
      return undefined;
    }
    try {
      const path = `${filesDir}/${SESSION_FILE}`;
      if (!fileIo.accessSync(path)) {
        return undefined;
      }
      const stat = fileIo.statSync(path);
      if (stat.size <= 0) {
        return undefined;
      }
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const raw = DiagLogger.decoder.decodeToString(new Uint8Array(buf));
      return JSON.parse(raw) as VpnSessionMarker;
    } catch {
      return undefined;
    }
  }

  static clearSessionMarker(filesDir: string): void {
    if (!filesDir) {
      return;
    }
    try {
      const path = `${filesDir}/${SESSION_FILE}`;
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path);
      }
    } catch {
      // Ignore
    }
  }

  private static readTextFile(path: string): string {
    try {
      if (!fileIo.accessSync(path)) {
        return '';
      }
      const stat = fileIo.statSync(path);
      if (stat.size <= 0) {
        return '';
      }
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      return DiagLogger.decoder.decodeToString(new Uint8Array(buf));
    } catch {
      return '';
    }
  }

  private static splitNonEmptyLines(text: string): string[] {
    if (!text) {
      return [];
    }
    const rawLines = text.split('\n');
    const out: string[] = [];
    for (let i = 0; i < rawLines.length; i++) {
      const s = rawLines[i].trim();
      if (s.length > 0) {
        out.push(s);
      }
    }
    return out;
  }

  static readRecentLines(filesDir: string, maxLines: number = 250): DiagLogItem[] {
    if (!filesDir) {
      return [];
    }
    const curLines = DiagLogger.splitNonEmptyLines(DiagLogger.readTextFile(`${filesDir}/${LOG_FILE}`));
    let combined = curLines;
    if (combined.length < maxLines) {
      const oldLines = DiagLogger.splitNonEmptyLines(DiagLogger.readTextFile(`${filesDir}/${BACKUP_FILE}`));
      if (oldLines.length > 0) {
        const need = maxLines - combined.length;
        const startOld = Math.max(0, oldLines.length - need);
        combined = oldLines.slice(startOld).concat(combined);
      }
    }
    if (combined.length > maxLines) {
      combined = combined.slice(combined.length - maxLines);
    }
    const items: DiagLogItem[] = [];
    for (let i = 0; i < combined.length; i++) {
      const line = combined[i];
      let level = 'INFO';
      if (line.includes('[ERROR]') || line.includes('[FATAL]')) {
        level = 'ERROR';
      } else if (line.includes('[WARN]')) {
        level = 'WARN';
      }
      const item: DiagLogItem = {
        id: i + 1,
        raw: line,
        level: level
      };
      items.push(item);
    }
    return items;
  }

  static readRawText(filesDir: string, maxLines: number = 300): string {
    const items = DiagLogger.readRecentLines(filesDir, maxLines);
    const lines: string[] = [];
    for (let i = 0; i < items.length; i++) {
      lines.push(items[i].raw);
    }
    return lines.join('\n');
  }

  static getLogFileSize(filesDir: string): number {
    if (!filesDir) {
      return 0;
    }
    let total = 0;
    const paths: string[] = [`${filesDir}/${LOG_FILE}`, `${filesDir}/${BACKUP_FILE}`];
    for (let i = 0; i < paths.length; i++) {
      try {
        if (fileIo.accessSync(paths[i])) {
          total += fileIo.statSync(paths[i]).size;
        }
      } catch {
        // Ignore
      }
    }
    return total;
  }

  static clearLogs(filesDir: string): void {
    if (!filesDir) {
      return;
    }
    const paths: string[] = [`${filesDir}/${LOG_FILE}`, `${filesDir}/${BACKUP_FILE}`];
    for (let i = 0; i < paths.length; i++) {
      try {
        if (fileIo.accessSync(paths[i])) {
          fileIo.unlinkSync(paths[i]);
        }
      } catch {
        // Ignore
      }
    }
  }
}
