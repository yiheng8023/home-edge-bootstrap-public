// Package routeprobe samples configured HTTPS resources through a caller-supplied
// transport. It cannot infer which egress that transport used.
package routeprobe

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"syscall"
	"time"

	"home-edge-bootstrap/yamlbridge/internal/healthpolicy"
)

type Check struct {
	URL      string `json:"url"`
	Status   int    `json:"status"`
	Contains string `json:"contains,omitempty"`
}

type Download struct {
	URL    string `json:"url"`
	Bytes  int64  `json:"bytes"`
	Range  bool   `json:"range,omitempty"`
	SHA256 string `json:"sha256,omitempty"`
}

type Profile struct {
	Checks   []Check  `json:"checks"`
	Download Download `json:"download"`
}

var dnsName = regexp.MustCompile(`^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$`)

// ValidHost checks syntax only. The operator chooses trusted public resources
// and the egress adapter owns DNS. Local resolution would test a different path.
func ValidHost(h string) bool {
	if len(h) > 253 || !dnsName.MatchString(h) || net.ParseIP(h) != nil {
		return false
	}
	for _, suffix := range []string{".localhost", ".local", ".lan", ".internal", ".home.arpa", ".invalid", ".onion"} {
		if strings.HasSuffix(h, suffix) {
			return false
		}
	}
	return true
}

func validTarget(raw string, bytes int64) bool {
	u, err := url.Parse(raw)
	return err == nil && len(raw) <= 1024 && u.Scheme == "https" && u.User == nil &&
		(u.RawQuery == "" || (bytes > 0 && u.RawQuery == "bytes="+strconv.FormatInt(bytes, 10))) &&
		!u.ForceQuery && u.Fragment == "" && ValidHost(u.Host)
}

func (p Profile) Valid() bool {
	d := p.Download
	if len(p.Checks) == 0 || len(p.Checks) > 3 || !validTarget(d.URL, d.Bytes) || d.Bytes < 65536 || d.Bytes > 524288 {
		return false
	}
	if !d.Range || d.SHA256 != "" {
		hash, err := hex.DecodeString(d.SHA256)
		if err != nil || len(hash) != sha256.Size || strings.ToLower(d.SHA256) != d.SHA256 {
			return false
		}
	}
	seen := map[string]bool{}
	for _, c := range p.Checks {
		if seen[c.URL] || !validTarget(c.URL, 0) || !((c.Status == 204 && c.Contains == "") ||
			(c.Status == 200 && strings.TrimSpace(c.Contains) != "" && len(c.Contains) <= 256)) {
			return false
		}
		seen[c.URL] = true
	}
	return true
}

// Never interpret an authentication challenge, TLS policy failure, cancellation
// or an unexpected HTTP response as evidence that changing routes will help.
func transferError(err error) healthpolicy.Signal {
	var gateway interface{ EgressFailure() bool }
	var network net.Error
	if (errors.As(err, &gateway) && gateway.EgressFailure()) ||
		errors.Is(err, io.EOF) || errors.Is(err, io.ErrUnexpectedEOF) ||
		errors.Is(err, syscall.ECONNRESET) || (errors.As(err, &network) && network.Timeout()) {
		return healthpolicy.RepairableFailure
	}
	return healthpolicy.Unknown
}

func identityResponse(r *http.Response) bool {
	encoding := r.Header.Get("Content-Encoding")
	return !r.Uncompressed && (encoding == "" || strings.EqualFold(encoding, "identity"))
}

func (p Profile) Measure(ctx context.Context, transport http.RoundTripper) healthpolicy.RouteSample {
	s := healthpolicy.RouteSample{Service: healthpolicy.Unknown}
	if transport == nil || !p.Valid() {
		return s
	}
	client := &http.Client{Transport: transport, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	get := func(target, interval string) (*http.Response, error) {
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, target, nil)
		if err != nil {
			return nil, err
		}
		req.Header.Set("Accept-Encoding", "identity")
		req.Header.Set("Cache-Control", "no-cache")
		if interval != "" {
			req.Header.Set("Range", interval)
		}
		return client.Do(req)
	}
	for _, check := range p.Checks {
		start := time.Now()
		r, err := get(check.URL, "")
		if err != nil {
			s.Service = transferError(err)
			return s
		}
		if r.StatusCode != check.Status || !identityResponse(r) {
			r.Body.Close()
			return s
		}
		body, err := io.ReadAll(io.LimitReader(r.Body, 16385))
		r.Body.Close()
		if err != nil {
			s.Service = transferError(err)
			return s
		}
		if len(body) > 16384 || !bytes.Contains(body, []byte(check.Contains)) {
			return s
		}
		s.Latency += time.Since(start)
	}
	d := p.Download
	interval := ""
	if d.Range {
		interval = fmt.Sprintf("bytes=0-%d", d.Bytes-1)
	}
	start := time.Now()
	r, err := get(d.URL, interval)
	if err != nil {
		s.Service = transferError(err)
		return s
	}
	defer r.Body.Close()
	if !identityResponse(r) || r.ContentLength > d.Bytes ||
		(d.SHA256 == "" && !strings.EqualFold(strings.TrimSpace(strings.SplitN(r.Header.Get("Content-Type"), ";", 2)[0]), "application/octet-stream")) {
		return s
	}
	if d.Range {
		total, ok := strings.CutPrefix(r.Header.Get("Content-Range"), fmt.Sprintf("bytes 0-%d/", d.Bytes-1))
		n, e := strconv.ParseInt(total, 10, 64)
		if r.StatusCode != 206 || !ok || e != nil || n < d.Bytes {
			return s
		}
	} else if r.StatusCode != 200 {
		return s
	}
	hash := sha256.New()
	n, err := io.Copy(hash, io.LimitReader(r.Body, d.Bytes+1))
	if err != nil {
		s.Service = transferError(err)
		return s
	}
	if n < d.Bytes {
		s.Service = healthpolicy.RepairableFailure
		return s
	}
	if n > d.Bytes || (d.SHA256 != "" && fmt.Sprintf("%x", hash.Sum(nil)) != d.SHA256) {
		return s
	}
	s.Service = healthpolicy.Available
	s.Elapsed, s.Received, s.Expected = time.Since(start), n, d.Bytes
	return s
}
