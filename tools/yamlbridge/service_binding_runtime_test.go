package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

// Opt in with a verified local binary. No household profile, external listener,
// subscription or upstream service request is involved.
func TestServiceBindingRealCore(t *testing.T) {
	core := os.Getenv("HOME_EDGE_TEST_MIHOMO")
	if core == "" {
		t.Skip("no isolated test core supplied")
	}
	if !filepath.IsAbs(core) {
		t.Fatal("use an absolute test core path")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	dir := t.TempDir()
	reservation, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	addr := reservation.Addr().String()
	reservation.Close()
	var key [24]byte
	if _, err := rand.Read(key[:]); err != nil {
		t.Fatal(err)
	}
	secret := hex.EncodeToString(key[:])
	runtimePath, secretPath := filepath.Join(dir, "config.yaml"), filepath.Join(dir, "secret")
	source := fmt.Sprintf("mode: rule\nexternal-controller: %s\nsecret: '%s'\n", addr, secret) +
		"log-level: silent\nallow-lan: false\ndns: {enable: false}\nprofile: {store-selected: false}\n" +
		"proxies:\n  - {name: Alpha, type: http, server: 127.0.0.1, port: 1}\n  - {name: Beta, type: http, server: 127.0.0.1, port: 2}\n" +
		"proxy-groups:\n  - {name: Manual, type: select, proxies: [Beta, Alpha]}\nrules: ['MATCH,Manual']\n"
	for path, data := range map[string]string{runtimePath: source, secretPath: secret} {
		if err := os.WriteFile(path, []byte(data), 0600); err != nil {
			t.Fatal(err)
		}
	}
	cmd := exec.CommandContext(ctx, core, "-d", dir, "-f", runtimePath)
	cmd.Dir = dir
	cmd.Env = []string{"HOME=" + dir, "PATH=/usr/bin:/bin"}
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	defer func() {
		_ = cmd.Process.Kill()
		_ = cmd.Wait()
	}()
	controller := &serviceHealthController{
		api: "http://" + addr, credential: secret,
		client: &http.Client{Timeout: 3 * time.Second, Transport: &http.Transport{Proxy: nil, DisableKeepAlives: true}, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }},
	}
	var graph serviceHealthGraph
	for deadline := time.Now().Add(10 * time.Second); time.Now().Before(deadline); {
		graph, err = controller.graph(ctx)
		if err == nil {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	if err != nil || graph["Manual"].Now != "Beta" {
		t.Fatal("isolated controller not ready")
	}
	before := filepath.Join(dir, "graph.json")
	if err := shWriteJSON(before, map[string]any{"proxies": graph}, true); err != nil {
		t.Fatal(err)
	}
	hash, err := shConfigHash(runtimePath)
	if err != nil {
		t.Fatal(err)
	}
	r := serviceBindRequest{SchemaVersion: 1, API: controller.api, SecretFile: secretPath, RuntimeConfig: runtimePath, CorePath: core, ExpectedRuntimeHash: hash, BeforeGraphFile: before}
	in, planPath, receiptPath := filepath.Join(dir, "request.json"), filepath.Join(dir, "plan.json"), filepath.Join(dir, "binding.json")
	writeBindingRequest(t, in, r)
	if err := runServiceBindCheck([]string{in, planPath}); err != nil {
		t.Fatal(err)
	}
	var plan struct {
		Status string `json:"binding_preflight"`
		Hash   string `json:"probe_sha256"`
	}
	raw, err := os.ReadFile(planPath)
	if err != nil || json.Unmarshal(raw, &plan) != nil || plan.Status != "passed" || len(plan.Hash) != 64 {
		t.Fatal("isolated test core lacks binding capabilities")
	}
	r.ExpectedProbe = plan.Hash
	writeBindingRequest(t, in, r)
	if err := runServiceBindReload([]string{in, receiptPath}); err != nil {
		t.Fatal(err)
	}
	hr := serviceHealthRequest{CorePath: core, RuntimeConfig: runtimePath, LoadedBindingFile: receiptPath}
	after, err := controller.graph(ctx)
	if err != nil || after["Manual"].Now != "Beta" || controller.loadedDefinition(ctx, hr, after) != "" {
		t.Fatal("controlled reload lost selection or did not bind live instances")
	}
	// An external reload must invalidate the receipt even for identical bytes.
	payload, _ := json.Marshal(map[string]string{"payload": source})
	if _, err := controller.request(ctx, "PUT", "/configs", payload); err != nil {
		t.Fatal(err)
	}
	fresh, err := controller.graph(ctx)
	if err != nil || fresh["Manual"].Now != "Beta" || controller.loadedDefinition(ctx, hr, fresh) != "loaded_definition_changed" {
		t.Fatal("stale binding survived external reload or selection changed")
	}
}
