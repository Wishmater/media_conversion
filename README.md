# media_conversion

Re-encodes video to **HEVC** or **AV1** with copy-passthrough audio/subtitles/metadata,
and automatically picks the best output container (MP4 vs MKV).

Output is written as `<original>_CONVERTED.<ext>` next to the source file.

## Usage

```bash
# Convert to HEVC (default)
./convert-video.nu concert.mp4

# Convert to AV1
./convert-video.nu concert.mkv --codec av1 --crf 30

# Test — compare HEVC vs AV1 on a 30s segment before committing
./convert-video.nu test concert.mp4
./convert-video.nu test concert.mp4 --start 10:00 --length 60
```

### Normal mode flags

| Flag | Default | Description |
|---|---|---|
| `--codec` | `hevc` | `hevc` (libx265) or `av1` (libsvtav1). |
| `--crf` | auto | Quality override. Auto-picked: 22 (hevc), 32 (av1). Lower = better/larger. |
| `--preset` | auto | Encoder preset. Auto-picked: `slow` (hevc), `4` (av1). Slower = smaller. |

### Test subcommand

```
./convert-video.nu test <file> [--start TIME] [--length SECS]
```

Extracts a segment, encodes it to **both** HEVC and AV1 (with factory defaults
for each), then reports size comparisons. Leaves all 3 files for visual inspection.

| Flag | Default | Description |
|---|---|---|
| `--start` | random | Start position in seconds or `HH:MM:SS`. |
| `--length` | `30` | Segment duration in seconds. |

Output files:
- `<stem>_TEST_ORIGINAL.mkv` — the cut segment (stream copy, zero loss)
- `<stem>_TEST_HEVC.mkv` — HEVC encode of the segment
- `<stem>_TEST_AV1.mkv` — AV1 encode of the segment

## Decision logic: MP4 vs MKV

The script outputs **MKV** if any of these are true:

1. **Input is already MKV** — avoids container-migration metadata surprises.
2. **Lossy subtitle codecs** detected: `.ass`, `.ssa`, `.pgs`, `.dvd_subtitle`, `.dvb_subtitle`, `.xsub`. MP4 only supports `mov_text` which strips all formatting and can't store bitmap subs at all.
3. **Attachment streams** present: embedded fonts (`.ttf`/`.otf` for styled subs), cover art as attachment, etc. MP4 has no attachment concept.
4. **Cover art as video stream** (`attached_pic` disposition) — re-encoding a cover image in MP4 is wasteful, and many players expect MKV for this.

Otherwise it outputs **MP4** for broad device compatibility.

## What is preserved / what can be lost

| Element | MKV output | MP4 output |
|---|---|---|
| Video | Re-encoded to HEVC or AV1 10-bit | Re-encoded to HEVC or AV1 10-bit |
| Audio (all tracks) | Copied losslessly | Copied losslessly |
| Chapters | Preserved | Preserved (fewer players read MP4 chapters) |
| Global metadata (title, etc.) | Preserved | Preserved |
| SRT subtitles | Copied | Converted to `mov_text` (plain text, no styling loss since SRT has none) |
| ASS/SSA subtitles | Copied intact | Converted to `mov_text` — **loses all styling** |
| PGS/Blu-ray subs (bitmap) | Copied intact | **Dropped entirely** |
| Embedded fonts | Preserved | **Dropped** |
| Cover art (attachment) | Preserved | **Dropped** |
| Cover art (attached_pic video) | Preserved (copied, not re-encoded) | Re-encoded (wasteful) |

## Codec comparison

| | HEVC (libx265) | AV1 (libsvtav1) |
|---|---|---|
| **Best for** | Live-action, concerts, dark scenes, film grain | Animation, screen recordings, flat colors |
| **Default CRF** | 22 | 32 |
| **Default preset** | slow | 4 |
| **File size** | 30–50% smaller than H.264 | 20–30% smaller than HEVC (content-dependent) |
| **Encode speed** | Fast | 3–5x slower than HEVC |
| **Dark areas** | Excellent — `aq-mode=3` preserves shadow detail | Good, but less mature; can show blocking |
| **Grain/noise** | Faithful retention | Synthetic grain reconstruction |
| **Royalties** | Patent-encumbered (irrelevant for personal use) | Royalty-free |

**Quick heuristic:** Run `--test` on your content — 30 seconds gives hard numbers and clips you can visually compare.

## Requirements

- [ffmpeg](https://ffmpeg.org/) with libx265 and libsvtav1 support
- [nushell](https://www.nushell.sh/) 0.108+
