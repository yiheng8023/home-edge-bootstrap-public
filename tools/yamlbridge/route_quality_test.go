package main

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestRouteQualityPlanHoldsManualAndAmbiguousPathsWithoutControllerWrites(t *testing.T) {
	for _, mode := range []string{"manual", "manual-root", "pinned", "balanced", "cycle", "missing-bypass"} {
		t.Run(mode, func(t *testing.T) {
			stage := t.TempDir()
			write := func(name, contents string) {
				t.Helper()
				if err := os.WriteFile(filepath.Join(stage, name), []byte(contents), 0600); err != nil {
					t.Fatal(err)
				}
			}
			t.Setenv("HOME_EDGE_SERVICE_PROBE_BYPASS_MARK", "")
			group, current, kind, leaf := "Main", "Region", "URLTest", "candidate"
			want := "quality_unknown"
			switch mode {
			case "manual":
				current, want = "Manual Choice", "manual_pinned"
			case "manual-root":
				group, want = "Manual Select", "manual_pinned"
			case "pinned":
				current, want = "fixed", "manual_pinned"
			case "balanced":
				kind, want = "LoadBalance", "unbound_route"
			case "cycle":
				leaf, want = current, "unbound_route"
			}
			write("runtime.yaml", probeFixture)
			write("site.json", `{"schema_version":1,"pinned_routes":["fixed"],"checks":[{"url":"https://example.com/live","status":204}],"download":{"url":"https://example.com/file","range":true,"bytes":131072}}`)
			core, err := os.Executable()
			if err != nil {
				t.Fatal(err)
			}
			request, _ := json.Marshal(map[string]any{
				"schema_version": 1, "profile": filepath.Join(stage, "site.json"), "runtime_config": filepath.Join(stage, "runtime.yaml"),
				"core_path": core, "api": "http://127.0.0.1:18080", "group": group, "current": current, "dry_run": true,
			})
			write("request.json", string(request))
			graph, _ := json.Marshal(map[string]any{"proxies": serviceHealthGraph{
				group:       {Type: "Selector", Now: current, All: []string{current, "backup"}},
				current:     {Type: kind, Now: leaf, All: []string{leaf}},
				"candidate": {Type: "Http", ID: "instance-1"},
				"backup":    {Type: "Http", ID: "instance-2"},
			}})
			write("graph.json", string(graph))
			if err := run([]string{"route-quality", "plan", stage}); err != nil {
				t.Fatal(err)
			}
			out, err := os.ReadFile(filepath.Join(stage, "plan.json"))
			var plan struct {
				Reason string `json:"reason"`
				Action string `json:"action"`
			}
			if err != nil || json.Unmarshal(out, &plan) != nil || plan.Reason != want || plan.Action == "select_candidate" {
				t.Fatalf("unsafe plan %q: %v", out, err)
			}
			for _, s := range []string{"instance-1", "Main", "example.com", "<example>", current} {
				if strings.Contains(string(out), s) {
					t.Fatalf("sensitive diagnostic: %q", out)
				}
			}
		})
	}
}

func TestQualityDefaultsHaveBoundedAuthenticatedContent(t *testing.T) {
	// Check the known payload independently without requiring network access.
	profile := defaultQualityProfile()
	content := strings.Repeat("0", 128<<10)
	if !profile.Valid() || profile.Interval != 3600 || profile.Download.Bytes != int64(len(content)) ||
		profile.Download.SHA256 != fmt.Sprintf("%x", sha256.Sum256([]byte(content))) {
		t.Fatalf("default profile cannot verify the documented small sample")
	}
}
