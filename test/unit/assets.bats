#!/usr/bin/env bats
# The brand assets: well-formed, safe to embed, and the right shape.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  ASSETS="$ROOT/assets"
}

@test "the expected assets exist" {
  for f in logo.svg logo-dark.svg menubar-template.svg social-preview.svg social-preview.png; do
    [ -f "$ASSETS/$f" ] || { echo "missing: $f"; return 1; }
  done
}

@test "every SVG is well-formed XML" {
  compgen -G "$ASSETS/*.svg" >/dev/null
  for f in "$ASSETS"/*.svg; do
    xmllint --noout "$f" || { echo "malformed: $f"; return 1; }
  done
}

@test "every SVG has a viewBox" {
  compgen -G "$ASSETS/*.svg" >/dev/null
  for f in "$ASSETS"/*.svg; do
    grep -q 'viewBox="' "$f" || { echo "no viewBox: $f"; return 1; }
  done
}

@test "the logos have an accessible title" {
  for f in logo.svg logo-dark.svg; do
    grep -q '<title' "$ASSETS/$f" || { echo "no title: $f"; return 1; }
  done
}

@test "no SVG contains scripts, event handlers or external references" {
  compgen -G "$ASSETS/*.svg" >/dev/null
  for f in "$ASSETS"/*.svg; do
    if grep -Eiq '<script|<foreignObject|<image|<use[^>]*href|\son[a-z]+=|https?://[^"]*\.(svg|png|jpg|js|css)' "$f"; then
      echo "unsafe content in $f"; return 1
    fi
  done
}

@test "the menu bar template uses a single color" {
  colors="$(grep -Eo '(stroke|fill)="#[0-9a-fA-F]{3,6}"' "$ASSETS/menubar-template.svg" | sed 's/.*="//; s/"//' | tr 'A-F' 'a-f' | sort -u)"
  [ "$(printf '%s\n' "$colors" | grep -c .)" -eq 1 ]
}

@test "the social preview is 1280 by 640" {
  [ "$(sips -g pixelWidth "$ASSETS/social-preview.png" | awk '/pixelWidth/{print $2}')" -eq 1280 ]
  [ "$(sips -g pixelHeight "$ASSETS/social-preview.png" | awk '/pixelHeight/{print $2}')" -eq 640 ]
}

@test "the social preview stays under GitHub's 1 MB limit" {
  [ "$(stat -f %z "$ASSETS/social-preview.png")" -lt 1000000 ]
}
