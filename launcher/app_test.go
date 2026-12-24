package main

import (
	"context"
	"testing"
)

// The player leaves the launcher open, and a version comes out meanwhile.
func TestCheckButtonFindsANewVersion(t *testing.T) {
	g := newGithub(t)
	a := &App{store: Store{t.TempDir()}, changed: func() {}}
	g.publish(t, "1.0", "one")
	a.check(context.Background(), 0)
	a.install()
	has := func(do action) bool {
		for _, b := range a.view().Buttons {
			if b.Do == do {
				return true
			}
		}
		return false
	}
	if !has(doPlay) || !has(doCheck) || has(doInstall) {
		t.Fatalf("up to date: %+v", a.view().Buttons)
	}
	g.publish(t, "1.1", "two")
	a.check(context.Background(), 0)
	if !has(doPlay) || !has(doInstall) {
		t.Fatalf("new version: %+v", a.view().Buttons)
	}
	g.files = nil // GitHub is gone: still playable, and can look again
	a.latest = nil
	a.check(context.Background(), 0)
	if !has(doPlay) || !has(doCheck) || !a.offline {
		t.Fatalf("offline: %+v", a.view())
	}
}
