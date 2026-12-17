package main

import (
	"context"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"
)

// The real shell runs this test executable as its bridge and as a stand-in
// for the external core. Only the clock and the external systems are fixtures.
func TestMain(m *testing.M) {
	if os.Getenv("HOME_EDGE_TEST_QUALITY_CHILD") == "1" {
		if len(os.Args) >= 5 && os.Args[1] == "-d" {
			os.Exit(qualityFixtureCore(os.Args[4]))
		}
		now, err := strconv.ParseInt(os.Getenv("HOME_EDGE_TEST_EPOCH"), 10, 64)
		if err != nil {
			os.Exit(2)
		}
		qualityNow = func() time.Time { return time.Unix(now, 0) }
		main()
		return
	}
	os.Exit(m.Run())
}

// Accept only the private listener contract, then forward the TLS tunnel to
// this test's loopback HTTPS server. No DNS, public traffic or live controller.
func qualityFixtureCore(path string) int {
	var cfg struct {
		Proxies []struct {
			Name, Server string
			Port         int
		}
		Listeners []struct {
			Listen, Proxy string
			Port          json.Number
			Users         []struct{ Username, Password string }
		}
		Rules []string
	}
	data, err := os.ReadFile(path)
	if err != nil || json.Unmarshal(data, &cfg) != nil || len(cfg.Proxies) != 1 || len(cfg.Listeners) != 1 ||
		len(cfg.Rules) != 1 || cfg.Rules[0] != "MATCH,REJECT" {
		return 2
	}
	proxy, listener := cfg.Proxies[0], cfg.Listeners[0]
	if proxy.Server != "127.0.0.1" || listener.Listen != "127.0.0.1" || listener.Proxy != proxy.Name || len(listener.Users) != 1 {
		return 2
	}
	if os.Args[len(os.Args)-1] == "-t" {
		return 0
	}
	ln, err := net.Listen("tcp4", net.JoinHostPort(listener.Listen, listener.Port.String()))
	if err != nil {
		return 2
	}
	defer ln.Close()
	_ = http.Serve(ln, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		r.Header.Set("Authorization", r.Header.Get("Proxy-Authorization"))
		u, p, ok := r.BasicAuth()
		if !ok || u != listener.Users[0].Username || p != listener.Users[0].Password || r.Method != "CONNECT" || r.Host != "example.com:443" {
			w.WriteHeader(407)
			return
		}
		if proxy.Name == "slow" && os.Getenv("HOME_EDGE_TEST_GATEWAY_ERROR") == "1" {
			w.WriteHeader(502)
			return
		}
		qualityLoopbackTunnel(w, fmt.Sprintf("127.0.0.1:%d", proxy.Port))
	}))
	return 1
}

func qualityLoopbackTunnel(w http.ResponseWriter, address string) {
	dst, err := net.DialTimeout("tcp4", address, time.Second)
	if err != nil {
		w.WriteHeader(502)
		return
	}
	defer dst.Close()
	src, buf, err := w.(http.Hijacker).Hijack()
	if err != nil {
		return
	}
	defer src.Close()
	fmt.Fprint(buf, "HTTP/1.1 200 OK\r\n\r\n")
	buf.Flush()
	go func() { _, _ = io.Copy(dst, src); dst.Close() }()
	_, _ = io.Copy(src, dst)
}

func TestQualityShellTransaction(t *testing.T) {
	for _, tool := range []string{"jq", "curl", "openssl", "sh"} {
		if _, err := exec.LookPath(tool); err != nil {
			t.Skip("requires linux fixture tools: " + tool)
		}
	}
	dir, err := os.MkdirTemp("/tmp", "quality-flow-")
	if err != nil {
		t.Fatal(err)
	}
	defer os.RemoveAll(dir)
	write := func(name, contents string) string {
		p := filepath.Join(dir, name)
		if err := os.WriteFile(p, []byte(contents), 0700); err != nil {
			t.Fatal(err)
		}
		return p
	}
	var mu sync.Mutex
	var events []string
	current := "Active"
	scenario := ""
	var replacement []byte
	var proxies []map[string]any
	for _, name := range []string{"slow", "bad", "fast"} {
		name := name
		ts := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			mu.Lock()
			events = append(events, name+r.URL.Path)
			post := current == "Fast" && name == "fast"
			reject := post && (scenario == "rollback" || scenario == "background" || scenario == "late-manual")
			if (scenario == "early-manual" && name == "fast" && !post) || (scenario == "late-manual" && post) {
				current = "Manual Pick"
			}
			if scenario == "provider-refresh" && name == "fast" && !post && r.URL.Path == "/file" {
				if err := os.WriteFile(dir+"/cache.yaml", replacement, 0600); err != nil {
					t.Error(err)
				}
			}
			mu.Unlock()
			if r.URL.Path == "/health" {
				if name == "bad" || reject {
					w.WriteHeader(429)
					return
				}
				w.WriteHeader(204)
				return
			}
			if name == "slow" {
				time.Sleep(200 * time.Millisecond)
			}
			w.Header().Set("Content-Type", "application/octet-stream")
			w.Header().Set("Content-Range", "bytes 0-65535/1000000")
			w.WriteHeader(206)
			fmt.Fprint(w, strings.Repeat("x", 65536))
		}))
		defer ts.Close()
		write("ca.pem", string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: ts.Certificate().Raw})))
		proxies = append(proxies, map[string]any{"name": name, "type": "http", "server": "127.0.0.1", "port": ts.Listener.Addr().(*net.TCPAddr).Port})
	}
	controller := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		graph := serviceHealthGraph{"Main": {Type: "Selector", Now: current, All: []string{"Active", "Duplicate", "bad", "Fast", "Manual Pick"}},
			"Active": {Type: "URLTest", Now: "slow", All: []string{"slow"}}, "Duplicate": {Type: "Fallback", Now: "slow", All: []string{"slow"}},
			"Fast": {Type: "URLTest", Now: "fast", All: []string{"fast"}}, "Manual Pick": {Type: "Selector", Now: "fast", All: []string{"fast"}},
			"slow": {Type: "Http", ID: "s"}, "bad": {Type: "Http", ID: "b"}, "fast": {Type: "Http", ID: "f"}}
		if scenario == "background" {
			unrelated := "bad"
			if current == "Fast" {
				unrelated = "slow"
			}
			graph["Unrelated"] = serviceHealthProxy{Type: "URLTest", All: []string{"bad", "slow"}, Now: unrelated}
		}
		switch {
		case r.Method == "PUT" && r.URL.Path == "/proxies/Main":
			var sel struct{ Name string }
			if json.NewDecoder(r.Body).Decode(&sel) != nil {
				w.WriteHeader(400)
				return
			}
			current = sel.Name
			events = append(events, "put:"+current)
			if scenario == "lost-reply" && current == "Fast" {
				w.WriteHeader(503) // committed, but no usable acknowledgement
				return
			}
			w.WriteHeader(204)
		case r.Method != "GET":
			t.Error("unexpected controller write")
			w.WriteHeader(400)
		case r.URL.Path == "/version":
			fmt.Fprint(w, `{"meta":true,"version":"fixture"}`)
		case r.URL.Path == "/configs":
			fmt.Fprint(w, `{"mode":"rule"}`)
		case r.URL.Path == "/proxies":
			json.NewEncoder(w).Encode(map[string]any{"proxies": graph})
		case strings.HasSuffix(r.URL.Path, "/delay"):
			fmt.Fprint(w, `{"delay":1}`)
		default:
			json.NewEncoder(w).Encode(graph[strings.TrimPrefix(r.URL.Path, "/proxies/")])
		}
	}))
	defer controller.Close()
	cache, _ := json.Marshal(map[string]any{"proxies": proxies})
	changed := append([]map[string]any{}, proxies...)
	changed[2] = map[string]any{"name": "fast", "type": "http", "server": "127.0.0.1", "port": 1}
	replacement, _ = json.Marshal(map[string]any{"proxies": changed})
	runtime, _ := json.Marshal(map[string]any{"routing-mark": 7894, "proxy-providers": map[string]any{
		"service": map[string]any{"type": "file", "path": write("cache.yaml", string(cache))},
	}})
	write("config.yaml", string(runtime))
	write("pid", strconv.Itoa(os.Getpid()))
	write("iptables", "#!/bin/sh\necho '-P OUTPUT ACCEPT'\n")
	write("which", "#!/bin/sh\n[ \"$1\" != nft ] && command -v \"$1\"\n")
	write("route-quality.json", `{"schema_version":1,"min_kib_s":512,"checks":[{"url":"https://example.com/health","status":204}],"download":{"url":"https://example.com/file","bytes":65536,"range":true}}`)
	core, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	preflight, err := filepath.Abs("../../adapters/merlin/service-health-preflight.sh")
	if err != nil {
		t.Fatal(err)
	}
	exercise := func(epoch int, extra ...string) (string, error) {
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		cmd := exec.CommandContext(ctx, "sh", "../../scripts/self-heal.sh")
		cmd.Env = append([]string{"HOME_EDGE_TEST_QUALITY_CHILD=1", "HOME_EDGE_TEST_EPOCH=" + strconv.Itoa(epoch),
			"HOME=" + dir, "PATH=" + dir + ":" + os.Getenv("PATH"), "SSL_CERT_FILE=" + dir + "/ca.pem",
			"HOME_EDGE_STATE_ROOT=" + dir, "HEAL_LOG=" + dir + "/log", "HEAL_LOCK_DIR=" + dir + "/lock", "HEAL_STATE_DIR=" + dir + "/state",
			"HEAL_API_CACHE=" + dir + "/api", "CLASH_API=" + controller.URL, "HEAL_GROUP=Main", "HEAL_ROLE_GROUPS_ENABLED=0",
			"HOME_EDGE_YAMLBRIDGE_BIN=" + core, "HOME_EDGE_SERVICE_HEALTH_PREFLIGHT=" + preflight,
			"SERVICE_HEALTH_RUNTIME_CONFIG=" + dir + "/config.yaml", "SERVICE_HEALTH_PID_FILE=" + dir + "/pid", "HEAL_DRY_RUN=0"}, extra...)
		out, err := cmd.CombinedOutput()
		log, _ := os.ReadFile(dir + "/log")
		if strings.Contains(string(out)+string(log), "example.com") || strings.Contains(string(log), "Manual Pick") {
			t.Error("quality log leaked route or endpoint")
		}
		return string(log) + string(out), err
	}
	assertRun := func(epoch int, want string, extra ...string) {
		t.Helper()
		log, err := exercise(epoch, extra...)
		mu.Lock()
		defer mu.Unlock()
		if err != nil || strings.Join(events, " ") != want {
			t.Fatalf("run %d: %v events %v, want %s: %s", epoch, err, events, want, log)
		}
		events = nil
	}
	const first = "slow/health slow/file"
	const compare = first + " bad/health fast/health fast/file"
	assertRun(9500, "", "HEAL_SCHEDULED=1", "HEAL_DRY_RUN=1")
	assertRun(9600, first, "HEAL_DRY_RUN=1")
	assertRun(9700, "", "HEAL_VERIFY_ONLY=1")
	if _, err := os.Stat(dir + "/state/route-quality.json"); !os.IsNotExist(err) {
		t.Fatal("read-only checks must not advance live counters")
	}
	assertRun(10000, first)
	assertRun(10180, compare+" put:Fast fast/health fast/file")
	assertRun(10360, "")
	mu.Lock()
	current = "Active"
	mu.Unlock()
	gateway := []string{"HEAL_STATE_DIR=" + dir + "/gateway", "HOME_EDGE_TEST_GATEWAY_ERROR=1"}
	assertRun(11000, "", gateway...)
	assertRun(11180, "bad/health fast/health fast/file put:Fast fast/health fast/file", gateway...)
	for _, tc := range []struct {
		mode, want, selection string
		failure               bool
	}{
		{"rollback", compare + " put:Fast fast/health put:Active", "Active", true},
		{"background", compare + " put:Fast fast/health put:Active", "Active", true},
		{"early-manual", compare, "Manual Pick", false},
		{"late-manual", compare + " put:Fast fast/health", "Manual Pick", true},
		{"lost-reply", compare + " put:Fast fast/health fast/file", "Fast", false},
		{"provider-refresh", compare, "Active", false},
	} {
		mu.Lock()
		current, scenario = "Active", tc.mode
		mu.Unlock()
		state := "HEAL_STATE_DIR=" + dir + "/" + tc.mode
		assertRun(20000, first, state)
		log, err := exercise(20180, state)
		mu.Lock()
		got, selection := strings.Join(events, " "), current
		events = nil
		mu.Unlock()
		if (err != nil) != tc.failure || got != tc.want || selection != tc.selection {
			t.Fatalf("%s: %v events %s selection %s: %s", tc.mode, err, got, selection, log)
		}
		if tc.mode == "provider-refresh" {
			assertRun(20360, first, state)
		} else if tc.mode == "rollback" || tc.mode == "background" {
			assertRun(20360, first+" bad/health", state)
		} else {
			assertRun(20360, "", state)
		}
	}
}

// Exercise the complete reference listener with a caller-supplied verified
// core. Both the configured upstream proxy and target terminate on loopback.
func TestRouteQualityRealCore(t *testing.T) {
	core := os.Getenv("HOME_EDGE_TEST_MIHOMO")
	if core == "" {
		t.Skip("no isolated test core supplied")
	}
	dir := t.TempDir()
	var requests []string
	var mu sync.Mutex
	origin := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		requests = append(requests, r.URL.Path)
		mu.Unlock()
		if r.URL.Path == "/status" {
			w.WriteHeader(204)
			return
		}
		if r.URL.Path != "/payload" || r.Header.Get("Range") != "bytes=0-65535" {
			w.WriteHeader(400)
			return
		}
		w.Header().Set("Content-Type", "application/octet-stream")
		w.Header().Set("Content-Range", "bytes 0-65535/65536")
		w.WriteHeader(206)
		fmt.Fprint(w, strings.Repeat("x", 65536))
	}))
	defer origin.Close()
	upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "CONNECT" || r.Host != "example.com:443" {
			w.WriteHeader(403)
			return
		}
		qualityLoopbackTunnel(w, origin.Listener.Addr().String())
	}))
	defer upstream.Close()
	executable, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	write := func(name, contents string) string {
		path := filepath.Join(dir, name)
		if err := os.WriteFile(path, []byte(contents), 0600); err != nil {
			t.Fatal(err)
		}
		return path
	}
	ca := write("ca.pem", string(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: origin.Certificate().Raw})))
	runtime := write("runtime.yaml", fmt.Sprintf("routing-mark: 7894\nproxies:\n  - {name: Sample, type: http, server: 127.0.0.1, port: %d}\n", upstream.Listener.Addr().(*net.TCPAddr).Port))
	profile := write("profile.json", `{"schema_version":1,"checks":[{"url":"https://example.com/status","status":204}],"download":{"url":"https://example.com/payload","range":true,"bytes":65536}}`)
	req, _ := json.Marshal(qualityRequest{Schema: 1, Profile: profile, Runtime: runtime, Core: core, API: "http://127.0.0.1:18080", Group: "Main", Current: "Sample", DryRun: true, QuickOK: true})
	write("request.json", string(req))
	write("graph.json", `{"proxies":{"Main":{"type":"Selector","all":["Sample"],"now":"Sample"},"Sample":{"type":"Http"}}}`)
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	command := exec.CommandContext(ctx, executable, "route-quality", "plan", dir)
	command.Env = []string{"PATH=/usr/bin:/bin", "HOME=" + dir, "SSL_CERT_FILE=" + ca, "HOME_EDGE_TEST_QUALITY_CHILD=1", "HOME_EDGE_TEST_EPOCH=10000", "HOME_EDGE_SERVICE_PROBE_BYPASS_MARK=7894"}
	if out, err := command.CombinedOutput(); err != nil {
		t.Fatalf("%v: %s", err, out)
	}
	var result qualityPlan
	err = qualityRead(filepath.Join(dir, "plan.json"), &result)
	mu.Lock()
	defer mu.Unlock()
	if err != nil || result.Reason != "current_healthy" || strings.Join(requests, ",") != "/status,/payload" {
		t.Fatalf("real-core plan: %s requests=%v err=%v", result.Reason, requests, err)
	}
}
