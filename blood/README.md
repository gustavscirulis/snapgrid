# SnapGrid (Blood rewrite)

A native rewrite of SnapGrid in [Blood](https://bloodlang.dev). It replaces the slow Electron app
for day-to-day use: a fast CLI, an MCP server, a local read-only web UI, a native desktop GUI, and
an OCR + DeepSeek tagger. It reads the **same** `~/.config/SnapGrid/storage` directory as the
Electron app (`SNAP_STORAGE` overrides the path). The Electron app stays untouched.

## Build

Requires Blood 0.0.28 (`~/.blood/bin`) and Clang 16+.

```sh
scripts/build.sh          # builds target/snapgrid (CLI)
scripts/build.sh --gui    # also builds target/snapgrid-gui (native GUI, wgpu)
```

The GUI build uses `BLOOD_CC=scripts/wgpu-cc` for wgpu-native. `blood check` covers `gui/`; the
link step currently fails in the cached `ui` package sandbox because it refuses the wgpu header
outside its package root (`~/.local/opt/wgpu-29/include/webgpu/webgpu.h`). See `CONTRACT.md` for
data layout and internals.

## Usage

`snapgrid --help`, `--version`, and `--storage DIR` (before or after the command) are global.
All `--json` commands print pure JSON on stdout; warnings go to stderr.

```sh
snapgrid search "dark pricing page" [--limit N] [--or] [--tag NAME] [--space ID|none] [--json]
snapgrid list [--tag NAME] [--space ID|none] [--limit N] [--offset N] [--json]
snapgrid show <id> [--json]        snapgrid path <id> [--json]
snapgrid tags [--json]             snapgrid stats [--json]
snapgrid dupes [--json]            snapgrid scan [--json]
snapgrid ocr [--limit N] [--force] [--json]
snapgrid tag [--limit N] [--force] [--dry-run] [--model M] [--json]
snapgrid thumbs [--limit N] [--json]
snapgrid trash list|put <id>|restore <id>|empty [--json]
snapgrid import <path>... [--space ID]     snapgrid export [--out FILE]
snapgrid spaces list|add <id> <name>|rm <id>|assign <spaceId|none> <itemId>...
snapgrid open <id>                 snapgrid mcp      snapgrid serve [--port N]
```

- `search` ranks title, pattern names, context and summary. Default is AND; `--or` matches any word.
- `list` pages the catalog newest-first; `--tag` filters by exact tag name.
- `show` / `path` look up one item by id (or unique prefix). `path` prints only the image path.
- `tags` / `stats` summarize the catalog (counts, tagged/untagged, date range, spaces, types).
- `dupes` finds identical images (BLAKE3) and reports wasted bytes.
- `scan` checks that every item has its media and thumbnail on disk.
- `ocr` fills `ocrText` for items without it; `tag` runs the DeepSeek tagger (needs a key from
  `DEEPSEEK_API_KEY` or `~/.config/SnapGrid/keys.json`). `--dry-run` skips the network.
- `thumbs` regenerates missing thumbnails with ImageMagick.
- `trash` moves items to `<storage>/.trash` and back; `empty` deletes the trash.
- `import` copies image/video files into the catalog; `export` writes JSONL to stdout or a file.
- `spaces` manages collections: `list` (with counts), `add <id> <name>`, `rm <id>` (clears items),
  `assign <spaceId|none> <itemId>...`. `list`/`search` take `--space` and the query operator
  `space:<id>|none`. The web UI has a space row (filter, create, delete) and a space picker in the
  item detail view.
- `open` launches the item's image with `xdg-open`.
- `mcp` runs the stdio MCP server (tools `search_catalog`, `get_item`, `list_tags`, `stats`,
  `list_items`).
- `serve` starts the local read-only web UI on `http://127.0.0.1:8787/` (use `--port N`).

## New features over the Electron app

- Fast search with operators: `tag:<name>`, `type:<image|video>`, `space:<id>`, `-<word>` (exclude).
- Spaces (collections) browsable in the web UI: filter by space, create/delete a space, assign an
  item to a space from its detail view (CLI: `snapgrid spaces assign`).
- Videos: `import` accepts `.mp4`/`.mov`/`.webm`; ffmpeg grabs a frame thumbnail at 1 s; the web
  UI plays video in the detail view; `/api/image/<id>` serves `Range` requests (206).
- OCR text is stored per item (`ocrText`) and is searchable when present.
- Duplicate finder, thumbnail repair, scan check, trash/restore, import/export, spaces management.
- MCP server for agents, local web UI (`snapgrid serve`), and native GUI (`snapgrid-gui`).
- DeepSeek tagger that fills title, context, summary, tags and dominant colors.

## Limitations

- Web UI navigation: left sidebar for All Designs / each space / Uncategorized / Trash (one click to
  switch workspace, `+ New space` inline). Cards have hover **Remove** (from current space) and
  **Trash**; the detail view has **Remove from this space** and **Move to Trash**; Trash lists items
  with **Restore** and **Empty trash**. Trash is reversible; only Empty trash deletes files.
  POST endpoints require the `X-SnapGrid: 1` header.
- The Electron app is not modified; both can read the same storage, but do not run write commands
  while the Electron app is writing.
- Pre-alpha: Blood 0.0.28 and `pkg/tls` are young; network-dependent paths (`tag`, `serve`) are
  less battle-tested than local commands.
- `ocr` and `thumbs` need `tesseract` and ImageMagick (`magick`) installed.
- `tag` spends DeepSeek API credit and requires a key; `--dry-run` skips the network and needs no key.
- Native GUI window is unbuilt in this checkout (wgpu header sandbox blocker above); use `serve`
  for the visual browser, or `blood build` once wgpu-native headers are available inside the `ui`
  package environment.
