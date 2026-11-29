package event

import (
	"errors"
	"strings"
	"testing"
)

// The size limit is inclusive: exactly 1 MiB is accepted, one byte more is rejected.
func TestValidateSizeLimitIsInclusive(t *testing.T) {
	v, _ := NewSchemaValidator("")
	base := `{"source":"a","type":"b","raw":{"p":""}}`
	pad := strings.Repeat("x", (1<<20)-len(base))
	exact := strings.Replace(base, `"p":""`, `"p":"`+pad+`"`, 1)
	if len(exact) != 1<<20 {
		t.Fatalf("test setup: %d bytes", len(exact))
	}
	if _, err := v.Validate([]byte(exact)); err != nil {
		t.Fatalf("exactly 1 MiB rejected: %v", err)
	}
	if _, err := v.Validate([]byte(exact + " ")); !errors.Is(err, ErrInvalid) {
		t.Fatal("1 MiB + 1 byte accepted")
	}
	if _, err := v.Validate(nil); !errors.Is(err, ErrInvalid) {
		t.Fatal("empty body accepted")
	}
}
