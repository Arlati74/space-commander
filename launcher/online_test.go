package main

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func serve(t *testing.T, answer func(w http.ResponseWriter)) *int {
	asked := 0
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		asked++
		answer(w)
	}))
	old := onlineURL
	onlineURL = s.URL
	t.Cleanup(func() { s.Close(); onlineURL = old })
	return &asked
}

func TestOnlineIsReadAndCleaned(t *testing.T) {
	serve(t, func(w http.ResponseWriter) {
		fmt.Fprint(w, `{"count":4,"pilots":[{"id":"1","name":"Nova","doing":"low","place":"SUNSET MEGACITY"},
			{"name":"A\u202e\nB and a very long tail","doing":"later","place":"<b>"},{"name":"\n","doing":"menu","place":""}]}`)
	})
	o, err := fetchOnline(context.Background())
	if err != nil || o.Count != 4 || len(o.Pilots) != 2 {
		t.Fatalf("%+v %v", o, err)
	}
	if got := o.Pilots[0].words(); got != "Low flying: SUNSET MEGACITY" {
		t.Error(got)
	}
	if p := o.Pilots[1]; p.Name != "AB and a very lo" || p.words() != "Playing" {
		t.Errorf("%q %q", p.Name, p.words())
	}
}

func TestOnlineWithoutAnAnswer(t *testing.T) {
	for _, text := range []string{"", "null", "{}", "<html>"} {
		serve(t, func(w http.ResponseWriter) { fmt.Fprint(w, text) })
		if o, err := fetchOnline(context.Background()); err == nil {
			t.Errorf("%q was taken for %+v", text, o)
		}
	}
	s := newStage(1) // draws nothing, and does not fail
	s.show(states["current"])
	s.frame(0)
}

func TestOnlineIsOnlyAskedWhileLookedAt(t *testing.T) {
	asked := serve(t, func(w http.ResponseWriter) { fmt.Fprint(w, `{"count":0,"pilots":[]}`) })
	s := newStage(1)
	ctx, cancel := context.WithTimeout(context.Background(), 700*time.Millisecond)
	defer cancel()
	s.watch(ctx, func() bool { return false })
	if *asked != 0 {
		t.Error("asked though nobody looks")
	}
	ctx, cancel = context.WithTimeout(context.Background(), 1200*time.Millisecond)
	defer cancel()
	s.watch(ctx, func() bool { return true })
	if *asked != 1 || s.online == nil {
		t.Error("asked", *asked, "times")
	}
}

// With PICTURES set, saves how the list looks.
func TestOnlinePictures(t *testing.T) {
	s, soft := newStage(1), &Soft{}
	if err := s.loadScenes(func() {}); err != nil {
		t.Fatal(err)
	}
	w, h := s.size()
	all := []Player{{"Nova", "low", "SUNSET MEGACITY"}, {"Rex", "open", ""}, {"Captain Longname", "watch", "SHATTERED DOME"},
		{strings.Repeat("W", 16), "watch", "A PLACE WITH A LONG NAME"}, {"Kim", "duel", "FALLEN TITAN"}, {"Zoe", "menu", ""}}
	now := 0.0
	for i, n := range []int{0, 2, 6} {
		s.online = &Online{n, all[:n]}
		s.show(states["current"])
		s.turnTo(i)
		for end := now + 4; now < end; now += 0.05 {
			s.frame(now)
		}
		soft.draw(s.frame(now), w, h)
		save(t, fmt.Sprintf("online%d", n), soft)
	}
}
