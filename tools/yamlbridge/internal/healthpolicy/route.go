package healthpolicy

import "time"

// RouteSample covers one named outbound. Service must describe all required
// application checks. A quick transport probe alone cannot set it to Available.
type RouteSample struct {
	ID        string
	Bound     bool
	Preferred bool
	Service   Signal
	Latency   time.Duration
	Expected  int64
	Received  int64
	Elapsed   time.Duration
}

// Quality counts useful bytes per end-to-end second, including setup and stalls.
// Missing evidence cannot make a current route bad or a candidate eligible.
func (s RouteSample) Quality(minKiB int64) (Signal, int64) {
	if s.ID == "" || !s.Bound || minKiB <= 0 {
		return Unknown, 0
	}
	if s.Service == RepairableFailure {
		return RepairableFailure, 0
	}
	if s.Service != Available || s.Expected <= 0 || s.Expected > 1<<30 ||
		s.Received < 0 || s.Received > s.Expected || s.Elapsed <= 0 {
		return Unknown, 0
	}
	if s.Received < s.Expected {
		return RepairableFailure, 0
	}
	rate := (s.Received * int64(time.Second) / int64(s.Elapsed)) / 1024
	if rate < minKiB {
		return RepairableFailure, rate
	}
	return Available, rate
}

// ReplacementFloor keeps selection and post-checks on the same threshold.
// A near-tie on opposite sides of the floor is usually measurement noise.
func ReplacementFloor(minKiB, previousKiB int64) int64 {
	if previousKiB > 0 && previousKiB < minKiB {
		return max(minKiB, (5*previousKiB+3)/4)
	}
	return minKiB
}

// BestRoute applies explicit preferences only to passing routes, then ranks by
// delivered throughput. Keep the original order on exact ties.
func BestRoute(samples []RouteSample, minKiB int64) (RouteSample, bool) {
	var best RouteSample
	var bestRate int64
	for _, s := range samples {
		signal, rate := s.Quality(minKiB)
		if signal != Available {
			continue
		}
		if best.ID == "" || (s.Preferred && !best.Preferred) ||
			(s.Preferred == best.Preferred && (rate > bestRate || (rate == bestRate && s.Latency < best.Latency))) {
			best, bestRate = s, rate
		}
	}
	return best, best.ID != ""
}

type RouteOption struct {
	ID        string // effective egress identity, shared by aliases
	Preferred bool
}

type RouteCheck struct {
	Version, Current           string
	Now                        int64
	QuickOK, RegionOK, Manual  bool
	Interval, Cooldown, MinKiB int64
	MaxCandidates              int
	Candidates                 []RouteOption
}

type RouteMemory struct {
	Version, Current string
	Checked          int64
	RetryAt          int64
	Pending          bool
	Offset           int
	BlockedUntil     map[string]int64
}

type RouteDecision struct {
	Action                Action
	Reason, Target        string
	Memory                RouteMemory
	CurrentKiB, TargetKiB int64
	Tested                int
}

// Evaluate requests observations only when needed. No route names, endpoints,
// controller operations or persistence decisions belong in this policy.
func (in RouteCheck) Evaluate(old RouteMemory, probe func(string) RouteSample) RouteDecision {
	d := RouteDecision{Action: Hold, Reason: "invalid_policy", Memory: old}
	if in.Manual {
		d.Action, d.Reason = HoldManual, "manual_pinned"
		d.Memory.Pending = false
		d.Memory.Current = ""
		return d
	}
	if in.Current == "" || in.Version == "" || in.Now <= 0 || in.MaxCandidates < 1 ||
		in.MinKiB <= 0 || in.Interval < 60 || in.Cooldown < 60 || old.Offset < 0 || probe == nil {
		return d
	}
	if old.Version != in.Version {
		old = RouteMemory{Version: in.Version}
	}
	if old.Checked > in.Now || old.Checked < 0 {
		d.Reason = "clock_unknown"
		return d
	}
	m := old
	m.BlockedUntil = make(map[string]int64)
	for id, until := range old.BlockedUntil {
		if until > in.Now {
			m.BlockedUntil[id] = until
		}
	}
	if m.Current != in.Current {
		// The routine sampling clock belongs to the managed group. URL tests
		// can rotate its leaf every few minutes. Only the clock may follow
		// those changes, never a failure streak or a planned switch.
		// A nested selector can independently return to a quarantined exit.
		// Start a fresh confirmation there instead of reusing stale evidence.
		if m.Pending || m.BlockedUntil[in.Current] > in.Now {
			m.Checked, m.RetryAt = 0, 0
		}
		m.Current, m.Pending, m.Offset = in.Current, false, 0
	}
	d.Memory = m
	if m.Checked != 0 && (in.Now-m.Checked < 60 ||
		(in.QuickOK && in.RegionOK && !m.Pending && in.Now-m.Checked < in.Interval)) {
		d.Reason = "not_due"
		return d
	}
	if m.RetryAt > in.Now {
		d.Reason = "backoff"
		return d
	}
	measure := func(id string) RouteSample {
		s := probe(id)
		if s.ID != id {
			return RouteSample{}
		}
		return s
	}
	current := measure(in.Current)
	state, rate := current.Quality(in.MinKiB)
	d.CurrentKiB, d.Memory.Checked = rate, in.Now
	d.Memory.RetryAt = 0
	d.Memory.Pending = false
	switch {
	case state == Unknown:
		d.Action, d.Reason = ObserveOnly, "quality_unknown"
		if !in.QuickOK || !in.RegionOK {
			d.Memory.RetryAt = in.Now + min(900, in.Interval)
		}
		return d
	case state == Available && in.RegionOK:
		d.Action, d.Reason, d.Memory.Offset = KeepCurrent, "current_healthy", 0
		// A broken quick-check URL should not turn the short cron interval
		// into an equally frequent download schedule.
		if !in.QuickOK {
			d.Memory.RetryAt = in.Now + min(900, in.Interval)
		}
		return d
	}
	d.Memory.Pending = true
	if !m.Pending || in.Now-m.Checked > in.Interval {
		d.Action, d.Reason = AwaitFailures, "failure_pending"
		return d
	}
	if state == RepairableFailure {
		d.Memory.BlockedUntil[in.Current] = in.Now + in.Cooldown
	}
	seen := map[string]bool{in.Current: true}
	var samples []RouteSample
	count := len(in.Candidates)
	for i := 0; i < count && d.Tested < in.MaxCandidates; i++ {
		idx := (m.Offset%count + i) % count
		option := in.Candidates[idx]
		id := option.ID
		if id == "" || seen[id] || d.Memory.BlockedUntil[id] > in.Now {
			continue
		}
		seen[id] = true
		d.Memory.Offset = (idx + 1) % count
		d.Tested++
		s := measure(id)
		s.Preferred = option.Preferred
		if signal, _ := s.Quality(in.MinKiB); signal == RepairableFailure {
			d.Memory.BlockedUntil[id] = in.Now + in.Cooldown
		}
		samples = append(samples, s)
	}
	best, ok := BestRoute(samples, ReplacementFloor(in.MinKiB, rate))
	if !ok {
		d.Reason = "no_verified_candidate"
		d.Memory.RetryAt = in.Now + min(900, in.Interval)
		return d
	}
	d.Action, d.Reason, d.Target = SelectCandidate, "candidate_verified", best.ID
	_, d.TargetKiB = best.Quality(in.MinKiB)
	return d
}
