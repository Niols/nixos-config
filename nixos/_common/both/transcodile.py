#!/usr/bin/env python3
import json, subprocess, sys, time
from pathlib import Path
import logging
import os
import signal

OUTPUT_SUFFIX = ".AV1[Transcodile].mkv"
SKIP_SUFFIX = ".skip[Transcodile]"
MEDIA_EXTENSIONS = (".mkv", ".mp4")
HDR_TRANSFERS = ("smpte2084", "arib-std-b67")
MIN_AGE_SECONDS = 3600
MAX_WIDTH, MAX_HEIGHT = 1920, 1080
CODECS_TO_TRANSCODE = ("h264", "mpeg2video")
CODECS_TO_KEEP = ("hevc", "av1")

log = logging.getLogger(__name__)

JOURNAL_PRIORITIES = {
    logging.DEBUG: 7,
    logging.INFO: 6,
    logging.WARNING: 4,
    logging.ERROR: 3,
    logging.CRITICAL: 2,
}


class JournalFormatter(logging.Formatter):
    def format(self, record):
        priority = JOURNAL_PRIORITIES.get(record.levelno, 6)
        lines = super().format(record).splitlines()
        return "\n".join(f"<{priority}>{line}" for line in lines)


handler = logging.StreamHandler()
if "JOURNAL_STREAM" in os.environ:
    handler.setFormatter(JournalFormatter("%(message)s"))
else:
    handler.setFormatter(logging.Formatter("%(levelname)s %(message)s"))
logging.basicConfig(level=logging.DEBUG, handlers=[handler])


def probe_streams(path):
    command = ["ffprobe", "-v", "error", "-show_streams", "-of", "json", path]
    log.debug("%s: probing with %s", path, command)
    return json.loads(subprocess.check_output(command))["streams"]


def is_cover_art(stream):
    return bool(stream.get("disposition", {}).get("attached_pic"))


def transcode_if_needed(source):
    target = source.with_name(source.stem + OUTPUT_SUFFIX)
    skip_marker = source.with_name("." + source.name + SKIP_SUFFIX)

    if target.exists():
        log.debug("%s: target %s exists", source, target)
        return True

    if skip_marker.exists():
        log.debug("%s: skip marker %s exists", source, skip_marker)
        return True

    if time.time() - source.stat().st_mtime < MIN_AGE_SECONDS:
        log.debug("%s: modified less than %s seconds ago", source, MIN_AGE_SECONDS)
        return True

    streams = probe_streams(source)

    ## Cover arts are videos to ffmpeg, so we filter them out. We however keep
    ## the index in the original videos list.
    video_streams = [s for s in streams if s["codec_type"] == "video"]
    video_streams = [
        (index, stream)
        for index, stream in enumerate(video_streams)
        if not is_cover_art(stream)
    ]

    # audio_streams = [s for s in streams if s["codec_type"] == "audio"]
    subtitle_streams = [s for s in streams if s["codec_type"] == "subtitle"]

    if len(video_streams) != 1:
        log.warning(
            "%s: skipping because found %s video streams", source, len(video_streams)
        )
        return True

    video_index, video = video_streams[0]

    ## Handle portrait videos as well as landscape, making MAX_WIDTH and
    ## MAX_HEIGHT mean more “max long-side, max short-side”.
    width, height = video["width"], video["height"]
    needs_downscaling = (
        max(width, height) > MAX_WIDTH or min(width, height) > MAX_HEIGHT
    )
    if needs_downscaling:
        log.info(
            "%s: needs downscaling from width x height = %s x %s",
            source,
            width,
            height,
        )
    else:
        log.debug(
            "%s: does not need downscaling from width x height = %s x %s",
            source,
            width,
            height,
        )

    if video["codec_name"] in CODECS_TO_TRANSCODE:
        log.info("%s: needs transcoding from codec %s", source, video["codec_name"])
        needs_transcoding = True
    elif video["codec_name"] in CODECS_TO_KEEP:
        log.debug(
            "%s: does not need transcoding because already in %s",
            source,
            CODECS_TO_KEEP,
        )
        needs_transcoding = False
    else:
        log.warning(
            "%s: skipping because of unknown codec %s", source, video["codec_name"]
        )
        return False

    if needs_downscaling or needs_transcoding:
        log.debug(
            "%s: needs_downscaling = %s, needs_transcoding = %s",
            source,
            needs_downscaling,
            needs_transcoding,
        )
    else:
        log.info(
            "%s: skipping: needs_downscaling = %s, needs_transcoding = %s",
            source,
            needs_downscaling,
            needs_transcoding,
        )
        return True

    if video.get("color_transfer") in HDR_TRANSFERS:
        log.warning("%s: skipping because detected as HDR", source)
        return True

    command = [
        "ffmpeg", "-nostdin", "-y",
        "-v", "error",
        "-i", source,
        "-map", "0",
        "-c", "copy",
        f"-c:v:{video_index}", "libsvtav1",
        "-crf", "30",
        "-preset", "6",
    ]  # fmt: skip

    if needs_downscaling:
        box_width, box_height = (
            (MAX_WIDTH, MAX_HEIGHT) if width >= height else (MAX_HEIGHT, MAX_WIDTH)
        )
        command += [
            f"-filter:v:{video_index}",
            f"scale={box_width}:{box_height}"
            ":force_original_aspect_ratio=decrease"
            ":force_divisible_by=2",
        ]

    ## MP4 `mov_text` subtitles aren't supported by MKV so we convert them to SRT.
    for subtitle_index, subtitle in enumerate(subtitle_streams):
        if subtitle.get("codec_name") == "mov_text":
            command += [f"-c:s:{subtitle_index}", "srt"]

    partial_target = target.with_name(target.name + ".part")
    command += ["-f", "matroska", partial_target]

    try:
        log.info("%s: transcoding...", source)
        log.debug("%s: running %s", source, command)
        result = subprocess.run(command, capture_output=True, text=True)

        if result.returncode != 0:
            log.error(
                "%s: command failed: %s\nstdout: %s\nstderr: %s",
                source,
                command,
                result.stdout,
                result.stderr,
            )
            return False

        log.info("%s: transcoding done", source)

        source_size = source.stat().st_size
        target_size = partial_target.stat().st_size
        size_ratio = target_size / source_size
        log.info("%s: output is %.0f%% of the original size", source, 100 * size_ratio)

        if size_ratio > 0.9:
            log.info(
                "%s: this is not enough (> 0.9); removing output and marking as skipped",
                source,
            )
            skip_marker.write_text(
                f"output size was {100 * size_ratio:.0f}% of source size\n"
                f"source: {source}\n"
                f"source size: {source_size}\n"
                f"output size: {target_size}\n",
                encoding="utf-8",
            )
            return True

        log.debug("%s: renaming %s to %s", source, partial_target, target)
        partial_target.rename(target)

        return True

    finally:
        ## Clean up the partial target in case of error (in a normal execution,
        ## it will have been renamed by now)
        partial_target.unlink(missing_ok=True)


def main(libraries):
    all_succeeded = True
    for library in libraries:
        if not library.is_dir():
            log.error("%s: not a directory", library)
            all_succeeded = False
            continue
        for source in sorted(library.rglob("*")):
            if source.suffix.lower() not in MEDIA_EXTENSIONS or source.name.endswith(
                OUTPUT_SUFFIX
            ):
                continue
            try:
                all_succeeded &= transcode_if_needed(source)
            except Exception:
                log.exception("%s", source)
                all_succeeded = False
    return 0 if all_succeeded else 1


def handle_sigterm(signum, frame):
    log.warning("Received SIGTERM, stopping...")
    sys.exit(128 + signum)


signal.signal(signal.SIGTERM, handle_sigterm)

if len(sys.argv) < 2:
    sys.exit(f"usage: {sys.argv[0]} DIRECTORY...")
sys.exit(main([Path(argument) for argument in sys.argv[1:]]))
