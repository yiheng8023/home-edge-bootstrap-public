package healthpolicy_test

import (
	"testing"
	"time"

	"home-edge-bootstrap/yamlbridge/internal/healthpolicy"
)

func TestRankRequiresAWorkingServiceAndACompleteFastTransfer(t *testing.T) {
	sample := func(id string, latency, transfer time.Duration) healthpolicy.RouteSample {
		return healthpolicy.RouteSample{
			ID: id, Bound: true, Service: healthpolicy.Available, Latency: latency,
			Expected: 128 << 10, Received: 128 << 10, Elapsed: transfer,
		}
	}
	slow := sample("short-rtt", 12*time.Millisecond, 6*time.Second)
	slow.Preferred = true
	failed := sample("failed", time.Millisecond, time.Second)
	failed.Service = healthpolicy.RepairableFailure
	short := sample("truncated", time.Millisecond, time.Millisecond)
	short.Received--
	unknown := sample("unbound", time.Millisecond, time.Millisecond)
	unknown.Bound = false
	candidates := []healthpolicy.RouteSample{slow, failed, short, unknown}
	if _, ok := healthpolicy.BestRoute(candidates, 64); ok {
		t.Fatal("latency or preference overrode missing proof")
	}
	candidates = append(candidates, sample("adequate", 43*time.Millisecond, time.Second),
		sample("faster", 120*time.Millisecond, 500*time.Millisecond))
	best, ok := healthpolicy.BestRoute(candidates, 64)
	if !ok || best.ID != "faster" {
		t.Fatalf("wanted faster complete transfer, got %+v", best)
	}
}

func TestRouteChecksConfirmAndQuarantineTheEffectiveRoute(t *testing.T) {
	in := healthpolicy.RouteCheck{
		Version: "policy-v1", Current: "one", Now: 1000, QuickOK: true, RegionOK: true,
		Interval: 3600, Cooldown: 1800, MaxCandidates: 2, MinKiB: 64,
		Candidates: []healthpolicy.RouteOption{{ID: "one"}, {ID: "two"}, {ID: "three"}},
	}
	var calls []string
	probe := func(id string) healthpolicy.RouteSample {
		calls = append(calls, id)
		duration := time.Second
		if id == in.Current {
			duration = 4 * time.Second
		}
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.Available,
			Expected: 131072, Received: 131072, Elapsed: duration}
	}
	first := in.Evaluate(healthpolicy.RouteMemory{}, probe)
	if first.Action != healthpolicy.AwaitFailures || len(calls) != 1 {
		t.Fatalf("one slow observation should only schedule confirmation: %+v %v", first, calls)
	}
	in.Now += 180
	next := in.Evaluate(first.Memory, probe)
	if next.Action != healthpolicy.SelectCandidate || next.Target != "two" || len(calls) != 4 {
		t.Fatalf("wanted a fresh candidate, got %+v %v", next, calls)
	}
	in.Current = "two"
	in.Now += 180
	first = in.Evaluate(next.Memory, probe)
	in.Now += 180
	calls = nil
	last := in.Evaluate(first.Memory, probe)
	if last.Target != "three" || len(calls) != 2 || calls[1] != "three" {
		t.Fatalf("re-selected the failed route through an alias: %+v %v", last, calls)
	}
}

func TestNoQualitySwitchOnManualHoldUnknownOrStaleEvidence(t *testing.T) {
	in := healthpolicy.RouteCheck{Version: "profile", Current: "a", Now: 10000, QuickOK: true,
		RegionOK: true, Interval: 3600, Cooldown: 1200, MaxCandidates: 2, MinKiB: 64,
		Candidates: []healthpolicy.RouteOption{{ID: "b"}}}
	count := 0
	probe := func(id string) healthpolicy.RouteSample {
		count++
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.Available, Expected: 131072, Received: 131072, Elapsed: time.Second}
	}
	ok := in.Evaluate(healthpolicy.RouteMemory{}, probe)
	in.Now += 180
	if check := in.Evaluate(ok.Memory, probe); check.Reason != "not_due" || count != 1 {
		t.Fatal("scheduled another healthy download too early")
	}
	in.QuickOK = false
	if check := in.Evaluate(ok.Memory, probe); check.Action != healthpolicy.KeepCurrent || count != 2 {
		t.Fatal("one failed delay check outweighed actual delivery")
	}
	prev := ok.Memory
	prev.Pending = true
	in.Manual = true
	if check := in.Evaluate(prev, probe); check.Action != healthpolicy.HoldManual || count != 2 || check.Memory.Pending {
		t.Fatal("manual hold must break the failure streak without probing")
	}
	in.Manual = false
	check := in.Evaluate(prev, func(string) healthpolicy.RouteSample {
		return healthpolicy.RouteSample{ID: "wrong", Bound: true, Service: healthpolicy.RepairableFailure}
	})
	if check.Action != healthpolicy.ObserveOnly || check.Memory.Pending {
		t.Fatal("mismatched route evidence was counted")
	}
	in.Now += 180
	in.QuickOK = true
	if check = in.Evaluate(check.Memory, probe); check.Reason != "not_due" || count != 2 {
		t.Fatal("inconclusive probes must also respect the traffic budget")
	}
	in.Now += 3600
	check = in.Evaluate(prev, func(id string) healthpolicy.RouteSample {
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.RepairableFailure}
	})
	if check.Action != healthpolicy.AwaitFailures || check.Tested != 0 {
		t.Fatal("stale failure reused after a long break")
	}
}

func TestDegradedRouteNeedsAnAppreciablyFasterReplacement(t *testing.T) {
	in := healthpolicy.RouteCheck{Version: "same", Current: "slow", Now: 1000, QuickOK: true, RegionOK: true,
		Interval: 3600, Cooldown: 1800, MaxCandidates: 2, MinKiB: 64,
		Candidates: []healthpolicy.RouteOption{{ID: "marginal", Preferred: true}, {ID: "clear"}}}
	old := healthpolicy.RouteMemory{Version: "same", Current: "slow", Pending: true, Checked: 820}
	got := in.Evaluate(old, func(id string) healthpolicy.RouteSample {
		d := map[string]time.Duration{"slow": 2020 * time.Millisecond, "marginal": 2 * time.Second, "clear": time.Second}
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.Available, Expected: 131072, Received: 131072, Elapsed: d[id]}
	})
	if got.Target != "clear" {
		t.Fatalf("a marginal improvement won: %+v", got)
	}
}

func TestUnprovenAlternativesBackOffAndRotateWithinBudget(t *testing.T) {
	in := healthpolicy.RouteCheck{Version: "v", Current: "bad", Now: 1000, RegionOK: true, Interval: 3600, Cooldown: 1800,
		MinKiB: 32, MaxCandidates: 1, Candidates: []healthpolicy.RouteOption{{ID: "unknown"}, {ID: "better"}}}
	old := healthpolicy.RouteMemory{Version: "v", Current: "bad", Checked: 820, Pending: true}
	calls := 0
	probe := func(id string) healthpolicy.RouteSample {
		calls++
		s := healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.Unknown}
		if id == "bad" {
			s.Service = healthpolicy.RepairableFailure
		}
		if id == "better" {
			s.Service = healthpolicy.Available
			s.Expected = 65536
			s.Received = 65536
			s.Elapsed = time.Second
		}
		return s
	}
	first := in.Evaluate(old, probe)
	if first.Tested != 1 || first.Action != healthpolicy.Hold || calls != 2 {
		t.Fatal("unverified switch or budget exceeded")
	}
	in.Now += 180
	next := in.Evaluate(first.Memory, probe)
	if next.Reason != "backoff" || calls != 2 {
		t.Fatal("unbounded sampling during common outage")
	}
	in.Now += 720
	next = in.Evaluate(next.Memory, probe)
	if next.Target != "better" || calls != 4 {
		t.Fatalf("first candidates starved later options: %+v", next)
	}
}

func TestHealthyDeliveryThrottlesPersistentTransportAlarm(t *testing.T) {
	in := healthpolicy.RouteCheck{Version: "v", Current: "a", Now: 1000, RegionOK: true,
		Interval: 3600, Cooldown: 1800, MinKiB: 32, MaxCandidates: 1}
	probes := 0
	probe := func(id string) healthpolicy.RouteSample {
		probes++
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.Available,
			Expected: 65536, Received: 65536, Elapsed: time.Second}
	}
	good := in.Evaluate(healthpolicy.RouteMemory{}, probe)
	in.Now += 180
	if got := in.Evaluate(good.Memory, probe); probes != 1 || got.Reason != "backoff" {
		t.Fatalf("a failing quick probe caused repeated downloads: %v", got)
	}
	in.Now += 720
	if got := in.Evaluate(good.Memory, probe); probes != 2 || got.Action != healthpolicy.KeepCurrent {
		t.Fatalf("a persistent alarm was silenced: %v", got)
	}
}

func TestReplacementMustStillBeatThePreviousTransferOnVerification(t *testing.T) {
	in := healthpolicy.RouteSample{ID: "replacement", Bound: true, Service: healthpolicy.Available,
		Expected: 65536, Received: 65536, Elapsed: time.Second}
	if signal, _ := in.Quality(healthpolicy.ReplacementFloor(64, 63)); signal == healthpolicy.Available {
		t.Fatal("post-check accepted a marginal replacement")
	}
	for _, previous := range []int64{0, 64, 500} {
		if signal, _ := in.Quality(healthpolicy.ReplacementFloor(64, previous)); signal != healthpolicy.Available {
			t.Fatal("region or outage repair incorrectly required an extra speed margin")
		}
	}
}

func TestNormalSelectorChurnDoesNotMultiplyHourlyDownloads(t *testing.T) {
	in := healthpolicy.RouteCheck{Version: "stable", Current: "a", Now: 1000, QuickOK: true,
		RegionOK: true, Interval: 3600, Cooldown: 1800, MinKiB: 32, MaxCandidates: 1}
	downloads := 0
	probe := func(id string) healthpolicy.RouteSample {
		downloads++
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.Available,
			Expected: 65536, Received: 65536, Elapsed: time.Second}
	}
	m := in.Evaluate(healthpolicy.RouteMemory{}, probe).Memory
	for i := 1; i <= 20; i++ {
		in.Now += 180
		in.Current = []string{"a", "b"}[i%2]
		d := in.Evaluate(m, probe)
		m = d.Memory
		if m.Current != in.Current || m.Pending || d.Target != "" {
			t.Fatal("evidence crossed a route change")
		}
	}
	if downloads != 2 {
		t.Fatalf("20 healthy nested changes caused %d downloads instead of 2", downloads)
	}
	in.Now += 180
	in.QuickOK = false
	if got := in.Evaluate(m, probe); got.Action != healthpolicy.KeepCurrent || downloads != 3 {
		t.Fatal("suppressed a real transport alarm")
	}
}

func TestReturnToQuarantinedExitIsRecheckedWithoutBlindSwitch(t *testing.T) {
	in := healthpolicy.RouteCheck{Version: "v", Current: "previously-slow", Now: 1180, QuickOK: true,
		RegionOK: true, Interval: 3600, Cooldown: 1800, MinKiB: 32, MaxCandidates: 1}
	old := healthpolicy.RouteMemory{Version: "v", Current: "verified", Checked: 1000,
		BlockedUntil: map[string]int64{"previously-slow": 2600}}
	probe := func(id string) healthpolicy.RouteSample {
		return healthpolicy.RouteSample{ID: id, Bound: true, Service: healthpolicy.RepairableFailure}
	}
	got := in.Evaluate(old, probe)
	if got.Action != healthpolicy.AwaitFailures || got.Target != "" || !got.Memory.Pending {
		t.Fatalf("missed a bad automatic return or switched on stale evidence: %v", got)
	}
	in.Manual = true
	if got := in.Evaluate(old, probe); got.Action != healthpolicy.HoldManual || got.Memory.Pending {
		t.Fatal("quarantine overrode a manual pin")
	}
}
