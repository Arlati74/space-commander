package main

import (
	"fmt"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

var pastNews = []News{
	{Release{"0.20", []string{"Your pilot climbs into the ship before each match", "Low flying has mountains and five planets to choose from"}}, true},
	{Release{"0.19", []string{"Play with friends over the internet: send them your lobby's join code", "They pick MULTIPLAYER, then JOIN WITH CODE. No router setup"}}, false},
	{Release{"0.18", []string{"Races in low flying, against friends or AIs"}}, false},
}

var states = map[string]View{
	"install": {Phase: ready, News: pastNews[1:], Status: "Version 0.19 is ready to install, 87 MB", Tone: fresh,
		Buttons: []Button{{"INSTALL", doInstall, true}}},
	"update": {Phase: ready, News: pastNews, Status: "Version 0.20 is out, 87 MB", Tone: fresh,
		Buttons: []Button{{"UPDATE", doInstall, true}, {"PLAY 0.19", doPlay, false}}},
	"current": {Phase: ready, News: pastNews[1:], Status: "Version 0.19, up to date", Tone: good,
		Buttons: []Button{{"PLAY", doPlay, true}, {"CHECK FOR UPDATES", doCheck, false}}},
	"downloading": {Phase: downloading, News: pastNews, Status: "DOWNLOADING 0.20",
		Buttons: []Button{{"CANCEL", doCancel, false}}, Done: 36e6, Total: 87e6, Rate: 12.4e6},
	"installing": {Phase: unpacking, News: pastNews, Status: "INSTALLING 0.20", Done: 1, Total: 1},
	"problem": {Phase: ready, Status: "Can't reach GitHub. Check your internet connection.", Tone: bad,
		Buttons: []Button{{"TRY AGAIN", doCheck, true}}},
}

func save(t *testing.T, name string, s *Soft) {
	folder := os.Getenv("PICTURES")
	if folder == "" {
		return
	}
	f, err := os.Create(filepath.Join(folder, name+".png"))
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	png.Encode(f, s.out)
}

// Draws every state in one of the scenes, and a launch. With PICTURES set to a
// folder, saves them there.
func TestFrames(t *testing.T) {
	s, soft := newStage(1), &Soft{}
	if err := s.loadScenes(func() {}); err != nil {
		t.Fatal(err)
	}
	w, h := s.size()
	now := 0.0
	run := func(seconds float64) {
		for end := now + seconds; now < end; now += 0.05 {
			s.frame(now)
		}
		soft.draw(s.frame(now), w, h)
	}
	for i, name := range []string{"install", "update", "current", "downloading", "installing", "problem"} {
		s.show(states[name])
		s.turnTo(i % len(s.scenes))
		if name == "update" {
			s.hover, s.focus = 1, 0
		} else {
			s.hover, s.focus = nothing, nothing
		}
		run(4)
		save(t, name, soft)
	}
	s.show(states["current"])
	s.turnTo(0)
	run(6)
	s.play()
	for i := range 6 {
		run(0.25)
		save(t, fmt.Sprintf("launch%d", i), soft)
	}
}

func TestButtonsAreWhereTheyAreDrawn(t *testing.T) {
	s := newStage(1.5)
	for name, v := range states {
		s.show(v)
		for i := range v.Buttons {
			r := s.place(i)
			if got := s.under(int((r.X+r.W/2)*1.5), int((r.Y+r.H/2)*1.5)); got != i {
				t.Error(name, "missed button", i, "got", got)
			}
			if r.X < margin || r.X+r.W > width-margin+1 {
				t.Error(name, "button outside", r)
			}
		}
	}
	if s.under(100, 100) != nothing {
		t.Error("hit something in the title")
	}
	if s.under(int(width*1.5)-10, 10) != closing {
		t.Error("missed the close button")
	}
}

func TestNewsScrollsNoFurtherThanItsEnd(t *testing.T) {
	s := newStage(1)
	v := states["current"]
	v.News = []News{{Release{"1", []string{strings.Repeat("a long note that goes on ", 60)}}, false}}
	s.show(v)
	s.frame(0)
	s.wheel(1e6)
	for i := range 100 {
		s.frame(float64(i) / 20)
	}
	if s.scroll <= 0 || s.scroll > 1000 {
		t.Error("scrolled to", s.scroll)
	}
	s.show(states["problem"]) // without news
	s.frame(6)
	if s.scrollTo != 0 {
		t.Error("still scrolled")
	}
}

func BenchmarkSoft(b *testing.B) {
	s, soft := newStage(1), &Soft{}
	s.loadScenes(func() {})
	s.show(states["current"])
	w, h := s.size()
	for i := range b.N {
		soft.draw(s.frame(float64(i)/30), w, h)
	}
}

// The pictures must come out as they went in, or black turns grey.
func TestBlackStaysBlack(t *testing.T) {
	s := newScenes()[0]
	if err := s.load(width); err != nil {
		t.Fatal(err)
	}
	p := s.ships[0].flame.Pix
	if p[0] != 0 || p[1] != 0 || p[2] != 0 {
		t.Error("the corner of a flame is", p[:3])
	}
	darkest := 255
	for i := 0; i < len(s.place.Pix); i += 4 {
		darkest = min(darkest, int(s.place.Pix[i])+int(s.place.Pix[i+1])+int(s.place.Pix[i+2]))
	}
	if darkest > 3 {
		t.Error("the darkest spot in space is", darkest)
	}
}
