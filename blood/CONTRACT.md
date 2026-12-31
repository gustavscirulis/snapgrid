# SnapGrid Blood rewrite — shared contract (READ FIRST)

Goal: replace the slow Electron SnapGrid with a fast native **Blood** app over the same on-disk
storage. All code is Blood 0.0.28 at `/home/semihmutlu/dev/snapgrid/blood`. The old Electron app
stays untouched (reference only).

## Blood quick facts (do not invent syntax)

- Compiler: `export PATH="$HOME/.blood/bin:$PATH"`; run from `/home/semihmutlu/dev/snapgrid/blood`.
- Read: `blood guide std`, `blood guide language`, `blood guide traps`, `blood guide testing`,
  `blood guide effects`, `blood guide ui`, and `/home/semihmutlu/.blood/toolchains/v0.0.28/share/skill/SKILL.md`.
- No `let mut` (locals are mutable). No `;`. No imports (`p.thing` or bare prelude names).
  `pub`/`priv` on every item. `s.len()`. `if x is .Some(v)`. Calls: `f(mut x)`, `f(move x)`.
  Failures: `fn f() -> T needs { S } fails { E }`; `?`; `catch { E { .. } => v }`.
  Strings: `"$x ${e}"`; `std.text.join`; `std.bytes.Bytes` for building text.
- `@derive(std.Json)` works on structs (field `r#type` encodes as `"type"`). Missing fields with
  defaults decode to the default. `std.json.encode(v)`; `std.json.decode<T>(s) fails { std.json.Bad }`.
- `std.sys.Fs` (needs `{ std.sys.Fs }`): `read_text`, `write`, `write_atomic(path, bytes)`,
  `list(dir)->Vec<DirEntry>`, `exists`, `make_dir_all`, `rename`, `remove`, `remove_tree`,
  `copy_file`, `stat`. `std.sys.Env.var(key)->Option<str>`, `std.sys.Process.run(cmd)`,
  `std.sys.Stdio.write_out([u8]) / eprintln(str)`.
- Closure bodies use `{ x => ... }`; `match` on `str` with `|`. `if`/`match` are expressions.
- Examples in the wild: `~/dev/BloodDB/src/*.blood`, `~/dev/bloodshot/src/**/*.blood`.
- Cached pkg sources (read-only reference):
  - ui: `~/.cache/blood/v1/pkgs/7cda25d0f2e611193ac7998adc1b53ac2fc0fe71621ee56f2705c575b18e3605/`
  - http: `~/.cache/blood/v1/pkgs/f5ffc6d8b65db77945d09d02f06f6831aa0c194062d2b468979c3ae94b0bf827/`

## Golden rules for every agent

1. **Own only your files** (list in your task). Never edit another module, `core/src/model.blood`,
   `core/src/jsonout.blood`, `workspace.blood`, or any package.blood (unless your task says so).
2. **Frozen signatures.** The public `pub fn` signatures already in the stub files are the contract.
   Keep names, parameter types, return types, `needs`, and `fails` exactly. If one truly cannot work,
   report it; do not change it or edit callers.
3. Check only your files: `blood check <your files>` (others may be mid-edit; ignore diagnostics
   that point at files you do not own). Tests: `blood test <your *_tests.blood>`.
   Do not run `blood build` or the whole workspace test suite.
4. No invented language features, no Python, no Node at runtime. Blood only; external tools only
   where the contract names them (`tesseract`, `magick`, `xdg-open`).
5. Report at the end, max 6 lines: files written, what works, `blood check`/`blood test` result,
   signatures you could not keep (if any).

## Data on disk (real user catalog)

Storage dir: env `SNAP_STORAGE` else `$HOME/.config/SnapGrid/storage` (3838 items today).

```
<storage>/metadata/<id>.json   one JSON object per item (see Meta)
<storage>/images/<id>.png      images (or <id>.mp4 for video; id starts with "vid_")
<storage>/thumbnails/<id>.jpg  JPEG thumbnails
<storage>/spaces.json          [] | [{id,name}] | {id: name}
<storage>/queue/               queue dir (ignore)
```

Real metadata keys: `id,type,width,height,createdAt,title,filePath,spaceId,imageContext,
imageSummary,patterns,taggedBy,taggedAt,tagModel,tagOcrEngine,tagOcrChars,tagDominantColors`
(plus new optional `ocrText`). Unknown keys in a file MUST survive a metadata update
(`meta_patch`).

Node `snap` CLI parity reference: `~/dev/snap-catalog/AGENTS.md`, `~/dev/snap-catalog/lib/catalog.mjs`.

## Packages

- `core/` — package `snapgrid`, library, `namespace snapgrid` in every file.
- `cli/` — package `snapgrid-cli`, `namespace snapgrid.cli`, entry `snapgrid.cli.main`.
- `gui/` — package `snapgrid-gui`, `namespace snapgrid.gui`, entry `snapgrid.gui.main`, uses `pkg/ui`
  (native desktop window, Linux needs Clang 19+ and wgpu-native; build env in `scripts/`).

Already written (do NOT edit): `core/src/model.blood`, `core/src/jsonout.blood`.
Read them: `Meta`, `Pattern`, `Space`, `Hit`, `Catalog`, `TAGGER_ID`, `Meta.is_video`,
`Meta.display_title`, `lower_ascii`, `find_index`, and JSON builders `json_str`, `item_json`,
`items_json`, `search_json`, `media_path_of`, `thumb_path_of`.

## Module contracts (stubs already compile)

### core/src/storage.blood (`namespace snapgrid`)
- `storage_resolve() -> str needs { std.sys.Env }` — `SNAP_STORAGE` > `$HOME/.config/SnapGrid/storage`; no trailing slash.
- `catalog_load(dir) -> Catalog needs { std.sys.Fs }` — read all `metadata/*.json`; skip corrupt
  files (eprintln warning; record in `errors`); spaces via `spaces_load`; sort items recent-first
  (`createdAt` desc, then `id` desc). Missing dirs => empty catalog, never fail.
- `meta_path(dir, id) -> str`, `media_path(dir, id, is_video) -> str`, `thumb_path(dir, id) -> str`.
- `meta_read(dir, id) -> Meta needs { std.sys.Fs } fails { std.sys.IoError, std.json.Bad, NotFound }`
  (strip trailing `.json`; fallback id = filename stem; the file's `id` may be missing).
- `meta_write(dir, m) -> bool needs { std.sys.Fs }` — atomic `write_atomic`, `std.json.encode(m)`,
  creates `metadata/` dir if needed. Never fails (false on error).
- `meta_patch(dir, id, fields_json) -> bool needs { std.sys.Fs }` — parse existing file as
  `std.json.Value`, merge the TOP-LEVEL keys of the JSON object `fields_json` (replace existing
  key, add new keys, keep every unknown key), atomic write. False on parse/IO error.
- `spaces_load(dir) -> Vec<Space> needs { std.sys.Fs }` — handle `[]`, `[{id,name}]`,
  `{id:name}` map, and `{spaces:[{id,name}]}`; corrupt/missing => `[]`.
- `spaces_save(dir, spaces) -> bool needs { std.sys.Fs }` — write `[{"id":..,"name":..}]` atomically.

### core/src/search.blood (`namespace snapgrid`)
- `SearchOptions { or_mode, limit = 20, tag }`. `search(items, query, opts) -> Vec<Hit>`.
  Parity with `searchCatalog` in `~/dev/snap-catalog/lib/catalog.mjs`:
  lowercase query, whitespace tokens; AND default / OR with `or_mode`. Fields: title,
  pattern names, imageContext, imageSummary, misc = `id type spaceId`. Score per token:
  occ(title)*10 + occ(pattern)*8 + exact-pattern-name 6 per matching pattern + confidence*2 per
  matching pattern + occ(context)*5 + occ(summary)*3 + occ(misc)*1. Multi-token phrase bonus:
  title +20, patterns +15, context +10, summary +5. Ties: createdAt desc as string, then id desc.
  Empty query => first `limit` items in catalog order, score 0. `opts.tag` filters by exact
  case-insensitive pattern name. Extra query operators (document them in file docs):
  `tag:<name>` adds a tag filter; `-<word>` excludes items containing word; `type:<image|video>`.
  Also search `ocrText` when present (weight: context 5 bracket, e.g. 4*occ). Limit capped 100.
- `list_by_tag(items, tag, offset, limit) -> Vec<Hit>` — recent-first catalog order preserved,
  score 0, optional case-insensitive exact tag filter, slice `offset..offset+limit`.
- `count_by_tag(items, tag) -> u64`.

### core/src/stats.blood (`namespace snapgrid`)
- `tag_counts(items) -> Vec<TagCount>` — name, count, avg_confidence (rounded to 3 decimals,
  `.None` when no numeric confidence); sorted count desc, name asc.
- `tags_json(items) -> str` — `{"totalTags":N,"tags":[{"name":..,"count":..,"avgConfidence":..|null}]}`.
- `stats_json(storage, items, spaces) -> str` — exactly Node `getStats` shape:
  `{"storage":..,"total":..,"tagged":..,"untagged":..,"distinctTags":..,"dateRange":{"earliest":..|null,"latest":..|null},"byType":{"image":N,..},"spaces":[{"spaceId":..|null,"name":..|null,"count":..}],"knownSpaces":[{"id":..,"name":..}]}`.
  tagged = items with >= 1 pattern; dates filter non-empty createdAt, sort, first/last; spaces
  by count desc.
- `stats_print(storage, items, spaces) -> str` — short human text (counts, tagged, date range, tags).

### core/src/trash.blood (`namespace snapgrid`)
Trash lives in `<storage>/.trash/{images,metadata,thumbnails}`.
- `trash_item(dir, id) -> bool` — move `images/<id>.png|.mp4`, `metadata/<id>.json`,
  `thumbnails/<id>.jpg` into `.trash/<kind>/` (create dirs); true if metadata moved.
- `restore_item(dir, id) -> bool` — reverse move; true if metadata restored.
- `list_trash(dir) -> Vec<Meta>` — read `.trash/metadata/*.json` (corrupt skipped), recent-first.
- `empty_trash(dir) -> u64` — delete `.trash` contents, return count of removed metadata files.

### core/src/dupes.blood (`namespace snapgrid`)
- `find_dupes(dir) -> Vec<DupGroup>` — BLAKE3 (`std.hash.blake3` via `std.sys.Fs.read`) of each
  media file in `images/`; groups with >= 2 files: `hash` hex lower, `ids` sorted, `size_bytes`
  of one file, `wasted_bytes = size*(n-1)`. Sort by wasted desc.
- `dupes_json(groups) -> str` — `{"groups":N,"wastedBytes":..,"items":[{"hash":..,"ids":[..],"sizeBytes":..,"wastedBytes":..}]}`.

### core/src/ocr.blood (`namespace snapgrid`)
- `ocr_text(path) -> str needs { std.sys.Process }` — `tesseract <path> stdout -l eng --psm 3`;
  if that fails/empty fall back to `magick <path> txt:-` (strip non-text lines roughly); never fails
  (empty string on error). Trim result; cap 8000 bytes.
- `dominant_colors(path, count) -> Vec<str> needs { std.sys.Process }` — ImageMagick
  `magick <path> -resize 64x64! -colors <count> -format %c histogram:info:-`, parse `#rrggbb`
  top-first; `[]` on failure.
- `image_dimensions(path) -> Option<(u64,u64)> needs { std.sys.Process }` —
  `magick identify -format "%w %h" <path>`.
Command builder: `std.sys.command("prog")` + args — check `std.sys.Command` methods in `std.sig`
(`blood map --sig 'std.sys.Command*'`).

### core/src/thumbs.blood (`namespace snapgrid`)
- `has_thumbnail(dir, id) -> bool`, `missing_thumbnails(dir) -> Vec<str>` (ids of image items without
  `thumbnails/<id>.jpg`), `ensure_thumbnail(dir, m) -> bool` (skip videos; source =
  `media_path_of`; run `magick <src> -resize 800x> -quality 90 jpeg:<dest>`; true if file exists
  now), `generate_missing(dir, limit) -> ThumbReport` (`limit == 0` means all; count generated /
  failed / skipped).

### core/src/keys.blood (`namespace snapgrid`)
- `resolve_api_key(provider) -> Option<str> needs { std.sys.Env, std.sys.Fs }` — provider in
  `deepseek|openai|claude|gemini|openrouter`; env names: `DEEPSEEK_API_KEY`, `OPENAI_API_KEY`,
  `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`; else JSON object in
  `$HOME/.config/SnapGrid/keys.json` `{"deepseek":"..."}`. Trim whitespace; empty => `.None`.
- `redact(s) -> str` — keep first 4 + last 4 chars, middle `…` (or `(unset)` if empty).

### core/src/export.blood (`namespace snapgrid`)
- `export_jsonl(storage, items, out_path) -> u64 needs { std.sys.Fs }` — write one
  `item_json(storage, m, .None)` per line to `out_path` (`"-"` => stdout needs Stdio: NOT supported,
  caller handles); returns count.
- `import_file(dir, path, space) -> Option<Meta> needs { std.sys.Fs, std.sys.Process, std.sys.Clock, std.sys.Random }`
  — copy `path` to `images/<id>.<png|mp4>` (video if extension mp4/mov/webm, id prefix `vid_`),
  id = `img_<millis>_<6 hex>` / `vid_<millis>_<6 hex>`; probe width/height with `magick identify`
  (0 on failure); `createdAt` UTC ISO-8601 `YYYY-MM-DDTHH:MM:SS.000Z`; write metadata atomically
  with `id,type,width,height,createdAt,title:"" ,filePath,spaceId:<space or null>,imageContext:"",
  imageSummary:"",patterns:[]`; then `thumbs::ensure_thumbnail`. Return the Meta.

### core/src/tagger.blood (`namespace snapgrid`)
- `TagResult` (@derive std.Json): `title, imageContext, imageSummary, patterns`.
- `parse_model_content(content) -> Option<TagResult>` — decode strict JSON; clamp title to 80
  chars, context 240, summary 600; keep up to 8 patterns with kebab-case lowercase names and
  confidence rounded to 2 decimals in 0.0..=1.0; missing title => "Untitled screenshot".
- `build_prompt(meta, ocr, colors) -> str` — plain text description block: dimensions, filename,
  createdAt, dominant colors, OCR text (cap 4000 chars), existing title; ask for STRICT JSON
  `{"title","imageContext","imageSummary","patterns":[{"name","confidence"}]}` with the rules from
  `scripts/tag-screenshots.mjs` (SPEC: in repo `scripts/tag-screenshots.mjs` lines ~250-285).
- `tag_catalog(dir, api_key, opts) -> TagReport needs { std.sys.Fs, std.sys.Process }`:
  loads catalog, skips items with `taggedBy` unless `force`, respects `limit` (0=all), for each:
  OCR + colors (ocr.blood), POST `https://api.deepseek.com/chat/completions` **via `curl` through
  `std.sys.Process`** (no HTTP library; body JSON: model `opts.model` or `deepseek-chat`,
  messages [{role:"system",content:...},{role:"user",content: prompt}], `response_format:
  {"type":"json_object"}`, temperature 0.2). Keep the API key out of argv: write a 0600 curl
  config file (`header = "Authorization: Bearer <key>"` + `header = "Content-Type: application/json"`)
  and a body file under `<storage>/.tmp/` or `/tmp`, run `curl -sS -m 60 -K cfg -d @body
  https://api.deepseek.com/chat/completions`, parse the response (`choices[0].message.content`
  is a JSON string) with `parse_model_content`, delete temp files. On success `storage::meta_patch`
  fields: `title,imageContext,imageSummary,patterns,taggedBy=TAGGER_ID,taggedAt=<ISO8601>,
  tagModel,tagOcrEngine:"tesseract",tagOcrChars:<len>,tagDominantColors,ocrText:<ocr capped 2000>`;
  retry up to 3 with sleep 1s,2s,4s on non-2xx/parse fail; `dry_run` => OCR+prompt only, no
  network, count as skipped. Sequential is fine (ignore `concurrency`). Never print the API key.
  `TagReport.tokens_in/out` from `usage.prompt_tokens/completion_tokens` when present (else 0).
  No panics: every failure increments `failed`. Parse response with `std.json.Value.parse`.

### cli/src/serve.blood (`namespace snapgrid.cli`)
`serve_http(storage, port) -> u8 needs { std.sys.Fs, std.sys.Stdio }` — local read-only web UI
server on `127.0.0.1:<port>` using `pkg/http` (read the http README server section: cached path
above, lines 67-170; API `http.serve` / `http.serve_with`; the cli package manifest already has
`http` and `tls` deps and `main` provides `http.Client.Host, tls.Unaudited`, so server transports
are available). Endpoints (all GET):
`/` => `web::index_html()` text/html; `/api/search?q=&limit=&or=1&tag=` => search_json;
`/api/list?limit=&offset=&tag=` => list JSON; `/api/item/<id>` => item_json (404 `{"error":"not found"}`);
`/api/tags` => tags_json; `/api/stats` => stats_json; `/api/thumb/<id>` => bytes of
`thumbnails/<id>.jpg` (Content-Type image/jpeg, 404 if missing); `/api/image/<id>` => bytes of
the media file (image/png or video/mp4). Percent-decode `q` (`+` => space). Print
`snapgrid serve http://127.0.0.1:<port>/` to stderr at start. Keep it robust: handler errors =>
500, unknown path => 404. You may edit ONLY `cli/src/serve.blood` (not main).

### cli/src/query_cmds.blood (`namespace snapgrid.cli`)
`a` = args after the command name. All print to stdout (end with `\n`), return exit code.
- `cmd_search(a, storage)` — `snapgrid search <words...> [--limit N] [--or] [--tag NAME] [--json]`
  `--json` => `search_json(storage, query, items, hits)`; human => `id | title | score | imagePath`
  lines. Empty result exit 0.
- `cmd_list` — `[--tag] [--limit N] [--offset N] [--json]`; JSON:
  `{"count":<returned>,"items":[...],"offset":O,"limit":L,"tag":..|null}` (items via `items_json`
  wrapped in the object — build text with `std.json.encode`/`Bytes`).
- `cmd_show <id> [--json]` — item_json; not found => exit 1 (stderr `not found: <id>`).
- `cmd_path <id> [--json]` — prints ONLY the absolute imagePath (or `{"id":..,"path":..}` with
  `--json`); not found => exit 1.
- `cmd_tags [--json]` — tags_json, or `name  count  avg` lines.
- `cmd_stats [--json]` — stats_json, or stats_print.
`--storage DIR` is handled globally by main before dispatch (it passes `storage` in). Many
functions use `std.sys.Stdio.write_out(bytes)` — a `fn out(s: str)` helper in your file is fine.

### cli/src/action_cmds.blood (`namespace snapgrid.cli`)
- `cmd_tag(a, storage)` — (needs { std.sys.Fs, std.sys.Stdio, std.sys.Process, std.sys.Env }) `snapgrid tag [--limit N] [--force] [--dry-run] [--model M] [--json]`;
  key via `keys::resolve_api_key("deepseek")`; missing key => stderr message + exit 2; runs
  `tagger::tag_catalog`; prints one-line summary (or JSON `{"tagged":..,"skipped":..,"failed":..}`).
- `cmd_ocr(a, storage)` — `snapgrid ocr [--limit N] [--force] [--json]`; fills `ocrText` in
  metadata for items missing it (or all with `--force`) via `ocr::ocr_text` + `meta_patch`;
  summary `{"ocr":N,"failed":M,"skipped":K}`.
- `cmd_thumbs(a, storage)` — `snapgrid thumbs [--limit N] [--json]`; `thumbs::generate_missing`.
- `cmd_dupes(a, storage)` — `dupes_json` or human list.
- `cmd_trash(a, storage)` — subcommands `list [--json]`, `put <id>`, `restore <id>`, `empty`
  (empty prints count; destructive only with the `empty` word).
- `cmd_import(a, storage)` — `snapgrid import <path>... [--space ID]`; for each `export::import_file`;
  print `imported <id> -> <imagePath>`; exit 1 if any failed.
- `cmd_export(a, storage)` — `snapgrid export [--out FILE]`; default `-` writes JSONL to stdout
  (loop `item_json` lines, do NOT call export_jsonl for `-`), else file + `exported N -> FILE`.
- `cmd_spaces(a, storage)` — `list` (JSON `{"spaces":[...]}`), `add <id> <name>`, `rm <id>`.
- `cmd_open(a, storage)` — `snapgrid open <id>`: `xdg-open <imagePath>` via Process.
- `cmd_scan(a, storage)` — `snapgrid scan [--json]`: load catalog, verify every item's media and
  thumbnail exists, print counts + `{"total":..,"missingMedia":N,"missingThumb":N}`.

### cli/src/main.blood (`namespace snapgrid.cli`)
`pub fn main() -> u8` — parse argv (`std.os.args()`; args[0] is program), global `--storage DIR`
and `--help`/`-h`/`--version` (print `snapgrid <version> (blood)`), dispatch to `query_cmds` /
`action_cmds` / `mcp::serve_stdio(storage)` / `serve::serve_http(storage, port)` (default port
8787, `--port N`). Unknown command => stderr usage + exit 2. `main` wraps the dispatch in
`provide { http.Client.Host, tls.Unaudited } { ... }` (already verified to compile; it includes
`std.sys.Host`).
Root command names: `search list show path tags stats dupes ocr tag thumbs trash import export
spaces open scan mcp serve help version`.
Also: `pub fn prog_version() -> str { "0.1.0" }`.

### cli/src/mcp.blood (`namespace snapgrid.cli`)
`serve_stdio(storage) -> u8 needs { std.sys.Fs, std.sys.Stdio }` — line-delimited JSON-RPC 2.0
on stdin/stdout (stdout protocol only; logs via eprintln). Methods: `initialize` (echo back a
supported protocolVersion: prefer client's if in {2024-11-05, 2025-03-26, 2025-06-18} else
2025-06-18; capabilities `{"tools":{}}`; serverInfo `{"name":"snap-catalog","version":"0.1.0"}`),
`notifications/initialized`/any notification (no reply), `ping`, `tools/list`, `tools/call`,
`resources/list` => `{"resources":[]}`, `prompts/list` => `{"prompts":[]}`.
Tools: `search_catalog {query, limit?<=100 default 10}` -> `{query,count,results:[...]}`
(results via `item_json` with score, count = returned), `get_item {id}` -> item object,
`list_tags {}` -> tags_json object, `stats {}` -> stats_json object, `list_items {limit?, offset?,
tag?}` -> list JSON. Each tool result: `{"content":[{"type":"text","text":"<pretty json>"}],
"structuredContent":<object>}`; tool failure: `{"content":[{"type":"text","text":"..."}],
"isError":true}`. Parse request with `std.json.Value`; build responses with `Bytes`+`json_str`.
Unknown tool/method => JSON-RPC error object code -32601 / -32602.

### cli/src/serve.blood (`namespace snapgrid.cli`)
`serve_http(storage, port) -> u8 needs { std.sys.Fs, std.sys.Stdio }` — local read-only web UI
server on `127.0.0.1:<port>` using `pkg/http` (read the http README server section: cached path
above, lines 67-170; API `http.serve` / `http.serve_with`). Endpoints (all GET):
`/` => `web::index_html()` text/html; `/api/search?q=&limit=&or=1&tag=` => search_json;
`/api/list?limit=&offset=&tag=` => list JSON; `/api/item/<id>` => item_json (404 `{"error":"not found"}`);
`/api/tags` => tags_json; `/api/stats` => stats_json; `/api/thumb/<id>` => bytes of
`thumbnails/<id>.jpg` (Content-Type image/jpeg, 404 if missing); `/api/image/<id>` => bytes of
the media file (image/png or video/mp4). Percent-decode `q` (`+` => space). Print
`snapgrid serve http://127.0.0.1:<port>/` to stderr at start. Any service layer the http server
needs must be provided inside this function; if the signature's `needs` is insufficient, edit
ONLY `cli/package.blood` to add deps/caps and put required `provide` in main via a comment in your
report. Keep it robust: handler errors => 500, unknown path => 404.

### cli/src/web.blood (`namespace snapgrid.cli`)
`index_html() -> str` — one self-contained HTML page (inline CSS+JS, no external URLs, no CDN)
for the `/api/*` endpoints above. Dark theme, dense fast gallery: top bar with search input
(`/` focuses, debounce 120ms, Enter immediate) and "match any word" checkbox (`or=1`), tag chips
row (top 30 tags from `/api/tags`, click toggles `tag=`), virtualized or CSS-columns grid of
thumbnails (`/api/thumb/<id>`, lazy `loading="lazy"`), caption = title, count line, detail modal
on click (big `/api/image/<id>`, title, summary, context, patterns, "copy path", "open" link,
Esc closes), keyboard: `j/k/ArrowDown/ArrowUp` move selection, `Enter` opens, `o` opens original,
`/` search. Fetch `/api/search?q=...&limit=200&or=`; empty query loads `/api/list?limit=500`.
Escape all text (textContent, never innerHTML with data). Use a raw string `r#"..."#` or build
with `Bytes` — the result must be valid HTML.

### gui/src/state.blood + gui/src/main.blood (`namespace snapgrid.gui`)
Native desktop app with `pkg/ui` (optional slice; UI run needs a GPU window; verification may be
`blood check` + unit tests). Read `blood guide ui`, `configured ui` README in the cached pkg dir,
and `~/dev/bloodshot/pkg/ui/README.md`. State/draw:
- load catalog with `snapgrid.catalog_load`, filter with `snapgrid.search`, show virtualized grid
  of thumbnails (decode JPEG thumbnails to RGBA8 via the `image` package or magick to raw RGB and
  `ui.Window.upload_image` — inspect the ui package for the reachable way to get an `ui.ImageId`
  into a `View`; if `ui.run` hides the window, use the low-level `ui.Window`/`ui.Scene` loop from
  `window/run.blood`), title text, search field, selection, detail pane (title, summary, patterns),
  keyboard nav (arrows, `/`, Esc, Enter). Keep it compiling; if the window/image API blocks you,
  leave a compiling minimal app and report the exact blocker.

## CLI UX (final binary `snapgrid`, built at `blood/target/snapgrid`)

```
snapgrid search "dark pricing page" [--limit N] [--or] [--tag NAME] [--json]
snapgrid list [--tag NAME] [--limit N] [--offset N] [--json]
snapgrid show <id> [--json]        snapgrid path <id> [--json]
snapgrid tags [--json]             snapgrid stats [--json]
snapgrid dupes [--json]            snapgrid scan [--json]
snapgrid ocr [--limit N] [--force] [--json]
snapgrid tag [--limit N] [--force] [--dry-run] [--model M] [--json]
snapgrid thumbs [--limit N] [--json]
snapgrid trash list|put <id>|restore <id>|empty [--json]
snapgrid import <path>... [--space ID]     snapgrid export [--out FILE]
snapgrid spaces list|add <id> <name>|rm <id>
snapgrid open <id>                 snapgrid mcp      snapgrid serve [--port N] [--storage DIR]
```
`--storage DIR` is accepted before or after the command. `SNAP_STORAGE` env is respected.
