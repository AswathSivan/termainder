#!/usr/bin/env bats
# The shipped sounds: present, valid audio, audible, not clipping, and distinct.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  SOUNDS="$ROOT/assets/sounds"
  EVENTS="done fail attention"
}

# peak <file>: the loudest sample (0 to 32767), from a 16-bit WAV copy of the sound.
peak() {
  afconvert -f WAVE -d LEI16 "$1" "$BATS_TEST_TMPDIR/p.wav"
  python3 -I -c 'import sys,wave,struct
w=wave.open(sys.argv[1]); n=w.getnframes()
print(max(abs(x) for x in struct.unpack("<%dh"%n, w.readframes(n))))' "$BATS_TEST_TMPDIR/p.wav"
}

@test "all three sounds exist" {
  for e in $EVENTS; do [ -f "$SOUNDS/termainder-$e.aiff" ] || { echo "missing: $e"; return 1; }; done
}

@test "each sound is a valid AIFF" {
  for e in $EVENTS; do
    afinfo "$SOUNDS/termainder-$e.aiff" | grep -q 'File type ID:   AIFF' || { echo "not AIFF: $e"; return 1; }
  done
}

@test "each sound is short: between 0.3 and 1.5 seconds" {
  for e in $EVENTS; do
    d="$(afinfo "$SOUNDS/termainder-$e.aiff" | awk '/estimated duration/{print $3}')"
    awk -v d="$d" 'BEGIN{exit !(d>=0.3 && d<=1.5)}' || { echo "$e is $d s"; return 1; }
  done
}

@test "each sound is audible but never clips" {
  for e in $EVENTS; do
    p="$(peak "$SOUNDS/termainder-$e.aiff")"
    [ "$p" -gt 8000 ] && [ "$p" -lt 30000 ] || { echo "$e peak is $p"; return 1; }
  done
}

@test "the three sounds are different from each other" {
  sum() { cksum < "$SOUNDS/termainder-$1.aiff"; }
  [ -n "$(sum done)" ] && [ -n "$(sum fail)" ] && [ -n "$(sum attention)" ]
  [ "$(sum done)" != "$(sum fail)" ]
  [ "$(sum done)" != "$(sum attention)" ]
  [ "$(sum fail)" != "$(sum attention)" ]
}
