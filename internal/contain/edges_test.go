package contain

import (
	"strings"
	"testing"
	"time"
)

// Edge cases aimed at mutation-testing survivors (28 Nov 2026).

func TestValidKeyLengthLimit(t *testing.T) {
	ok := "source:" + strings.Repeat("a", 256-len("source:"))
	if !ValidKey(ok) || ValidKey(ok+"a") {
		t.Fatal("key length limit is 256 characters, inclusive")
	}
}

func TestNewGuardClampsThresholdToOne(t *testing.T) {
	c := newClock()
	b := NewBlocklist()
	b.Now = c.now
	g := NewGuard(b, 0, time.Second, time.Minute)
	if g.Threshold != 1 || !g.Bad("10.0.0.1") || !b.Blocked("ip:10.0.0.1") {
		t.Fatal("threshold 0 must behave as 1: the first bad request blocks")
	}
	if g.Bad("") {
		t.Fatal("an empty client address must never be blocked")
	}
}

// A bad request exactly Window old still counts; one a nanosecond older does not.
func TestGuardWindowEdgeIsInclusive(t *testing.T) {
	c := newClock()
	b := NewBlocklist()
	b.Now = c.now
	g := NewGuard(b, 2, 10*time.Second, time.Minute)
	g.Bad("a")
	c.add(10 * time.Second)
	if !g.Bad("a") {
		t.Fatal("hit exactly one window old should still count")
	}
	g.Bad("b")
	c.add(10*time.Second + time.Nanosecond)
	if g.Bad("b") {
		t.Fatal("hit older than the window must not count")
	}
}
