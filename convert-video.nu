#!/usr/bin/env nu

# ─── Video Re-encoder ────────────────────────────────────────────────────────
# Re-encodes video to HEVC or AV1 while keeping audio, subtitles, chapters,
# fonts, and cover art intact whenever possible.
#
# Decides output container automatically:
#   • MKV if the source has ASS/PGS/SSA/DVD subtitles, embedded fonts, or
#     other attachment streams that MP4 cannot store.
#   • MKV if the input itself is already MKV.
#   • MP4 otherwise — broadest device compatibility.
#
# Usage:
#   ./convert-video.nu input.mp4                    # HEVC, normal
#   ./convert-video.nu input.mkv --codec av1        # AV1, normal
#   ./convert-video.nu test input.mp4               # test both codecs (30s, random)
#   ./convert-video.nu test input.mp4 --start 5:00 --length 60
#
#   ./convert-video.nu input.mp4 --loglevel error    # less ffmpeg noise
#   ./convert-video.nu input.mp4 --loglevel quiet    # total silence
# ─────────────────────────────────────────────────────────────────────────────

# ═══════════════════════════════════════════════════════════════════════════
#  Entry point — normal mode
# ═══════════════════════════════════════════════════════════════════════════

def main [file: string, --crf: int, --preset: string, --codec: string = "hevc", --loglevel: string = "warning"] {
  let file = ($file | path expand)
  if not ($file | path exists) {
    error make { msg: $"File not found: ($file)" }
  }

  let codec = ($codec | str downcase)
  if $codec not-in ["hevc" "av1"] {
    error make { msg: $"Unknown codec: ($codec). Valid: hevc, av1" }
  }

  let cfg = (preset-for $codec --crf $crf --preset $preset)
  let in_size = (ls $file | get 0.size | into int)
  let out_base = ($file | path dirname | path join $"($file | path parse | get stem)_CONVERTED")

  let result = (encode $file $out_base $cfg $loglevel)

  let pct = ($result.size | into float) * 100.0 / ($in_size | into float) | math round -p 1
  print $"\n(ansi bo)Done.(ansi rst) (human-size $result.size) — (ansi y)($pct)%(ansi rst) of original (human-size $in_size)"
}

# ═══════════════════════════════════════════════════════════════════════════
#  Entry point — test mode
# ═══════════════════════════════════════════════════════════════════════════

def "main test" [file: string, --start: string, --length: int = 30, --loglevel: string = "warning"] {
  let file = ($file | path expand)
  if not ($file | path exists) {
    error make { msg: $"File not found: ($file)" }
  }

  let data = (probe $file)
  let duration = (if ($data.format?.duration? | is-not-empty) {
    $data.format.duration | into float
  } else {
    error make { msg: "Could not determine file duration" }
  })

  let len_f = ($length | into float)
  if $len_f >= $duration {
    error make { msg: $"Segment length ($length)s exceeds file duration ($duration | math round -p 1)s" }
  }

  let start_val = (if ($start | is-not-empty) {
    $start
  } else {
    random int 0..(($duration - $len_f) | into int) | into string
  })

  let dir = ($file | path dirname)
  let stem = ($file | path parse | get stem)
  let original = ($dir | path join $"($stem)_TEST_ORIGINAL.mkv")

  print $"(ansi bo)Mode:(ansi rst)         TEST — ($length)s segment at ($start_val)s"
  print $"(ansi bo)Input:(ansi rst)       ($file)"
  print ""

  # Cut segment
  print $"(ansi y)Cutting original segment...(ansi rst)"
  ^ffmpeg -y -v error -ss $start_val -t ($length | into string) -i $file -c copy -map 0 $original
  let orig_size = (ls $original | get 0.size | into int)
  print $"  (ansi g)✓(ansi rst) (human-size $orig_size)"

  # Encode to both codecs
  let hevc_cfg = (preset-for "hevc")
  let av1_cfg = (preset-for "av1")

  let hevc_r = (encode $original $"($dir)/($stem)_TEST_HEVC" $hevc_cfg $loglevel)
  let av1_r  = (encode $original $"($dir)/($stem)_TEST_AV1"  $av1_cfg $loglevel)

  # Report
  let orig_f = ($orig_size | into float)
  let pct_h = ($hevc_r.size | into float) * 100.0 / $orig_f | math round -p 1
  let pct_a = ($av1_r.size | into float) * 100.0 / $orig_f | math round -p 1

  let pad = 16
  let lbl_orig = ("Original (cut)" | fill -w $pad -c " ")
  let lbl_hevc = ("HEVC" | fill -w $pad -c " ")
  let lbl_av1  = ("AV1" | fill -w $pad -c " ")

  print $"\n(ansi bo)═════════════════════════════════════(ansi rst)"
  print $"(ansi bo)  Size comparison \(($length)s\) segment:(ansi rst)"
  print $"(ansi bo)═════════════════════════════════════(ansi rst)"
  print $"  (ansi bo)($lbl_orig)(ansi rst) (human-size $orig_size)"
  print $"  (ansi bo)($lbl_hevc)(ansi rst) (human-size $hevc_r.size)  (ansi y)($pct_h)% of original(ansi rst)"
  print $"  (ansi bo)($lbl_av1)(ansi rst) (human-size $av1_r.size)  (ansi y)($pct_a)% of original(ansi rst)"

  if $hevc_r.size > $av1_r.size {
    let diff = (($hevc_r.size - $av1_r.size) | into float) * 100.0 / ($hevc_r.size | into float) | math round -p 1
    print $"\n  (ansi g)AV1 is ($diff)% smaller than HEVC(ansi rst)"
  } else if $av1_r.size > $hevc_r.size {
    let diff = (($av1_r.size - $hevc_r.size) | into float) * 100.0 / ($av1_r.size | into float) | math round -p 1
    print $"\n  (ansi g)HEVC is ($diff)% smaller than AV1(ansi rst)"
  }

  print $"\n  (ansi d)Files left for visual inspection:(ansi rst)"
  print $"    • (ansi d)($original)(ansi rst)"
  print $"    • (ansi d)($hevc_r.path)(ansi rst)"
  print $"    • (ansi d)($av1_r.path)(ansi rst)"
}

# ═══════════════════════════════════════════════════════════════════════════
#  encode — probes, decides container, runs ffmpeg, returns { path, size }
# ═══════════════════════════════════════════════════════════════════════════

def encode [
  file: string,           # input file
  out_base: string,       # path without extension (encode appends .mkv/.mp4)
  cfg: record,            # { encoder, crf, preset, extra, label }
  loglevel: string,       # ffmpeg -v level: quiet, error, warning, info
] {
  let data = (probe $file)
  let streams = ($data.streams | default [])
  let in_ext = ($file | path parse | get extension | str downcase)
  let container = (pick-container $streams $in_ext)
  let out_path = $"($out_base).($container.ext)"

  let in_size = (ls $file | get 0.size | into int)

  print $"(ansi bo)Input:(ansi rst)       ($file) (human-size $in_size)"
  print $"(ansi bo)Output:(ansi rst)      ($out_path)"
  print $"(ansi bo)Codec:(ansi rst)       ($cfg.label | str upcase) ($cfg.encoder)"
  print $"(ansi bo)Container:(ansi rst)   ($container.ext | str upcase) — ($container.reason)"
  print $"(ansi bo)CRF:(ansi rst)         ($cfg.crf)"
  print $"(ansi bo)Preset:(ansi rst)      ($cfg.preset)"

  mut args = [
    -v $loglevel
  ]
  if $loglevel not-in ["info" "quiet"] {
    $args = ($args | append "-stats")
  }
  $args = ($args | append [
    -i $file
    -map 0 -map_metadata 0 -map_chapters 0
    -c copy
    -c:v $cfg.encoder -preset $cfg.preset -crf ($cfg.crf | into string)
    -pix_fmt yuv420p10le
  ])
  if ($cfg.extra | length) > 0 {
    $args = ($args | append $cfg.extra)
  }
  if $container.ext == "mp4" {
    $args = ($args | append ["-map" "-0:t?" "-c:s" "mov_text"])
  }
  $args = ($args | append [$out_path])
  print $"(ansi d)⟳ ($args | str join ' ')(ansi rst)"

  ^ffmpeg ...$args

  { path: $out_path, size: (ls $out_path | get 0.size | into int) }
}

# ═══════════════════════════════════════════════════════════════════════════
#  pick-container — pure: returns { ext, reason } for a set of streams
# ═══════════════════════════════════════════════════════════════════════════

def pick-container [streams: list, in_ext: string] {
  if $in_ext == "mkv" {
    return { ext: "mkv", reason: "mkv source — keeping mkv to preserve all streams & metadata" }
  }
  let lossy = ["ass" "ssa" "pgs" "dvd_subtitle" "hdmv_pgs_subtitle" "dvb_subtitle" "xsub"]
  let has_lossy_subs = ($streams | where {|s|
    let name = ($s.codec_name? | str downcase)
    $s.codec_type == "subtitle" and ($lossy | any {|c| $name =~ $c })
  } | length) > 0
  let has_attachments = ($streams | where codec_type == "attachment" | length) > 0
  let has_cover = ($streams | where {|s|
    ($s.disposition?.attached_pic? == 1) and ($s.codec_type == "video")
  } | length) > 0
  if ($has_lossy_subs or $has_attachments or $has_cover) {
    { ext: "mkv", reason: "detected ASS/PGS subs, attachments, or cover art that MP4 would lose" }
  } else {
    { ext: "mp4", reason: "nothing MP4 would lose — MP4 for broad compatibility" }
  }
}

# ═══════════════════════════════════════════════════════════════════════════
#  preset-for — returns a complete codec config, applying user overrides
# ═══════════════════════════════════════════════════════════════════════════

def preset-for [codec: string, --crf: int, --preset: string] {
  let base = (match $codec {
    "av1" => { crf: 32, preset: "4",  encoder: "libsvtav1", label: "AV1",  extra: [] },
    _     => { crf: 22, preset: "slow", encoder: "libx265",  label: "HEVC",
               extra: ["-x265-params" "aq-mode=3:aq-strength=1.0"] },
  })
  {
    encoder: $base.encoder,
    crf:     (if $crf != null     { $crf }     else { $base.crf }),
    preset:  (if $preset != null  { $preset }  else { $base.preset }),
    extra:   $base.extra,
    label:   $base.label,
  }
}

# ═══════════════════════════════════════════════════════════════════════════
#  Utilities
# ═══════════════════════════════════════════════════════════════════════════

def probe [file: string] {
  ^ffprobe -v quiet -print_format json -show_streams -show_format $file | from json
}

def human-size [bytes: int] {
  if $bytes >= 1_000_000_000 {
    $"($bytes / 1_000_000_000 | math round -p 1) GB"
  } else if $bytes >= 1_000_000 {
    $"($bytes / 1_000_000 | math round -p 1) MB"
  } else if $bytes >= 1_000 {
    $"($bytes / 1_000 | math round -p 1) KB"
  } else {
    $"($bytes) B"
  }
}
