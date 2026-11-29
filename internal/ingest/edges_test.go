package ingest

import (
	"context"
	"testing"
	"time"

	"github.com/Fhionnghaile/aegis-gateway/internal/event"
	"github.com/Fhionnghaile/aegis-gateway/internal/metrics"
	"github.com/Fhionnghaile/aegis-gateway/internal/publish"
)

// Edge cases aimed at mutation-testing survivors (28 Nov 2026).

func TestQueueCapacityClampedToOne(t *testing.T) {
	q := NewQueue(0)
	if q.Cap() != 1 || q.Enqueue(event.Event{}) != nil || q.Enqueue(event.Event{}) != ErrFull {
		t.Fatal("capacity 0 must behave as 1")
	}
	if q.Len() != 1 {
		t.Fatalf("len %d", q.Len())
	}
}

// Zero workers is clamped to one, so events are still published (not stranded in the queue).
func TestPoolWithZeroWorkersStillPublishes(t *testing.T) {
	q := NewQueue(10)
	pub := &publish.MemoryPublisher{}
	m := &metrics.Metrics{}
	p := NewPool(q, pub, 0, m)
	p.Start(context.Background())
	for i := 0; i < 3; i++ {
		_ = q.Enqueue(event.Event{})
	}
	deadline := time.Now().Add(2 * time.Second)
	for pub.Count() < 3 && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	p.Stop()
	if pub.Count() != 3 || m.Published.Load() != 3 {
		t.Fatalf("published %d (metric %d), want 3", pub.Count(), m.Published.Load())
	}
}
