package main

import (
	"context"
	"errors"
	"fmt"
	"net"
	"sync"
	"syscall"
	"time"
)

// version is the launcher's own. Raise it with every launcher change: people's
// launchers replace themselves when version.json names a newer one.
const version = "1.1"

// versionMark lets tools/publish.py read the version out of the finished .exe.
var versionMark = "SPACE-COMMANDER-LAUNCHER=" + version + ";"

type phase int

const (
	checking phase = iota
	ready
	downloading
	unpacking
	launcherUpdate
)

type action int

const (
	none action = iota
	doInstall
	doPlay
	doCheck
	doCancel
)

// Button is one thing the player can press.
type Button struct {
	Text string
	Do   action
	Main bool
}

// View is everything the window shows.
type View struct {
	Phase   phase
	Status  string
	Bad     bool
	Heading string
	Notes   []string
	Buttons []Button
	Done    int64
	Total   int64
	Hover   int
	Focus   int
}

// App is the launcher without its window.
type App struct {
	mu      sync.Mutex
	store   Store
	phase   phase
	latest  *Manifest
	have    *Record
	offline bool
	problem string
	done    int64
	cancel  context.CancelFunc
	changed func()
}

func (a *App) set(change func()) {
	a.mu.Lock()
	change()
	a.mu.Unlock()
	a.changed()
}

// check looks for a new version. It returns once the answer is in, and not
// sooner than least.
func (a *App) check(ctx context.Context, least time.Duration) *Manifest {
	began := time.Now()
	a.set(func() {
		a.phase, a.problem = checking, ""
		a.have = a.store.installed()
	})
	m, err := fetchManifest(ctx)
	time.Sleep(least - time.Since(began))
	a.set(func() {
		a.phase, a.offline = ready, err != nil
		if err == nil {
			a.latest = m
		} else if a.have == nil {
			a.problem = explain(err)
		}
	})
	return m
}

func (a *App) install() {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	a.mu.Lock()
	m := a.latest
	if m == nil || a.phase != ready {
		a.mu.Unlock()
		return
	}
	a.phase, a.problem, a.done, a.cancel = downloading, "", 0, cancel
	a.mu.Unlock()
	a.changed()
	err := a.store.install(ctx, m, func(done int64) {
		a.mu.Lock()
		// Redraw for each fifth of a percent, not for each packet
		step := m.Size / 500
		show := done < 0 || step == 0 || done/step != a.done/step
		if done < 0 {
			a.phase = unpacking
		} else {
			a.done = done
		}
		a.mu.Unlock()
		if show {
			a.changed()
		}
	})
	have := a.store.installed()
	a.set(func() {
		a.phase, a.have, a.cancel = ready, have, nil
		if err != nil && !errors.Is(err, context.Canceled) {
			a.problem = explain(err)
		}
	})
}

func (a *App) stop() {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.cancel != nil {
		a.cancel()
	}
}

func explain(err error) string {
	var dns *net.DNSError
	var op net.Error
	const diskFull, diskFullToo = syscall.Errno(112), syscall.Errno(39) // Windows
	switch {
	case errors.Is(err, diskFull), errors.Is(err, diskFullToo):
		return "The disk is full. Make some room, then try again."
	case errors.As(err, &dns):
		return "Can't reach GitHub. Check your internet connection."
	case errors.As(err, &op), errors.Is(err, context.Canceled):
		return "The connection to GitHub was lost. Try again."
	}
	text := []rune(err.Error())
	if len(text) > 0 && text[0] >= 'a' && text[0] <= 'z' {
		text[0] -= 32
	}
	return string(text) + "."
}

func mb(n int64) string { return fmt.Sprintf("%.0f", float64(n)/1e6) }

func (a *App) view() View {
	a.mu.Lock()
	defer a.mu.Unlock()
	v := View{Phase: a.phase, Hover: -1}
	update := a.latest != nil && (a.have == nil || a.have.outdated(a.latest))
	if a.latest != nil {
		v.Heading, v.Notes = "NEW IN "+a.latest.Version, a.latest.Notes
	} else if a.have != nil && a.have.Version != "" {
		v.Heading, v.Notes = "NEW IN "+a.have.Version, a.have.Notes
	}
	switch a.phase {
	case checking:
		v.Status = "Looking for updates…"
		if a.have != nil {
			v.Buttons = []Button{{"PLAY", doPlay, true}} // still there while looking
		}
	case launcherUpdate:
		v.Status = "Updating the launcher…"
	case downloading:
		v.Status = fmt.Sprintf("Downloading %s:  %s of %s MB", a.latest.Version, mb(a.done), mb(a.latest.Size))
		v.Done, v.Total = a.done, a.latest.Size
		v.Buttons = []Button{{"CANCEL", doCancel, false}}
	case unpacking:
		v.Status = "Installing…"
		v.Done, v.Total = 1, 1
	case ready:
		switch {
		case a.have == nil && a.latest == nil:
			v.Status = "The game can't be downloaded right now."
			v.Buttons = []Button{{"TRY AGAIN", doCheck, true}}
		case a.have == nil:
			v.Status = "Version " + a.latest.Version + ",  " + mb(a.latest.Size) + " MB download"
			v.Buttons = []Button{{"INSTALL", doInstall, true}}
		case update:
			v.Status = "Version " + a.latest.Version + " is out,  " + mb(a.latest.Size) + " MB download"
			old := "PLAY " + a.have.Version
			if a.have.Version == a.latest.Version || a.have.Version == "" {
				old = "JUST PLAY"
			}
			v.Buttons = []Button{{"UPDATE", doInstall, true}, {old, doPlay, false}}
		case a.offline:
			v.Status = "Version " + a.have.Version + ".  Couldn't check for updates."
			v.Buttons = []Button{{"PLAY", doPlay, true}, {"CHECK FOR UPDATES", doCheck, false}}
		default:
			v.Status = "Version " + a.have.Version + ",  up to date"
			v.Buttons = []Button{{"PLAY", doPlay, true}, {"CHECK FOR UPDATES", doCheck, false}}
		}
		if a.problem != "" {
			v.Status, v.Bad = a.problem, true
		}
	}
	return v
}
