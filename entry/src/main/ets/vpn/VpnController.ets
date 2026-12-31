import { common, Want, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { socket, vpnExtension } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import libMihuNapi from 'libmihu_napi.so';
import { DiagLogger } from '../service/DiagLogger';
import {
  ConnectionsSnapshot,
  CoreStatusResult,
  DelayResult,
  IpcRequest,
  IpcResponse,
  LogEntry,
  ProxiesResponse,
  TrafficSnapshot
} from '../model/Models';

interface PendingCall {
  resolve: (data: string) => void;
  reject: (err: Error) => void;
}

interface VpnLaunchPayload {
  yamlPath: string;
  mtu: number;
  ipv6: boolean;
}

export class VpnController {
  private static instance: VpnController | undefined;
  private context: common.UIAbilityContext | undefined;
  private client: socket.LocalSocket | undefined;
  private connected: boolean = false;
  private reqSeq: number = 1;
  private pending: Map<number, PendingCall> = new Map();
  private rxBuffer: string = '';
  private decoder: util.TextDecoder = new util.TextDecoder('utf-8');
  private encoder: util.TextEncoder = new util.TextEncoder();
  private onDisconnectCb: (() => void) | undefined = undefined;
  private manualStopping: boolean = false;

  static getInstance(): VpnController {
    if (!VpnController.instance) {
      VpnController.instance = new VpnController();
    }
    return VpnController.instance;
  }

  init(context: common.UIAbilityContext): void {
    this.context = context;
  }

  setOnDisconnect(cb: () => void): void {
    this.onDisconnectCb = cb;
  }

  private getBundleName(): string {
    return this.context?.applicationInfo?.name || 'com.mihu.harmony';
  }

  private getFilesDir(): string {
    return this.context ? this.context.filesDir : '';
  }

  async startVpn(yamlPath: string, mtu: number, ipv6: boolean): Promise<void> {
    if (!this.context) {
      throw new Error('Context not initialized');
    }
    DiagLogger.info(this.getFilesDir(), 'UI', `startVpn mtu=${mtu} ipv6=${ipv6}`);
    this.cleanupStaleIpcFiles();
    this.writeLaunchPayload(yamlPath, mtu, ipv6);
    try {
      await vpnExtension.startVpnExtensionAbility(this.buildVpnWant(yamlPath, mtu, ipv6));
      await this.waitAndConnectIpc();
      await this.startBackgroundTask();
      DiagLogger.info(this.getFilesDir(), 'UI', 'startVpn connected');
    } catch (e) {
      const err = e as Error;
      DiagLogger.error(this.getFilesDir(), 'UI', `startVpn failed: ${err.message}`);
      try {
        await this.stopVpn();
      } catch {
        // Ignore cleanup failure
      }
      throw err;
    }
  }

  private cleanupStaleIpcFiles(): void {
    if (!this.context) {
      return;
    }
    const files: string[] = [
      `${this.context.filesDir}/mihu_ipc.sock`,
      `${this.context.filesDir}/vpn_last_error.txt`
    ];
    for (let i = 0; i < files.length; i++) {
      try {
        if (fileIo.accessSync(files[i])) {
          fileIo.unlinkSync(files[i]);
        }
      } catch {
        // Ignore
      }
    }
  }

  private writeLaunchPayload(yamlPath: string, mtu: number, ipv6: boolean): void {
    if (!this.context) {
      return;
    }
    const launchPath = `${this.context.filesDir}/vpn_launch.json`;
    const payload: VpnLaunchPayload = {
      yamlPath: yamlPath,
      mtu: mtu,
      ipv6: ipv6
    };
    const file = fileIo.openSync(
      launchPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
    );
    const bytes = this.encoder.encodeInto(JSON.stringify(payload));
    fileIo.writeSync(file.fd, bytes.buffer);
    fileIo.closeSync(file);
  }

  private readAndDeleteLastError(errPath: string): string {
    try {
      if (!fileIo.accessSync(errPath)) {
        return '';
      }
      const stat = fileIo.statSync(errPath);
      let msg = '';
      if (stat.size > 0) {
        const file = fileIo.openSync(errPath, fileIo.OpenMode.READ_ONLY);
        const buf = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buf);
        fileIo.closeSync(file);
        msg = this.decoder.decodeToString(new Uint8Array(buf)).trim();
      }
      fileIo.unlinkSync(errPath);
      return msg;
    } catch {
      return '';
    }
  }

  async stopVpn(): Promise<void> {
    this.manualStopping = true;
    DiagLogger.info(this.getFilesDir(), 'UI', 'stopVpn (user requested)');
    try {
      await this.stopBackgroundTask();
      this.disconnectIpc();
      if (!this.context) {
        return;
      }
      await vpnExtension.stopVpnExtensionAbility({
        bundleName: this.getBundleName(),
        abilityName: 'MihuVpnAbility'
      });
    } finally {
      this.manualStopping = false;
    }
  }

  private async startBackgroundTask(): Promise<void> {
    if (!this.context) {
      return;
    }
    try {
      const wantAgentInfo: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: this.getBundleName(),
            abilityName: 'EntryAbility'
          }
        ],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agentObj: WantAgent = await wantAgent.getWantAgent(wantAgentInfo);
      await backgroundTaskManager.startBackgroundRunning(this.context, ['dataTransfer'], agentObj);
      hilog.info(0xFF00, 'VpnController', 'startBackgroundRunning succeeded');
      DiagLogger.info(this.getFilesDir(), 'UI', 'startBackgroundRunning(dataTransfer) succeeded');
    } catch (e) {
      const err = e as Error;
      hilog.warn(0xFF00, 'VpnController', 'startBackgroundRunning failed: %{public}s', err.message);
      DiagLogger.warn(this.getFilesDir(), 'UI', `startBackgroundRunning failed: ${err.message}`);
    }
  }

  private async stopBackgroundTask(): Promise<void> {
    if (!this.context) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch {
      // Ignore if not running
    }
  }

  private buildVpnWant(yamlPath: string, mtu: number, ipv6: boolean): Want {
    return {
      bundleName: this.getBundleName(),
      abilityName: 'MihuVpnAbility',
      parameters: {
        'yamlPath': yamlPath,
        'mtu': mtu,
        'ipv6': ipv6
      }
    };
  }

  private async waitAndConnectIpc(): Promise<void> {
    if (!this.context) {
      throw new Error('No context');
    }
    const sockPath = `${this.context.filesDir}/mihu_ipc.sock`;
    const errPath = `${this.context.filesDir}/vpn_last_error.txt`;
    for (let i = 0; i < 150; i++) {
      const lastErr = this.readAndDeleteLastError(errPath);
      if (lastErr) {
        throw new Error(lastErr);
      }
      try {
        if (fileIo.accessSync(sockPath)) {
          await this.connectSocket(sockPath);
          return;
        }
      } catch {
        // Retry
      }
      await this.sleep(100);
    }
    throw new Error('连接 VPN 服务超时');
  }

  private async connectSocket(sockPath: string): Promise<void> {
    this.disconnectIpc();
    const sock = socket.constructLocalSocketInstance();
    sock.on('message', (info: socket.LocalSocketMessageInfo) => {
      this.onMessage(info);
    });
    sock.on('close', () => {
      const wasConnected = this.connected;
      this.connected = false;
      this.failAllPending('IPC 连接已断开');
      if (wasConnected && !this.manualStopping) {
        const marker = DiagLogger.readSessionMarker(this.getFilesDir());
        if (marker) {
          DiagLogger.error(
            this.getFilesDir(),
            'UI',
            `IPC socket closed unexpectedly while vpn_session still active (likely SIGKILL/OOM, lastHeartbeat=${marker.lastHeartbeat}, lastMem=${marker.lastMemMB.toFixed(1)}MB)`
          );
        } else {
          DiagLogger.warn(this.getFilesDir(), 'UI', 'IPC socket closed unexpectedly (session marker already cleared)');
        }
        this.stopBackgroundTask();
        if (this.onDisconnectCb) {
          this.onDisconnectCb();
        }
      }
    });
    await sock.connect({ address: { address: sockPath }, timeout: 3000 });
    this.client = sock;
    this.connected = true;
  }

  private disconnectIpc(): void {
    this.connected = false;
    this.rxBuffer = '';
    if (this.client) {
      try {
        this.client.off('message');
        this.client.off('close');
        this.client.close();
      } catch {
        // Ignore
      }
      this.client = undefined;
    }
    this.failAllPending('VPN 已停止');
  }

  private failAllPending(reason: string): void {
    this.pending.forEach((p: PendingCall) => {
      p.reject(new Error(reason));
    });
    this.pending.clear();
  }

  private onMessage(info: socket.LocalSocketMessageInfo): void {
    const chunk = this.decoder.decodeToString(new Uint8Array(info.message));
    const combined = this.rxBuffer + chunk;
    const lines = combined.split('\n');
    this.rxBuffer = lines.pop() ?? '';

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (!line) {
        continue;
      }
      try {
        const resp = JSON.parse(line) as IpcResponse;
        const call = this.pending.get(resp.id);
        if (call) {
          this.pending.delete(resp.id);
          if (resp.ok) {
            call.resolve(resp.data);
          } else {
            call.reject(new Error(resp.error || 'IPC error'));
          }
        }
      } catch {
        // Ignore malformed frame
      }
    }
  }

  private async call(method: string, params: string[]): Promise<string> {
    if (!this.connected || !this.client) {
      throw new Error('VPN 未连接');
    }
    const id = this.reqSeq++;
    const req: IpcRequest = { id: id, method: method, params: params };
    const payload = JSON.stringify(req) + '\n';
    const bytes = this.encoder.encodeInto(payload);

    return await new Promise<string>((resolve, reject) => {
      this.pending.set(id, { resolve: resolve, reject: reject });
      this.client?.send({ data: bytes.buffer }).catch((err: Error) => {
        this.pending.delete(id);
        reject(err);
      });
    });
  }

  isConnected(): boolean {
    return this.connected;
  }

  async checkAlive(): Promise<boolean> {
    if (!this.connected || !this.client) {
      return false;
    }
    try {
      const timeoutPromise = new Promise<never>((_resolve, reject) => {
        setTimeout(() => {
          reject(new Error('IPC health check timeout'));
        }, 1500);
      });
      await Promise.race([this.getTraffic(), timeoutPromise]);
      return true;
    } catch (e) {
      const err = e as Error;
      DiagLogger.warn(this.getFilesDir(), 'UI', `checkAlive failed: ${err.message}`);
      this.disconnectIpc();
      await this.stopBackgroundTask();
      return false;
    }
  }

  async getProxies(): Promise<ProxiesResponse> {
    const raw = await this.call('getProxies', []);
    return JSON.parse(raw) as ProxiesResponse;
  }

  async reloadConfig(yamlText: string): Promise<CoreStatusResult> {
    const raw = await this.call('reloadConfig', [yamlText]);
    return JSON.parse(raw) as CoreStatusResult;
  }

  async selectProxy(groupName: string, proxyName: string): Promise<CoreStatusResult> {
    const raw = await this.call('selectProxy', [groupName, proxyName]);
    return JSON.parse(raw) as CoreStatusResult;
  }

  async setMode(mode: string): Promise<CoreStatusResult> {
    const raw = await this.call('setMode', [mode]);
    return JSON.parse(raw) as CoreStatusResult;
  }

  async testDelay(proxyName: string, testUrl: string, timeoutMs: number): Promise<DelayResult> {
    const raw = await this.call('testDelay', [proxyName, testUrl, `${timeoutMs}`]);
    return JSON.parse(raw) as DelayResult;
  }

  async getTraffic(): Promise<TrafficSnapshot> {
    const raw = await this.call('getTraffic', []);
    return JSON.parse(raw) as TrafficSnapshot;
  }

  async getConnections(): Promise<ConnectionsSnapshot> {
    const raw = await this.call('getConnections', []);
    return JSON.parse(raw) as ConnectionsSnapshot;
  }

  async closeConnection(id: string): Promise<CoreStatusResult> {
    const raw = await this.call('closeConnection', [id]);
    return JSON.parse(raw) as CoreStatusResult;
  }

  async closeAllConnections(): Promise<CoreStatusResult> {
    const raw = await this.call('closeAllConnections', []);
    return JSON.parse(raw) as CoreStatusResult;
  }

  async getLogs(limit: number): Promise<LogEntry[]> {
    const raw = await this.call('getLogs', [`${limit}`]);
    return JSON.parse(raw) as LogEntry[];
  }

  getLocalCoreVersion(): string {
    try {
      return libMihuNapi.getVersion();
    } catch {
      return 'mihomo';
    }
  }

  async forceGC(): Promise<void> {
    if (this.connected) {
      await this.call('forceGC', []);
    } else {
      libMihuNapi.forceGC();
    }
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(resolve, ms);
    });
  }
}
