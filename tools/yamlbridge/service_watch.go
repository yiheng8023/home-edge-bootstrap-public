package main

// A watch follows actual proxy rules. It has no controller, selection, binding
// or journal access. Evidence here must never be fed into named-node repair.
import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net"
	"os"
	"os/signal"
	"regexp"
	"strings"
	"syscall"
	"time"
)

type watchRequest struct {
	Schema   int            `json:"schema_version"`
	Proxy    string         `json:"proxy_url"`
	Timeout  int            `json:"timeout_sec"`
	Services []watchService `json:"services"`
}
type watchService struct {
	Name         string   `json:"name"`
	Host         string   `json:"host,omitempty"`
	Dependencies []string `json:"dependencies,omitempty"`
}
type watchEndpoint struct {
	State  string `json:"state"`
	Reason string `json:"reason"`
	Status int    `json:"http_status"`
}
type watchEntry struct {
	Name         string          `json:"name"`
	Scope        string          `json:"verification_scope"`
	Probe        string          `json:"probe_state"`
	Reason       string          `json:"probe_reason"`
	Status       int             `json:"http_status"`
	Dependencies []watchEndpoint `json:"dependencies"`
	Attention    bool            `json:"needs_attention"`
}
type watchReport struct {
	Schema          int          `json:"schema_version"`
	Config          string       `json:"config_sha256"`
	ObservedAt      int64        `json:"observed_at"`
	Mode            string       `json:"mode"`
	Binding         string       `json:"route_binding"`
	EgressBound     bool         `json:"egress_bound"`
	AccountVerified bool         `json:"account_verified"`
	Services        []watchEntry `json:"services"`
}

var watchID = regexp.MustCompile(`^[a-z][a-z0-9_-]{0,31}$`)
var watchDNS = regexp.MustCompile(`^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$`)

// Operator-supplied DNS names only, no arbitrary methods, ports, paths, URL
// credentials, or redirects. The chosen proxy owns DNS resolution.
func validWatchHost(h string) bool {
	if len(h) > 253 || !watchDNS.MatchString(h) || net.ParseIP(h) != nil {
		return false
	}
	for _, suffix := range []string{".localhost", ".local", ".lan", ".internal", ".home.arpa", ".invalid", ".onion"} {
		if strings.HasSuffix(h, suffix) {
			return false
		}
	}
	return true
}

func (r watchRequest) valid() bool {
	if r.Schema != 1 || !validObservationProxy(r.Proxy) || r.Timeout < 1 || r.Timeout > 15 || len(r.Services) == 0 || len(r.Services) > 8 {
		return false
	}
	seen := map[string]bool{}
	total := 0
	for _, s := range r.Services {
		_, known := probeTargets[s.Name]
		if !watchID.MatchString(s.Name) || seen[s.Name] || (known && s.Host != "") || (!known && !validWatchHost(s.Host)) || len(s.Dependencies) > 3 {
			return false
		}
		seen[s.Name] = true
		hosts := map[string]bool{s.Host: true}
		for _, host := range s.Dependencies {
			if !validWatchHost(host) || hosts[host] {
				return false
			}
			hosts[host] = true
		}
		total += 1 + len(s.Dependencies)
	}
	return total <= 16 && total*r.Timeout <= 90
}

// Root GETs provide transport evidence only. Even a 2xx response does not
// demonstrate application behavior. Keep unrecognized and policy errors distinct.
func watchTransport(ctx context.Context, proxy, host string, timeout time.Duration) watchEndpoint {
	bounded, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	status, _, _, err := serviceProxyRequest(bounded, proxy, "https://"+host+"/")
	e := watchEndpoint{"unknown", "unexpected_http_status", status}
	switch {
	case ctx.Err() != nil:
		e.Reason = "probe_cancelled"
	case err != nil && status == 0:
		e.State, e.Reason = "transport_failed", "request_transport_failed"
	case err != nil:
		e.Reason = "transport_or_body_incomplete"
	case status == 401 || status == 407:
		e.Reason = "authentication_required"
	case status == 403:
		e.Reason = "permission_or_policy_unknown"
	case status == 429:
		e.Reason = "rate_limited"
	case status >= 500:
		e.Reason = "service_error"
	case status >= 300 && status < 400:
		e.Reason = "redirect_unverified"
	case status == 404 || status == 405 || (status >= 200 && status < 300):
		e.State, e.Reason = "http_response", "endpoint_responded"
	}
	return e
}

func watchAttention(state, reason string) bool {
	return state == "region_denied" || state == "transport_failed" || reason == "service_error"
}

func observeServices(ctx context.Context, req watchRequest) watchReport {
	out := watchReport{Schema: 1, Mode: "observe", Binding: "proxy_endpoint_only"}
	timeout := time.Duration(req.Timeout) * time.Second
	for _, s := range req.Services {
		e := watchEntry{Name: s.Name, Scope: "transport_only", Dependencies: []watchEndpoint{}}
		if s.Host == "" {
			p, _ := serviceProxyObserver(ctx, s.Name, req.Proxy, timeout)
			e.Scope, e.Probe, e.Reason, e.Status = "frontend_only", p.State, p.Reason, p.HTTPStatus
		} else {
			p := watchTransport(ctx, req.Proxy, s.Host, timeout)
			e.Probe, e.Reason, e.Status = p.State, p.Reason, p.Status
		}
		e.Attention = watchAttention(e.Probe, e.Reason)
		for _, h := range s.Dependencies {
			dep := watchTransport(ctx, req.Proxy, h, timeout)
			e.Dependencies = append(e.Dependencies, dep)
			e.Attention = e.Attention || watchAttention(dep.State, dep.Reason)
		}
		out.Services = append(out.Services, e)
	}
	out.ObservedAt = serviceHealthNow().Unix()
	return out
}

func runServiceWatch(args []string) error {
	if len(args) != 2 {
		return errors.New("usage: service-watch REQUEST NEW_REPORT")
	}
	raw, err := shRead(args[0], 32768)
	var req watchRequest
	if err != nil || shDecode(raw, &req) != nil || !req.valid() {
		return errors.New("invalid service-watch request")
	}
	parent, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	ctx, cancel := context.WithTimeout(parent, 90*time.Second)
	defer cancel()
	report := observeServices(ctx, req)
	if parent.Err() != nil {
		return errors.New("watch interrupted")
	}
	digest := sha256.Sum256(raw)
	report.Config = hex.EncodeToString(digest[:])
	return shWriteJSON(args[1], report, true)
}
