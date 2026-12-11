package main

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestServiceWatchNoRegistrationOrAccountAndNoAuthority(t *testing.T) {
	old := serviceProxyRequest
	t.Cleanup(func() { serviceProxyRequest = old })
	n := 0
	serviceProxyRequest = func(ctx context.Context, proxy, target string) (int, []byte, string, error) {
		n++
		if proxy != "http://127.0.0.1:7890" {
			t.Fatal("proxy changed")
		}
		switch target {
		case probeTargets["gemini"]:
			return 200, []byte("Gemini 目前不支持你所在的地区。敬请期待！"), "", nil
		case "https://geminiweb-pa.clients6.google.com/":
			return 404, nil, "", nil
		case probeTargets["openai"]:
			return 302, nil, "https://example.org/login?fixture=private", nil
		case "https://api.openai.com/":
			return 0, nil, "", errors.New("private")
		case probeTargets["anthropic"]:
			return 429, nil, "", nil
		case "https://api.anthropic.com/":
			return 401, nil, "", nil
		case "https://another.example/":
			return 200, []byte("private"), "", nil
		default:
			t.Fatal("unexpected target")
			return 0, nil, "", nil
		}
	}
	req := watchRequest{Schema: 1, Proxy: "http://127.0.0.1:7890", Timeout: 8,
		Services: []watchService{{Name: "gemini", Dependencies: []string{"geminiweb-pa.clients6.google.com"}}, {Name: "openai", Dependencies: []string{"api.openai.com"}}, {Name: "anthropic", Dependencies: []string{"api.anthropic.com"}}, {Name: "other", Host: "another.example"}}}
	raw, _ := json.Marshal(req)
	dir := t.TempDir()
	cfg, report := filepath.Join(dir, "config"), filepath.Join(dir, "report")
	if err := os.WriteFile(cfg, raw, 0600); err != nil {
		t.Fatal(err)
	}
	if err := run([]string{"service-watch", cfg, report}); err != nil {
		t.Fatal(err)
	}
	body, err := os.ReadFile(report)
	var r watchReport
	if err != nil || json.Unmarshal(body, &r) != nil || n != 7 || len(r.Services) != 4 || r.Mode != "observe" || r.EgressBound || r.AccountVerified || len(r.Config) != 64 {
		t.Fatal("unexpected report")
	}
	for _, value := range []string{"private", "example", "127.0.0.1", "google.com", "https://"} {
		if strings.Contains(string(body), value) {
			t.Fatal("watch leaked target or private data")
		}
	}
	a, b, c, d := r.Services[0], r.Services[1], r.Services[2], r.Services[3]
	if !a.Attention || a.Probe != "region_denied" || a.Dependencies[0].State != "http_response" ||
		b.Reason != "authentication_required" || !b.Attention || b.Dependencies[0].State != "transport_failed" ||
		c.Attention || c.Reason != "rate_limited" || c.Dependencies[0].State != "unknown" ||
		d.Scope != "transport_only" || d.Probe != "http_response" {
		t.Fatalf("wrong evidence: %+v", r)
	}
}

func TestWatchRejectsAmbiguousOrUnsafeInputBeforeNetwork(t *testing.T) {
	old := serviceProxyRequest
	t.Cleanup(func() { serviceProxyRequest = old })
	serviceProxyRequest = func(context.Context, string, string) (int, []byte, string, error) {
		t.Fatal("unexpected request")
		return 0, nil, "", nil
	}
	dir := t.TempDir()
	for _, services := range []string{`[]`, `[{"name":"gemini","host":"other.example"}]`, `[{"name":"x"}]`, `[{"name":"gemini"},{"name":"gemini"}]`, `[{"name":"gemini","mode":"auto"}]`, `[{"name":"gemini","NAME":"openai"}]`, `[{"name":"gemini","dependencies":["api.example","api.example"]}]`, `[{"name":"evil\nheader","host":"test.example"}]`} {
		raw := `{"schema_version":1,"timeout_sec":5,"proxy_url":"http://127.0.0.1:7890","services":` + services + "}"
		cfg := filepath.Join(dir, "request")
		if err := os.WriteFile(cfg, []byte(raw), 0600); err != nil {
			t.Fatal(err)
		}
		if runServiceWatch([]string{cfg, filepath.Join(dir, "result")}) == nil {
			t.Fatal("invalid registration accepted")
		}
	}
	for _, bad := range []string{"192.168.1.1", "::1", "localhost", "router.lan", "name.local", "svc.internal", "host.example:8080", "host.example/", "a.example?key=x", "user@host.example", "a..test", "-bad.test", "127.1"} {
		if validWatchHost(bad) {
			t.Fatalf("invalid host %s", bad)
		}
	}
	req := watchRequest{Schema: 1, Proxy: "https://127.0.0.1:7890", Timeout: 15, Services: []watchService{{Name: "x", Host: "x.example", Dependencies: []string{"x1.example", "x2.example", "x3.example"}}, {Name: "gemini", Dependencies: []string{"y1.example", "y2.example"}}}}
	if req.valid() {
		t.Fatal("accepted an unschedulable request")
	}
}
