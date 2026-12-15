"""Assemble a clean Playtime development candidate after native and Papyrus builds."""
from pathlib import Path
from shutil import copyfile
import struct
import subprocess
import sys
import uuid

import build_plugin

ROOT = Path(__file__).resolve().parents[2]
JSON_DIR = Path("SKSE/Plugins/StorageUtilData/DeviousPlaytime")


def clean_script(path):
    raw = path.read_bytes()
    if raw[:8] != bytes.fromhex("fa57c0de03020001"):
        raise ValueError(path)
    # Only replace the debug header's source path, user name and host name.
    pos = 16
    for _ in range(3):
        pos += 2 + struct.unpack_from(">H", raw, pos)[0]
    source = (path.stem + ".psc").encode("ascii")
    return raw[:16] + struct.pack(">H", len(source)) + source + bytes(4) + raw[pos:]


def stage():
    if not __debug__:
        raise RuntimeError("Verification requires Python assertions")
    output = ROOT / "build/candidates" / uuid.uuid4().hex
    output.mkdir(parents=True, exist_ok=False)
    files = [Path("SKSE/Plugins/DeviousPlaytime." + suffix) for suffix in ("dll", "ini")]
    files += [JSON_DIR / (name + ".json") for name in
              ("actions", "animations", "dialogue_en", "dialogue_zh", "strategies")]
    files += [Path("SKSE/Plugins/DeviousPlaytime") / (name + ".json")
              for name in ("device_exclusions", "device_preferences")]
    files += [Path("Interface/Translations") / ("DeviousPlaytime_" + lang + ".txt")
              for lang in ("english", "chinesesimp")]
    scripts = [src.relative_to(ROOT) for src in (ROOT/"Source/Scripts").glob("DPT*.psc")]
    for name in files + scripts:
        target = output / name
        target.parent.mkdir(parents=True, exist_ok=True)
        copyfile(ROOT / name, target)
    (output / "Scripts").mkdir()
    binaries = [Path("Scripts") / src.with_suffix(".pex").name for src in scripts]
    for name in binaries:
        (output/name).write_bytes(clean_script(ROOT/name))
    # Rebuild only in staging. Protect dialogue IDs, briefing flags and voice filenames.
    generated = [Path("DeviousPlaytime.esp"), Path("Seq/DeviousPlaytime.seq"), JSON_DIR/"speech_events.json"]
    reference = {name:(ROOT/name).read_bytes() for name in generated}
    build_plugin.MOD = output
    build_plugin.build()
    for name, original in reference.items():
        if (output/name).read_bytes() != original:
            raise ValueError(f"Generated file differs from reviewed baseline: {name}")
    expected = set(files + scripts + binaries + generated)
    assert len(expected)==38 and expected=={p.relative_to(output) for p in output.rglob("*") if p.is_file()}
    subprocess.run([sys.executable, "-B", str(Path(__file__).with_name("verify_package.py")), str(output)],check=True)
    print(output)


if __name__ == "__main__":
    stage()
