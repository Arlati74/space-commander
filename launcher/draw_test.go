package main

import (
	"fmt"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

var states = map[string]View{
	"install": {Phase: ready, Heading: "NEW IN 0.9.1", Notes: []string{"Roll is now on the left stick: hold LT"}, Status: "Version 0.9.1,  85 MB download",
		Buttons: []Button{{"INSTALL", doInstall, true}}, Hover: -1, Focus: -1},
	"update": {Phase: ready, Heading: "NEW IN 0.10", Notes: []string{"Your pilot climbs into the ship before each match", "Low flying has mountains and five planets to choose from", "Fixed a crash"}, Status: "Version 0.10 is out,  85 MB download",
		Buttons: []Button{{"UPDATE", doInstall, true}, {"JUST PLAY", doPlay, false}}, Hover: 1, Focus: 0},
	"current": {Phase: ready, Heading: "NEW IN 0.10", Notes: []string{"Your pilot climbs into the ship before each match"}, Status: "Version 0.10,  up to date",
		Buttons: []Button{{"PLAY", doPlay, true}, {"CHECK FOR UPDATES", doCheck, false}}, Hover: -1, Focus: -1},
	"downloading": {Phase: downloading, Heading: "NEW IN 0.10", Notes: []string{strings.Repeat("a long note that goes on ", 20)}, Status: "Downloading 0.10:  31 of 85 MB",
		Buttons: []Button{{"CANCEL", doCancel, false}}, Done: 31, Total: 85, Hover: -1, Focus: -1},
	"problem": {Phase: ready, Status: "Can't reach GitHub. Check your internet connection.", Bad: true,
		Buttons: []Button{{"TRY AGAIN", doCheck, true}}, Hover: -1, Focus: -1},
}

// Draws every state. With PICTURES set to a folder, saves them there.
func TestPaint(t *testing.T) {
	for _, scale := range []float64{1, 1.5} {
		p := newPainter(scale)
		for name, v := range states {
			picture := p.paint(v)
			for i, b := range v.Buttons {
				if _, _, w, _ := place(v.Buttons, i); p.measure(p.button, b.Text) > w-20 {
					room := p.measure(p.button, b.Text)
					t.Errorf("%q is %.0f wide", b.Text, room)
				}
			}
			if folder := os.Getenv("PICTURES"); folder != "" {
				f, _ := os.Create(filepath.Join(folder, fmt.Sprintf("%s-%g.png", name, scale)))
				png.Encode(f, picture)
				f.Close()
			}
		}
	}
}

func TestButtonsAreWhereTheyAreDrawn(t *testing.T) {
	p := newPainter(1.5)
	b := states["update"].Buttons
	for i := range b {
		x, y, w, h := place(b, i)
		if p.hit(b, int((x+w/2)*1.5), int((y+h/2)*1.5)) != i {
			t.Error("missed button", i)
		}
	}
	if p.hit(b, 5, 5) != -1 {
		t.Error("hit nothing at the corner")
	}
}
