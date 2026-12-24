package main

import (
	"archive/zip"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Where the launcher looks for updates. tools/publish.py writes this file.
// Tests replace both with -ldflags or directly.
var (
	manifestURL = "https://raw.githubusercontent.com/Arlati74/space-commander/download/version.json"
	urlPrefix   = "https://raw.githubusercontent.com/Arlati74/space-commander/"
)

const (
	gameExe      = "SpaceCommander.exe"
	recordName   = "installed.json"
	maxDownload  = 1 << 30
	maxInstalled = 4 << 30
)

// File is something to download.
type File struct {
	Version string `json:"version"`
	URL     string `json:"url"`
	Size    int64  `json:"size"`
	SHA256  string `json:"sha256"`
}

func (f *File) check() error {
	if f.Version == "" || f.Size <= 0 || f.Size > maxDownload || len(f.SHA256) != 64 || !strings.HasPrefix(f.URL, urlPrefix) {
		return errors.New("the update information is damaged")
	}
	if _, err := hex.DecodeString(f.SHA256); err != nil {
		return errors.New("the update information is damaged")
	}
	return nil
}

// Manifest is version.json: the newest game and the newest launcher.
type Manifest struct {
	File
	Notes    []string `json:"notes"`
	Launcher *File    `json:"launcher"`
	// Versions before this one, newest first
	History []Release `json:"history"`
}

// Release is what was new in a version.
type Release struct {
	Version string   `json:"version"`
	Notes   []string `json:"notes"`
}

// Record is kept next to the installed game.
type Record struct {
	Version string   `json:"version"`
	SHA256  string   `json:"sha256"`
	Notes   []string `json:"notes"`
}

var client = &http.Client{}

func fetchManifest(ctx context.Context) (*Manifest, error) {
	ctx, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, "GET", manifestURL, nil)
	if err != nil {
		return nil, err
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("GitHub answered %s", resp.Status)
	}
	var m Manifest
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(&m); err != nil {
		return nil, errors.New("the update information is damaged")
	}
	if err := m.check(); err != nil {
		return nil, err
	}
	if m.Launcher != nil && m.Launcher.check() != nil {
		m.Launcher = nil // the game can still be updated
	}
	return &m, nil
}

// newer compares versions such as 0.9.1 and 0.10.
func newer(a, b string) bool {
	x, y := strings.Split(a, "."), strings.Split(b, ".")
	for i := 0; i < len(x) || i < len(y); i++ {
		var p, q int
		if i < len(x) {
			p, _ = strconv.Atoi(x[i])
		}
		if i < len(y) {
			q, _ = strconv.Atoi(y[i])
		}
		if p != q {
			return p > q
		}
	}
	return false
}

// Store is the folder the game is installed in.
type Store struct{ Root string }

func (s Store) game() string { return filepath.Join(s.Root, "game") }
func (s Store) exe() string  { return filepath.Join(s.game(), gameExe) }

// installed returns nil when there is no game to play.
func (s Store) installed() *Record {
	old := s.game() + ".old"
	if _, err := os.Stat(s.game()); os.IsNotExist(err) {
		// An update was cut off between its last two steps: go back.
		os.Rename(old, s.game())
	}
	if _, err := os.Stat(s.exe()); err != nil {
		return nil
	}
	r := &Record{}
	if data, err := os.ReadFile(filepath.Join(s.game(), recordName)); err != nil || json.Unmarshal(data, r) != nil {
		return &Record{}
	}
	return r
}

func (r *Record) outdated(m *Manifest) bool {
	return newer(m.Version, r.Version) || (m.Version == r.Version && !strings.EqualFold(m.SHA256, r.SHA256))
}

// Progress is called with bytes done, and -1 once the files are being unpacked.
type Progress func(done int64)

// install downloads the game and swaps it in. The old version stays playable
// until the new one is complete.
func (s Store) install(ctx context.Context, m *Manifest, progress Progress) error {
	if err := os.MkdirAll(s.Root, 0o755); err != nil {
		return err
	}
	part := filepath.Join(s.Root, strings.ToLower(m.SHA256[:16])+".part")
	// Forget half downloads of other versions
	if old, _ := filepath.Glob(filepath.Join(s.Root, "*.part")); old != nil {
		for _, p := range old {
			if p != part {
				os.Remove(p)
			}
		}
	}
	if err := download(ctx, &m.File, part, progress); err != nil {
		return err
	}
	progress(-1)
	fresh := s.game() + ".new"
	if err := os.RemoveAll(fresh); err != nil {
		return err
	}
	if err := unpack(ctx, part, fresh); err != nil {
		os.RemoveAll(fresh)
		return err
	}
	if _, err := os.Stat(filepath.Join(fresh, gameExe)); err != nil {
		os.RemoveAll(fresh)
		os.Remove(part)
		return errors.New("the download has no game in it")
	}
	data, _ := json.Marshal(Record{m.Version, m.SHA256, m.Notes})
	if err := os.WriteFile(filepath.Join(fresh, recordName), data, 0o644); err != nil {
		return err
	}
	if err := s.swap(fresh); err != nil {
		return err // the download is kept, so trying again is quick
	}
	os.Remove(part)
	return nil
}

var errInUse = errors.New("close Space Commander first, then try again")

func (s Store) swap(fresh string) error {
	old := s.game() + ".old"
	if _, err := os.Stat(s.game()); err == nil {
		if err := os.RemoveAll(old); err != nil {
			return errInUse
		}
		if err := retry(func() error { return os.Rename(s.game(), old) }); err != nil {
			return errInUse
		}
	}
	// Virus scanners like to hold on to new files for a moment
	if err := retry(func() error { return os.Rename(fresh, s.game()) }); err != nil {
		os.Rename(old, s.game())
		return err
	}
	os.RemoveAll(old)
	return nil
}

func retry(do func() error) error {
	var err error
	for i := 0; i < 8; i++ {
		if err = do(); err == nil {
			return nil
		}
		time.Sleep(250 * time.Millisecond)
	}
	return err
}

func unpack(ctx context.Context, from, to string) error {
	z, err := zip.OpenReader(from)
	if err != nil {
		return err
	}
	defer z.Close()
	var total uint64
	for _, f := range z.File {
		name := filepath.FromSlash(f.Name)
		total += f.UncompressedSize64
		if !filepath.IsLocal(name) || total > maxInstalled {
			return errors.New("the download is damaged")
		}
		target := filepath.Join(to, name)
		if f.FileInfo().IsDir() {
			if err := os.MkdirAll(target, 0o755); err != nil {
				return err
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		if err := unpackFile(ctx, f, target); err != nil {
			return err
		}
	}
	return nil
}

func unpackFile(ctx context.Context, f *zip.File, target string) error {
	in, err := f.Open()
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.Create(target)
	if err != nil {
		return err
	}
	_, err = io.Copy(out, &stopReader{ctx, in})
	if e := out.Close(); err == nil {
		err = e
	}
	return err
}

type stopReader struct {
	ctx context.Context
	r   io.Reader
}

func (s *stopReader) Read(p []byte) (int, error) {
	if err := s.ctx.Err(); err != nil {
		return 0, err
	}
	return s.r.Read(p)
}

var (
	stall     = 30 * time.Second
	retryWait = 2 * time.Second
)

// permanent marks an error that trying again won't fix.
type permanent struct{ error }

// download fetches f into path, carrying on from what is already there, and
// checks the result.
func download(ctx context.Context, f *File, path string, progress Progress) error {
	failures := 0
	for {
		before := sizeOf(path)
		err := fetchRest(ctx, f, path, progress)
		if err == nil {
			break
		}
		if ctx.Err() != nil {
			return ctx.Err()
		}
		var p permanent
		if errors.As(err, &p) {
			return p.error
		}
		if sizeOf(path) > before {
			failures = 0
		}
		if failures++; failures >= 4 {
			return err
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(retryWait * time.Duration(failures)):
		}
	}
	sum, err := hashOf(path)
	if err != nil {
		return err
	}
	if !strings.EqualFold(sum, f.SHA256) {
		os.Remove(path)
		return errors.New("the download was damaged, please try again")
	}
	return nil
}

func sizeOf(path string) int64 {
	if info, err := os.Stat(path); err == nil {
		return info.Size()
	}
	return 0
}

func hashOf(path string) (string, error) {
	file, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer file.Close()
	h := sha256.New()
	if _, err := io.Copy(h, file); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

func fetchRest(ctx context.Context, f *File, path string, progress Progress) error {
	have := sizeOf(path)
	if have > f.Size {
		os.Remove(path)
		have = 0
	}
	progress(have)
	if have == f.Size {
		return nil
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	// Give up on a connection that has gone silent
	quiet := time.AfterFunc(stall, cancel)
	defer quiet.Stop()
	req, err := http.NewRequestWithContext(ctx, "GET", f.URL, nil)
	if err != nil {
		return permanent{err}
	}
	if have > 0 {
		req.Header.Set("Range", fmt.Sprintf("bytes=%d-", have))
	}
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	flags := os.O_CREATE | os.O_WRONLY
	switch {
	case resp.StatusCode == http.StatusPartialContent && strings.HasPrefix(resp.Header.Get("Content-Range"), fmt.Sprintf("bytes %d-", have)):
		flags |= os.O_APPEND
	case resp.StatusCode == http.StatusOK:
		flags |= os.O_TRUNC
		have = 0
	default:
		err := fmt.Errorf("GitHub answered %s", resp.Status)
		if resp.StatusCode == http.StatusNotFound {
			return permanent{err}
		}
		return err
	}
	out, err := os.OpenFile(path, flags, 0o644)
	if err != nil {
		return permanent{err}
	}
	defer out.Close()
	buf := make([]byte, 128<<10)
	for {
		n, err := resp.Body.Read(buf)
		if n > 0 {
			quiet.Reset(stall)
			if have+int64(n) > f.Size {
				out.Close()
				os.Remove(path)
				return errors.New("the download was damaged, please try again")
			}
			if _, err := out.Write(buf[:n]); err != nil {
				return permanent{err} // most likely a full disk
			}
			have += int64(n)
			progress(have)
		}
		if err == io.EOF {
			break
		}
		if err != nil {
			return err
		}
	}
	if have < f.Size {
		return io.ErrUnexpectedEOF
	}
	return nil
}

// replaceSelf puts a newer launcher in the place of the running one. Windows
// lets a running program be renamed, but not overwritten.
func replaceSelf(ctx context.Context, f *File, self string) error {
	fresh := self + ".new"
	os.Remove(fresh)
	if err := download(ctx, f, fresh, func(int64) {}); err != nil {
		os.Remove(fresh)
		return err
	}
	if err := os.Chmod(fresh, 0o755); err != nil {
		return err
	}
	old := self + ".old"
	os.Remove(old)
	if err := os.Rename(self, old); err != nil {
		os.Remove(fresh)
		return err
	}
	if err := os.Rename(fresh, self); err != nil {
		os.Rename(old, self)
		os.Remove(fresh)
		return err
	}
	return nil
}
