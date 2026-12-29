#!/usr/bin/env python3
import json, subprocess, sys, time
from pathlib import Path
import logging

OUTPUT_SUFFIX = ".x265.mkv"
MEDIA_EXTENSIONS = (".mkv", ".mp4")
HDR_TRANSFERS = ("smpte2084", "arib-std-b67")
MIN_AGE_SECONDS = 3600
MAX_WIDTH, MAX_HEIGHT = 1920, 1080

logger = logging.getLogger(__name__)
logging.basicConfig(level=logging.DEBUG, format="%(levelname)s %(message)s")

def probe_streams(path):
    command = ["ffprobe", "-v", "error", "-show_streams", "-of", "json", path]
    logger.debug(f"{path}: probing with {command}")
    return json.loads(subprocess.check_output(command))["streams"]

def is_cover_art(stream):
    return bool(stream.get("disposition", {}).get("attached_pic"))

def transcode_if_needed(source):
    target = source.with_name(source.stem + OUTPUT_SUFFIX)
    if target.exists():
        logger.debug(f"{source}: target {target} exists")
        return True

    if time.time() - source.stat().st_mtime < MIN_AGE_SECONDS:
        logger.debug(f"{source}: modified less than {MIN_AGE_SECONDS} seconds ago")
        return True

    streams = probe_streams(source)

    ## Cover arts are videos to ffmpeg, so we filter them out. We however keep
    ## the index in the original videos list.
    video_streams = [s for s in streams if s["codec_type"] == "video"]
    video_streams = [(index, stream) for index, stream in enumerate(video_streams)
                     if not is_cover_art(stream)]

    audio_streams = [s for s in streams if s["codec_type"] == "audio"]
    subtitle_streams = [s for s in streams if s["codec_type"] == "subtitle"]

    if len(video_streams) != 1 or len(audio_streams) > 1:
        logging.warning(f"SKIP {source}: {len(video_streams)} video, "
              f"{len(audio_streams)} audio streams")
        return True

    video_index, video = video_streams[0]
    needs_downscale = video["width"] > MAX_WIDTH or video["height"] > MAX_HEIGHT
    if not (needs_downscale or video["codec_name"] == "h264"):
        return True
    if video.get("color_transfer") in HDR_TRANSFERS:
        logging.warning(f"SKIP {source}: HDR")
        return True

    command = ["echo", "ffmpeg", "-nostdin", "-y", "-v", "error", "-i", source,
               "-map", "0", "-c", "copy",
               f"-c:v:{video_index}", "libx265",
               "-crf", "22", "-preset", "medium"]
    if needs_downscale:
        command += [f"-filter:v:{video_index}",
                    f"scale={MAX_WIDTH}:{MAX_HEIGHT}"
                    ":force_original_aspect_ratio=decrease"
                    ":force_divisible_by=2"]

    ## MP4 `mov_text` subtitles aren't supported by MKV so we convert them to SRT.
    for subtitle_index, subtitle in enumerate(subtitle_streams):
        if subtitle.get("codec_name") == "mov_text":
            command += [f"-c:s:{subtitle_index}", "srt"]

    partial_target = target.with_name(target.name + ".part")
    command += ["-f", "matroska", partial_target]

    logger.info("Transcoding %s", source)
    logger.debug(f"{source}: transcoding with {command}")
    if subprocess.run(command).returncode != 0:
        partial_target.unlink(missing_ok=True)
        logging.error(f"FAIL {source}")
        return False

    partial_target.rename(target)
    return True

def main(libraries):
    all_succeeded = True
    for library in libraries:
        if not library.is_dir():
            logging.error(f"FAIL {library}: not a directory")
            all_succeeded = False
            continue
        for source in sorted(library.rglob("*")):
            if (source.suffix.lower() not in MEDIA_EXTENSIONS
                    or source.name.endswith(OUTPUT_SUFFIX)):
                continue
            try:
                all_succeeded &= transcode_if_needed(source)
            except Exception as error:
                logging.exception(f"FAIL {source}: {error}")
                all_succeeded = False
    return 0 if all_succeeded else 1

if len(sys.argv) < 2:
    sys.exit(f"usage: {sys.argv[0]} DIRECTORY...")
sys.exit(main([Path(argument) for argument in sys.argv[1:]]))
