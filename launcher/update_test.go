package main

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math/rand"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func zipOf(t *testing.T, files map[string][]byte) []byte {
	t.Helper()
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	for name, data := range files {
		w, err := z.Create(name)
		if err != nil {
			t.Fatal(err)
		}
		w.Write(data)
	}
	z.Close()
	return b.Bytes()
}

func fileFor(url, version string, data []byte) File {
	sum := sha256.Sum256(data)
	return File{version, url, int64(len(data)), hex.EncodeToString(sum[:])}
}

// github serves files by path, and can cut the connection part way.
type github struct {
	*httptest.Server
	files  map[string][]byte
	cut    atomic.Int32 // how many more answers to cut short
	asked  atomic.Int32
	served atomic.Int64
}

func newGithub(t *testing.T) *github {
	g := &github{files: map[string][]byte{}}
	g.Server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		g.asked.Add(1)
		data, ok := g.files[r.URL.Path]
		if !ok {
			http.NotFound(w, r)
			return
		}
		from := 0
		if h := r.Header.Get("Range"); h != "" {
			fmt.Sscanf(h, "bytes=%d-", &from)
			w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", from, len(data)-1, len(data)))
		}
		body := data[from:]
		w.Header().Set("Content-Length", fmt.Sprint(len(body)))
		if from > 0 {
			w.WriteHeader(http.StatusPartialContent)
		}
		if g.cut.Add(-1) >= 0 {
			body = body[:len(body)/2]
		}
		n, _ := w.Write(body)
		g.served.Add(int64(n))
	}))
	t.Cleanup(g.Close)
	oldPrefix, oldURL, oldWait := urlPrefix, manifestURL, retryWait
	urlPrefix, manifestURL, retryWait = g.URL+"/", g.URL+"/version.json", time.Millisecond
	t.Cleanup(func() { urlPrefix, manifestURL, retryWait = oldPrefix, oldURL, oldWait })
	return g
}

func (g *github) publish(t *testing.T, version, content string) *Manifest {
	t.Helper()
	junk := make([]byte, 600<<10)
	rand.New(rand.NewSource(1)).Read(junk)
	data := zipOf(t, map[string][]byte{gameExe: []byte(content), "data/extra.bin": junk})
	path := "/" + version + ".zip"
	g.files[path] = data
	m := &Manifest{File: fileFor(g.URL+path, version, data), Notes: []string{"new in " + version}}
	g.files["/version.json"], _ = json.Marshal(m)
	return m
}

func quietly(int64) {}

func wantGame(t *testing.T, s Store, version, content string) {
	t.Helper()
	r := s.installed()
	if r == nil || r.Version != version {
		t.Fatalf("installed %+v, want %s", r, version)
	}
	if data, _ := os.ReadFile(s.exe()); string(data) != content {
		t.Fatalf("game is %q, want %q", data, content)
	}
	left, _ := os.ReadDir(s.Root)
	if len(left) != 1 {
		t.Fatalf("left behind: %v", left)
	}
}

func TestInstallThenUpdate(t *testing.T) {
	g, s, ctx := newGithub(t), Store{t.TempDir()}, context.Background()
	if s.installed() != nil {
		t.Fatal("nothing is installed yet")
	}
	g.publish(t, "0.9.1", "one")
	m, err := fetchManifest(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.install(ctx, m, quietly); err != nil {
		t.Fatal(err)
	}
	wantGame(t, s, "0.9.1", "one")
	if s.installed().outdated(m) {
		t.Fatal("just installed, so not outdated")
	}
	old := m
	g.publish(t, "0.10", "two")
	m, _ = fetchManifest(ctx)
	if !s.installed().outdated(m) {
		t.Fatal("0.10 is newer than 0.9.1")
	}
	if err := s.install(ctx, m, quietly); err != nil {
		t.Fatal(err)
	}
	wantGame(t, s, "0.10", "two")
	if s.installed().outdated(old) {
		t.Fatal("a stale answer must not offer an older version")
	}
}

func TestCarriesOnAfterACut(t *testing.T) {
	g, s := newGithub(t), Store{t.TempDir()}
	m := g.publish(t, "1.0", "game")
	g.cut.Store(6) // more than the tries allowed without progress
	if err := s.install(context.Background(), m, quietly); err != nil {
		t.Fatal(err)
	}
	wantGame(t, s, "1.0", "game")
	if g.served.Load() != m.Size {
		t.Fatalf("sent %d bytes for a file of %d", g.served.Load(), m.Size)
	}
}

func TestCancelKeepsTheOldGameAndTheHalfDownload(t *testing.T) {
	g, s := newGithub(t), Store{t.TempDir()}
	if err := s.install(context.Background(), g.publish(t, "1.0", "old"), quietly); err != nil {
		t.Fatal(err)
	}
	m := g.publish(t, "1.1", "new")
	ctx, cancel := context.WithCancel(context.Background())
	err := s.install(ctx, m, func(done int64) {
		if done > m.Size/3 {
			cancel()
		}
	})
	if err != context.Canceled {
		t.Fatal(err)
	}
	if r := s.installed(); r == nil || r.Version != "1.0" {
		t.Fatalf("%+v", r)
	}
	first := int64(-2)
	if err := s.install(context.Background(), m, func(done int64) {
		if first == -2 {
			first = done
		}
	}); err != nil {
		t.Fatal(err)
	}
	if first <= 0 {
		t.Fatal("started over instead of carrying on")
	}
	wantGame(t, s, "1.1", "new")
}

func TestDamagedDownloadIsRefused(t *testing.T) {
	g, s := newGithub(t), Store{t.TempDir()}
	s.install(context.Background(), g.publish(t, "1.0", "old"), quietly)
	m := g.publish(t, "1.1", "new")
	bad := bytes.Clone(g.files["/1.1.zip"])
	bad[len(bad)/2] ^= 1
	g.files["/1.1.zip"] = bad
	if err := s.install(context.Background(), m, quietly); err == nil || !strings.Contains(err.Error(), "damaged") {
		t.Fatal(err)
	}
	wantGame(t, s, "1.0", "old")
}

func TestZipCannotEscape(t *testing.T) {
	g, s := newGithub(t), Store{t.TempDir()}
	data := zipOf(t, map[string][]byte{gameExe: []byte("x"), "../evil.txt": []byte("x")})
	g.files["/z.zip"] = data
	m := &Manifest{File: fileFor(g.URL+"/z.zip", "1.0", data)}
	if s.install(context.Background(), m, quietly) == nil {
		t.Fatal("accepted a path outside the folder")
	}
	if _, err := os.Stat(filepath.Join(s.Root, "evil.txt")); err == nil {
		t.Fatal("wrote outside the folder")
	}
}

func TestRecoversFromACutOffSwap(t *testing.T) {
	g, s := newGithub(t), Store{t.TempDir()}
	s.install(context.Background(), g.publish(t, "1.0", "old"), quietly)
	os.Rename(s.game(), s.game()+".old")
	wantGame(t, s, "1.0", "old")
}

func TestManifestIsChecked(t *testing.T) {
	g := newGithub(t)
	if _, err := fetchManifest(context.Background()); err == nil {
		t.Fatal("missing file accepted")
	}
	m := g.publish(t, "1.0", "x")
	for name, spoil := range map[string]func(*Manifest){
		"elsewhere": func(m *Manifest) { m.URL = "https://example.com/x.zip" },
		"no hash":   func(m *Manifest) { m.SHA256 = "" },
		"huge":      func(m *Manifest) { m.Size = maxDownload + 1 },
		"unnamed":   func(m *Manifest) { m.Version = "" },
	} {
		c := *m
		spoil(&c)
		g.files["/version.json"], _ = json.Marshal(c)
		if _, err := fetchManifest(context.Background()); err == nil {
			t.Error(name, "accepted")
		}
	}
}

func TestSilentConnectionIsDropped(t *testing.T) {
	old := stall
	stall = 50 * time.Millisecond
	defer func() { stall = old }()
	g, s := newGithub(t), Store{t.TempDir()}
	m := g.publish(t, "1.0", "x")
	hang := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		<-r.Context().Done()
	}))
	defer hang.Close()
	m.URL = hang.URL
	if s.install(context.Background(), m, quietly) == nil {
		t.Fatal("no error")
	}
}

func TestReplaceSelf(t *testing.T) {
	g := newGithub(t)
	self := filepath.Join(t.TempDir(), "launcher.exe")
	os.WriteFile(self, []byte("old"), 0o755)
	g.files["/l.exe"] = []byte("new launcher")
	f := fileFor(g.URL+"/l.exe", "2.0", g.files["/l.exe"])
	if err := replaceSelf(context.Background(), &f, self); err != nil {
		t.Fatal(err)
	}
	if data, _ := os.ReadFile(self); string(data) != "new launcher" {
		t.Fatalf("%q", data)
	}
	f.SHA256 = strings.Repeat("0", 64)
	if replaceSelf(context.Background(), &f, self) == nil {
		t.Fatal("wrong file accepted")
	}
	if data, _ := os.ReadFile(self); string(data) != "new launcher" {
		t.Fatal("launcher lost")
	}
}

func TestNewer(t *testing.T) {
	for _, c := range []struct {
		a, b string
		want bool
	}{{"0.10", "0.9.1", true}, {"0.9.1", "0.10", false}, {"1.0", "1.0.0", false}, {"0.9.1", "", true}, {"0.9.1", "0.9", true}} {
		if newer(c.a, c.b) != c.want {
			t.Error(c)
		}
	}
}
