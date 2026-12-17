package routeprobe_test

import (
	"context"
	"crypto/sha256"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"home-edge-bootstrap/yamlbridge/internal/healthpolicy"
	"home-edge-bootstrap/yamlbridge/internal/routeprobe"
)

// Use a real HTTPS server. Only the dial destination is replaced.
func transport(t *testing.T, handler http.HandlerFunc) *http.Transport {
	t.Helper()
	server := httptest.NewTLSServer(handler)
	t.Cleanup(server.Close)
	tr := server.Client().Transport.(*http.Transport).Clone()
	tr.DialContext = func(ctx context.Context, network, _ string) (net.Conn, error) {
		return (&net.Dialer{}).DialContext(ctx, network, server.Listener.Addr().String())
	}
	t.Cleanup(tr.CloseIdleConnections)
	return tr
}

func TestMeasureChecksServiceAndExactDownload(t *testing.T) {
	const size = 65536
	data := strings.Repeat("x", size)
	digest := fmt.Sprintf("%x", sha256.Sum256([]byte(data)))
	profile := routeprobe.Profile{
		Checks:   []routeprobe.Check{{URL: "https://example.com/health", Status: 200, Contains: "ready"}},
		Download: routeprobe.Download{URL: "https://example.com/file", Bytes: size, Range: true, SHA256: digest},
	}
	tr := transport(t, func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Cookie") != "" || r.Header.Get("Authorization") != "" || r.Header.Get("Accept-Encoding") != "identity" {
			t.Error("credentials or encoding negotiation on anonymous request")
		}
		if r.URL.Path == "/health" {
			fmt.Fprint(w, "ready")
			return
		}
		if r.URL.Path != "/file" || r.Header.Get("Range") != "bytes=0-65535" {
			t.Errorf("unbounded or wrong request to %s", r.URL.Path)
		}
		w.Header().Set("Content-Type", "application/octet-stream")
		w.Header().Set("Content-Range", "bytes 0-65535/1048576")
		w.WriteHeader(206)
		fmt.Fprint(w, data)
	})
	s := profile.Measure(context.Background(), tr)
	if s.Bound || s.Service != healthpolicy.Available || s.Received != size || s.Expected != size ||
		s.Elapsed <= 0 || s.Latency <= 0 {
		t.Fatalf("unexpected anonymous sample %+v", s)
	}
}

func TestRefuseRedirectsChallengesAndBogusTransfers(t *testing.T) {
	for _, name := range []string{"login", "redirect", "limit", "wrong-range", "wrong-digest", "compressed", "partial", "oversize", "ignored", "offline"} {
		t.Run(name, func(t *testing.T) {
			p := routeprobe.Profile{
				Checks:   []routeprobe.Check{{URL: "https://example.com/health", Status: 204}},
				Download: routeprobe.Download{URL: "https://example.com/file", Bytes: 65536, Range: true},
			}
			want := healthpolicy.Unknown
			if name == "wrong-digest" {
				p.Download.SHA256 = strings.Repeat("0", 64)
			}
			if name == "partial" || name == "offline" {
				want = healthpolicy.RepairableFailure
			}
			tr := transport(t, func(w http.ResponseWriter, r *http.Request) {
				switch r.URL.Path {
				case "/health":
					switch name {
					case "login":
						fmt.Fprint(w, "please sign in")
					case "redirect":
						http.Redirect(w, r, "/redirected", http.StatusFound)
					case "limit":
						w.WriteHeader(429)
					case "offline":
						panic(http.ErrAbortHandler)
					default:
						w.WriteHeader(204)
					}
				case "/file":
					if name == "login" || name == "limit" || name == "redirect" {
						t.Error("download after inconclusive service check")
					}
					w.Header().Set("Content-Range", "bytes 0-65535/1000000")
					w.Header().Set("Content-Type", "application/octet-stream")
					n := 65536
					switch name {
					case "wrong-range":
						w.Header().Set("Content-Range", "bytes 1-65536/1000000")
					case "partial":
						n /= 2
					case "oversize":
						n *= 2
					case "compressed":
						w.Header().Set("Content-Encoding", "gzip")
					case "ignored":
						w.WriteHeader(200)
						return
					}
					w.WriteHeader(206)
					fmt.Fprint(w, strings.Repeat("y", n))
				default:
					t.Error("followed a redirect")
				}
			})
			if got := p.Measure(context.Background(), tr); got.Service != want || got.Bound {
				t.Fatalf("wrong assessment: %+v", got)
			}
		})
	}
}

func TestRejectUnboundedOrAmbiguousProfilesBeforeContact(t *testing.T) {
	for _, name := range []string{"bad-target", "loopback", "credentials", "redirect-status", "empty-marker", "empty-list", "invalid-digest", "oversize", "unverified-full"} {
		p := routeprobe.Profile{
			Checks:   []routeprobe.Check{{URL: "https://example.com/health", Status: 204}},
			Download: routeprobe.Download{URL: "https://example.com/file", Bytes: 131072, Range: true},
		}
		switch name {
		case "bad-target":
			p.Checks[0].URL = "http://example.com/health"
		case "loopback":
			p.Download.URL = "https://127.0.0.1/test"
		case "credentials":
			p.Download.URL = "https://name:pass@example.com/test"
		case "redirect-status":
			p.Checks[0].Status = 302
		case "empty-marker":
			p.Checks[0].Status = 200
		case "empty-list":
			p.Checks = nil
		case "invalid-digest":
			p.Download.SHA256 = "bad"
		case "oversize":
			p.Download.Bytes = 1 << 30
		case "unverified-full":
			p.Download.Range = false
		}
		if p.Valid() {
			t.Errorf("unsafe profile %s passed", name)
		}
	}
}
