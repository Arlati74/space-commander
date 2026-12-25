package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"regexp"
	"strings"
	"time"
	"unicode"
)

// The game's meeting point knows who is playing: see meeting/ and
// scripts/online.gd, which has the same words. Tests replace it.
var onlineURL = "https://space-commander-meeting.spacecommander.workers.dev/online"

const (
	onlineEvery = time.Minute // the service is a free one: be modest
	onlineRows  = 5
)

// Player is someone who has the game open.
type Player struct {
	Name  string `json:"name"`
	Doing string `json:"doing"`
	Place string `json:"place"`
}

// Online is who plays right now. There may be more than are listed.
type Online struct {
	Count  int      `json:"count"`
	Pilots []Player `json:"pilots"`
}

var doings = map[string]string{
	"menu": "In the menu", "lobby": "In a lobby", "open": "In an open lobby", "ai": "Duel vs AI", "duel": "Duel",
	"race": "Race", "brawl": "Free for all", "mission": "On a mission", "low": "Low flying", "free": "Free flight", "watch": "Watching a match",
}

var placeName = regexp.MustCompile(`^[A-Z][A-Z0-9' -]{0,23}$`)

func (p Player) words() string {
	what, known := doings[p.Doing]
	if !known { // a newer game has more to do
		what = "Playing"
	}
	if p.Place == "" {
		return what
	}
	return what + ": " + p.Place
}

func fetchOnline(ctx context.Context) (*Online, error) {
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, "GET", onlineURL, nil)
	if err != nil {
		return nil, err
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("the service answered %s", resp.Status)
	}
	var said Online
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1<<16)).Decode(&said); err != nil || said.Pilots == nil {
		return nil, errors.New("the answer is damaged")
	}
	// Names come from other players: only what can be shown as one short line
	var fine []Player
	for _, p := range said.Pilots {
		name := strings.TrimSpace(strings.Map(func(r rune) rune {
			if !unicode.IsPrint(r) {
				return -1
			}
			return r
		}, p.Name))
		if r := []rune(name); len(r) > 16 {
			name = string(r[:16])
		}
		if name == "" {
			continue
		}
		if !placeName.MatchString(p.Place) {
			p.Place = ""
		}
		fine = append(fine, Player{name, p.Doing, p.Place})
	}
	said.Count = min(max(said.Count, len(fine)), 9999)
	said.Pilots = fine
	return &said, nil
}

// watch keeps the list fresh while the launcher is being looked at.
func (s *Stage) watch(ctx context.Context, looked func() bool) {
	var last time.Time
	for ctx.Err() == nil {
		if looked() && time.Since(last) >= onlineEvery {
			o, _ := fetchOnline(ctx) // without an answer nothing is shown
			s.mu.Lock()
			if (o == nil) != (s.online == nil) {
				s.onlineAt = s.now
			}
			s.online = o
			s.mu.Unlock()
			last = time.Now()
		}
		select {
		case <-ctx.Done():
		case <-time.After(500 * time.Millisecond):
		}
	}
}

// players draws the list in the upper right.
func (s *Stage) players(x, seen float64) {
	o := s.online
	if o == nil {
		return
	}
	seen *= smooth((s.now - s.onlineAt) / 0.5)
	const top, wide, row = 58.0, 264.0, 42.0
	shown := o.Pilots[:min(len(o.Pilots), onlineRows)]
	note := ""
	if more := o.Count - len(shown); more > 0 {
		note = fmt.Sprintf("and %d more", more)
	} else if o.Count == 0 {
		note = "Be the first one in"
	}
	tall := 50 + row*float64(len(shown))
	if note != "" {
		tall += 26
	}
	left := width - margin - wide + x
	s.box(Rect{left - slant*tall/2, top, wide, tall}, Op{Color: ink.fade(0.74 * seen), Lean: slant, Round: 4})
	at := func(y float64) float64 { return left + 22 - slant*y } // along the slanted side
	c := green
	if o.Count == 0 {
		c = dim
	}
	s.box(Rect{at(25), top + 21, 8, 8}, Op{Color: c.fade(0.55 * seen), Round: 4, Soft: 12, Add: true})
	s.box(Rect{at(25), top + 21, 8, 8}, Op{Color: c.fade(seen), Round: 4})
	head := fmt.Sprintf("%d ONLINE", o.Count)
	if o.Count == 0 {
		head = "NOBODY ONLINE"
	}
	s.write(headType, at(34)+19, top+34, white.fade(seen), head)
	y := 50.0
	for _, p := range shown {
		s.write(smallType, at(y+15), top+y+15, white.fade(seen), s.short(smallType, strings.ToUpper(p.Name), wide-44))
		s.write(tinyType, at(y+31), top+y+31, ice.fade(seen), s.short(tinyType, strings.ToUpper(p.words()), wide-44))
		y += row
	}
	s.write(tinyType, at(y+10), top+y+10, dim.fade(seen), note)
}

// short cuts words that are wider than there is room for.
func (s *Stage) short(t Type, words string, most float64) string {
	if s.letters.width(t, words) <= most {
		return words
	}
	r := []rune(words)
	for len(r) > 1 && s.letters.width(t, string(r)+"...") > most {
		r = r[:len(r)-1]
	}
	return string(r) + "..."
}
