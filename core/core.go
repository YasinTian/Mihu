package main

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/common/convert"
	"github.com/metacubex/mihomo/common/utils"
	"go.yaml.in/yaml/v3"
	"github.com/metacubex/mihomo/component/dialer"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/listener"
	LC "github.com/metacubex/mihomo/listener/config"
	"github.com/metacubex/mihomo/listener/sing_tun"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

const maxLogEntries = 500

type logEntry struct {
	ID      int64  `json:"id"`
	Time    string `json:"time"`
	Level   string `json:"level"`
	Payload string `json:"payload"`
}

type coreManager struct {
	mu          sync.Mutex
	homeDir     string
	running     bool
	tunListener *sing_tun.Listener
	currentMode atomic.Value // string

	fdWaitMap  sync.Map // int64 -> chan struct{}
	delayCache sync.Map // string -> int (>0 ms, -1 timeout/error)
	reqCounter atomic.Int64

	offlineMu              sync.Mutex
	offlineYAML            string
	offlineProxies         map[string]constant.Proxy
	offlineGroupFirstProxy map[string]string
	offlineDelayCache      sync.Map // string -> int (>0 ms, -1 timeout/error)
	offlineDNSOnce         sync.Once

	logOnce sync.Once
	logMu   sync.Mutex
	logSeq  int64
	logs    []logEntry
	logCbMu sync.RWMutex
	logCb   func(level int, msg string)
	diagMu  sync.Mutex
}

var manager = &coreManager{}

type rpcResp struct {
	OK    bool   `json:"ok"`
	Error string `json:"error,omitempty"`
}

func okJSON() string {
	b, _ := json.Marshal(rpcResp{OK: true})
	return string(b)
}

func errJSON(err error) string {
	msg := "unknown error"
	if err != nil {
		msg = err.Error()
	}
	b, _ := json.Marshal(rpcResp{OK: false, Error: msg})
	return string(b)
}

func (m *coreManager) setLogCallback(fn func(level int, msg string)) {
	m.logCbMu.Lock()
	m.logCb = fn
	m.logCbMu.Unlock()
}

func localNow() time.Time {
	now := time.Now()
	if _, off := now.Zone(); off == 0 {
		return now.In(time.FixedZone("CST", 8*3600))
	}
	return now
}

func (m *coreManager) init(homeDir string) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if homeDir == "" {
		return errors.New("homeDir is empty")
	}
	if err := os.MkdirAll(homeDir, 0o755); err != nil {
		return fmt.Errorf("mkdir homeDir: %w", err)
	}
	m.homeDir = homeDir
	constant.SetHomeDir(homeDir)

	if filepath.Base(homeDir) == "mihomo" {
		debug.SetGCPercent(30)
		debug.SetMemoryLimit(32 << 20)
	} else {
		debug.SetGCPercent(20)
		debug.SetMemoryLimit(16 << 20)
	}

	m.logOnce.Do(func() {
		sub := log.Subscribe()
		go func() {
			for ev := range sub {
				m.logMu.Lock()
				m.logSeq++
				if len(m.logs) >= maxLogEntries {
					copy(m.logs, m.logs[1:])
					m.logs = m.logs[:maxLogEntries-1]
				}
				m.logs = append(m.logs, logEntry{
					ID:      m.logSeq,
					Time:    localNow().Format("15:04:05"),
					Level:   ev.LogLevel.String(),
					Payload: ev.Payload,
				})
				m.logMu.Unlock()

				m.logCbMu.RLock()
				cb := m.logCb
				m.logCbMu.RUnlock()
				if cb != nil {
					cb(int(ev.LogLevel), ev.Payload)
				}

				if ev.LogLevel == log.ERROR {
					m.appendDiagLog("ERROR", ev.Payload)
				} else if ev.LogLevel == log.WARNING {
					p := ev.Payload
					if !strings.Contains(p, "i/o timeout") &&
						!strings.Contains(p, "context deadline exceeded") &&
						!strings.Contains(p, "connection reset by peer") &&
						!strings.Contains(p, "network is unreachable") &&
						!strings.Contains(p, "EOF") {
						m.appendDiagLog("WARN", p)
					}
				}
			}
		}()
	})

	return nil
}

const maxDiagLogBytes int64 = 262144

func (m *coreManager) appendDiagLog(level string, msg string) {
	if m.homeDir == "" || filepath.Base(m.homeDir) != "mihomo" {
		return
	}
	baseDir := filepath.Dir(m.homeDir)
	logPath := filepath.Join(baseDir, "mihu_diag.log")
	backupPath := filepath.Join(baseDir, "mihu_diag.log.1")

	clean := strings.ReplaceAll(strings.ReplaceAll(strings.TrimSpace(msg), "\r", " "), "\n", " ")
	line := fmt.Sprintf("%s [%s] [CORE] %s\n", localNow().Format("2006-01-02 15:04:05"), level, clean)

	m.diagMu.Lock()
	defer m.diagMu.Unlock()

	if st, err := os.Stat(logPath); err == nil && st.Size() >= maxDiagLogBytes {
		_ = os.Remove(backupPath)
		_ = os.Rename(logPath, backupPath)
	}
	f, err := os.OpenFile(logPath, os.O_WRONLY|os.O_CREATE|os.O_APPEND, 0o644)
	if err != nil {
		return
	}
	_, _ = f.WriteString(line)
	_ = f.Close()
}

func (m *coreManager) validateConfig(yamlText string) error {
	if strings.TrimSpace(yamlText) == "" {
		return errors.New("config yaml is empty")
	}
	_, err := m.parseRuntimeConfig(yamlText)
	return err
}

func (m *coreManager) parseRuntimeConfig(yamlText string) (*config.Config, error) {
	if strings.TrimSpace(yamlText) == "" {
		return nil, errors.New("config yaml is empty")
	}
	rawCfg, err := config.UnmarshalRawConfig([]byte(yamlText))
	if err != nil {
		return nil, err
	}

	if len(rawCfg.Proxy) > 0 && len(rawCfg.ProxyProvider) == 0 {
		validProxies := make([]map[string]any, 0, len(rawCfg.Proxy))
		for _, mapping := range rawCfg.Proxy {
			p, pErr := adapter.ParseProxy(mapping)
			if pErr != nil || p == nil {
				name, _ := mapping["name"].(string)
				log.Warnln("[MihuCore] skipped invalid proxy %q: %v", name, pErr)
				continue
			}
			_ = p.Close()
			validProxies = append(validProxies, mapping)
		}
		if len(validProxies) == 0 {
			return nil, errors.New("配置中没有可用的有效节点")
		}
		yamlBytes, _, buildErr := buildUnifiedConfigYAML(validProxies, m.loadRulesConfig())
		if buildErr != nil {
			return nil, buildErr
		}
		return executor.ParseWithBytes(yamlBytes)
	}

	rawCfg.Tun.Enable = false
	rawCfg.ExternalController = ""
	rawCfg.ExternalControllerTLS = ""
	rawCfg.ExternalControllerUnix = ""
	rawCfg.ExternalControllerPipe = ""
	rawCfg.AllowLan = false
	rawCfg.Port = 0
	rawCfg.SocksPort = 0
	rawCfg.RedirPort = 0
	rawCfg.TProxyPort = 0
	rawCfg.MixedPort = 0
	rawCfg.UnifiedDelay = true

	return config.ParseRawConfig(rawCfg)
}

func (m *coreManager) start(yamlText string, tunFd int, mtu int, ipv4 string, dnsAddr string, protectFn func(reqId int64, fd int)) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.running {
		m.stopLocked()
	}

	cfg, err := m.parseRuntimeConfig(yamlText)
	if err != nil {
		return fmt.Errorf("parse config: %w", err)
	}

	m.currentMode.Store(cfg.General.Mode.String())

	if protectFn != nil {
		dialer.DefaultSocketHook = func(network, address string, conn syscall.RawConn) error {
			var ctrlErr error
			err := conn.Control(func(fd uintptr) {
				reqID := m.reqCounter.Add(1)
				ch := make(chan struct{}, 1)
				m.fdWaitMap.Store(reqID, ch)
				defer m.fdWaitMap.Delete(reqID)

				startTime := time.Now()
				protectFn(reqID, int(fd))

				timer := time.NewTimer(5 * time.Second)
				defer timer.Stop()
				select {
				case <-ch:
					if elapsed := time.Since(startTime); elapsed > 100*time.Millisecond {
						log.Warnln("[SocketHook] slow protect took %dms reqId=%d fd=%d addr=%s", elapsed.Milliseconds(), reqID, fd, address)
					}
				case <-timer.C:
					log.Warnln("[SocketHook] protect fd timeout reqId=%d fd=%d addr=%s", reqID, fd, address)
					m.appendDiagLog("WARN", fmt.Sprintf("protect fd timeout reqId=%d fd=%d addr=%s", reqID, fd, address))
					ctrlErr = errors.New("protect fd timeout")
				}
			})
			if err != nil {
				return err
			}
			return ctrlErr
		}
	}

	m.clearDelayCache()
	executor.ApplyConfig(cfg, true)
	adapter.UnifiedDelay.Store(true)
	m.syncGlobalWithPrimary()

	if tunFd > 0 {
		if ipv4 == "" {
			ipv4 = "172.19.0.1/30"
		}
		prefix4, err := netip.ParsePrefix(ipv4)
		if err != nil {
			prefix4 = netip.MustParsePrefix("172.19.0.1/30")
		}
		if dnsAddr == "" {
			dnsAddr = "172.19.0.2"
		}
		if mtu <= 0 {
			mtu = 1400
		}

		stack := cfg.General.Tun.Stack
		if stack == 0 {
			stack = constant.TunGvisor
		}

		tunOpts := LC.Tun{
			Enable:              true,
			Device:              "utun",
			Stack:               stack,
			DNSHijack:           []string{"any:53", "tcp://any:53"},
			AutoRoute:           false,
			AutoDetectInterface: false,
			Inet4Address:        []netip.Prefix{prefix4},
			MTU:                 uint32(mtu),
			FileDescriptor:      tunFd,
		}

		tunL, err := sing_tun.New(tunOpts, tunnel.Tunnel)
		if err != nil {
			dialer.DefaultSocketHook = nil
			listener.Cleanup()
			m.appendDiagLog("ERROR", fmt.Sprintf("start tun failed: %v", err))
			return fmt.Errorf("start tun: %w", err)
		}
		m.tunListener = tunL
		log.Infoln("[MihuCore] started tunFd=%d mtu=%d mode=%s stack=%s", tunFd, mtu, cfg.General.Mode.String(), stack.String())
		m.appendDiagLog("INFO", fmt.Sprintf("started tunFd=%d mtu=%d mode=%s stack=%s", tunFd, mtu, cfg.General.Mode.String(), stack.String()))
	}

	m.running = true
	return nil
}

func (m *coreManager) reloadConfig(yamlText string) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if !m.running {
		return errors.New("core is not running")
	}

	cfg, err := m.parseRuntimeConfig(yamlText)
	if err != nil {
		return fmt.Errorf("parse config: %w", err)
	}

	m.currentMode.Store(cfg.General.Mode.String())
	m.clearDelayCache()
	executor.ApplyConfig(cfg, true)
	if r := resolver.DefaultResolver; r != nil {
		r.ClearCache()
	}
	adapter.UnifiedDelay.Store(true)
	m.syncGlobalWithPrimary()
	log.Infoln("[MihuCore] reloaded config mode=%s", cfg.General.Mode.String())
	m.appendDiagLog("INFO", fmt.Sprintf("reloaded config mode=%s", cfg.General.Mode.String()))
	return nil
}

func (m *coreManager) clearDelayCache() {
	m.delayCache.Range(func(key, _ any) bool {
		m.delayCache.Delete(key)
		return true
	})
}

func (m *coreManager) markProtected(reqId int64) {
	if val, ok := m.fdWaitMap.Load(reqId); ok {
		if ch, ok2 := val.(chan struct{}); ok2 {
			select {
			case ch <- struct{}{}:
			default:
			}
		}
	}
}

func (m *coreManager) stop() {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.stopLocked()
}

func (m *coreManager) stopLocked() {
	wasRunning := m.running
	if m.tunListener != nil {
		_ = m.tunListener.Close()
		m.tunListener = nil
	}
	dialer.DefaultSocketHook = nil
	listener.Cleanup()
	if r := resolver.DefaultResolver; r != nil {
		r.ClearCache()
	}
	if r := resolver.SystemResolver; r != nil {
		r.ClearCache()
	}
	resolver.ResetConnection()
	m.running = false
	if wasRunning {
		var ms runtime.MemStats
		runtime.ReadMemStats(&ms)
		m.appendDiagLog("INFO", fmt.Sprintf("stopped heap=%.1fMB sys=%.1fMB goroutines=%d",
			float64(ms.HeapAlloc)/1048576.0, float64(ms.Sys)/1048576.0, runtime.NumGoroutine()))
	}
}

type proxyNodeDTO struct {
	Name  string `json:"name"`
	Type  string `json:"type"`
	Delay int    `json:"delay"`
}

type proxiesResponse struct {
	Mode         string         `json:"mode"`
	ActiveGroup  string         `json:"activeGroup"`
	CurrentProxy string         `json:"currentProxy"`
	Nodes        []proxyNodeDTO `json:"nodes"`
}

func unwrapSelector(p constant.Proxy) *outboundgroup.Selector {
	var unwrapped constant.ProxyAdapter = p
	if wrapper, ok := p.(*adapter.Proxy); ok {
		unwrapped = wrapper.ProxyAdapter
	}
	sel, _ := unwrapped.(*outboundgroup.Selector)
	return sel
}

func isRealProxyType(t constant.AdapterType) bool {
	switch t {
	case constant.Direct, constant.Reject, constant.RejectDrop, constant.Compatible, constant.Pass,
		constant.Selector, constant.URLTest, constant.Fallback, constant.LoadBalance, constant.Relay:
		return false
	default:
		return true
	}
}

func findPrimarySelector(allProxies map[string]constant.Proxy) (string, *outboundgroup.Selector, []string, string) {
	if p, ok := allProxies["PROXY"]; ok {
		if sel := unwrapSelector(p); sel != nil {
			raw, err := p.MarshalJSON()
			if err == nil {
				var parsed struct {
					Now string   `json:"now"`
					All []string `json:"all"`
				}
				if json.Unmarshal(raw, &parsed) == nil && len(parsed.All) > 0 {
					return "PROXY", sel, parsed.All, parsed.Now
				}
			}
		}
	}

	var bestName string
	var bestSel *outboundgroup.Selector
	var bestAll []string
	var bestNow string
	bestReal := -1
	bestTotal := -1

	for name, p := range allProxies {
		if name == "GLOBAL" {
			continue
		}
		sel := unwrapSelector(p)
		if sel == nil {
			continue
		}
		raw, err := p.MarshalJSON()
		if err != nil {
			continue
		}
		var parsed struct {
			Now string   `json:"now"`
			All []string `json:"all"`
		}
		if json.Unmarshal(raw, &parsed) != nil || len(parsed.All) == 0 {
			continue
		}
		realCount := 0
		for _, childName := range parsed.All {
			if child, ok := allProxies[childName]; ok && isRealProxyType(child.Type()) {
				realCount++
			}
		}
		totalCount := len(parsed.All)
		better := realCount > bestReal ||
			(realCount == bestReal && totalCount > bestTotal) ||
			(realCount == bestReal && totalCount == bestTotal && (bestName == "" || name < bestName))
		if better {
			bestName = name
			bestSel = sel
			bestAll = parsed.All
			bestNow = parsed.Now
			bestReal = realCount
			bestTotal = totalCount
		}
	}

	if bestSel != nil {
		return bestName, bestSel, bestAll, bestNow
	}
	return "", nil, nil, ""
}

func (m *coreManager) syncGlobalWithPrimary() {
	allProxies := tunnel.Proxies()
	_, _, _, now := findPrimarySelector(allProxies)
	if now == "" {
		return
	}
	if globalProxy, ok := allProxies["GLOBAL"]; ok {
		if globalSel := unwrapSelector(globalProxy); globalSel != nil {
			_ = globalSel.Set(now)
		}
	}
}

func (m *coreManager) getProxiesJSON() string {
	allProxies := tunnel.Proxies()
	activeGroup, _, childNames, currentProxy := findPrimarySelector(allProxies)

	if len(childNames) == 0 {
		if globalProxy, ok := allProxies["GLOBAL"]; ok {
			if raw, err := globalProxy.MarshalJSON(); err == nil {
				var parsed struct {
					Now string   `json:"now"`
					All []string `json:"all"`
				}
				if json.Unmarshal(raw, &parsed) == nil {
					activeGroup = "GLOBAL"
					currentProxy = parsed.Now
					for _, childName := range parsed.All {
						if child, ok := allProxies[childName]; ok && isRealProxyType(child.Type()) {
							childNames = append(childNames, childName)
						}
					}
				}
			}
		}
	}

	nodes := make([]proxyNodeDTO, 0, len(childNames))
	for _, childName := range childNames {
		child, ok := allProxies[childName]
		nodeType := ""
		delay := 0
		if cached, okCached := m.delayCache.Load(childName); okCached {
			if v, okInt := cached.(int); okInt {
				delay = v
			}
		}
		if ok {
			nodeType = child.Type().String()
			if delay == 0 {
				if childRaw, err := child.MarshalJSON(); err == nil {
					var childInfo struct {
						History []struct {
							Delay uint16 `json:"delay"`
						} `json:"history"`
					}
					if json.Unmarshal(childRaw, &childInfo) == nil && len(childInfo.History) > 0 {
						delay = int(childInfo.History[len(childInfo.History)-1].Delay)
					}
				}
			}
		}
		nodes = append(nodes, proxyNodeDTO{
			Name:  childName,
			Type:  nodeType,
			Delay: delay,
		})
	}

	mode := tunnel.Mode().String()
	resp := proxiesResponse{
		Mode:         mode,
		ActiveGroup:  activeGroup,
		CurrentProxy: currentProxy,
		Nodes:        nodes,
	}
	b, _ := json.Marshal(resp)
	return string(b)
}

func formatProxyType(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "vless":
		return "Vless"
	case "vmess":
		return "Vmess"
	case "ss":
		return "Shadowsocks"
	case "ssr":
		return "ShadowsocksR"
	case "trojan":
		return "Trojan"
	case "hysteria":
		return "Hysteria"
	case "hysteria2":
		return "Hysteria2"
	case "tuic":
		return "Tuic"
	case "wireguard":
		return "WireGuard"
	case "socks5":
		return "Socks5"
	case "http":
		return "Http"
	case "snell":
		return "Snell"
	case "ssh":
		return "SSH"
	case "anytls":
		return "AnyTLS"
	case "select":
		return "Selector"
	case "url-test":
		return "URLTest"
	case "fallback":
		return "Fallback"
	case "load-balance":
		return "LoadBalance"
	case "direct":
		return "Direct"
	case "reject":
		return "Reject"
	case "reject-drop":
		return "RejectDrop"
	case "pass":
		return "Pass"
	default:
		if raw != "" {
			return raw
		}
		return "Proxy"
	}
}

func (m *coreManager) parseProxiesFromYAML(yamlText string) string {
	emptyResp := func() string {
		b, _ := json.Marshal(proxiesResponse{
			Mode:        "rule",
			ActiveGroup: "PROXY",
			Nodes:       []proxyNodeDTO{},
		})
		return string(b)
	}

	if strings.TrimSpace(yamlText) == "" {
		return emptyResp()
	}

	m.offlineMu.Lock()
	if yamlText != m.offlineYAML {
		m.resetOfflineStateLocked(yamlText)
	}
	m.offlineMu.Unlock()

	rawCfg, err := config.UnmarshalRawConfig([]byte(yamlText))
	if err != nil || rawCfg == nil {
		return emptyResp()
	}

	orderedProxies := make([]string, 0, len(rawCfg.Proxy))
	proxyTypes := make(map[string]string, len(rawCfg.Proxy))
	for _, p := range rawCfg.Proxy {
		name, _ := p["name"].(string)
		name = strings.TrimSpace(name)
		if name == "" {
			continue
		}
		typeStr, _ := p["type"].(string)
		orderedProxies = append(orderedProxies, name)
		proxyTypes[name] = typeStr
	}

	groupTypes := make(map[string]string, len(rawCfg.ProxyGroup))
	for _, g := range rawCfg.ProxyGroup {
		gName, _ := g["name"].(string)
		gName = strings.TrimSpace(gName)
		if gName == "" {
			continue
		}
		gType, _ := g["type"].(string)
		groupTypes[gName] = gType
	}

	extractMembers := func(g map[string]any) []string {
		seen := make(map[string]bool)
		var members []string
		if rawList, ok := g["proxies"].([]any); ok {
			for _, item := range rawList {
				if s, okStr := item.(string); okStr && s != "" && !seen[s] {
					seen[s] = true
					members = append(members, s)
				}
			}
		}
		incAll, _ := g["include-all"].(bool)
		incAllProxies, _ := g["include-all-proxies"].(bool)
		if incAll || incAllProxies {
			for _, pName := range orderedProxies {
				if !seen[pName] {
					seen[pName] = true
					members = append(members, pName)
				}
			}
		}
		return members
	}

	var activeGroup string
	var childNames []string

	if len(rawCfg.Proxy) > 0 && len(rawCfg.ProxyProvider) == 0 {
		activeGroup = "PROXY"
		childNames = make([]string, 0, len(orderedProxies)+1)
		childNames = append(childNames, orderedProxies...)
		childNames = append(childNames, "DIRECT")
	} else {
		for _, g := range rawCfg.ProxyGroup {
			gName, _ := g["name"].(string)
			gType, _ := g["type"].(string)
			if gName == "PROXY" && strings.EqualFold(gType, "select") {
				members := extractMembers(g)
				if len(members) > 0 {
					activeGroup = "PROXY"
					childNames = members
					break
				}
			}
		}

		if len(childNames) == 0 {
			bestReal := -1
			bestTotal := -1
			for _, g := range rawCfg.ProxyGroup {
				gName, _ := g["name"].(string)
				gType, _ := g["type"].(string)
				if gName == "" || gName == "GLOBAL" || !strings.EqualFold(gType, "select") {
					continue
				}
				members := extractMembers(g)
				if len(members) == 0 {
					continue
				}
				realCount := 0
				for _, member := range members {
					if _, isProxy := proxyTypes[member]; isProxy {
						realCount++
					}
				}
				totalCount := len(members)
				better := realCount > bestReal ||
					(realCount == bestReal && totalCount > bestTotal) ||
					(realCount == bestReal && totalCount == bestTotal && (activeGroup == "" || gName < activeGroup))
				if better {
					activeGroup = gName
					childNames = members
					bestReal = realCount
					bestTotal = totalCount
				}
			}
		}

		if len(childNames) == 0 {
			activeGroup = "PROXY"
			childNames = orderedProxies
		}
	}

	nodes := make([]proxyNodeDTO, 0, len(childNames))
	for _, name := range childNames {
		rawType := ""
		if t, ok := proxyTypes[name]; ok {
			rawType = t
		} else if t, ok := groupTypes[name]; ok {
			rawType = t
		} else if name == "DIRECT" || name == "REJECT" || name == "PASS" {
			rawType = strings.ToLower(name)
		}
		delay := 0
		if cached, okCached := m.offlineDelayCache.Load(name); okCached {
			if v, okInt := cached.(int); okInt {
				delay = v
			}
		}
		nodes = append(nodes, proxyNodeDTO{
			Name:  name,
			Type:  formatProxyType(rawType),
			Delay: delay,
		})
	}

	currentProxy := ""
	if len(nodes) > 0 {
		currentProxy = nodes[0].Name
	}

	modeStr := rawCfg.Mode.String()
	if modeStr == "" {
		modeStr = "rule"
	}

	resp := proxiesResponse{
		Mode:         modeStr,
		ActiveGroup:  activeGroup,
		CurrentProxy: currentProxy,
		Nodes:        nodes,
	}
	b, _ := json.Marshal(resp)
	return string(b)
}

func (m *coreManager) clearOfflineDelayCache() {
	m.offlineDelayCache.Range(func(key, _ any) bool {
		m.offlineDelayCache.Delete(key)
		return true
	})
}

func (m *coreManager) resetOfflineStateLocked(yamlText string) {
	for _, p := range m.offlineProxies {
		if p != nil {
			_ = p.Close()
		}
	}
	m.offlineProxies = nil
	m.offlineGroupFirstProxy = nil
	m.offlineYAML = yamlText
	m.clearOfflineDelayCache()
}

func (m *coreManager) ensureOfflineDNS() {
	m.offlineDNSOnce.Do(func() {
		if resolver.DefaultResolver != nil {
			return
		}
		fastNS := []dns.NameServer{
			{Net: "udp", Addr: "223.5.5.5:53"},
			{Net: "udp", Addr: "119.29.29.29:53"},
		}
		r := dns.NewResolver(dns.Config{
			Main:         fastNS,
			Default:      fastNS,
			ProxyServer:  fastNS,
			DirectServer: fastNS,
			IPv6:         false,
		})
		resolver.DefaultResolver = r
		resolver.ProxyServerHostResolver = r.Resolver
		resolver.DirectHostResolver = r.Resolver
	})
}

func (m *coreManager) ensureOfflineProxies(yamlText string) (map[string]constant.Proxy, map[string]string, error) {
	adapter.UnifiedDelay.Store(true)
	m.ensureOfflineDNS()

	m.offlineMu.Lock()
	defer m.offlineMu.Unlock()

	if m.offlineYAML == yamlText && m.offlineProxies != nil {
		return m.offlineProxies, m.offlineGroupFirstProxy, nil
	}

	m.resetOfflineStateLocked(yamlText)

	rawCfg, err := config.UnmarshalRawConfig([]byte(yamlText))
	if err != nil || rawCfg == nil {
		return nil, nil, fmt.Errorf("parse yaml: %v", err)
	}

	proxies := make(map[string]constant.Proxy, len(rawCfg.Proxy)+1)
	proxies["DIRECT"] = adapter.NewProxy(outbound.NewDirect())

	orderedReal := make([]string, 0, len(rawCfg.Proxy))
	for _, mapping := range rawCfg.Proxy {
		p, err := adapter.ParseProxy(mapping)
		if err != nil || p == nil {
			continue
		}
		proxies[p.Name()] = p
		orderedReal = append(orderedReal, p.Name())
	}

	groupFirst := make(map[string]string, len(rawCfg.ProxyGroup))
	for _, g := range rawCfg.ProxyGroup {
		gName, _ := g["name"].(string)
		gName = strings.TrimSpace(gName)
		if gName == "" {
			continue
		}
		var firstMember string
		if rawList, ok := g["proxies"].([]any); ok {
			for _, item := range rawList {
				s, okStr := item.(string)
				if !okStr || s == "" {
					continue
				}
				if _, exists := proxies[s]; exists {
					if s != "DIRECT" {
						firstMember = s
						break
					} else if firstMember == "" {
						firstMember = s
					}
				}
			}
		}
		if firstMember == "" {
			incAll, _ := g["include-all"].(bool)
			incAllProxies, _ := g["include-all-proxies"].(bool)
			if (incAll || incAllProxies) && len(orderedReal) > 0 {
				firstMember = orderedReal[0]
			}
		}
		if firstMember != "" {
			groupFirst[gName] = firstMember
		}
	}

	m.offlineProxies = proxies
	m.offlineGroupFirstProxy = groupFirst
	return proxies, groupFirst, nil
}

func (m *coreManager) testOfflineDelay(yamlText string, proxyName string, testURL string, timeoutMs int) string {
	proxies, groupFirst, err := m.ensureOfflineProxies(yamlText)
	if err != nil {
		b, _ := json.Marshal(delayResponse{OK: false, Error: err.Error()})
		return string(b)
	}

	p, ok := proxies[proxyName]
	if !ok {
		if fallbackName, okG := groupFirst[proxyName]; okG {
			p, ok = proxies[fallbackName]
		}
	}
	if !ok || p == nil {
		m.offlineDelayCache.Store(proxyName, -1)
		b, _ := json.Marshal(delayResponse{OK: false, Error: "proxy not found"})
		return string(b)
	}

	if testURL == "" {
		testURL = "https://www.gstatic.com/generate_204"
	}
	if timeoutMs <= 0 {
		timeoutMs = 5000
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(timeoutMs)*time.Millisecond)
	defer cancel()

	delay, err := p.URLTest(ctx, testURL, utils.IntRanges[uint16]{})
	if err != nil {
		m.offlineDelayCache.Store(proxyName, -1)
		b, _ := json.Marshal(delayResponse{OK: false, Error: err.Error()})
		return string(b)
	}
	d := int(delay)
	if d <= 0 {
		d = 1
	}
	m.offlineDelayCache.Store(proxyName, d)
	b, _ := json.Marshal(delayResponse{OK: true, Delay: uint16(d)})
	return string(b)
}

func (m *coreManager) selectProxy(groupName string, proxyName string) error {
	allProxies := tunnel.Proxies()
	var sel *outboundgroup.Selector
	if groupName != "" {
		if p, ok := allProxies[groupName]; ok {
			sel = unwrapSelector(p)
		}
	}
	if sel == nil {
		_, sel, _, _ = findPrimarySelector(allProxies)
	}
	if sel == nil {
		return fmt.Errorf("no selectable proxy group found")
	}
	if err := sel.Set(proxyName); err != nil {
		return err
	}
	if globalProxy, ok := allProxies["GLOBAL"]; ok {
		if globalSel := unwrapSelector(globalProxy); globalSel != nil {
			_ = globalSel.Set(proxyName)
		}
	}
	return nil
}

func (m *coreManager) setMode(modeStr string) error {
	mode, ok := tunnel.ModeMapping[strings.ToLower(modeStr)]
	if !ok {
		return fmt.Errorf("invalid mode: %s", modeStr)
	}
	tunnel.SetMode(mode)
	m.currentMode.Store(mode.String())
	return nil
}

type delayResponse struct {
	OK    bool   `json:"ok"`
	Delay uint16 `json:"delay"`
	Error string `json:"error,omitempty"`
}

func (m *coreManager) testDelay(proxyName string, testURL string, timeoutMs int) string {
	allProxies := tunnel.Proxies()
	p, ok := allProxies[proxyName]
	if !ok {
		b, _ := json.Marshal(delayResponse{OK: false, Error: "proxy not found"})
		return string(b)
	}
	if testURL == "" {
		testURL = "https://www.gstatic.com/generate_204"
	}
	if timeoutMs <= 0 {
		timeoutMs = 5000
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(timeoutMs)*time.Millisecond)
	defer cancel()

	expectedStatus := utils.IntRanges[uint16]{}
	delay, err := p.URLTest(ctx, testURL, expectedStatus)
	if err != nil {
		m.delayCache.Store(proxyName, -1)
		b, _ := json.Marshal(delayResponse{OK: false, Error: err.Error()})
		return string(b)
	}
	d := int(delay)
	if d <= 0 {
		d = 1
	}
	m.delayCache.Store(proxyName, d)
	b, _ := json.Marshal(delayResponse{OK: true, Delay: uint16(d)})
	return string(b)
}

type trafficDTO struct {
	Up        int64  `json:"up"`
	Down      int64  `json:"down"`
	UpTotal   int64  `json:"upTotal"`
	DownTotal int64  `json:"downTotal"`
	Memory    uint64 `json:"memory"`
}

func (m *coreManager) getTrafficJSON() string {
	up, down := statistic.DefaultManager.Now()
	snap := statistic.DefaultManager.Snapshot()
	mem := snap.Memory
	if mem == 0 {
		var ms runtime.MemStats
		runtime.ReadMemStats(&ms)
		mem = ms.HeapAlloc
	}
	dto := trafficDTO{
		Up:        up,
		Down:      down,
		UpTotal:   snap.UploadTotal,
		DownTotal: snap.DownloadTotal,
		Memory:    mem,
	}
	b, _ := json.Marshal(dto)
	return string(b)
}

func (m *coreManager) getConnectionsJSON() string {
	snap := statistic.DefaultManager.Snapshot()
	b, _ := json.Marshal(snap)
	return string(b)
}

func (m *coreManager) closeConnection(id string) error {
	c := statistic.DefaultManager.Get(id)
	if c == nil {
		return errors.New("connection not found")
	}
	return c.Close()
}

func (m *coreManager) closeAllConnections() {
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		_ = c.Close()
		return true
	})
}

func (m *coreManager) getLogsJSON(limit int) string {
	m.logMu.Lock()
	defer m.logMu.Unlock()

	if limit <= 0 || limit > len(m.logs) {
		limit = len(m.logs)
	}
	start := len(m.logs) - limit
	slice := make([]logEntry, limit)
	copy(slice, m.logs[start:])
	b, _ := json.Marshal(slice)
	return string(b)
}

func (m *coreManager) forceGC() {
	runtime.GC()
	debug.FreeOSMemory()
}

func (m *coreManager) version() string {
	return constant.Version
}

type convertLinksResp struct {
	OK        bool   `json:"ok"`
	YAML      string `json:"yaml,omitempty"`
	Count     int    `json:"count,omitempty"`
	FirstName string `json:"firstName,omitempty"`
	Error     string `json:"error,omitempty"`
}

type customRuleDTO struct {
	ID       string `json:"id"`
	Enabled  bool   `json:"enabled"`
	RuleType string `json:"ruleType"`
	Value    string `json:"value"`
	Policy   string `json:"policy"`
}

type ruleProviderDTO struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Behavior string `json:"behavior"`
	URL      string `json:"url"`
	Policy   string `json:"policy"`
	Enabled  bool   `json:"enabled"`
}

type rulesConfigDTO struct {
	CustomRules   []customRuleDTO   `json:"customRules"`
	RuleProviders []ruleProviderDTO `json:"ruleProviders"`
	FinalPolicy   string            `json:"finalPolicy"`
	DNSMode       string            `json:"dnsMode"`
}

func defaultRulesConfig() rulesConfigDTO {
	return rulesConfigDTO{
		CustomRules: []customRuleDTO{},
		RuleProviders: []ruleProviderDTO{
			{
				ID:       "private",
				Name:     "private",
				Behavior: "domain",
				URL:      "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/private.txt",
				Policy:   "DIRECT",
				Enabled:  true,
			},
			{
				ID:       "direct",
				Name:     "direct",
				Behavior: "domain",
				URL:      "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/direct.txt",
				Policy:   "DIRECT",
				Enabled:  true,
			},
			{
				ID:       "proxy",
				Name:     "proxy",
				Behavior: "domain",
				URL:      "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/proxy.txt",
				Policy:   "PROXY",
				Enabled:  true,
			},
			{
				ID:       "lancidr",
				Name:     "lancidr",
				Behavior: "ipcidr",
				URL:      "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/lancidr.txt",
				Policy:   "DIRECT",
				Enabled:  true,
			},
			{
				ID:       "cncidr",
				Name:     "cncidr",
				Behavior: "ipcidr",
				URL:      "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/cncidr.txt",
				Policy:   "DIRECT",
				Enabled:  true,
			},
		},
		FinalPolicy: "PROXY",
		DNSMode:     "redir-host",
	}
}

func (m *coreManager) loadRulesConfig() rulesConfigDTO {
	if m.homeDir == "" {
		return defaultRulesConfig()
	}
	cfgPath := filepath.Join(filepath.Dir(m.homeDir), "rules_config.json")
	raw, err := os.ReadFile(cfgPath)
	if err != nil {
		return defaultRulesConfig()
	}
	var parsed rulesConfigDTO
	if err := json.Unmarshal(raw, &parsed); err != nil {
		return defaultRulesConfig()
	}
	if parsed.FinalPolicy != "DIRECT" {
		parsed.FinalPolicy = "PROXY"
	}
	if parsed.DNSMode != "fake-ip" {
		parsed.DNSMode = "redir-host"
	}
	return parsed
}

func sanitizeProviderKey(raw string, idx int) string {
	var b strings.Builder
	for _, r := range raw {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '_' || r == '-' {
			b.WriteRune(r)
		}
	}
	out := b.String()
	if out == "" {
		out = fmt.Sprintf("rp_%d", idx+1)
	}
	return out
}

type preparedRuleProvider struct {
	key      string
	behavior string
	policy   string
	isLanIP  bool
}

func buildUnifiedConfigYAML(proxies []map[string]any, rulesCfg rulesConfigDTO) ([]byte, []string, error) {
	proxyNames := make([]string, 0, len(proxies))
	for i, p := range proxies {
		name, _ := p["name"].(string)
		name = strings.TrimSpace(name)
		if name == "" {
			name = fmt.Sprintf("Node-%d", i+1)
			p["name"] = name
		}
		proxyNames = append(proxyNames, name)
	}

	selectProxies := make([]string, 0, len(proxyNames)+1)
	selectProxies = append(selectProxies, proxyNames...)
	selectProxies = append(selectProxies, "DIRECT")

	dnsMode := strings.ToLower(strings.TrimSpace(rulesCfg.DNSMode))
	if dnsMode != "fake-ip" {
		dnsMode = "redir-host"
	}

	ruleProvidersMap := map[string]any{}
	usedKeys := make(map[string]bool)
	preparedProviders := make([]preparedRuleProvider, 0, len(rulesCfg.RuleProviders))
	for i, rp := range rulesCfg.RuleProviders {
		if !rp.Enabled {
			continue
		}
		u := strings.TrimSpace(rp.URL)
		if !strings.HasPrefix(u, "http://") && !strings.HasPrefix(u, "https://") {
			continue
		}
		behavior := strings.ToLower(strings.TrimSpace(rp.Behavior))
		if behavior != "domain" && behavior != "ipcidr" && behavior != "classical" {
			behavior = "classical"
		}
		policy := strings.ToUpper(strings.TrimSpace(rp.Policy))
		if policy != "PROXY" && policy != "DIRECT" && policy != "REJECT" {
			policy = "PROXY"
		}
		key := sanitizeProviderKey(rp.Name, i)
		for usedKeys[key] {
			key = fmt.Sprintf("%s_%d", key, i+1)
		}
		usedKeys[key] = true

		ruleProvidersMap[key] = map[string]any{
			"type":     "http",
			"behavior": behavior,
			"url":      u,
			"path":     fmt.Sprintf("./ruleset/%s.yaml", key),
			"interval": 86400,
		}
		lowerMeta := strings.ToLower(rp.ID + " " + rp.Name + " " + rp.URL)
		isLanIP := behavior == "ipcidr" && (strings.Contains(lowerMeta, "lan") || strings.Contains(lowerMeta, "private"))
		preparedProviders = append(preparedProviders, preparedRuleProvider{
			key:      key,
			behavior: behavior,
			policy:   policy,
			isLanIP:  isLanIP,
		})
	}

	domesticDNS := []string{"223.5.5.5#DIRECT", "119.29.29.29#DIRECT"}
	overseasDoH := []string{"https://dns.cloudflare.com/dns-query", "https://dns.google/dns-query"}

	nameserverPolicy := map[string]any{
		"+.cn":                 domesticDNS,
		"+.jsdelivr.net":       domesticDNS,
		"+.huawei.com":         domesticDNS,
		"+.hicloud.com":        domesticDNS,
		"+.dbankcloud.cn":      domesticDNS,
		"+.qq.com":             domesticDNS,
		"+.baidu.com":          domesticDNS,
		"+.taobao.com":         domesticDNS,
		"+.alipay.com":         domesticDNS,
		"+.bilibili.com":       domesticDNS,
		"+.google.com":         overseasDoH,
		"+.googleapis.com":     overseasDoH,
		"+.gstatic.com":        overseasDoH,
		"+.youtube.com":        overseasDoH,
		"+.ytimg.com":          overseasDoH,
		"+.github.com":         overseasDoH,
		"+.githubusercontent.com": overseasDoH,
		"+.openai.com":         overseasDoH,
		"+.chatgpt.com":        overseasDoH,
		"+.anthropic.com":      overseasDoH,
		"+.claude.ai":          overseasDoH,
		"+.x.com":              overseasDoH,
		"+.twitter.com":        overseasDoH,
		"+.telegram.org":       overseasDoH,
		"+.t.me":               overseasDoH,
	}

	for _, pp := range preparedProviders {
		if pp.behavior != "domain" {
			continue
		}
		if pp.policy == "PROXY" {
			nameserverPolicy["rule-set:"+pp.key] = overseasDoH
		} else if pp.policy == "DIRECT" {
			nameserverPolicy["rule-set:"+pp.key] = domesticDNS
		}
	}

	dnsMap := map[string]any{
		"enable":                  true,
		"enhanced-mode":           dnsMode,
		"respect-rules":           true,
		"default-nameserver":      []string{"223.5.5.5", "119.29.29.29"},
		"direct-nameserver":       []string{"223.5.5.5", "119.29.29.29"},
		"proxy-server-nameserver": []string{"223.5.5.5", "119.29.29.29"},
		"nameserver":              domesticDNS,
		"nameserver-policy":       nameserverPolicy,
	}

	if dnsMode == "fake-ip" {
		fakeIPFilter := []string{
			"*.lan",
			"*.local",
			"*.localhost",
			"+.stun.*.*",
			"+.stun.*.*.*",
			"+.stun.*.*.*.*",
			"+.ntp.org",
			"time.*.com",
			"+.pool.ntp.org",
			"+.msftconnecttest.com",
			"+.msftncsi.com",
			"+.cn",
			"+.huawei.com",
			"+.hicloud.com",
			"+.dbankcloud.cn",
			"+.qq.com",
			"+.wechat.com",
			"+.weixin.qq.com",
			"+.alipay.com",
			"+.taobao.com",
			"+.baidu.com",
			"+.bilibili.com",
		}
		for _, pp := range preparedProviders {
			if pp.behavior == "domain" && pp.policy == "DIRECT" {
				fakeIPFilter = append(fakeIPFilter, "rule-set:"+pp.key)
			}
		}
		for _, cr := range rulesCfg.CustomRules {
			if !cr.Enabled {
				continue
			}
			if strings.ToUpper(strings.TrimSpace(cr.Policy)) != "DIRECT" {
				continue
			}
			val := strings.TrimSpace(cr.Value)
			if val == "" {
				continue
			}
			switch strings.ToUpper(strings.TrimSpace(cr.RuleType)) {
			case "DOMAIN":
				fakeIPFilter = append(fakeIPFilter, val)
			case "DOMAIN-SUFFIX":
				fakeIPFilter = append(fakeIPFilter, "+."+strings.TrimPrefix(val, "."))
			}
		}
		dnsMap["fake-ip-range"] = "198.18.0.1/16"
		dnsMap["fake-ip-filter"] = fakeIPFilter
	}

	cfgMap := map[string]any{
		"mixed-port":    0,
		"allow-lan":     false,
		"mode":          "rule",
		"unified-delay": true,
		"log-level":     "info",
		"ipv6":          false,
		"dns":           dnsMap,
		"sniffer": map[string]any{
			"enable":            true,
			"force-dns-mapping": true,
			"parse-pure-ip":     true,
			"sniff": map[string]any{
				"HTTP": map[string]any{"ports": []any{80, "8080-8880"}},
				"TLS":  map[string]any{"ports": []any{443, 8443}},
				"QUIC": map[string]any{"ports": []any{443, 8443}},
			},
		},
		"proxies": proxies,
		"proxy-groups": []map[string]any{
			{
				"name":    "PROXY",
				"type":    "select",
				"proxies": selectProxies,
			},
		},
	}

	rules := make([]string, 0, 32)
	for _, cr := range rulesCfg.CustomRules {
		if !cr.Enabled {
			continue
		}
		val := strings.TrimSpace(cr.Value)
		if val == "" {
			continue
		}
		policy := strings.ToUpper(strings.TrimSpace(cr.Policy))
		if policy != "PROXY" && policy != "DIRECT" && policy != "REJECT" {
			policy = "PROXY"
		}
		rt := strings.ToUpper(strings.TrimSpace(cr.RuleType))
		switch rt {
		case "DOMAIN-SUFFIX", "DOMAIN", "DOMAIN-KEYWORD":
			rules = append(rules, fmt.Sprintf("%s,%s,%s", rt, val, policy))
		case "IP-CIDR", "IP-CIDR6":
			if !strings.Contains(val, "/") {
				if strings.Contains(val, ":") {
					val += "/128"
				} else {
					val += "/32"
				}
			}
			if _, pErr := netip.ParsePrefix(val); pErr != nil {
				log.Warnln("[MihuCore] skipped invalid custom IP-CIDR %q: %v", val, pErr)
				continue
			}
			rules = append(rules, fmt.Sprintf("%s,%s,%s,no-resolve", rt, val, policy))
		}
	}

	rules = append(rules, "DOMAIN-SUFFIX,jsdelivr.net,DIRECT")

	for _, pp := range preparedProviders {
		if pp.behavior == "domain" || pp.behavior == "classical" {
			rules = append(rules, fmt.Sprintf("RULE-SET,%s,%s", pp.key, pp.policy))
		}
	}
	for _, pp := range preparedProviders {
		if pp.behavior == "ipcidr" {
			if pp.isLanIP {
				rules = append(rules, fmt.Sprintf("RULE-SET,%s,%s,no-resolve", pp.key, pp.policy))
			} else {
				rules = append(rules, fmt.Sprintf("RULE-SET,%s,%s", pp.key, pp.policy))
			}
		}
	}

	if len(ruleProvidersMap) > 0 {
		cfgMap["rule-providers"] = ruleProvidersMap
	}

	finalPolicy := strings.ToUpper(strings.TrimSpace(rulesCfg.FinalPolicy))
	if finalPolicy != "DIRECT" {
		finalPolicy = "PROXY"
	}
	rules = append(rules, fmt.Sprintf("MATCH,%s", finalPolicy))
	cfgMap["rules"] = rules

	yamlBytes, err := yaml.Marshal(cfgMap)
	if err != nil {
		return nil, nil, err
	}
	return yamlBytes, proxyNames, nil
}

func decodeBase64Flex(s string) ([]byte, error) {
	clean := strings.TrimSpace(s)
	clean = strings.TrimRight(clean, "=")
	if b, err := base64.RawStdEncoding.DecodeString(clean); err == nil {
		return b, nil
	}
	if b, err := base64.RawURLEncoding.DecodeString(clean); err == nil {
		return b, nil
	}
	if b, err := base64.StdEncoding.DecodeString(strings.TrimSpace(s)); err == nil {
		return b, nil
	}
	return base64.URLEncoding.DecodeString(strings.TrimSpace(s))
}

func parseShadowrocketVMess(line string) (map[string]any, bool) {
	trimmed := strings.TrimSpace(line)
	if len(trimmed) < 8 || !strings.EqualFold(trimmed[:8], "vmess://") {
		return nil, false
	}
	rest := trimmed[8:]

	fragment := ""
	if hashIdx := strings.IndexByte(rest, '#'); hashIdx >= 0 {
		fragment = rest[hashIdx+1:]
		rest = rest[:hashIdx]
	}

	encodedPart := rest
	queryPart := ""
	if qIdx := strings.IndexByte(rest, '?'); qIdx >= 0 {
		encodedPart = rest[:qIdx]
		queryPart = rest[qIdx+1:]
	}

	decodedBytes, err := decodeBase64Flex(encodedPart)
	if err != nil {
		return nil, false
	}
	decoded := strings.TrimSpace(string(decodedBytes))
	if decoded == "" || strings.HasPrefix(decoded, "{") {
		return nil, false
	}

	atIdx := strings.LastIndex(decoded, "@")
	if atIdx <= 0 || atIdx >= len(decoded)-1 {
		return nil, false
	}
	userInfo := decoded[:atIdx]
	hostPort := decoded[atIdx+1:]

	host, portStr, err := net.SplitHostPort(hostPort)
	if err != nil || host == "" {
		return nil, false
	}
	port, err := strconv.Atoi(portStr)
	if err != nil || port <= 0 || port > 65535 {
		return nil, false
	}

	cipher := "auto"
	uuid := userInfo
	if colonIdx := strings.IndexByte(userInfo, ':'); colonIdx >= 0 {
		c := strings.TrimSpace(userInfo[:colonIdx])
		if c != "" {
			cipher = c
		}
		uuid = strings.TrimSpace(userInfo[colonIdx+1:])
	}
	if uuid == "" {
		return nil, false
	}

	var q url.Values
	if queryPart != "" {
		q, _ = url.ParseQuery(queryPart)
	}
	if q == nil {
		q = url.Values{}
	}

	name := strings.TrimSpace(q.Get("remarks"))
	if name == "" {
		name = strings.TrimSpace(q.Get("remark"))
	}
	if name == "" && fragment != "" {
		if unesc, uErr := url.QueryUnescape(fragment); uErr == nil {
			name = strings.TrimSpace(unesc)
		} else {
			name = strings.TrimSpace(fragment)
		}
	}
	if name == "" {
		name = fmt.Sprintf("%s:%d", host, port)
	}

	alterId := 0
	if aidStr := strings.TrimSpace(q.Get("alterId")); aidStr != "" {
		if v, aErr := strconv.Atoi(aidStr); aErr == nil && v >= 0 {
			alterId = v
		}
	} else if aidStr := strings.TrimSpace(q.Get("aid")); aidStr != "" {
		if v, aErr := strconv.Atoi(aidStr); aErr == nil && v >= 0 {
			alterId = v
		}
	}

	udp := true
	if udpStr := strings.TrimSpace(q.Get("udp")); udpStr == "0" || strings.EqualFold(udpStr, "false") {
		udp = false
	}

	tlsStr := strings.TrimSpace(q.Get("tls"))
	tlsEnabled := tlsStr == "1" || strings.EqualFold(tlsStr, "true")

	allowInsStr := strings.TrimSpace(q.Get("allowInsecure"))
	skipCert := allowInsStr == "1" || strings.EqualFold(allowInsStr, "true")

	p := map[string]any{
		"name":             name,
		"type":             "vmess",
		"server":           host,
		"port":             port,
		"uuid":             uuid,
		"alterId":          alterId,
		"cipher":           cipher,
		"udp":              udp,
		"tls":              tlsEnabled,
		"skip-cert-verify": skipCert,
	}

	if sni := strings.TrimSpace(q.Get("peer")); sni != "" {
		p["servername"] = sni
	} else if sni := strings.TrimSpace(q.Get("sni")); sni != "" {
		p["servername"] = sni
	}

	obfs := strings.ToLower(strings.TrimSpace(q.Get("obfs")))
	obfsHost := strings.TrimSpace(q.Get("obfsParam"))
	if strings.HasPrefix(obfsHost, "{") {
		var hostJSON map[string]any
		if json.Unmarshal([]byte(obfsHost), &hostJSON) == nil {
			if h, ok := hostJSON["Host"].(string); ok && h != "" {
				obfsHost = h
			} else if h, ok := hostJSON["host"].(string); ok && h != "" {
				obfsHost = h
			}
		}
	}
	obfsPath := strings.TrimSpace(q.Get("path"))
	pathOrSlash := obfsPath
	if pathOrSlash == "" {
		pathOrSlash = "/"
	}

	switch obfs {
	case "websocket", "ws":
		p["network"] = "ws"
		wsOpts := map[string]any{
			"path": pathOrSlash,
		}
		if obfsHost != "" {
			wsOpts["headers"] = map[string]any{
				"Host": obfsHost,
			}
		}
		p["ws-opts"] = wsOpts
	case "grpc":
		p["network"] = "grpc"
		p["grpc-opts"] = map[string]any{
			"grpc-service-name": obfsPath,
		}
	case "http":
		p["network"] = "http"
		httpOpts := map[string]any{
			"path": []string{pathOrSlash},
		}
		if obfsHost != "" {
			httpOpts["headers"] = map[string]any{
				"Host": []string{obfsHost},
			}
		}
		p["http-opts"] = httpOpts
	case "h2":
		p["network"] = "h2"
		h2Opts := map[string]any{
			"path": pathOrSlash,
		}
		if obfsHost != "" {
			h2Opts["host"] = []string{obfsHost}
		}
		p["h2-opts"] = h2Opts
	}

	return p, true
}

func (m *coreManager) convertLinksToYAML(rawText string) string {
	trimmed := strings.TrimSpace(rawText)
	if trimmed == "" {
		b, _ := json.Marshal(convertLinksResp{OK: false, Error: "内容为空"})
		return string(b)
	}

	if !strings.Contains(trimmed, "://") {
		if decoded, err := decodeBase64Flex(trimmed); err == nil {
			decStr := strings.TrimSpace(string(decoded))
			if strings.Contains(decStr, "://") {
				trimmed = decStr
			}
		}
	}

	lines := strings.Split(strings.ReplaceAll(trimmed, "\r\n", "\n"), "\n")
	proxies := make([]map[string]any, 0, len(lines))
	for _, rawLine := range lines {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		if srProxy, ok := parseShadowrocketVMess(line); ok {
			proxies = append(proxies, srProxy)
			continue
		}
		if parsed, err := convert.ConvertsV2Ray([]byte(line)); err == nil && len(parsed) > 0 {
			proxies = append(proxies, parsed...)
		}
	}

	if len(proxies) == 0 {
		b, _ := json.Marshal(convertLinksResp{OK: false, Error: "未识别到有效的节点链接"})
		return string(b)
	}

	usedNames := make(map[string]int, len(proxies))
	for i, p := range proxies {
		baseName, _ := p["name"].(string)
		baseName = strings.TrimSpace(baseName)
		if baseName == "" {
			baseName = fmt.Sprintf("Node-%d", i+1)
		}
		count := usedNames[baseName]
		usedNames[baseName] = count + 1
		if count > 0 {
			p["name"] = fmt.Sprintf("%s-%d", baseName, count+1)
		} else {
			p["name"] = baseName
		}
	}

	yamlBytes, proxyNames, err := buildUnifiedConfigYAML(proxies, m.loadRulesConfig())
	if err != nil {
		b, _ := json.Marshal(convertLinksResp{OK: false, Error: err.Error()})
		return string(b)
	}

	if _, err := config.Parse(yamlBytes); err != nil {
		b, _ := json.Marshal(convertLinksResp{OK: false, Error: fmt.Sprintf("生成的配置校验失败: %v", err)})
		return string(b)
	}

	b, _ := json.Marshal(convertLinksResp{
		OK:        true,
		YAML:      string(yamlBytes),
		Count:     len(proxies),
		FirstName: proxyNames[0],
	})
	return string(b)
}
