#!/usr/bin/env bash
# SnapGrid Blood CLI integration test + real-catalog speed/parity run.
# Builds the CLI, exercises a temp fixture storage under /tmp, then compares
# `snapgrid search` against the Node `snap` reference on the real catalog.
# Read-only against $HOME/.config/SnapGrid/storage; never edits it.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BIN="$ROOT/target/snapgrid"
REAL_STORAGE="$HOME/.config/SnapGrid/storage"
SNAP_CLI="$HOME/dev/snap-catalog/bin/snap"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "PASS $1"; }
fail() { FAIL=$((FAIL + 1)); echo "FAIL $1"; }

# ---------------------------------------------------------------- build
echo "== build =="
if (cd "$ROOT" && PATH="$HOME/.blood/bin:$PATH" blood build snapgrid.cli.main -o target/snapgrid); then
  if [ -x "$BIN" ]; then
    pass "build produced $BIN"
  else
    fail "build completed but $BIN is missing or not executable"
  fi
else
  fail "blood build snapgrid.cli.main -o target/snapgrid failed"
fi

if [ ! -x "$BIN" ]; then
  echo "RESULT PASS=$PASS FAIL=$FAIL (no binary; aborting assertions)"
  exit 1
fi

# ---------------------------------------------------------------- fixture
TMP="$(mktemp -d /tmp/snapgrid-integration.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
FIX="$TMP/storage"
mkdir -p "$FIX/metadata" "$FIX/images" "$FIX/thumbnails"

REAL_META="$REAL_STORAGE/metadata"
REAL_IMAGES="$REAL_STORAGE/images"
REAL_THUMBS="$REAL_STORAGE/thumbnails"

# Copy 2 real metadata files (read-only) when readable.
REAL_COPIED=0
REAL_IDS=()
if [ -d "$REAL_META" ]; then
  while IFS= read -r mf; do
    [ -n "$mf" ] || continue
    [ "$REAL_COPIED" -lt 2 ] || break
    id="$(jq -r '.id // empty' "$mf" 2>/dev/null)"
    [ -n "$id" ] || id="$(basename "$mf" .json)"
    if cp "$mf" "$FIX/metadata/$id.json" 2>/dev/null; then
      REAL_COPIED=$((REAL_COPIED + 1))
      REAL_IDS+=("$id")
      # copy matching image/thumbnail if available
      for ext in png mp4; do
        if [ -r "$REAL_IMAGES/$id.$ext" ]; then
          cp "$REAL_IMAGES/$id.$ext" "$FIX/images/$id.$ext" 2>/dev/null || true
          break
        fi
      done
      if [ -r "$REAL_THUMBS/$id.jpg" ]; then
        cp "$REAL_THUMBS/$id.jpg" "$FIX/thumbnails/$id.jpg" 2>/dev/null || true
      fi
    fi
  done < <(find "$REAL_META" -maxdepth 1 -type f -name '*.json' -readable 2>/dev/null | sort)
fi
if [ -r "$REAL_STORAGE/spaces.json" ]; then
  cp "$REAL_STORAGE/spaces.json" "$FIX/spaces.json" 2>/dev/null || true
  # keep fixture space-independent: an explicit empty list is safest
  printf '[]\n' > "$FIX/spaces.json"
else
  printf '[]\n' > "$FIX/spaces.json"
fi

# Minimal 1x1 PNG + JPEG fallbacks for items with no real media.
B64_PNG='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl2ZQAAAABJRU5ErkJggg=='
B64_JPG='/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AVN//2Q=='
make_png() { printf '%s' "$B64_PNG" | base64 -d > "$1"; }
make_jpg() { printf '%s' "$B64_JPG" | base64 -d > "$1"; }

# Synthesize 2 metadata items (guaranteed titles/patterns/media).
SYN1="img_1899999999000_aaaa11"
SYN2="img_1899999998000_bbbb22"
cat > "$FIX/metadata/$SYN1.json" <<EOF
{
  "id": "$SYN1",
  "type": "image",
  "width": 1,
  "height": 1,
  "createdAt": "2026-01-02T10:00:00.000Z",
  "title": "Zebrafinch Pricing Dashboard",
  "filePath": "$FIX/images/$SYN1.png",
  "spaceId": null,
  "imageContext": "Synthetic integration fixture for pricing layout",
  "imageSummary": "A synthetic dashboard used only by the integration test.",
  "patterns": [{"name": "zebrafinch-tag", "confidence": 0.91}, {"name": "pricing", "confidence": 0.8}]
}
EOF
cat > "$FIX/metadata/$SYN2.json" <<EOF
{
  "id": "$SYN2",
  "type": "image",
  "width": 1,
  "height": 1,
  "createdAt": "2026-01-01T10:00:00.000Z",
  "title": "Quarterly Budget Notes",
  "filePath": "$FIX/images/$SYN2.png",
  "spaceId": null,
  "imageContext": "Synthetic budget notes fixture",
  "imageSummary": "A synthetic notes screenshot used only by the integration test.",
  "patterns": [{"name": "fixture-notes", "confidence": 0.75}]
}
EOF

# Ensure every fixture metadata item has an image (and thumbnail).
for mf in "$FIX"/metadata/*.json; do
  id="$(jq -r '.id // empty' "$mf" 2>/dev/null)"
  [ -n "$id" ] || id="$(basename "$mf" .json)"
  if [ ! -s "$FIX/images/$id.png" ] && [ ! -s "$FIX/images/$id.mp4" ]; then
    make_png "$FIX/images/$id.png"
  fi
  if [ ! -s "$FIX/thumbnails/$id.jpg" ]; then
    make_jpg "$FIX/thumbnails/$id.jpg"
  fi
done
make_png "$FIX/images/$SYN1.png"
make_jpg "$FIX/thumbnails/$SYN1.jpg"
make_png "$FIX/images/$SYN2.png"
make_jpg "$FIX/thumbnails/$SYN2.jpg"

COUNT_META="$(find "$FIX/metadata" -maxdepth 1 -type f -name '*.json' | wc -l | tr -d ' ')"
echo "fixture: $FIX ($COUNT_META metadata files, $REAL_COPIED real)"
if [ "$COUNT_META" -ne 4 ]; then
  fail "fixture has $COUNT_META metadata files (expected 4)"
else
  pass "fixture has 4 metadata files"
fi

SG() { "$BIN" --storage "$FIX" "$@"; }

# ---------------------------------------------------------------- assertions
echo "== fixture assertions =="

# 1. stats --json valid JSON
if SG stats --json > "$TMP/stats.json" 2> "$TMP/stats.err" && jq -e . "$TMP/stats.json" >/dev/null 2>&1; then
  pass "stats --json is valid JSON"
else
  fail "stats --json is valid JSON ($(head -c 200 "$TMP/stats.err" 2>/dev/null))"
fi

# 2. search finds item by title word
if SG search Zebrafinch --json > "$TMP/search.json" 2> "$TMP/search.err" \
   && jq -e --arg id "$SYN1" '[.results[].id] | index($id) != null' "$TMP/search.json" >/dev/null 2>&1; then
  pass "search Zebrafinch finds $SYN1"
else
  fail "search Zebrafinch finds $SYN1 ($(head -c 200 "$TMP/search.err" 2>/dev/null))"
fi

# 3. --json count matches result length
if [ -s "$TMP/search.json" ] && jq -e '.count == (.results | length)' "$TMP/search.json" >/dev/null 2>&1; then
  pass "search --json count matches results length"
else
  fail "search --json count matches results length"
fi

# 4. list --limit 1 --json returns count 1
if SG list --limit 1 --json > "$TMP/list.json" 2> "$TMP/list.err" \
   && jq -e '.count == 1 and (.items | length) == 1' "$TMP/list.json" >/dev/null 2>&1; then
  pass "list --limit 1 --json returns count 1"
else
  fail "list --limit 1 --json returns count 1 ($(head -c 200 "$TMP/list.err" 2>/dev/null))"
fi

# 5. path prints an existing file path
P="$(SG path "$SYN1" 2> "$TMP/path.err" | head -n 1)"
if [ -n "$P" ] && [ -f "$P" ]; then
  pass "path $SYN1 prints existing file ($P)"
else
  fail "path $SYN1 prints existing file (got '$P')"
fi

# 6. show --json | jq -e .id
if SG show "$SYN1" --json 2> "$TMP/show.err" | jq -e --arg id "$SYN1" '.id == $id' >/dev/null 2>&1; then
  pass "show $SYN1 --json has .id"
else
  fail "show $SYN1 --json has .id"
fi

# 7. unknown id exits 1
SG show "no_such_id_zzz999" --json > /dev/null 2> "$TMP/unknown.err"
RC=$?
if [ "$RC" -eq 1 ]; then
  pass "unknown id exits 1"
else
  fail "unknown id exits 1 (exit=$RC)"
fi

# 8. tags --json totalTags > 0
if SG tags --json 2> "$TMP/tags.err" | jq -e '.totalTags > 0' >/dev/null 2>&1; then
  pass "tags --json has totalTags > 0"
else
  fail "tags --json has totalTags > 0"
fi

# 9. mcp initialize + tools/call search_catalog
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"integration","version":"1.0"}}}'
CALL='{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"search_catalog","arguments":{"query":"Zebrafinch","limit":5}}}'
printf '%s\n%s\n' "$INIT" "$CALL" | SNAP_STORAGE="$FIX" timeout 10 "$BIN" mcp > "$TMP/mcp.out" 2> "$TMP/mcp.err"
MCP_RC=$?
if [ "$MCP_RC" -eq 0 ] && jq -s -e '
    ([.[] | select(.id == 1)] | length) >= 1
    and ([.[] | select(.id == 1)][0].result.capabilities != null)
    and ([.[] | select(.id == 2)] | length) >= 1
    and ([.[] | select(.id == 2)][0].result.structuredContent.count) > 0
    and ([.[] | select(.id == 2)][0].result.structuredContent.results | length) > 0
  ' "$TMP/mcp.out" >/dev/null 2>&1; then
  pass "mcp initialize + tools/call search_catalog"
else
  fail "mcp initialize + tools/call search_catalog (exit=$MCP_RC, $(head -c 200 "$TMP/mcp.err" 2>/dev/null))"
fi

# 10. scan --json valid
if SG scan --json > "$TMP/scan.json" 2> "$TMP/scan.err" && jq -e . "$TMP/scan.json" >/dev/null 2>&1; then
  pass "scan --json is valid JSON"
else
  fail "scan --json is valid JSON ($(head -c 200 "$TMP/scan.err" 2>/dev/null))"
fi

# spaces: create, assign, filter, list counts, rm clears
$BIN spaces add pricing-ui "Pricing UI" --storage "$FIX" >/dev/null 2>"$TMP/sp1.err"
if $BIN spaces assign pricing-ui img_1899999999000_aaaa11 --storage "$FIX" >/dev/null 2>"$TMP/sp2.err"; then
  pass "spaces assign item to space"
else
  fail "spaces assign item to space ($(head -c 200 "$TMP/sp2.err"))"
fi
if $BIN list --space pricing-ui --json --storage "$FIX" 2>/dev/null | jq -e '.count == 1 and (.items[0].id == "img_1899999999000_aaaa11") and .space == "pricing-ui"' >/dev/null; then
  pass "list --space returns the assigned item"
else
  fail "list --space returns the assigned item"
fi
if $BIN spaces list --storage "$FIX" 2>/dev/null | jq -e '.spaces[0].id == "pricing-ui" and .spaces[0].count == 1 and .uncategorized == 3' >/dev/null; then
  pass "spaces list has counts"
else
  fail "spaces list has counts"
fi
if $BIN search "space:pricing-ui" --limit 5 --json --storage "$FIX" 2>/dev/null | jq -e '.count == 1' >/dev/null; then
  pass "search space: operator"
else
  fail "search space: operator"
fi
$BIN spaces rm pricing-ui --storage "$FIX" >/dev/null 2>&1
if $BIN list --space none --json --storage "$FIX" 2>/dev/null | jq -e '.count == 4' >/dev/null; then
  pass "spaces rm clears spaceId on items"
else
  fail "spaces rm clears spaceId on items"
fi

# ---------------------------------------------------------------- real catalog
echo "== real catalog speed + parity =="
if [ -d "$REAL_STORAGE/metadata" ] && [ -f "$SNAP_CLI" ]; then
  now_ms() { echo $(( $(date +%s%N) / 1000000 )); }

  T0="$(now_ms)"
  "$BIN" search "dark pricing" --json --storage "$REAL_STORAGE" > "$TMP/blood-search.json" 2> "$TMP/blood-search.err"
  BLOOD_RC=$?
  T1="$(now_ms)"
  BLOOD_MS=$((T1 - T0))

  T2="$(now_ms)"
  node "$SNAP_CLI" search "dark pricing" --json > "$TMP/node-search.json" 2> "$TMP/node-search.err"
  NODE_RC=$?
  T3="$(now_ms)"
  NODE_MS=$((T3 - T2))

  echo "TIMING blood=${BLOOD_MS}ms node=${NODE_MS}ms (query: dark pricing)"

  if [ "$BLOOD_RC" -ne 0 ]; then
    fail "blood search on real catalog exited $BLOOD_RC ($(head -c 200 "$TMP/blood-search.err" 2>/dev/null))"
  else
    pass "blood search on real catalog exits 0"
  fi
  if [ "$NODE_RC" -ne 0 ]; then
    fail "node snap search on real catalog exited $NODE_RC ($(head -c 200 "$TMP/node-search.err" 2>/dev/null))"
  else
    pass "node snap search on real catalog exits 0"
  fi

  if [ "$BLOOD_RC" -eq 0 ] && [ "$NODE_RC" -eq 0 ]; then
    if node "$SCRIPT_DIR/parity.mjs" "$TMP/blood-search.json" "$TMP/node-search.json"; then
      pass "real catalog search parity (first 10 ids)"
    else
      fail "real catalog search parity (first 10 ids)"
    fi
  fi
else
  echo "SKIP real catalog parity (storage or snap CLI missing)"
fi

echo "RESULT PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
