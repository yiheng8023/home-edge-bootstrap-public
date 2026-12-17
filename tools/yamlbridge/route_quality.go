package main

// This adapter reads short-lived controller snapshots from the shell. It has
// neither controller credentials nor a write API. All mutations stay behind
// self-heal.sh's selector guards, lock and shared switch budget.
import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/signal"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"syscall"
	"time"

	"home-edge-bootstrap/yamlbridge/internal/healthpolicy"
	"home-edge-bootstrap/yamlbridge/internal/routeprobe"
)

var qualityNow = time.Now

type qualityProfile struct {
	Schema int `json:"schema_version"`
	routeprobe.Profile
	Interval      int64    `json:"interval_sec"`
	Cooldown      int64    `json:"cooldown_sec"`
	MinKiB        int64    `json:"min_kib_s"`
	Timeout       int      `json:"timeout_sec"`
	MaxCandidates int      `json:"max_candidates"`
	Pins          []string `json:"pinned_routes"`
}

type qualityRequest struct {
	Schema   int    `json:"schema_version"`
	Profile  string `json:"profile"`
	Runtime  string `json:"runtime_config"`
	Core     string `json:"core_path"`
	API      string `json:"api"`
	StateDir string `json:"state_dir"`
	Group    string `json:"group"`
	Current  string `json:"current"`
	DryRun   bool   `json:"dry_run"`
	QuickOK  bool   `json:"quick_ok"`
	Include  string `json:"include"`
	Exclude  string `json:"exclude"`
	Region   string `json:"region"`
	Prefer   string `json:"prefer"`
}

type qualityPlan struct {
	Action     healthpolicy.Action `json:"action"`
	Reason     string              `json:"reason"`
	CurrentKiB int64               `json:"current_kib_s"`
	TargetKiB  int64               `json:"target_kib_s"`
	Tested     int                 `json:"tested"`
	Index      int                 `json:"index"`
	At         int64               `json:"at"`
	Proof      string              `json:"proof,omitempty"`
}

type qualityRun struct {
	r                                qualityRequest
	p                                qualityProfile
	g                                serviceHealthGraph
	dir, version                     string
	include, exclude, region, prefer *regexp.Regexp
}

func qualityRead(path string, out any) error {
	data, err := bindingPrivateRead(path, 65536)
	if err != nil || shDecode(data, out) != nil {
		return errors.New("invalid quality data")
	}
	return nil
}

func qualityHash(values ...any) string {
	b, _ := json.Marshal(values)
	return fmt.Sprintf("%x", sha256.Sum256(b))
}

func qualityLimits() qualityProfile {
	return qualityProfile{Interval: 3600, Cooldown: 1800, MinKiB: 32, MaxCandidates: 3, Timeout: 12}
}

// These are replaceable defaults for the reference adapter only. A changed
// measurement resource is inconclusive, never a successful or failed route.
func defaultQualityProfile() qualityProfile {
	p := qualityLimits()
	p.Schema = 1
	p.Checks = []routeprobe.Check{{URL: "https://cp.cloudflare.com/generate_204", Status: 204}}
	p.Download = routeprobe.Download{URL: "https://speed.cloudflare.com/__down?bytes=131072", Bytes: 131072,
		SHA256: "42b2f62042de1defb606014209ee8ec394992e8c740ef5702c4506188de213c5"}
	return p
}

func (q *qualityRun) load() error {
	r, p := &q.r, &q.p
	bad := errors.New("invalid route quality configuration or snapshot")
	if qualityRead(filepath.Join(q.dir, "request.json"), r) != nil || r.Schema != 1 ||
		!filepath.IsAbs(r.Runtime) || !filepath.IsAbs(r.Core) ||
		!qualityName(r.Group) || !qualityName(r.Current) {
		return bad
	}
	if _, err := controllerEndpoint(r.API); err != nil {
		return bad
	}
	*p = qualityLimits()
	if r.Profile == "" {
		*p = defaultQualityProfile()
	} else if !filepath.IsAbs(r.Profile) || qualityRead(r.Profile, p) != nil {
		return bad
	}
	if p.Schema != 1 || !p.Valid() ||
		p.Interval < 600 || p.Interval > 86400 || p.Cooldown < 300 || p.Cooldown > 86400 ||
		p.MinKiB < 1 || p.MinKiB > 1048576 || p.Timeout < 3 || p.Timeout > 20 ||
		p.MaxCandidates < 1 || p.MaxCandidates > 3 || len(p.Pins) > 128 {
		return bad
	}
	for _, name := range p.Pins {
		if !qualityName(name) {
			return bad
		}
	}
	for field, s := range map[**regexp.Regexp]string{&q.include: r.Include, &q.exclude: r.Exclude, &q.region: r.Region, &q.prefer: r.Prefer} {
		if s == "" {
			continue
		}
		re, err := regexp.Compile("(?i)" + s)
		if err != nil || len(s) > 2048 {
			return bad
		}
		*field = re
	}
	raw, err := bindingPrivateRead(filepath.Join(q.dir, "graph.json"), 2<<20)
	if err != nil {
		return bad
	}
	q.g, err = bindingGraph(raw)
	root := q.g[r.Group]
	if err != nil || !shSelectable(root) || !shContains(root.All, r.Current) || len(root.All) > 10000 {
		return bad
	}
	source, err := qualitySource(r.Runtime)
	if err != nil {
		return bad
	}
	// Keep the cooling history across selector changes, but not across a
	// subscription replacement, process restart or policy edit.
	q.version = qualityHash(p, source, shCoreIdentity(r.Core), r.API, r.Group, root.ID, root.All, r.Include, r.Exclude, r.Region, r.Prefer)
	return nil
}

// A provider may replace an outbound without changing its name or the
// controller's main YAML. Never reuse a decision across an inventory refresh.
func qualitySource(path string) (string, error) {
	raw, err := bindingPrivateRead(path, maxBytes)
	if err != nil {
		return "", err
	}
	var doc struct {
		Providers map[string]struct{ Type, Path string } `json:"proxy-providers"`
	}
	data, err := convert("decode", raw)
	if err != nil || json.Unmarshal(data, &doc) != nil || len(doc.Providers) > 128 {
		return "", errors.New("quality inventory unavailable")
	}
	digests := map[string][sha256.Size]byte{}
	remaining := int64(maxBytes)
	for name, provider := range doc.Providers {
		if provider.Type == "inline" {
			continue
		}
		if !filepath.IsAbs(provider.Path) {
			return "", errors.New("quality inventory path unverified")
		}
		cache, err := bindingPrivateRead(provider.Path, remaining)
		if err != nil || len(cache) == 0 {
			return "", errors.New("quality inventory incomplete")
		}
		remaining -= int64(len(cache))
		digests[name] = sha256.Sum256(cache)
	}
	return qualityHash(sha256.Sum256(raw), digests), nil
}

var qualityManual = regexp.MustCompile(`(?i)手动|(^|[^A-Za-z0-9])Manual([^A-Za-z0-9]|$)`)

func qualityName(s string) bool {
	return s != "" && len(s) <= 1024 && !strings.ContainsAny(s, "\r\n\t\x00")
}

func (q *qualityRun) protected(name string) bool {
	return qualityManual.MatchString(name) || shContains(q.p.Pins, name) || strings.HasPrefix(name, "Edge-")
}

// Never assume .now is a promise for a load-balancer, relay or unknown group.
// Multiple selectors can point to one leaf. That leaf has a single cooldown.
func (q *qualityRun) leaf(name string, path serviceHealthGraph) (string, bool) {
	for depth := 0; depth < 32 && qualityName(name); depth++ {
		if name == q.r.Group {
			break
		}
		if q.protected(name) {
			return "", true
		}
		if path != nil {
			path[name] = q.g[name]
		}
		if shConcrete(q.g, name) {
			return name, false
		}
		p := q.g[name]
		if !(shSelectable(p) || strings.EqualFold(p.Type, "urltest") || strings.EqualFold(p.Type, "fallback")) || !shContains(p.All, p.Now) {
			break
		}
		name = p.Now
	}
	return "", false
}

// Only the two selected paths participate in a transaction. An unrelated
// automatic group's next URL test must not prevent a needed rollback.
func (q *qualityRun) proof(plan qualityPlan) string {
	root := q.g[q.r.Group]
	root.Now = q.r.Current
	path := serviceHealthGraph{q.r.Group: root}
	q.leaf(root.Now, path)
	q.leaf(root.All[plan.Index], path)
	return qualityHash(q.version, path, plan.Index, plan.At, plan.CurrentKiB)
}

func (q *qualityRun) inRegion(name string) bool {
	return q.region == nil || q.region.MatchString(name) || q.region.MatchString(q.g[name].Now)
}

func (q *qualityRun) sample(ctx context.Context, name string) healthpolicy.RouteSample {
	var sample healthpolicy.RouteSample
	if !probePlatformSupported() || ctx.Err() != nil {
		return sample
	}
	outcome, err := withIsolatedOutbound(q.r.Runtime, name, q.r.Core, time.Duration(q.p.Timeout)*time.Second, isolatedRuntime(ctx), func(child context.Context, address string) {
		tr, e := isolatedTransport(address)
		if e != nil {
			return
		}
		defer tr.CloseIdleConnections()
		sample = q.p.Measure(child, tr)
	})
	sample.Bound = err == nil && outcome.EgressBound && ctx.Err() == nil
	return sample
}

func (q *qualityRun) key(name string) string {
	if name == "" {
		return ""
	}
	return qualityHash(name, q.g[name].ID)
}

func (q *qualityRun) memory() (healthpolicy.RouteMemory, error) {
	var m healthpolicy.RouteMemory
	if q.r.DryRun {
		return m, nil
	}
	path := q.r.StateDir
	bad := errors.New("quality state unavailable")
	if !strings.HasPrefix(path, "/tmp/") || filepath.Clean(path) != path || shSafeDir(path) != nil {
		return m, bad
	}
	file := filepath.Join(path, "route-quality.json")
	if _, err := os.Lstat(file); os.IsNotExist(err) {
		return m, nil
	}
	if qualityRead(file, &m) != nil || len(m.BlockedUntil) > 512 || m.Offset < 0 {
		return m, bad
	}
	return m, nil
}

func (q *qualityRun) save(m healthpolicy.RouteMemory) error {
	if q.r.DryRun {
		return nil
	}
	return shWriteJSON(filepath.Join(q.r.StateDir, "route-quality.json"), m, false)
}

func (q *qualityRun) plan(ctx context.Context) error {
	r, p := q.r, q.p
	root := q.g[r.Group]
	if root.Now != r.Current {
		return errors.New("quality selection changed")
	}
	m, err := q.memory()
	if err != nil {
		return err
	}
	leaf, pinned := q.leaf(r.Current, nil)
	now := qualityNow().Unix()
	in := healthpolicy.RouteCheck{
		Version: q.version, Current: q.key(leaf), Now: now, QuickOK: r.QuickOK, RegionOK: q.inRegion(r.Current),
		Manual: pinned || q.protected(r.Group), Interval: p.Interval, Cooldown: p.Cooldown, MinKiB: p.MinKiB, MaxCandidates: p.MaxCandidates,
	}
	indices := map[string]int{}
	names := map[string]string{in.Current: leaf}
	for i, name := range root.All {
		if name == r.Current || (q.include != nil && !q.include.MatchString(name)) ||
			(q.exclude != nil && q.exclude.MatchString(name)) || !q.inRegion(name) {
			continue
		}
		candidate, _ := q.leaf(name, nil)
		if candidate == "" || candidate == leaf {
			continue
		}
		id := q.key(candidate)
		preferred := q.prefer != nil && q.prefer.MatchString(name)
		if _, seen := indices[id]; !seen {
			in.Candidates = append(in.Candidates, healthpolicy.RouteOption{ID: id})
			indices[id], names[id] = i, candidate
		} else if preferred {
			indices[id] = i
		}
	}
	for i, option := range in.Candidates {
		in.Candidates[i].Preferred = q.prefer != nil && q.prefer.MatchString(root.All[indices[option.ID]])
	}
	sort.SliceStable(in.Candidates, func(i, j int) bool { return in.Candidates[i].Preferred && !in.Candidates[j].Preferred })
	decision := in.Evaluate(m, func(id string) healthpolicy.RouteSample {
		s := q.sample(ctx, names[id])
		s.ID = id
		return s
	})
	if leaf == "" && !in.Manual {
		decision.Reason = "unbound_route"
		decision.Memory.Pending = false
		decision.Memory.Current = ""
	}
	if ctx.Err() != nil {
		return errors.New("quality plan interrupted")
	}
	plan := qualityPlan{Action: decision.Action, Reason: decision.Reason, Tested: decision.Tested, Index: -1, At: now,
		CurrentKiB: decision.CurrentKiB, TargetKiB: decision.TargetKiB}
	if decision.Action == healthpolicy.SelectCandidate {
		plan.Index = indices[decision.Target]
		plan.Proof = q.proof(plan)
	}
	if decision.Memory.Current != m.Current || (decision.Reason != "not_due" && decision.Reason != "backoff") {
		if err := q.save(decision.Memory); err != nil {
			return err
		}
	}
	return shWriteJSON(filepath.Join(q.dir, "plan.json"), plan, true)
}

// Guard the selection on both sides of the PUT. Normalize exactly one
// authorized change; a new leaf, membership or runtime invalidates the plan.
func (q *qualityRun) check(ctx context.Context, phase string) error {
	var plan qualityPlan
	root := q.g[q.r.Group]
	now := qualityNow().Unix()
	stale := errors.New("stale route quality plan")
	if q.r.DryRun || qualityRead(filepath.Join(q.dir, "plan.json"), &plan) != nil ||
		plan.Action != healthpolicy.SelectCandidate || plan.Index < 0 || plan.Index >= len(root.All) ||
		now < plan.At || now-plan.At > 120 {
		return stale
	}
	target := root.All[plan.Index]
	leaf, pinned := q.leaf(target, nil)
	expected := q.r.Current
	if phase != "before" {
		expected = target
	}
	if pinned || leaf == "" || root.Now != expected || target == q.r.Current ||
		plan.Proof != q.proof(plan) {
		return stale
	}
	if phase != "verify" {
		return nil
	}
	m, err := q.memory()
	if err != nil || m.Version != q.version || m.Checked != plan.At || !m.Pending {
		return stale
	}
	s := q.sample(ctx, leaf)
	s.ID = q.key(leaf)
	signal, rate := s.Quality(healthpolicy.ReplacementFloor(q.p.MinKiB, plan.CurrentKiB))
	passed := signal == healthpolicy.Available && ctx.Err() == nil
	if passed {
		m.Current, m.Checked, m.Pending, m.Offset = s.ID, now, false, 0
	} else {
		if m.BlockedUntil == nil {
			m.BlockedUntil = map[string]int64{}
		}
		m.BlockedUntil[s.ID] = now + q.p.Cooldown
	}
	if err := q.save(m); err != nil {
		return err
	}
	return shWriteJSON(filepath.Join(q.dir, "check.json"), map[string]any{"passed": passed, "kib_s": rate}, true)
}

func runRouteQuality(args []string) error {
	if len(args) != 2 || !filepath.IsAbs(args[1]) {
		return errors.New("usage: yamlbridge route-quality plan|before|verify|after DIRECTORY")
	}
	q := qualityRun{dir: args[1]}
	if err := q.load(); err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	switch args[0] {
	case "plan":
		return q.plan(ctx)
	case "before", "verify", "after":
		return q.check(ctx, args[0])
	}
	return errors.New("unknown quality phase")
}
