export const initCore: (homeDir: string) => string;
export const validateConfig: (yamlText: string) => string;
export const startCore: (
  yamlText: string,
  tunFd: number,
  mtu: number,
  ipv4: string,
  dnsAddr: string,
  protectCb: (reqId: number, fd: number) => void
) => Promise<string>;
export const markProtected: (reqId: number) => void;
export const stopCore: () => string;
export const reloadConfig: (yamlText: string) => Promise<string>;
export const getProxies: () => string;
export const parseProxies: (yamlText: string) => string;
export const selectProxy: (groupName: string, proxyName: string) => string;
export const setMode: (mode: string) => string;
export const testDelay: (proxyName: string, testUrl: string, timeoutMs: number) => Promise<string>;
export const testOfflineDelay: (yamlText: string, proxyName: string, testUrl: string, timeoutMs: number) => Promise<string>;
export const getTraffic: () => string;
export const getConnections: () => string;
export const closeConnection: (id: string) => string;
export const closeAllConnections: () => string;
export const getLogs: (limit: number) => string;
export const convertLinks: (rawText: string) => string;
export const getVersion: () => string;
export const forceGC: () => void;
