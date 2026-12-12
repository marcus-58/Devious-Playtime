"""Build and verify the v1 Skyrim SE voice archive from the shipped ESP."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave
import zlib
from array import array
from collections import Counter
from contextlib import contextmanager, nullcontext
from dataclasses import dataclass
from pathlib import Path
from urllib import error, request


REPO = Path(__file__).resolve().parents[2]
ESP = REPO / "DeviousPlaytime.esp"
TOOLS = Path(os.environ.get("SKYRIM_TOOLS_DIR", "./tools"))
WORK = TOOLS / "dpt-voicepack-work"
VOICEBOX = TOOLS / "Voicebox DBVO"
VOICES = VOICEBOX / "voices"
LIPGEN = VOICEBOX / "lipgen"
AUDIO = TOOLS / "audio-v0.9.8-bin-windows-x64-cuda13.3"
MODEL = AUDIO / "models/Fish-Audio-S2-Pro-GGUF/fish-audio-s2-pro-q8_0.gguf"
ARCHIVE = Path(os.environ.get("SKYRIM_ARCHIVE_EXE", "./Archive.exe"))
MO2_OUTPUT = Path(os.environ.get("DPT_VOICEPACK_BSA", "./dist/DeviousPlaytime.bsa"))
URL = "http://127.0.0.1:8090"
VOICE_ROOT = Path("Sound/Voice/DeviousPlaytime.esp")
DEFAULT_VOICE = "FemaleYoungEager"
VOICE_REFERENCE_STEMS = {"DLC1SeranaVoice": "Serana"}
ASYNC_TOPIC = 0x06000831
PUBLIC_INFO = 0x06000818
FLUSH_INFO = 0x0600083F
QUEST = 0x06000800
TONE_GLOBALS = {0x0600082A, 0x0600080E}
SPACED_DASH = " - "
TAGS = {
    "playful": "[playful, teasing] ",
    "strict": "[stern, serious] ",
    "bystander": "[surprised, concerned] ",
    "neutral": "[natural, friendly] ",
}
WAVE_FORMAT = (1, 2, 44100, "NONE")
MAX_ATTEMPTS = 3
PROXY_LIMIT_SEC = 9.0
BSA_HEADER = struct.Struct("<4s8I")
BSA_FOLDER = struct.Struct("<QIIQ")
BSA_FILE = struct.Struct("<QII")
NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)
# Local-only requests should reach our server even when a system proxy is set.
HTTP = request.build_opener(request.ProxyHandler({}))


@dataclass(frozen=True)
class Line:
    form_id: int
    filename: str
    text: str
    tone: str
    category: str


@dataclass(frozen=True)
class Job:
    voice: str
    line: Line

    @property
    def path(self) -> Path:
        return VOICE_ROOT / self.voice / self.line.filename


def esp_records(blob: bytes, start: int, end: int, topic: int | None = None):
    cursor = start
    while cursor < end:
        if end - cursor < 24:
            raise ValueError(f"Truncated ESP header at {cursor:#x}")
        kind, size, flags, form_id = struct.unpack_from("<4sIII", blob, cursor)
        body = cursor + 24
        if kind == b"GRUP":
            if size < 24 or cursor + size > end:
                raise ValueError(f"Invalid ESP group at {cursor:#x}")
            yield from esp_records(blob, body, cursor + size, flags if form_id == 7 else topic)
            cursor += size
        else:
            if body + size > end:
                raise ValueError(f"Truncated ESP record {form_id:#x}")
            if kind in {b"QUST", b"DIAL", b"INFO"}:
                data = blob[body:body + size]
                if flags & 0x00040000:
                    length, = struct.unpack_from("<I", data)
                    data = zlib.decompress(data[4:])
                    if len(data) != length:
                        raise ValueError(f"Invalid compressed ESP record {form_id:#x}")
                yield kind, form_id, topic, list(esp_fields(data))
            cursor = body + size


def esp_fields(record: bytes):
    cursor = 0
    extended_size = None
    while cursor < len(record):
        if cursor + 6 > len(record):
            raise ValueError("Truncated ESP subrecord header")
        tag, size = struct.unpack_from("<4sH", record, cursor)
        cursor += 6
        if tag == b"XXXX":
            if size != 4 or extended_size is not None or cursor + size > len(record):
                raise ValueError("Invalid ESP extended subrecord size")
            extended_size, = struct.unpack_from("<I", record, cursor)
        else:
            if extended_size is not None:
                size, extended_size = extended_size, None
            if cursor + size > len(record):
                raise ValueError(f"Truncated ESP subrecord {tag!r}")
            yield tag, record[cursor:cursor + size]
        cursor += size
    if extended_size is not None:
        raise ValueError("Missing ESP extended subrecord")


def filename_for(quest_edid: str, topic_edid: str, form_id: int, response: int) -> str:
    info_hex = f"00{form_id & 0xFFFFFF:06X}"
    max_quest = 25 - len(topic_edid[:15])
    quest = quest_edid[:10] if len(quest_edid) > max_quest else quest_edid
    topic = topic_edid[:15 + (10 - len(quest))]
    return f"{quest}_{topic}_{info_hex}_{response}.fuz"


def dialogue_inventory(blob: bytes) -> list[Line]:
    if not blob.startswith(b"TES4"):
        raise ValueError("DeviousPlaytime.esp does not start with a TES4 record")
    records = list(esp_records(blob, 0, len(blob)))
    quest_edid = next(
        dict(fields)[b"EDID"].rstrip(b"\0").decode("ascii")
        for kind, form_id, _, fields in records if kind == b"QUST" and form_id == QUEST
    )
    topics = {}
    for kind, form_id, _, fields in records:
        if kind == b"DIAL":
            topic = dict(fields)
            if topic.get(b"QNAM") == struct.pack("<I", QUEST):
                topics[form_id] = topic[b"EDID"].rstrip(b"\0").decode("ascii")

    lines = []
    skipped = set()
    for kind, form_id, topic_id, fields in records:
        if kind != b"INFO" or topic_id not in topics:
            continue
        category, tone = "native", "neutral"
        if form_id == PUBLIC_INFO:
            category = tone = "bystander"
        elif topic_id == ASYNC_TOPIC:
            category = "async"
        if category != "bystander":
            for tag, value in fields:
                if tag != b"CTDA":
                    continue
                comparison, function, parameter = struct.unpack_from("<fH2xI", value, 4)
                if function == 74 and parameter in TONE_GLOBALS and comparison in (0.0, 1.0):
                    tone = "strict" if comparison == 1.0 else "playful"
                    break
        response = None
        for tag, value in fields:
            if tag == b"TRDT":
                response = value[12]
            if tag != b"NAM1":
                continue
            text = value.rstrip(b"\0").decode("ascii").strip()
            if form_id == FLUSH_INFO or not text:
                skipped.add(form_id)
                continue
            if not response:
                raise ValueError(f"INFO {form_id:#010x} has text without a response number")
            filename = filename_for(quest_edid, topics[topic_id], form_id, response)
            lines.append(Line(form_id, filename, text, tone, category))

    categories = Counter(line.category for line in lines)
    if len(topics) != 58 or categories != {"async": 462, "native": 112, "bystander": 1}:
        raise ValueError(f"Unexpected v1 ESP dialogue inventory: {len(topics)} topics, {dict(categories)}")
    if skipped != {FLUSH_INFO} or len({line.filename.casefold() for line in lines}) != len(lines):
        raise ValueError("Unexpected blank or duplicate v1 ESP dialogue response")
    return sorted(lines, key=lambda line: (line.category, line.form_id))


def voice_selection(names: list[str], available: dict[str, str]) -> list[str]:
    selected = []
    for name in names:
        if name.casefold() not in available:
            raise ValueError(f"No WAV and transcript pair for VoiceType {name}")
        voice = available[name.casefold()]
        if voice not in selected:
            selected.append(voice)
    return selected


def pilot_jobs(lines: list[Line]) -> tuple[list[Job], Job]:
    async_lines = [line for line in lines if line.category == "async"]
    longest = max(async_lines, key=lambda line: (len(line.text.split()), len(line.text)))
    example = next(line for line in async_lines if line.tone != longest.tone)
    native = {line.form_id: line for line in lines if line.category == "native"}
    pilot_native = (0x06000840, 0x06000844)
    if any(form_id not in native for form_id in pilot_native):
        raise ValueError("Missing required native dialogue for the five-line pilot")
    public = next(line for line in lines if line.category == "bystander")
    long_job = Job(DEFAULT_VOICE, longest)
    return [Job(DEFAULT_VOICE, example), long_job,
            *(Job(DEFAULT_VOICE, native[form_id]) for form_id in pilot_native),
            Job("MaleGuard", public)], long_job


def full_jobs(lines: list[Line], followers: list[str], bystanders: list[str]) -> list[Job]:
    public = next(line for line in lines if line.category == "bystander")
    jobs = []
    for voice in dict.fromkeys(followers + bystanders):
        if voice in followers:
            jobs.extend(Job(voice, line) for line in lines if line != public)
        if voice in bystanders:
            jobs.append(Job(voice, public))
    return jobs


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps(data, ensure_ascii=True, indent=2, allow_nan=False) + "\n", encoding="ascii")
    temp.replace(path)


@contextmanager
def fish_server(work: Path):
    config = work / "acpp_config.json"
    log_path = work / "audiocpp_server.log"
    (WORK / "ref_cache").mkdir(exist_ok=True)
    write_json(config, {
        "host": "127.0.0.1",
        "port": 8090,
        "backend": "cuda",
        "lazy_load": False,
        "models": [{
            "id": "fish",
            "family": "fish_audio",
            "path": str(MODEL),
            "task": "tts",
            "mode": "offline",
            "options": {"reference_cache_slots": 4, "reference_cache_dir": str(WORK / "ref_cache")},
        }],
    })
    try:
        with HTTP.open(URL + "/health", timeout=1):
            pass
    except error.HTTPError as exc:
        exc.close()
        raise RuntimeError(f"Port 8090 already serves HTTP: {exc.code}") from exc
    except error.URLError:
        pass
    else:
        raise RuntimeError("Port 8090 is already in use by an audio server")
    with log_path.open("wb") as log:
        server = subprocess.Popen(
            [AUDIO / "audiocpp_server.exe", "--config", config, "--no-ui", "--log"],
            cwd=AUDIO, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
            creationflags=NO_WINDOW,
        )
        try:
            until = time.monotonic() + 180
            while time.monotonic() < until:
                if server.poll() is not None:
                    raise RuntimeError(f"Fish server exited with code {server.returncode}. See {log_path}")
                try:
                    with HTTP.open(URL + "/health", timeout=2) as response:
                        if response.status == 200:
                            break
                except (OSError, error.URLError):
                    time.sleep(0.5)
            else:
                raise RuntimeError(f"Fish server failed to become ready. See {log_path}")
            yield
        finally:
            if server.poll() is None:
                server.terminate()
                try:
                    server.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()


def synthesize(job: Job) -> bytes:
    reference = VOICE_REFERENCE_STEMS.get(job.voice, job.voice)
    transcript = (VOICES / f"{reference}.txt").read_text(encoding="utf-8-sig").strip()
    if not transcript:
        raise ValueError(f"Empty reference transcript for {job.voice}")
    line = job.line
    payload = {
        "model": "fish",
        "input": TAGS[line.tone] + line.text.replace(SPACED_DASH, ", "),
        "voice_ref": str(VOICES / f"{reference}.wav"),
        "reference_text": transcript,
        "temperature": 0.9,
        "top_p": 0.85,
    }
    req = request.Request(URL + "/v1/audio/speech", json.dumps(payload).encode("ascii"),
                          {"Content-Type": "application/json"})
    try:
        with HTTP.open(req, timeout=150) as response:
            return response.read()
    except error.HTTPError as exc:
        with exc:
            detail = exc.read(512).decode("utf-8", errors="replace")
        raise RuntimeError(f"Fish HTTP {exc.code}: {detail}") from exc


def levels(samples: array) -> tuple[float, float]:
    rms = math.sqrt(sum(value * value for value in samples) / len(samples))
    peak = max(abs(value) for value in samples)
    return rms, peak


def dbfs(amplitude: float) -> float:
    return 20 * math.log10(amplitude / 32768) if amplitude else -math.inf


def checked_pcm(raw: bytes, text: str, long_pilot: bool) -> tuple[array, float, float, float]:
    with wave.open(io.BytesIO(raw), "rb") as audio:
        if (audio.getnchannels(), audio.getsampwidth(), audio.getframerate(), audio.getcomptype()) != WAVE_FORMAT:
            raise ValueError("Expected 44100 Hz, 16-bit, mono PCM WAV")
        frames = audio.getnframes()
        samples = array("h", audio.readframes(frames))
    duration = frames / WAVE_FORMAT[2]
    maximum = max(12.0, len(text) * 0.16 + 3.5)
    if len(samples) != frames or not 0.6 <= duration <= maximum:
        raise ValueError(f"Invalid or out-of-range WAV duration: {duration:.3f}s")
    if long_pilot and duration <= 7.0:
        raise ValueError(f"Long pilot line must exceed 7 seconds: {duration:.3f}s")
    if sys.byteorder != "little":
        samples.byteswap()
    rms, peak = levels(samples)
    if dbfs(rms) < -42.0:
        raise ValueError(f"Voice is too quiet: {dbfs(rms):.2f} dBFS RMS")
    return samples, duration, rms, peak


def audio_metrics(duration: float, rms: float, peak: float) -> dict:
    return {"duration_sec": round(duration, 4), "rms_dbfs": round(dbfs(rms), 3),
            "peak_dbfs": round(dbfs(peak), 3)}


def normalize(raw: bytes, out: Path, text: str, long_pilot: bool) -> dict:
    samples, duration, rms, peak = checked_pcm(raw, text, long_pilot)
    initial_rms = dbfs(rms)
    gain_db = min(6.0, max(-6.0, -20.0 - initial_rms))
    ceiling = math.floor(32768 * 10 ** (-1.5 / 20))
    gain = min(10 ** (gain_db / 20), ceiling / peak)
    normalized = array("h", (round(value * gain) for value in samples))
    norm_rms, norm_peak = levels(normalized)
    if sys.byteorder != "little":
        normalized.byteswap()
    with wave.open(str(out), "wb") as audio:
        audio.setnchannels(WAVE_FORMAT[0])
        audio.setsampwidth(WAVE_FORMAT[1])
        audio.setframerate(WAVE_FORMAT[2])
        audio.writeframes(normalized.tobytes())
    return audio_metrics(duration, norm_rms, norm_peak)


def run_tool(command: list, cwd: Path, timeout: int, *, hide_window: bool = False) -> None:
    startup = None
    if hide_window and os.name == "nt":
        startup = subprocess.STARTUPINFO(dwFlags=subprocess.STARTF_USESHOWWINDOW, wShowWindow=0)
    result = subprocess.run(command, cwd=cwd, timeout=timeout, stdin=subprocess.DEVNULL,
                            capture_output=True, startupinfo=startup, creationflags=NO_WINDOW)
    if result.returncode:
        details = result.stderr or result.stdout
        raise RuntimeError(f"{command[0].name} exited with {result.returncode}: {details[-512:]!r}")


def fuz_parts(blob: bytes) -> tuple[bytes, bytes]:
    if len(blob) <= 1024 or blob[:8] != b"FUZE\x01\0\0\0":
        raise ValueError("Invalid FUZE header or file length")
    lip_size, = struct.unpack_from("<I", blob, 8)
    if not 0 < lip_size < len(blob) - 24:
        raise ValueError("Invalid FUZE LIP length")
    lip = blob[12:12 + lip_size]
    xwm = blob[12 + lip_size:]
    if xwm[:4] != b"RIFF" or xwm[8:12] != b"XWMA":
        raise ValueError("Invalid FUZE XWM header")
    end = 8 + struct.unpack_from("<I", xwm, 4)[0]
    if end > len(xwm):
        raise ValueError("Truncated FUZE XWM")
    offset = 12
    valid_format = False
    while offset + 8 <= end:
        tag, size = struct.unpack_from("<4sI", xwm, offset)
        offset += 8
        if offset + size > end:
            raise ValueError("Truncated FUZE XWM chunk")
        if tag == b"fmt ":
            if size < 16:
                raise ValueError("Truncated FUZE XWM format")
            _, channels, rate, _, _, bits = struct.unpack_from("<HHIIHH", xwm, offset)
            if (channels, rate, bits) != (1, 44100, 16):
                raise ValueError(f"Expected a mono 44100 Hz, 16-bit XWM, got {channels}ch/{rate}Hz/{bits}bit")
            valid_format = True
        if tag == b"data" and size > 0 and valid_format:
            return lip, xwm
        offset += size + (size & 1)
    raise ValueError("Empty FUZE XWM audio data")


def staged_fuz(path: Path) -> bytes | None:
    try:
        data = path.read_bytes()
        fuz_parts(data)
    except (FileNotFoundError, ValueError):
        return None
    return data


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def metadata_path(work: Path, job: Job) -> Path:
    return work / "metrics" / job.voice / Path(job.line.filename).with_suffix(".json")


def wav_cache_path(job: Job) -> Path:
    return WORK / "wav_cache" / job.voice / Path(job.line.filename).with_suffix(".wav")


def cached_wav_metrics(job: Job, long_pilot: bool) -> dict | None:
    try:
        raw = wav_cache_path(job).read_bytes()
        _, duration, rms, peak = checked_pcm(raw, job.line.text, long_pilot)
    except (FileNotFoundError, ValueError, wave.Error, EOFError):
        return None
    metrics = audio_metrics(duration, rms, peak)
    if metrics["peak_dbfs"] > -1.5:
        return None
    return metrics | {"wav_sha256": digest(raw), "audio_source": "wav-cache"}


def render_job(job: Job, stage: Path, work: Path, temp: Path, attempt: int, long_pilot: bool,
               cached_audio: dict | None) -> None:
    wav = temp / "voice.wav"
    lip_wav = temp / "facefx_16k.wav"
    lip = temp / "voice.lip"
    xwm = temp / "voice.xwm"
    packed = temp / "voice.fuz"
    cache = wav_cache_path(job)
    if cached_audio is None:
        metrics = normalize(synthesize(job), wav, job.line.text, long_pilot)
        metrics.update({"wav_sha256": digest(wav.read_bytes()), "audio_source": "tts"})
        cache.parent.mkdir(parents=True, exist_ok=True)
        cache_tmp = temp / "cache.wav"
        shutil.copyfile(wav, cache_tmp)
        cache_tmp.replace(cache)
    else:
        metrics = cached_audio.copy()
        shutil.copyfile(cache, wav)

    run_tool([LIPGEN / "FaceFXWrapper.exe", "Skyrim", "USEnglish", "FonixData.cdf",
              wav, lip_wav, lip, job.line.text], LIPGEN, 30, hide_window=True)
    lip_bytes = lip.read_bytes()
    if not lip_bytes:
        raise ValueError("FaceFX returned empty LIP data")

    with wave.open(str(wav), "rb") as audio:
        rate = audio.getframerate()
    if rate != WAVE_FORMAT[2] or digest(wav.read_bytes()) != metrics["wav_sha256"]:
        raise ValueError(f"Expected an untouched 44100 Hz WAV before xWMAEncode, got {rate} Hz")
    run_tool([VOICEBOX / "tools/xWMAEncode.exe", wav, xwm], temp, 30)
    run_tool([VOICEBOX / "tools/fuz_extractor.exe", "-c", packed, lip, xwm], temp, 30)
    blob = packed.read_bytes()
    packed_lip, packed_xwm = fuz_parts(blob)
    if packed_lip != lip_bytes or packed_xwm != xwm.read_bytes():
        raise ValueError("FUZE payload does not match the LIP and XWM inputs")
    metrics.update({"attempts": attempt, "fuz_sha256": digest(blob), "wav_sample_rate_hz": rate})
    write_json(metadata_path(work, job), metrics)
    dest = stage / job.path
    dest.parent.mkdir(parents=True, exist_ok=True)
    packed.replace(dest)


def cached_metrics(work: Path, job: Job, blob: bytes) -> dict:
    try:
        metrics = json.loads(metadata_path(work, job).read_text(encoding="ascii"))
    except (FileNotFoundError, ValueError):
        return {}
    return metrics if metrics.get("fuz_sha256") == digest(blob) else {}


def collect_audio(jobs: list[Job], stage: Path, work: Path, *, pack_only: bool,
                  forced_jobs: set[Job], preserve_other_jobs: bool,
                  long_job: Job | None) -> tuple[list[Job], list[dict], list[dict]]:
    pending = {}
    records = []
    failures = []
    for job in jobs:
        if job in forced_jobs:
            pending[job] = None
            continue
        blob = staged_fuz(stage / job.path)
        is_long = job == long_job
        if blob is not None and (not is_long or (cached_metrics(work, job, blob).get("duration_sec") or 0) > 7):
            continue
        if preserve_other_jobs:
            raise ValueError(f"Dash-only refresh requires an existing valid FUZ for {job.path}")
        pending[job] = None if pack_only else cached_wav_metrics(job, is_long)
    to_synthesize = sum(cached is None for cached in pending.values())
    print(f"Audio jobs: {len(jobs)}, TTS: {to_synthesize}, WAV cache: {len(pending) - to_synthesize}, "
          f"staged FUZ: {len(jobs) - len(pending)}", flush=True)

    if pending and pack_only:
        raise ValueError(f"Pack-only staging is missing {len(pending)} required valid FUZ files")
    tools = []
    if pending:
        tools.extend((LIPGEN / "FaceFXWrapper.exe", LIPGEN / "FonixData.cdf",
                      VOICEBOX / "tools/xWMAEncode.exe", VOICEBOX / "tools/fuz_extractor.exe"))
    if to_synthesize:
        tools.extend((AUDIO / "audiocpp_server.exe", MODEL))
    for tool in tools:
        if not tool.is_file():
            raise FileNotFoundError(tool)

    complete = []
    previous_voice = None
    with fish_server(work) if to_synthesize else nullcontext():
        for index, job in enumerate(jobs, 1):
            if job.voice != previous_voice:
                print(f"[{index}/{len(jobs)}] {job.voice}", flush=True)
                previous_voice = job.voice
            if job in pending:
                errors = []
                for attempt in range(1, MAX_ATTEMPTS + 1):
                    try:
                        with tempfile.TemporaryDirectory(dir=work, prefix="audio-") as temp:
                            render_job(job, stage, work, Path(temp), attempt, job == long_job, pending[job])
                    except (OSError, ValueError, wave.Error, EOFError, RuntimeError, subprocess.SubprocessError) as exc:
                        detail = ascii(str(exc))
                        errors.append(detail)
                        print(f"[{index}/{len(jobs)}] {job.line.filename} attempt {attempt}: {detail}", flush=True)
                    else:
                        break
                else:
                    failures.append({"voice": job.voice, "filename": job.line.filename, "errors": errors})
                    write_json(work / "failed_lines.json", failures)
                    continue
            blob = (stage / job.path).read_bytes()
            lip, xwm = fuz_parts(blob)
            metrics = cached_metrics(work, job, blob)
            records.append({
                "voice": job.voice, "filename": job.line.filename,
                "form_id": f"0x{job.line.form_id:08X}", "tone": job.line.tone,
                "category": job.line.category, "duration_sec": metrics.get("duration_sec"),
                "rms_dbfs": metrics.get("rms_dbfs"), "peak_dbfs": metrics.get("peak_dbfs"),
                "fuz_bytes": len(blob), "lip_bytes": len(lip), "xwm_bytes": len(xwm),
                "wav_sample_rate_hz": metrics.get("wav_sample_rate_hz"),
                "xwm_sample_rate_hz": WAVE_FORMAT[2],
                "wav_sha256": metrics.get("wav_sha256"), "audio_source": metrics.get("audio_source"),
                "attempts": metrics.get("attempts"), "fuz_sha256": digest(blob),
            })
            complete.append(job)
            if index % 10 == 0 or index == len(jobs) or len(jobs) <= 5:
                print(f"[{index}/{len(jobs)}] checked {len(complete)}, failed {len(failures)}", flush=True)
    if not failures:
        (work / "failed_lines.json").unlink(missing_ok=True)
    return complete, records, failures


def verify_archive(path: Path, expected: dict[str, str]) -> dict:
    with path.open("rb") as stream:
        header = BSA_HEADER.unpack(stream.read(BSA_HEADER.size))
        magic, version, folder_start, flags, n_folders, n_files, dir_bytes, name_bytes, types = header
        if magic != b"BSA\0" or version != 105 or folder_start != BSA_HEADER.size:
            raise ValueError("Expected an SSE v105 BSA header")
        if flags & 0x3 != 0x3 or flags & 0x104 or n_files != len(expected) or not (types & 0x10):
            raise ValueError("Unexpected BSA directory, compression, voice type or file count flags")
        folders = [BSA_FOLDER.unpack(stream.read(BSA_FOLDER.size)) for _ in range(n_folders)]
        table = []
        directory_bytes = 0
        for _, count, _, offset in folders:
            if offset != stream.tell() + name_bytes:
                raise ValueError("BSA folder offset does not match file record table")
            length, = stream.read(1)
            directory = stream.read(length)
            if not directory.endswith(b"\0"):
                raise ValueError("BSA directory name is not NUL-terminated")
            directory_bytes += length
            folder = directory[:-1].decode("ascii")
            for _ in range(count):
                _, size, data_offset = BSA_FILE.unpack(stream.read(BSA_FILE.size))
                table.append((folder, size, data_offset))
        names = stream.read(name_bytes).split(b"\0")
        if directory_bytes != dir_bytes or len(table) != n_files or len(names) != n_files + 1 or names[-1]:
            raise ValueError("BSA path table size or entry count does not match its header")
        start = stream.tell()
        end = path.stat().st_size
        seen = set()
        payloads = []
        for (folder, size, offset), name in zip(table, names[:-1]):
            entry = (folder + "\\" + name.decode("ascii")).casefold()
            if entry not in expected or entry in seen or "_0000083f_" in entry:
                raise ValueError(f"Unexpected or duplicate BSA entry {entry}")
            if size & 0xC0000000 or offset < start or offset + size > end:
                raise ValueError(f"Compressed or out-of-bounds BSA entry {entry}")
            stream.seek(offset)
            blob = stream.read(size)
            fuz_parts(blob)
            if digest(blob) != expected[entry]:
                raise ValueError(f"Archived FUZ differs from staging: {entry}")
            seen.add(entry)
            payloads.append((offset, offset + size))
        payloads.sort()
        if any(left[1] > right[0] for left, right in zip(payloads, payloads[1:])):
            raise ValueError("Overlapping BSA payloads")
    return {"version": version, "compressed": False, "flags": flags, "file_count": n_files,
            "folder_count": n_folders, "validated_fuz": len(seen), "flush_entries": 0, "bytes": end}


def package(stage: Path, work: Path, output: Path, jobs: list[Job], records: list[dict]) -> dict:
    with tempfile.TemporaryDirectory(dir=work, prefix="archive-") as temp_dir:
        temp = Path(temp_dir)
        # Archive.exe strips the Data component when computing game-relative names.
        for job in jobs:
            asset = temp / "Data" / job.path
            asset.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(stage / job.path, asset)
        group = temp / "files.txt"
        group.write_text("\n".join(str(job.path) for job in jobs) + "\n", encoding="ascii")
        commands = temp / "pack.txt"
        commands.write_text("\n".join((
            f"Log: {work / 'archive.log'}", "New Archive", "Check: Voices",
            "Check: Retain Directory Names", "Check: Retain File Names",
            "Set File Group Root: Data\\", "Add File Group: files.txt",
            "Save Archive: DeviousPlaytime.bsa", "",
        )), encoding="ascii")
        run_tool([ARCHIVE, commands.name], temp, 120, hide_window=True)
        bsa = temp / "DeviousPlaytime.bsa"
        hashes = {str(job.path).casefold(): record["fuz_sha256"] for job, record in zip(jobs, records)}
        report = verify_archive(bsa, hashes)
        with bsa.open("rb") as stream:
            sha256 = hashlib.sha256()
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                sha256.update(chunk)
        output.parent.mkdir(parents=True, exist_ok=True)
        bsa.replace(output)
    return report | {"path": str(output), "sha256": sha256.hexdigest(), "packer": "Creation Kit Archive.exe"}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--pilot-test", action="store_true", help="Verify five lines in an isolated micro archive")
    modes.add_argument("--pack-only", action="store_true", help="Require existing valid staged FUZ files for the selected scope")
    modes.add_argument("--force-spaced-dashes", action="store_true",
                       help="Regenerate lines containing a spaced dash and repack with the other staged lines")
    parser.add_argument("--force", action="store_true", help="Regenerate selected audio, ignoring staged FUZ and WAV caches")
    parser.add_argument("--voices", nargs="+", default=[DEFAULT_VOICE], help="Full-coverage follower VoiceTypes")
    parser.add_argument("--bystanders", nargs="+", default=["all"], help="Public Show VoiceTypes, all, or none")
    args = parser.parse_args()
    if args.pack_only and args.force:
        parser.error("--force cannot be combined with --pack-only")
    if args.force_spaced_dashes and args.force:
        parser.error("--force cannot be combined with --force-spaced-dashes")
    esp_bytes = ESP.read_bytes()
    esp_hash = digest(esp_bytes)
    lines = dialogue_inventory(esp_bytes)
    available = {p.stem.casefold(): p.stem for p in sorted(VOICES.glob("*.wav"))
                 if re.fullmatch(r"[A-Za-z][A-Za-z0-9]*", p.stem) and p.with_suffix(".txt").is_file()}
    for voice, reference in VOICE_REFERENCE_STEMS.items():
        if reference.casefold() in available:
            available[voice.casefold()] = voice
            available[reference.casefold()] = voice
    work = WORK / "pilot" if args.pilot_test else WORK
    stage = work / "stage"
    output = work / "DeviousPlaytime.bsa" if args.pilot_test else MO2_OUTPUT
    long_job = None
    if args.pilot_test:
        jobs, long_job = pilot_jobs(lines)
        voice_selection([DEFAULT_VOICE, "MaleGuard"], available)
    else:
        followers = voice_selection(args.voices, available)
        generic = [voice for voice in available.values() if voice not in VOICE_REFERENCE_STEMS]
        if args.bystanders == ["all"]:
            if len(generic) != 33:
                raise ValueError(f"Expected 33 paired generic voice references, found {len(generic)}")
            bystanders = generic
        else:
            bystanders = [] if args.bystanders == ["none"] else voice_selection(args.bystanders, available)
        jobs = full_jobs(lines, followers, bystanders)

        # Keep additional voices from earlier complete or partially staged runs when expanding coverage.
        known = {str(job.path).casefold(): job for job in full_jobs(lines, list(available.values()), list(available.values()))}
        requested = {str(job.path).casefold() for job in jobs}
        extras = []
        for asset in sorted((stage / VOICE_ROOT).glob("*/*.fuz")):
            key = str(asset.relative_to(stage)).casefold()
            if key in known and key not in requested and staged_fuz(asset) is not None:
                extras.append(known[key])
        group_order = dict.fromkeys(job.voice for job in jobs + extras)
        rank = {voice: index for index, voice in enumerate(group_order)}
        jobs = sorted(jobs + extras, key=lambda job: rank[job.voice])
        if output.parent.exists() and any(path.name != output.name for path in output.parent.iterdir()):
            raise ValueError(f"Expected a voice-pack mod directory dedicated to {output.name}: {output.parent}")

    if args.force:
        forced_jobs = set(jobs)
    elif args.force_spaced_dashes:
        forced_jobs = {job for job in jobs if SPACED_DASH in job.line.text}
    else:
        forced_jobs = set()

    work.mkdir(parents=True, exist_ok=True)
    print("ESP dialogue inventory: 462 async, 112 native, 1 Public Show, 1 skipped flush INFO", flush=True)
    complete, records, failures = collect_audio(
        jobs, stage, work, pack_only=args.pack_only, forced_jobs=forced_jobs,
        preserve_other_jobs=args.force_spaced_dashes, long_job=long_job,
    )
    if digest(ESP.read_bytes()) != esp_hash:
        raise RuntimeError("The ESP changed during the voice pack build")
    archive = None
    if not failures and ARCHIVE.is_file():
        archive = package(stage, work, output, complete, records)
    elif not failures:
        raise FileNotFoundError(ARCHIVE)
    async_durations = [row["duration_sec"] for row in records
                       if row["category"] == "async" and row["duration_sec"] is not None]
    outliers = [f"{row['voice']}/{row['filename']}" for row in records
                if row["category"] == "async" and (row["duration_sec"] or 0) > PROXY_LIMIT_SEC]
    manifest = {
        "mode": "micro-pilot" if args.pilot_test else "v1",
        "force": args.force,
        "force_spaced_dashes": args.force_spaced_dashes,
        "status": "passed" if archive else "failed",
        "esp_sha256": esp_hash,
        "esp_unchanged": True,
        "archive": archive,
        "summary": {
            "expected_files": len(jobs), "valid_files": len(complete), "failed_files": len(failures),
            "forced_files": len(forced_jobs),
            "by_voice": dict(Counter(row["voice"] for row in records)),
            "by_category": dict(Counter(row["category"] for row in records)),
            "max_async_duration_sec": max(async_durations, default=None),
            "outliers": {"async_over_proxy_cap": outliers,
                         "missing_audio_metrics": sum(row["duration_sec"] is None for row in records)},
        },
        "lines": records,
    }
    manifest_path = work / "voicepack_manifest.json"
    write_json(manifest_path, manifest)
    if failures:
        print(f"Incomplete voice pack: {len(failures)} lines failed. See {work / 'failed_lines.json'}", flush=True)
        return 1
    print(f"Verified {archive['file_count']} uncompressed SSE v105 FUZ entries in {output}", flush=True)
    print(f"Manifest: {manifest_path}", flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError, struct.error, subprocess.SubprocessError) as exc:
        sys.exit(f"Voice pack build failed: {ascii(str(exc))}")
