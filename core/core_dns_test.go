package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
)

func TestBuildUnifiedConfigYAML_DNSModesAndRouting(t *testing.T) {
	tmpHome := t.TempDir()
	constant.SetHomeDir(tmpHome)
	_ = os.MkdirAll(filepath.Join(tmpHome, "ruleset"), 0o755)

	proxies := []map[string]any{
		{
			"name":   "TestSS",
			"type":   "ss",
			"server": "1.2.3.4",
			"port":   443,
			"cipher": "aes-128-gcm",
			"password": "secret",
		},
	}

	// Test 1: redir-host (default)
	cfgRedir := defaultRulesConfig()
	yamlBytes, _, err := buildUnifiedConfigYAML(proxies, cfgRedir)
	if err != nil {
		t.Fatalf("buildUnifiedConfigYAML redir-host failed: %v", err)
	}
	yamlText := string(yamlBytes)
	if !strings.Contains(yamlText, "enhanced-mode: redir-host") {
		t.Fatalf("expected enhanced-mode: redir-host in yaml:\n%s", yamlText)
	}
	if !strings.Contains(yamlText, "direct-nameserver:") {
		t.Fatalf("expected direct-nameserver in yaml:\n%s", yamlText)
	}
	if !strings.Contains(yamlText, "rule-set:direct:") || !strings.Contains(yamlText, "rule-set:proxy:") {
		t.Fatalf("expected rule-set entries in nameserver-policy:\n%s", yamlText)
	}
	if strings.Contains(yamlText, "rule-set:cncidr:") || strings.Contains(yamlText, "rule-set:lancidr:") {
		t.Fatalf("ipcidr rule-set must not be in nameserver-policy:\n%s", yamlText)
	}
	idxProxy := strings.Index(yamlText, "RULE-SET,proxy,PROXY")
	idxLancidr := strings.Index(yamlText, "RULE-SET,lancidr,DIRECT,no-resolve")
	idxCncidr := strings.Index(yamlText, "RULE-SET,cncidr,DIRECT")
	if idxProxy < 0 || idxLancidr < 0 || idxCncidr < 0 {
		t.Fatalf("missing expected RULE-SET rules in yaml:\n%s", yamlText)
	}
	if idxProxy > idxCncidr {
		t.Fatalf("expected RULE-SET,proxy,PROXY before RULE-SET,cncidr,DIRECT:\n%s", yamlText)
	}
	if strings.Contains(yamlText, "RULE-SET,cncidr,DIRECT,no-resolve") {
		t.Fatalf("cncidr must not have no-resolve:\n%s", yamlText)
	}

	parsedRedir, err := executor.ParseWithBytes(yamlBytes)
	if err != nil {
		t.Fatalf("executor.ParseWithBytes(redir-host) failed: %v\n%s", err, yamlText)
	}
	if parsedRedir.DNS.EnhancedMode != constant.DNSMapping {
		t.Fatalf("expected DNSMapping (redir-host), got %v", parsedRedir.DNS.EnhancedMode)
	}

	// Test 2: fake-ip with filter & custom DIRECT rule
	cfgFake := defaultRulesConfig()
	cfgFake.DNSMode = "fake-ip"
	cfgFake.CustomRules = []customRuleDTO{
		{
			ID:       "r1",
			Enabled:  true,
			RuleType: "DOMAIN-SUFFIX",
			Value:    "example.cn",
			Policy:   "DIRECT",
		},
	}
	fakeBytes, _, err := buildUnifiedConfigYAML(proxies, cfgFake)
	if err != nil {
		t.Fatalf("buildUnifiedConfigYAML fake-ip failed: %v", err)
	}
	fakeText := string(fakeBytes)
	if !strings.Contains(fakeText, "enhanced-mode: fake-ip") {
		t.Fatalf("expected enhanced-mode: fake-ip in yaml:\n%s", fakeText)
	}
	if !strings.Contains(fakeText, "fake-ip-filter:") || !strings.Contains(fakeText, "+.example.cn") {
		t.Fatalf("expected fake-ip-filter with +.example.cn in yaml:\n%s", fakeText)
	}

	parsedFake, err := executor.ParseWithBytes(fakeBytes)
	if err != nil {
		t.Fatalf("executor.ParseWithBytes(fake-ip) failed: %v\n%s", err, fakeText)
	}
	if parsedFake.DNS.EnhancedMode != constant.DNSFakeIP {
		t.Fatalf("expected DNSFakeIP, got %v", parsedFake.DNS.EnhancedMode)
	}
}
