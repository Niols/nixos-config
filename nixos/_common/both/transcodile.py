#!/usr/bin/env python3
import json, subprocess, sys, time
from pathlib import Path
import logging
import os

OUTPUT_SUFFIX = ".x265.mkv"
MEDIA_EXTENSIONS = (".mkv", ".mp4")
HDR_TRANSFERS = ("smpte2084", "arib-std-b67")
MIN_AGE_SECONDS = 3600
MAX_WIDTH, MAX_HEIGHT = 1920, 1080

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
    if target.exists():
        log.debug("%s: target %s exists", source, target)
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

    audio_streams = [s for s in streams if s["codec_type"] == "audio"]
    subtitle_streams = [s for s in streams if s["codec_type"] == "subtitle"]

    if len(video_streams) != 1:
        log.warning(
            "%s: skipping because found %s video streams", source, len(video_streams)
        )
        return True

    video_index, video = video_streams[0]

    if video["width"] > MAX_WIDTH or video["height"] > MAX_HEIGHT:
        log.info(
            "%s: needs downscaling from width x height = %s x %s",
            source,
            video["width"],
            video["height"],
        )
        needs_downscaling = True
    else:
        log.debug(
            "%s: does not need downscaling from width x height = %s x %s",
            source,
            video["width"],
            video["height"],
        )
        needs_downscaling = False

    match video["codec_name"]:
        case "h264" | "mpeg2video":
            log.info("%s: needs transcoding from codec %s", source, video["codec_name"])
            needs_transcoding = True
        case "hevc":
            log.debug("%s: does not need transcoding because already HEVC", source)
            needs_transcoding = False
        case _:
            log.warning(
                "%s: skipping because of unknown codec %s", source, video["codec_name"]
            )
            return True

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
        f"-c:v:{video_index}", "libx265",
        "-crf", "22",
        "-preset", "medium",
    ]  # fmt: skip

    if needs_downscaling:
        ## Handle portrait videos as well as landscape, making MAX_WIDTH and
        ## MAX_HEIGHT mean more “max long-side, max short-side”.
        width, height = video["width"], video["height"]
        needs_downscale = (
            max(width, height) > MAX_WIDTH or min(width, height) > MAX_HEIGHT
        )
        box_width, box_height = (
            (MAX_WIDTH, MAX_HEIGHT) if width >= height else (MAX_HEIGHT, MAX_WIDTH)
        )
        command += [
            f"-filter:v:{video_index}",
            f"scale={MAX_WIDTH}:{MAX_HEIGHT}"
            ":force_original_aspect_ratio=decrease"
            ":force_divisible_by=2",
        ]

    ## MP4 `mov_text` subtitles aren't supported by MKV so we convert them to SRT.
    for subtitle_index, subtitle in enumerate(subtitle_streams):
        if subtitle.get("codec_name") == "mov_text":
            command += [f"-c:s:{subtitle_index}", "srt"]

    partial_target = target.with_name(target.name + ".part")
    command += ["-f", "matroska", partial_target]

    log.info("%s: transcoding...", source)
    log.debug("%s: running %s", source, command)
    # result = subprocess.run(command)
    # if result.returncode != 0:
    #     partial_target.unlink(missing_ok=True)
    #     log.error("%s: command failed: %s\nstdout: %s\nstderr: %s", source, command, result.stdout, result.stderr)
    #     return False
    # else:
    #     log.info("%s: transcoding done", source)

    log.debug("%s: renaming %s to %s", source, partial_target, target)
    # partial_target.rename(target)

    return True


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
            except Exception as error:
                log.exception("%s: %s", source, error)
                all_succeeded = False
    return 0 if all_succeeded else 1


if len(sys.argv) < 2:
    sys.exit(f"usage: {sys.argv[0]} DIRECTORY...")
sys.exit(main([Path(argument) for argument in sys.argv[1:]]))
