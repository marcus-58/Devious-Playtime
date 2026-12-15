"""Deep independent verifier for Devious Playtime (repo or MO2 mod directory)."""
import configparser
import ctypes
import json
import math
import re
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
MOD = Path(sys.argv[1]) if len(sys.argv) > 1 else REPO

EXPECTED_SCRIPTS = {
    "DPTController",
    "DPTDirector",
    "DPTActionExecutor",
    "DPTDeviceManager",
    "DPTMinigameManager",
    "DPTAnimationAdapter",
    "DPTPlayerMenu",
    "DPTDialogueProxy",
    "DPTConfigLoader",
    "DPTMCM",
    "DPTPlayerAlias",
    "DPTNative",
}

EXPECTED_MASTERS = [
    "Skyrim.esm",
    "Devious Devices - Integration.esm",
    "Devious Devices - Contraptions.esm",
    "SkyUI_SE.esp",
    "SexLab.esm",
    "DeviousMechanics.esp",
]

def parse_pex_functions(pex_bytes: bytes, script_name: str):
    """Parse Skyrim SE PEX (3.2 big-endian) and return set of compiled function/event names."""
    assert pex_bytes[:4] == bytes.fromhex("fa57c0de"), f"Bad PEX magic in {script_name}.pex"
    maj, minv, game_id = struct.unpack_from(">BBH", pex_bytes, 4)
    assert (maj, minv, game_id) == (3, 2, 1), f"Unexpected PEX version {(maj, minv, game_id)} in {script_name}.pex"
    off = 16  # magic(4) + ver(2) + game(2) + compileTime(8)

    def read_str():
        nonlocal off
        n, = struct.unpack_from(">H", pex_bytes, off)
        off += 2
        s = pex_bytes[off : off + n].decode("utf-8", "replace")
        off += n
        return s

    _src_file = read_str()
    _user = read_str()
    _machine = read_str()
    st_cnt, = struct.unpack_from(">H", pex_bytes, off)
    off += 2
    strings = [read_str() for _ in range(st_cnt)]

    has_dbg, = struct.unpack_from(">B", pex_bytes, off)
    off += 1
    assert has_dbg == 1, f"{script_name}.pex missing debug function table required for export verification"
    off += 8  # modTime
    fn_cnt, = struct.unpack_from(">H", pex_bytes, off)
    off += 2
    exported = set()
    for _ in range(fn_cnt):
        o_idx, _s_idx, f_idx, _ftype = struct.unpack_from(">HHHB", pex_bytes, off)
        off += 7
        line_cnt, = struct.unpack_from(">H", pex_bytes, off)
        off += 2 + 2 * line_cnt
        if strings[o_idx].lower() == script_name.lower():
            exported.add(strings[f_idx])
    return exported


# 1. Verify Papyrus sources & PEX (12/12 pairs, compiled PEX exports match every PSC Function/Event!)
sources = {p.stem: p.read_text(encoding="utf-8-sig") for p in (MOD / "Source/Scripts").glob("*.psc")}
pexes = {p.stem for p in (MOD / "Scripts").glob("*.pex")}
assert sources.keys() == EXPECTED_SCRIPTS, f"PSC mismatch: {sources.keys() ^ EXPECTED_SCRIPTS}"
assert pexes == EXPECTED_SCRIPTS, f"PEX mismatch: {pexes ^ EXPECTED_SCRIPTS}"
pex_exports = {}
for name in sorted(EXPECTED_SCRIPTS):
    data = (MOD / f"Scripts/{name}.pex").read_bytes()
    assert name.lower().encode() in data.lower(), f"Script name missing in {name}.pex"
    fns = parse_pex_functions(data, name)
    pex_exports[name] = {fn.lower(): fn for fn in fns}
    code_no_comments = re.sub(r";[^\n]*", "", sources[name])
    declared = set(
        re.findall(r"(?im)^\s*(?:(?:[A-Za-z0-9_\[\]]+\s+)?Function|Event)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(", code_no_comments)
    )
    missing_in_pex = sorted(d for d in declared if d.lower() not in pex_exports[name])
    assert not missing_in_pex, f"Stale {name}.pex missing compiled Function/Event(s): {missing_in_pex}"

# A player orgasm is an observation, not the end of the entire reward.
director = sources["DPTDirector"]
observed = director.split("Event OnCoreOrgasm(", 1)[1].split("EndEvent", 1)[0]
settled = director.split("Function TickReward()", 1)[1].split("EndFunction", 1)[0]
scene_end = sources["DPTAnimationAdapter"].split("Event OnOtherSceneEnd(", 1)[1].split("EndEvent", 1)[0]
assert "_rewardSucceeded = True" in observed and "_roundOrgasms +=" not in observed
assert "HasOrgasmPermission = False" not in observed + scene_end
assert settled.count("_roundOrgasms += 1") == settled.count("TriggerContinueCheckInDialogue()") == 1
assert "RewardVibrationBusy()" in settled and "RewardSceneActive()" in settled
assert "If !_rewardSucceeded && !_rewardRetried" in settled and "zadNGOrgasmFaction" in settled
assert "GetDirector().TickReward()" in sources["DPTController"]
print("Reward: scheduler owns settlement, event and scene handlers preserve permission.")

# Architectural invariants:
# - ONLY DPTController may call RegisterForSingleUpdate / VibrateEffectAsync / StopVibrating
# - ZERO Debug.MessageBox calls anywhere
# - ZERO UIListMenu usage anywhere (native Dialogue Tree + UIWheelMenu radial wheel only!)
# - ZERO silent 19s PlayHornyAnimation calls (must use StartThirdPersonAnimation + SexlabMoan!)
# - ONLY the guarded nearby Dom call and the existing ObjectReference proxy calls may use Say
guarded_speech = """
Bool useDirect = cfg.GetIniBool("Presentation", "bUseDirectActorSpeech", True)
Bool nearby = c.IsDomNearby(2048.0)
Bool inDialogue = UI.IsMenuOpen("Dialogue Menu") || c.ContractDomRef.IsInDialogueWithPlayer()
If useDirect && nearby
If !inDialogue && c.ContractDomRef.Is3DLoaded() && !c.ContractDomRef.IsDead() && !c.ContractDomRef.IsDisabled()
If _speechActive && _speechProxyRef != None && !_speechProxyRef.IsDeleted() && !_speechProxyRef.IsDisabled()
_speechProxyRef.Disable()
EndIf
_speechActive = False
_speechClearRem = 0.0
c.ContractDomRef.Say(c.DomSpeechTopic, None, False)
spoken = True
ElseIf inDialogue
_speechDispatching = False
Return
EndIf
EndIf
""".casefold()
adapter_say_calls = sorted(line.casefold() for line in (
    "c.ContractDomRef.Say(c.DomSpeechTopic, None, False)",
    "_speechProxyRef.Say(c.DomSpeechClearTopic, c.ContractDomRef, False)",
    "proxy.Say(c.DomSpeechTopic, c.ContractDomRef, False)",
    "proxy.Say(c.DomSpeechTopic, c.ContractDomRef, True)",
))
for name, src in sources.items():
    code = re.sub(r";[^\n]*", "", src)
    assert "Debug.MessageBox" not in code, f"Forbidden Debug.MessageBox in {name}.psc"
    assert "UIListMenu" not in code, f"Forbidden UIListMenu in {name}.psc (must use Dialogue Tree or UIWheelMenu!)"
    assert "PlayHornyAnimation" not in code, f"Forbidden silent 19s PlayHornyAnimation in {name}.psc"
    lines = [line.strip().casefold() for line in code.splitlines() if line.strip()]
    say_calls = [
        line for line in lines for _ in re.finditer(r"\.\s*say\s*\(", line)
    ]
    if name == "DPTAnimationAdapter":
        dispatch = re.search(r"(?m)^function domspeakwithtamperguard\([^\n]*\n(.*?)\nendfunction$", "\n".join(lines), re.S | re.M)
        assert dispatch and guarded_speech in "\n" + dispatch.group(1) + "\n", (
            "The direct ContractDomRef.Say call must be inside all six nearby speech gates."
        )
        assert "objectreference _speechproxyref = none" in lines
        assert "objectreference proxy = none" in dispatch.group(1).splitlines()
        assert sorted(say_calls) == adapter_say_calls, f"Unexpected Say call in {name}.psc"
    else:
        assert not say_calls, f"Forbidden Say call in {name}.psc: {say_calls}"
    if name != "DPTController":
        assert "RegisterForSingleUpdate" not in code, f"Forbidden RegisterForSingleUpdate in {name}.psc"
        assert "VibrateEffectAsync" not in code, f"Forbidden raw VibrateEffectAsync in {name}.psc"
        assert "StopVibrating" not in code, f"Forbidden raw StopVibrating in {name}.psc"

menu_source = re.sub(r";[^\n]*", "", sources["DPTPlayerMenu"])
for function, condition in (
    ("OpenActiveSubMenu", "!c.HasAnyActivePlay()"),
    ("RunDialogueActiveAction", "!c.HasAnyActivePlay() && aiPick != 5"),
):
    body = re.search(rf"(?ims)^Function {function}\([^\n]*\)\n(.*?)^EndFunction\b", menu_source)
    assert body and re.search(
        rf"(?im)^[ \t]*If {re.escape(condition)}[ \t]*\n"
        r'[ \t]*Debug\.Notification\("[\x20-\x7e]+"\)[ \t]*\n'
        r"[ \t]*Return[ \t]*\n[ \t]*EndIf[ \t]*$",
        body.group(1),
    ), f"Missing Idle gate in DPTPlayerMenu.{function}"
print("Papyrus: both Playtime menu entry points have the Idle gate.")

proxy_fns_psc = set(re.findall(r"Function\s+(Fragment_\w+)\s*\(", sources["DPTDialogueProxy"]))
proxy_fns = {fn for fn in pex_exports["DPTDialogueProxy"].values() if fn.startswith("Fragment_")}
assert proxy_fns == proxy_fns_psc, f"DPTDialogueProxy.pex fragment mismatch vs PSC: {proxy_fns ^ proxy_fns_psc}"
print(
    f"Papyrus: all {len(EXPECTED_SCRIPTS)} PSC/PEX pairs valid (0xFA57C0DE, compiled PEX exports verified), "
    f"scheduler/vibration/zero-MessageBox/zero-UIListMenu/voiced-anim invariants hold ({len(proxy_fns)} compiled fragments)."
)

# 2. Verify JSON configs, speech_events.json & dialogue packs
json_dir = MOD / "SKSE/Plugins/StorageUtilData/DeviousPlaytime"
for jf in ("strategies.json", "actions.json", "animations.json", "speech_events.json", "dialogue_en.json", "dialogue_zh.json"):
    p = json_dir / jf
    assert p.is_file(), f"Missing JSON: {p}"
    obj = json.loads(p.read_text(encoding="utf-8"))
    assert set(obj.keys()) <= {"int", "float", "string", "stringList", "intList", "floatList"}, f"Invalid top bucket in {jf}"

def verify_animations(data, director):
    strings, numbers = data["string"], data["int"]
    body = director.split("Function RunRandomDirectTease()", 1)[1].split("EndFunction", 1)[0]
    pool = re.findall(r'(?m)^\s*pool\[(\d+)\]\s*=\s*"(\w+)"', body)
    actions = {name for _, name in pool}
    assert len(actions) == len(pool) == int(re.search(r"new String\[(\d+)\]", body)[1])
    assert [int(i) for i, _ in pool] == list(range(len(pool)))
    assert f"Utility.RandomInt(0, {len(pool)-1})" in body
    alternatives = {
        "anim.kiss_whisper.ff_alt1": "Kissing,FF",
        "anim.grope_genital.ff_alt1": "Fingering,FF",
        "anim.finger_vaginal.ff_alt1": "Fingering,FF",
    }
    assert {k:v for k,v in strings.items() if "_alt" in k} == alternatives, alternatives
    for act in sorted(actions | {"serve_hand", "serve_oral", "reward"}):
        for pair in ("ff", "fm"):
            prefix = f"anim.{act}.{pair}"
            if act in {"tease_nipples", "verbal_tease"}:
                key = prefix + "_mode"
                assert strings.get(key) == "light" and prefix+"_req" not in strings, key
                continue
            req, opt = prefix+"_req", prefix+"_opt"
            assert prefix+"_mode" not in strings, prefix
            assert isinstance(strings.get(req), str) and strings[req].strip(), req
            assert isinstance(strings.get(opt), str), opt
            tokens = {t.strip().lower() for t in strings[req].split(",")}
            assert not tokens.intersection({"", "foreplay"}), req
            if act in actions:
                assert tokens - {"ff", "fm", "mf", "lesbian", "straight", "sex"}, req
                assert (pair == "ff") == ("lesbian" in tokens), req
                key = f"anim.{act}.stages"
                assert type(numbers.get(key)) is int and 1 <= numbers[key] <= 127, key
    print(f"Animation queries: {len(actions)} random actions, both pairs, stage limits and light-only modes checked.")


verify_animations(json.loads((json_dir / "animations.json").read_text(encoding="utf-8")), director)

en_dlg = json.loads((json_dir / "dialogue_en.json").read_text(encoding="utf-8"))["stringList"]
zh_dlg = json.loads((json_dir / "dialogue_zh.json").read_text(encoding="utf-8"))["stringList"]
assert set(en_dlg) == set(zh_dlg), f"Dialogue key mismatch: {set(en_dlg) ^ set(zh_dlg)}"
for k in en_dlg:
    assert len(en_dlg[k]) == len(zh_dlg[k]) and len(en_dlg[k]) > 0, f"Dialogue count mismatch on {k}"

speech_map = json.loads((json_dir / "speech_events.json").read_text(encoding="utf-8"))["int"]
dom_events = sorted(k[len("playful."):] for k in en_dlg if k.startswith("playful."))
expected_dom_infos = 0
for idx, ev in enumerate(dom_events, start=1):
    assert speech_map.get(f"event.{ev}") == idx, f"speech_events.json mismatch for event.{ev}"
    cnt = len(en_dlg[f"playful.{ev}"])
    assert speech_map.get(f"count.{ev}") == cnt, f"speech_events.json count mismatch for count.{ev}"
    expected_dom_infos += cnt * 2
print(f"JSON: all 6 JsonUtil files valid ({len(en_dlg)} dialogue keys, {len(dom_events)} Dom speech events / {expected_dom_infos} spoken INFOs).")

# 2b. Verify native scanner DLL & dual scanner JSON configs
dll_path = MOD / "SKSE/Plugins/DeviousPlaytime.dll"
assert dll_path.is_file() and dll_path.stat().st_size > 16384, f"Missing or invalid DLL: {dll_path}"
dll = dll_path.read_bytes()
assert dll[:2] == b"MZ" and b"DeviousPlaytime native scanner plugin v1.1.1 loading..." in dll
if sys.platform=="win32":
    class PluginInfo(ctypes.Structure):
        _fields_=[("version",ctypes.c_uint32),("name",ctypes.c_char_p),("pluginVersion",ctypes.c_uint32)]
    lib=ctypes.CDLL(str(dll_path.resolve()))
    info=PluginInfo()
    lib.SKSEPlugin_Query.argtypes=[ctypes.c_void_p,ctypes.POINTER(PluginInfo)]
    lib.SKSEPlugin_Query.restype=ctypes.c_bool
    assert lib.SKSEPlugin_Query(None,ctypes.byref(info)) and info.name == b"DeviousPlaytime"
    metadata=(ctypes.c_uint32*195).in_dll(lib, "SKSEPlugin_Version")
    assert lib.SKSEPlugin_Load and tuple(metadata[:2])==(1,0x01010010) and metadata[194]&1
    assert info.pluginVersion == 0x01010010
assert b"TraceInteraction" in dll and b"bTraceInteractions" in dll
assert not re.search(rb"[A-Za-z]:\\[A-Za-z0-9 _.()-]+\\", dll), "Unexpected local source path"
# Check the consumer and compiled symbols. Missing/old DLLs must never reach the three new calls.
consumer = sources["DPTController"]
games = sources["DPTMinigameManager"]
pex_ctrl = (MOD / "Scripts/DPTController.pex").read_bytes()
pex_games = (MOD / "Scripts/DPTMinigameManager.pex").read_bytes()
assert 'SKSE.GetPluginVersion("DeviousMechanics") >= 0x01010010' in consumer
assert b"OrgasmEnabled" in pex_ctrl and b"DeviousMechanics" in pex_ctrl
for path in ("OSLAroused", "SexlabArousedNG", "slaArousal", "BSSOSLBridge","GetActorArousal"):
    assert path.lower() not in consumer.lower() and path.lower().encode() not in pex_ctrl.lower()
for name in ("GetPlayerArousal","GetResistReductionPerSecond","GetVibrationGainPerSecond"):
    source, binary = (consumer,pex_ctrl) if name=="GetPlayerArousal" else (games,pex_games)
    assert "BSSNative."+name+"(" in source and name.lower().encode() in binary.lower(), name
surf = games.split("Function TickMinigame(",1)[1].split("ElseIf _activeGame == 2",1)[1].split("ElseIf _activeGame == 3",1)[0]
for forbidden in ("GetVibratorMultiplier", "GetSensitivity", "GetResistEfficiency", "IncreaseBaseSpeed",
                  "ResistBaseSpeed", "GetPlayerArousal", "0.004"):
    assert forbidden not in surf, forbidden
assert "While k <= 5" in surf and "gTarget - bestRate" in surf
assert "CancelIfMeterUnavailable()" in games and "EndTrialObjective(0)" in games
print("Mechanics 1.1.1: cached arousal, both forecast APIs and trial gating verified.")

scan_dir = MOD / "SKSE/Plugins/DeviousPlaytime"
excl_obj = json.loads((scan_dir / "device_exclusions.json").read_text(encoding="utf-8"))
assert isinstance(excl_obj.get("exclude_mods"), list) and isinstance(excl_obj.get("exclude_patterns"), list)
pref_obj = json.loads((scan_dir / "device_preferences.json").read_text(encoding="utf-8"))
presets = pref_obj.get("presets", [])
assert isinstance(presets, list) and len(presets) >= 2 and presets[0].get("id") == "none"
seen_pids = set()
auto_cnt = 0
for p in presets:
    pid = p.get("id", "").strip().lower()
    lbl = p.get("label", "").strip()
    assert pid and lbl and pid not in seen_pids, f"Invalid/duplicate preset entry: {p}"
    seen_pids.add(pid)
    if p.get("auto_theme"):
        auto_cnt += 1
assert auto_cnt >= 1, "At least one auto_theme preset expected in device_preferences.json"
print(f"Native Scanner: DeviousPlaytime.dll ({dll_path.stat().st_size} bytes) + {len(presets)} presets ({auto_cnt} auto_theme) + exclusions verified.")

# 3. Verify translation, help, INI and Papyrus registration coverage.
script_text = "\n".join(sources.values())
referenced_keys = set(re.findall(r'"(\$DPT_\w+)"', script_text))
for lang in ("english", "chinesesimp"):
    tp = MOD / f"Interface/Translations/DeviousPlaytime_{lang}.txt"
    raw = tp.read_bytes()
    assert raw.startswith(b"\xff\xfe"), f"Missing UTF-16 LE BOM in {tp.name}"
    text = raw.decode("utf-16")
    if lang == "english":
        assert text.isascii(), tp.name
    rows = [line.split("\t") for line in text.splitlines()]
    assert all(len(row) == 2 and row[0].startswith("$DPT_") and row[1].strip() for row in rows), tp.name
    mapping = dict(rows)
    assert len(mapping) == len(rows), f"Duplicate keys in {tp.name}"
    assert referenced_keys == mapping.keys(), f"Translation mismatch in {tp.name}: {referenced_keys ^ mapping.keys()}"
print(f"Translations: EN/ZH UTF-16 LE BOM files match all {len(referenced_keys)} $DPT_* keys.")

mcm = sources["DPTMCM"]
page = mcm.split("Event OnPageReset", 1)[1].split("EndEvent", 1)[0]
highlight = mcm.split("Event OnOptionHighlight", 1)[1].split("EndEvent", 1)[0]
option_ids = set(re.findall(r'(\b_oid\w+)\s*=\s*Add\w+Option\(', page))
help_ids = {
    option for condition in re.findall(r'If (.+)\n\s+SetInfoText\(', highlight)
    for option in re.findall(r'aiOption == (_oid\w+)', condition)
}
assert len(option_ids) == 43 and help_ids == option_ids, option_ids ^ help_ids
assert len(re.findall(r'_oidStat\w+\s*=\s*AddTextOption\([^\n]+OPTION_FLAG_DISABLED\)',page)) == 7
print("MCM: all 43 options have help, including seven read-only status rows.")

ini = configparser.ConfigParser(interpolation=None)
ini.optionxform = str
with (MOD / "SKSE/Plugins/DeviousPlaytime.ini").open(encoding="utf-8-sig") as stream:
    ini.read_file(stream)
assert set(ini.sections()) == {"General", "Director", "Minigames", "Punishments", "AntiTamper", "Presentation"}
ini_keys = {(section,key) for section in ini.sections() for key in ini[section]}
ini_cpp = (REPO / "native/IniConfig.cpp").read_text(encoding="utf-8")
numeric_defaults = re.findall(r'\bread\("([^"]+)", "([^"]+)", ([-.\df]+),', ini_cpp)
bool_defaults = re.findall(r'\breadBool\("([^"]+)", "([^"]+)", (true|false)\);', ini_cpp)
assert bool_defaults == [("Presentation", "bUseDirectActorSpeech", "true"),
                         ("Presentation", "bTraceInteractions", "false")]
known_keys = {(section, key) for section, key, _ in numeric_defaults + bool_defaults}
assert len(ini_keys) == 75 and ini_keys == known_keys, ini_keys ^ known_keys
for section,key,default in numeric_defaults:
    value = float(ini[section][key]) if key.startswith("f") else int(ini[section][key])
    assert math.isfinite(value) and value == float(default.rstrip("f")), key
    assert re.search(rf'"{key}",\s*{re.escape(default.rstrip("f"))}(?=[,)])', script_text), key
for section, key, default in bool_defaults:
    assert ini.getboolean(section, key) == (default == "true"), key
    assert re.search(rf'\bGetIniBool\("{section}",\s*"{key}",\s*{default}\)', script_text, re.I), key
print("INI: all 75 keys across six sections match the native and script defaults.")

native_declarations = set(re.findall(r'\bFunction\s+(\w+)\([^\n]*\)\s+global native\b',sources["DPTNative"],re.I))
native_bindings = (REPO / "native/PapyrusBindings.cpp").read_text(encoding="utf-8")
registered = set(re.findall(r'RegisterFunction\("(\w+)"sv, kScript,',native_bindings))
assert len(native_declarations) == 16 and native_declarations == registered, native_declarations ^ registered
print("Papyrus native API: all 16 declarations registered.")

# 4. Deep independent ESP & SEQ binary verification (fixes #22: counts GRUPs + checks HEDR + 1:1 JSON NAM1!)
def sanitize_ascii(text: str) -> str:
    rep = {
        "\u2014": " - ",
        "\u2013": "-",
        "\u2018": "'",
        "\u2019": "'",
        "\u201c": '"',
        "\u201d": '"',
        "\u2026": "...",
    }
    for k, v in rep.items():
        text = text.replace(k, v)
    return " ".join(text.split())


def walk_records(buf, stats, dial_children=None, cur_dial=None):
    i = 0
    while i < len(buf):
        tag, size, flags, fid = struct.unpack_from("<4sIII", buf, i)
        if tag == b"GRUP":
            assert size >= 24 and i + size <= len(buf), f"Truncated GRUP at offset {i}"
            stats["grups"] += 1
            child_dial = flags if fid == 7 else cur_dial
            yield from walk_records(buf[i + 24 : i + size], stats, dial_children, child_dial)
            i += size
        else:
            assert i + 24 + size <= len(buf), f"Truncated record {tag} at offset {i}"
            if tag != b"TES4":
                stats["records"] += 1
            if tag == b"INFO" and dial_children is not None and cur_dial is not None:
                dial_children.setdefault(cur_dial, []).append(fid)
            yield tag, flags, fid, buf[i + 24 : i + 24 + size]
            i += 24 + size
    assert i == len(buf), f"Unparsed trailing bytes: {i} != {len(buf)}"


def walk_fields(data):
    i = 0
    while i < len(data):
        tag, size = struct.unpack_from("<4sH", data, i)
        i += 6
        yield tag, data[i : i + size]
        i += size
    assert i == len(data), f"Subrecord overflow: {i} != {len(data)}"


def decode_scripts_block(data, pos):
    ver, fmt, n = struct.unpack_from("<HHH", data, pos)
    pos += 6
    assert (ver, fmt) == (5, 2), f"Unexpected VMAD header {(ver, fmt)}"
    scripts = {}
    for _ in range(n):
        slen, = struct.unpack_from("<H", data, pos); pos += 2
        sname = data[pos : pos + slen].decode("ascii"); pos += slen
        _flags, nprops = struct.unpack_from("<BH", data, pos); pos += 3
        props = {}
        for _ in range(nprops):
            plen, = struct.unpack_from("<H", data, pos); pos += 2
            pname = data[pos : pos + plen].decode("ascii"); pos += plen
            ptype, status = struct.unpack_from("<BB", data, pos); pos += 2
            assert status == 1, f"Unexpected property status {status} on {sname}.{pname}"
            if ptype == 1:
                unused, alias_id, fid = struct.unpack_from("<HhI", data, pos); pos += 8
                assert unused == 0, f"Non-zero unused field on {sname}.{pname}: {unused}"
                props[pname] = ("obj", alias_id, fid)
            elif ptype == 2:
                vlen, = struct.unpack_from("<H", data, pos); pos += 2
                props[pname] = ("str", data[pos : pos + vlen].decode("ascii")); pos += vlen
            else:
                raise AssertionError(f"Unsupported property type {ptype} on {sname}.{pname}")
        scripts[sname] = props
    return scripts, pos


esp = (MOD / "DeviousPlaytime.esp").read_bytes()
esp_stats = {"grups": 0, "records": 0}
dial_children = {}
recs = list(walk_records(esp, esp_stats, dial_children))
by_fid = {fid: (tag, flags, list(walk_fields(data))) for tag, flags, fid, data in recs}

hedr_ver, hedr_num_records, hedr_next_id = struct.unpack("<fII", dict(by_fid[0][2])[b"HEDR"])
physical_total = esp_stats["records"] + esp_stats["grups"]
assert hedr_num_records == physical_total, (
    f"HEDR numRecords mismatch: header={hedr_num_records} != physical={physical_total} "
    f"({esp_stats['records']} records + {esp_stats['grups']} GRUPs)"
)

masters = [v.rstrip(b"\0").decode("ascii") for t, v in by_fid[0][2] if t == b"MAST"]
assert masters == EXPECTED_MASTERS, f"Masters mismatch: {masters}"

mod_idx = len(EXPECTED_MASTERS) << 24
quest_fid = mod_idx | 0x800

# Verify core non-dialogue records + dialogue branches + top-level topics
core_expected = {
    0: b"TES4",
    quest_fid: b"QUST",
    mod_idx | 0x801: b"MGEF",
    mod_idx | 0x802: b"SPEL",
    mod_idx | 0x803: b"MGEF",
    mod_idx | 0x804: b"SPEL",
    mod_idx | 0x805: b"MGEF",
    mod_idx | 0x806: b"SPEL",
    mod_idx | 0x807: b"GLOB",
    mod_idx | 0x808: b"MESG",
    mod_idx | 0x809: b"MESG",
    mod_idx | 0x80A: b"MESG",
    mod_idx | 0x80B: b"FACT",
    mod_idx | 0x80C: b"GLOB",
    mod_idx | 0x80D: b"GLOB",
    mod_idx | 0x80E: b"GLOB",
    mod_idx | 0x80F: b"GLOB",
    mod_idx | 0x810: b"DLBR",
    mod_idx | 0x811: b"DIAL",
    mod_idx | 0x812: b"INFO",
    mod_idx | 0x813: b"DLBR",
    mod_idx | 0x814: b"DIAL",
    mod_idx | 0x815: b"INFO",
    mod_idx | 0x816: b"DLBR",
    mod_idx | 0x817: b"DIAL",
    mod_idx | 0x818: b"INFO",
    mod_idx | 0x820: b"MESG",
    mod_idx | 0x821: b"MESG",
    mod_idx | 0x822: b"MESG",
    mod_idx | 0x823: b"MESG",
    mod_idx | 0x824: b"MESG",
    mod_idx | 0x828: b"GLOB",
    mod_idx | 0x829: b"GLOB",
    mod_idx | 0x82A: b"GLOB",
    mod_idx | 0x82B: b"GLOB",
    mod_idx | 0x82C: b"GLOB",
    mod_idx | 0x82D: b"GLOB",
    mod_idx | 0x82E: b"GLOB",
    mod_idx | 0x82F: b"GLOB",
    mod_idx | 0x830: b"DLBR",
    mod_idx | 0x831: b"DIAL",
    mod_idx | 0x832: b"TACT",
    mod_idx | 0x833: b"GLOB",
    mod_idx | 0x834: b"DLBR",
    mod_idx | 0x835: b"DIAL",
    mod_idx | 0x836: b"INFO",
    mod_idx | 0x837: b"INFO",
    mod_idx | 0x838: b"DIAL",
    mod_idx | 0x839: b"INFO",
    mod_idx | 0x83A: b"DIAL",
    mod_idx | 0x83B: b"INFO",
    mod_idx | 0x83C: b"DIAL",
    mod_idx | 0x83D: b"INFO",
    mod_idx | 0x83E: b"DIAL",
    mod_idx | 0x83F: b"INFO",
    mod_idx | 0x8A0: b"GLOB",
    mod_idx | 0x8A1: b"GLOB",
    mod_idx | 0x8A2: b"GLOB",
    mod_idx | 0x8A4: b"DLBR",
    mod_idx | 0x8A5: b"DIAL",
    mod_idx | 0x8A6: b"DIAL",
    mod_idx | 0x8A7: b"DIAL",
    mod_idx | 0x8A8: b"DIAL",
    mod_idx | 0x8B0: b"DLBR",
    mod_idx | 0x8B1: b"DIAL",
    mod_idx | 0x8B2: b"DIAL",
    mod_idx | 0x8B3: b"DIAL",
    mod_idx | 0x8B4: b"DIAL",
    mod_idx | 0x8C0: b"DLBR",
    mod_idx | 0x8C1: b"DIAL",
    mod_idx | 0x8C2: b"DIAL",
    mod_idx | 0x8C3: b"DIAL",
    mod_idx | 0x8C4: b"DIAL",
    mod_idx | 0x8E0: b"GLOB",
    mod_idx | 0x8E1: b"GLOB",
    mod_idx | 0x8E2: b"QUST",
}
for fid, exp_tag in core_expected.items():
    assert fid in by_fid, f"Missing expected core FormID 0x{fid:08X}"
    assert by_fid[fid][0] == exp_tag, f"Record 0x{fid:08X} type {by_fid[fid][0]} != {exp_tag}"

# Deep check QUST VMAD: ALL 9 quest scripts + EVERY property + Player ReferenceAlias!
q_fields = dict(by_fid[quest_fid][2])
assert struct.unpack_from("<H", q_fields[b"DNAM"])[0] & 1, "Quest not StartGameEnabled"
assert struct.unpack("<I", q_fields[b"ALFR"])[0] == 0x14, "Player ReferenceAlias ALFR must be 0x14"
assert q_fields[b"ALID"].rstrip(b"\0") == b"Player"

q_vmad = q_fields[b"VMAD"]
q_scripts, pos = decode_scripts_block(q_vmad, 0)
expected_quest_scripts = {
    "DPTController": {
        "PlayerRef": ("obj", -1, 0x14),
        "BreathlessSpell": ("obj", -1, mod_idx | 0x802),
        "FlushedZoneSpell": ("obj", -1, mod_idx | 0x804),
        "PublicTremorSpell": ("obj", -1, mod_idx | 0x806),
        "ContractDomFaction": ("obj", -1, mod_idx | 0x80B),
        "PublicShowGlobal": ("obj", -1, mod_idx | 0x807),
        "ContractActiveGlobal": ("obj", -1, mod_idx | 0x80C),
        "SessionModeGlobal": ("obj", -1, mod_idx | 0x828),
        "MinigameActiveGlobal": ("obj", -1, mod_idx | 0x829),
        "ToneGlobal": ("obj", -1, mod_idx | 0x82A),
        "StrategyGlobal": ("obj", -1, mod_idx | 0x82B),
        "RuleModeGlobal": ("obj", -1, mod_idx | 0x82C),
        "SafewordGlobal": ("obj", -1, mod_idx | 0x82D),
        "TitleCustomGlobal": ("obj", -1, mod_idx | 0x82E),
        "DomMoodGlobal": ("obj", -1, mod_idx | 0x82F),
        "ContinueCheckPendingGlobal": ("obj", -1, mod_idx | 0x833),
        "RitualKindGlobal": ("obj", -1, mod_idx | 0x8A0),
        "RitualSubtypeGlobal": ("obj", -1, mod_idx | 0x8A1),
        "RitualReasonGlobal": ("obj", -1, mod_idx | 0x8A2),
        "ActiveTrialQuest": ("obj", -1, mod_idx | 0x8E2),
        "TrialProgressGlobal": ("obj", -1, mod_idx | 0x8E0),
        "TrialTargetGlobal": ("obj", -1, mod_idx | 0x8E1),
        "DomSpeechTopic": ("obj", -1, mod_idx | 0x831),
        "DomSpeechClearTopic": ("obj", -1, mod_idx | 0x83E),
        "SpeechProxyActivator": ("obj", -1, mod_idx | 0x832),
        "SpeechEventGlobal": ("obj", -1, mod_idx | 0x80D),
        "SpeechToneGlobal": ("obj", -1, mod_idx | 0x80E),
        "SpeechVariantGlobal": ("obj", -1, mod_idx | 0x80F),
        "OOCEmergencyMsg": ("obj", -1, mod_idx | 0x808),
        "ContinuePromptMsg": ("obj", -1, mod_idx | 0x809),
        "ReactionChoiceMsg": ("obj", -1, mod_idx | 0x80A),
        "FallbackContractMsg": ("obj", -1, mod_idx | 0x820),
        "FallbackArrangeMsg": ("obj", -1, mod_idx | 0x821),
        "FallbackNegotiateMsg": ("obj", -1, mod_idx | 0x822),
        "FallbackSubMenuMsg": ("obj", -1, mod_idx | 0x823),
        "FallbackMinigameMsg": ("obj", -1, mod_idx | 0x824),
    },
    "DPTConfigLoader": {},
    "DPTMCM": {"ModName": ("str", "Devious Playtime")},
    "DPTDeviceManager": {"PlayerRef": ("obj", -1, 0x14)},
    "DPTActionExecutor": {"PlayerRef": ("obj", -1, 0x14)},
    "DPTPlayerMenu": {"PlayerRef": ("obj", -1, 0x14)},
    "DPTDirector": {"PlayerRef": ("obj", -1, 0x14)},
    "DPTMinigameManager": {"PlayerRef": ("obj", -1, 0x14)},
    "DPTAnimationAdapter": {"PlayerRef": ("obj", -1, 0x14)},
}
assert q_scripts == expected_quest_scripts, f"QUST VMAD mismatch:\nActual:   {q_scripts}\nExpected: {expected_quest_scripts}"

q_frag_ver, q_frag_cnt, q_fname_len, alias_cnt = struct.unpack_from("<BHHH", q_vmad, pos)
pos += 7
assert (q_frag_ver, q_frag_cnt, q_fname_len, alias_cnt) == (2, 0, 0, 1)
a_u, a_id, a_qfid = struct.unpack_from("<HhI", q_vmad, pos); pos += 8
assert (a_u, a_id, a_qfid) == (0, 0, quest_fid)
a_scripts, pos = decode_scripts_block(q_vmad, pos)
assert a_scripts == {"DPTPlayerAlias": {}}
assert pos == len(q_vmad)

# Deep check dedicated repeatable DPTActiveTrialQuest (0x8E2: DNAM, QTGL before NEXT, INDX+QSDT+CNAM, 8 QOBJs!)
trial_flist = by_fid[mod_idx | 0x8E2][2]
trial_dnam = struct.unpack_from("<HBBII", dict(trial_flist)[b"DNAM"])
assert (trial_dnam[0] & 1) == 0, "DPTActiveTrialQuest must NOT be StartGameEnabled"
assert (trial_dnam[0] & 0x08) != 0, "DPTActiveTrialQuest must set AllowRepeatedStages (0x08)"
assert trial_dnam[4] == 6, f"DPTActiveTrialQuest questType must be 6 (Side/Misc), got {trial_dnam[4]}"
next_idx = [i for i, (st, _) in enumerate(trial_flist) if st == b"NEXT"][0]
qtgl_indices = [i for i, (st, _) in enumerate(trial_flist) if st == b"QTGL"]
assert qtgl_indices and all(i < next_idx for i in qtgl_indices), "QTGL subrecords MUST precede NEXT!"
trial_qtgls = [struct.unpack("<I", sv)[0] for st, sv in trial_flist if st == b"QTGL"]
assert trial_qtgls == [mod_idx | 0x8E0, mod_idx | 0x8E1], f"Unexpected QTGL list: {trial_qtgls}"
trial_stages = [struct.unpack("<HBB", sv)[:2] for st, sv in trial_flist if st == b"INDX"]
assert trial_stages == [(0, 0x02), (10, 0x00), (100, 0x00), (200, 0x00)], f"Unexpected INDX stages: {trial_stages}"
trial_qsdts = [sv[0] for st, sv in trial_flist if st == b"QSDT"]
assert trial_qsdts == [0x00, 0x00, 0x01, 0x02], f"Unexpected QSDT flags: {trial_qsdts}"
trial_qobjs = [struct.unpack("<H", sv)[0] for st, sv in trial_flist if st == b"QOBJ"]
assert trial_qobjs == [10, 20, 30, 40, 50, 60, 70, 80], f"Unexpected QOBJ list: {trial_qobjs}"

# Deep check ALL player-facing Dialogue Tree DIALs, INFOs, TCLT links, and VMAD fragments!
all_dials = {fid for fid, (tag, _, _) in by_fid.items() if tag == b"DIAL"}
player_infos = [
    fid for fid, (tag, _, _) in by_fid.items()
    if tag == b"INFO" and fid != (mod_idx | 0x83F) and ((fid & 0xFFFFFF) < 0x900 or (fid & 0xFFFFFF) >= 0xB00)
]
assert len(player_infos) == 113, f"Expected 113 player dialogue tree INFOs, found {len(player_infos)}"
bound_frag_names = set()
trial_fragments = {}
tclt_link_count = 0
for info_fid in sorted(player_infos):
    flist = by_fid[info_fid][2]
    fdict = dict(flist)
    trdt = fdict[b"TRDT"]
    assert len(trdt) == 24
    emo, emoval, _u1, rnum, _p1, snd, tflags, _p2 = struct.unpack("<IIIB3sIB3s", trdt)
    assert rnum == 1 and tflags == 1
    enam_flags, _ = struct.unpack("<HH", fdict[b"ENAM"])
    is_goodbye = bool(enam_flags & 1)
    tclts = [struct.unpack("<I", sv)[0] for st, sv in flist if st == b"TCLT"]
    for target in tclts:
        assert target in all_dials, f"Broken TCLT target 0x{target:08X} on INFO 0x{info_fid:08X}"
        assert target not in (mod_idx | 0x831, mod_idx | 0x83E), "TCLT must never link to hidden Dom speech topics!"
        tclt_link_count += 1
    if is_goodbye:
        assert not tclts, f"Goodbye INFO 0x{info_fid:08X} should not have TCLT links"
    else:
        assert tclts, f"Non-Goodbye player INFO 0x{info_fid:08X} must have TCLT links!"

    if b"VMAD" in fdict:
        ivmad = fdict[b"VMAD"]
        iscripts, ipos = decode_scripts_block(ivmad, 0)
        assert iscripts == {"DPTDialogueProxy": {}}
        fver, fflags = struct.unpack_from("<BB", ivmad, ipos); ipos += 2
        assert fver == 2
        # Critical Skyrim rule: non-Goodbye TCLT mutators MUST use Begin Fragment (1);
        # Safeword and trial decisions must be claimed before Goodbye.
        if info_fid == (mod_idx | 0x89B) or (mod_idx | 0xB28) <= info_fid <= (mod_idx | 0xB2D):
            expected_fflags = 1
        else:
            expected_fflags = 2 if is_goodbye else 1
        assert fflags == expected_fflags, f"INFO 0x{info_fid:08X} fragment timing {fflags} != {expected_fflags}"
        fn_len, = struct.unpack_from("<H", ivmad, ipos); ipos += 2
        assert ivmad[ipos : ipos + fn_len].decode("ascii") == "DPTDialogueProxy"; ipos += fn_len
        entry_u, = struct.unpack_from("<B", ivmad, ipos); ipos += 1
        assert entry_u == 1
        s2_len, = struct.unpack_from("<H", ivmad, ipos); ipos += 2
        assert ivmad[ipos : ipos + s2_len].decode("ascii") == "DPTDialogueProxy"; ipos += s2_len
        m_len, = struct.unpack_from("<H", ivmad, ipos); ipos += 2
        frag_name = ivmad[ipos : ipos + m_len].decode("ascii"); ipos += m_len
        assert ipos == len(ivmad)
        assert frag_name in proxy_fns, f"INFO 0x{info_fid:08X} binds missing fragment {frag_name}"
        local_id = info_fid & 0xFFFFFF
        if 0xB28 <= local_id <= 0xB2D:
            assert is_goodbye and fflags == 1
            assert frag_name == ("Fragment_RitualMGAccept" if local_id <= 0xB2B else "Fragment_RitualMGDecline")
        trial_fragments[info_fid] = frag_name
        bound_frag_names.add(frag_name)

assert bound_frag_names == proxy_fns, f"Unused/unbound proxy fragments: {proxy_fns ^ bound_frag_names}"

# Verify #14 CTDA alignment: Follower/Bound Dom accept CurrentFollowerFaction OR GetPlayerTeammate; Public Show excludes BOTH!
def extract_ctdas(fid):
    out = []
    for st, sv in by_fid[fid][2]:
        if st == b"CTDA":
            op, _p, val, fn, _p2, p1, p2, runon, ref, p3 = struct.unpack("<B3sfH2sIIIIi", sv)
            out.append((op, val, fn, p1))
    return out

for check_fid in (mod_idx | 0x812, mod_idx | 0x840, mod_idx | 0x815):
    c_list = extract_ctdas(check_fid)
    assert c_list[0] == (0x01, 1.0, 71, 0x0005C84E), f"Expected OR CurrentFollowerFaction on 0x{check_fid:08X}: {c_list[0]}"
    assert c_list[1] == (0x00, 1.0, 453, 0), f"Expected GetPlayerTeammate==1 on 0x{check_fid:08X}: {c_list[1]}"

assert extract_ctdas(mod_idx | 0x815)[2:] == [
    (0x00, 1.0, 71, mod_idx | 0x80B),
    (0x21, 0.0, 74, mod_idx | 0x828),
    (0x20, 0.0, 74, mod_idx | 0x829),
], "INFO_PLAYTIME must require the contract faction AND (active session OR active minigame)"
print("ESP: INFO_PLAYTIME CTDA gates on active session OR active minigame.")

pub_ctdas = extract_ctdas(mod_idx | 0x818)
assert (0x00, 0.0, 71, 0x0005C84E) in pub_ctdas, "Public Show must exclude CurrentFollowerFaction"
assert (0x00, 0.0, 453, 0) in pub_ctdas, "Public Show must exclude GetPlayerTeammate"

# Verify TACT speech proxy (0x832) has kIsMarker (0x00800000), MarkerX.nif, valid VNAM, and NO FULL hover prompt!
tact_tag, tact_flags, tact_fields = by_fid[mod_idx | 0x832]
assert (tact_flags & 0x00800000) != 0, "DPTSpeechProxyActivator MUST have kIsMarker (0x00800000) flag so MarkerX.nif is invisible!"
tact_dict = dict(tact_fields)
assert b"FULL" not in tact_dict, "DPTSpeechProxyActivator must NOT have FULL hover prompt"
assert tact_dict[b"MODL"].rstrip(b"\0") == b"MarkerX.nif"
assert struct.unpack("<I", tact_dict[b"VNAM"])[0] != 0

# Verify all 4 Blocking Ritual Dialogue Branches (DNAM=2 Blocking, SNAM -> greet DIAL)
for b_off, g_off in ((0x834, 0x835), (0x8A4, 0x8A5), (0x8B0, 0x8B1), (0x8C0, 0x8C1)):
    b_dict = dict(by_fid[mod_idx | b_off][2])
    assert struct.unpack("<I", b_dict[b"DNAM"])[0] == 2, f"DLBR 0x{b_off:X} must be Blocking (DNAM=2)"
    assert struct.unpack("<I", b_dict[b"SNAM"])[0] == (mod_idx | g_off), f"DLBR 0x{b_off:X} SNAM mismatch"

# Verify exhaustive state-space reachability across all 4 Ritual dialogues (#18):
def eval_info_conditions(info_fid, globals_map):
    ctdas = extract_ctdas(info_fid)
    if not ctdas:
        return True
    groups = []
    cur = []
    for op, val, fn, p1 in ctdas:
        cur.append((op, val, fn, p1))
        if not (op & 0x01):
            groups.append(cur)
            cur = []
    if cur:
        groups.append(cur)
    for grp in groups:
        grp_ok = False
        for op, val, fn, p1 in grp:
            if fn == 74:  # GetGlobalValue
                if p1 not in globals_map:
                    cond = True
                else:
                    actual = float(globals_map[p1])
                    cmp_op = (op >> 5) & 0x07
                    if cmp_op == 0: cond = (actual == val)
                    elif cmp_op == 1: cond = (actual != val)
                    elif cmp_op == 2: cond = (actual > val)
                    elif cmp_op == 3: cond = (actual >= val)
                    elif cmp_op == 4: cond = (actual < val)
                    elif cmp_op == 5: cond = (actual <= val)
                    else: raise AssertionError(f"Unsupported CTDA cmp_op {cmp_op} on 0x{info_fid:08X}")
            else:
                cond = True
            if cond:
                grp_ok = True
                break
        if not grp_ok:
            return False
    return True


def verify_ritual_state(label, start_dial, globals_map, post_start_globals=None):
    start_matches = [fid for fid in dial_children.get(start_dial, []) if eval_info_conditions(fid, globals_map)]
    assert start_matches, f"Ritual {label}: start DIAL 0x{start_dial:08X} has NO matching INFO!"
    active_globals = post_start_globals if post_start_globals is not None else globals_map
    queue = [start_matches[0]]
    visited = set()
    reached_goodbye = False
    while queue:
        info_fid = queue.pop(0)
        if info_fid in visited:
            continue
        visited.add(info_fid)
        flist = by_fid[info_fid][2]
        fdict = dict(flist)
        enam_flags, _ = struct.unpack("<HH", fdict[b"ENAM"])
        if enam_flags & 1:
            reached_goodbye = True
            continue
        tclts = [struct.unpack("<I", sv)[0] for st, sv in flist if st == b"TCLT"]
        selectable_next = []
        for tgt_dial in tclts:
            for cand in dial_children.get(tgt_dial, []):
                if eval_info_conditions(cand, active_globals):
                    selectable_next.append(cand)
                    break
        assert selectable_next, f"Ritual {label}: non-Goodbye INFO 0x{info_fid:08X} has NO selectable successor INFO!"
        queue.extend(selectable_next)
    assert reached_goodbye, f"Ritual {label}: no Goodbye terminal reachable from 0x{start_dial:08X}!"
    if label.startswith("Minigame"):
        tone = active_globals[G_TONE]
        expected = {mod_idx | (base + tone) for base in (0xB28, 0xB2A, 0xB2C)}
        assert expected <= visited, f"{label} missing accept/decline replies: {expected - visited}"
        if post_start_globals is not None:
            assert trial_fragments[start_matches[0]] == f"Fragment_StartMG{active_globals[G_RSUB]}"


G_CONTRACT = mod_idx | 0x80C
G_MODE = mod_idx | 0x828
G_MGACT = mod_idx | 0x829
G_TONE = mod_idx | 0x82A
G_CONT = mod_idx | 0x833
G_RKIND = mod_idx | 0x8A0
G_RSUB = mod_idx | 0x8A1
G_RRSN = mod_idx | 0x8A2

ritual_states_checked = 0
# 1. Punishment Sentencing Ritual (Kind=1, Subtype 0..2, Reason 0..1, Tone 0..1)
for sub in (0, 1, 2):
    for rsn in (0, 1):
        for tone in (0, 1):
            verify_ritual_state(
                f"Punish(sub={sub},rsn={rsn},tone={tone})",
                mod_idx | 0x8A5,
                {G_CONTRACT: 1, G_MODE: 2, G_MGACT: 1, G_CONT: 0, G_RKIND: 1, G_RSUB: sub, G_RRSN: rsn, G_TONE: tone},
            )
            ritual_states_checked += 1

# 2. Minigame Briefing / Repeat Ritual (Kind=2, Subtype 0..4, Reason 0/2 via Greet + Reason 1 via Player Propose DIALs)
player_mg_dials = {0: 0x880, 1: 0x882, 2: 0x884, 3: 0x886, 4: 0x888}
for sub in (0, 1, 2, 3, 4):
    for tone in (0, 1):
        for rsn in (0, 2):
            verify_ritual_state(
                f"MinigameGreet(sub={sub},rsn={rsn},tone={tone})",
                mod_idx | 0x8B1,
                {G_CONTRACT: 1, G_MODE: 2, G_MGACT: 1, G_CONT: 0, G_RKIND: 2, G_RSUB: sub, G_RRSN: rsn, G_TONE: tone},
            )
            ritual_states_checked += 1
        # Player proposes minigame from native dialogue (Begin Fragment sets Kind=2, Subtype=sub, Reason=1 before TCLT!)
        verify_ritual_state(
            f"MinigamePlayerPropose(sub={sub},rsn=1,tone={tone})",
            mod_idx | player_mg_dials[sub],
            {G_CONTRACT: 1, G_MODE: 0, G_MGACT: 0, G_CONT: 0, G_RKIND: 0, G_RSUB: 0, G_RRSN: 0, G_TONE: tone},
            post_start_globals={G_CONTRACT: 1, G_MODE: 0, G_MGACT: 1, G_CONT: 0, G_RKIND: 2, G_RSUB: sub, G_RRSN: 1, G_TONE: tone},
        )
        ritual_states_checked += 1

for game in range(5):
    start = sources["DPTDialogueProxy"].split(f"Function Fragment_StartMG{game}(",1)[1].split("EndFunction",1)[0]
    assert f"PreparePlayerMinigameBriefing({game})" in start
    assert f"StartTrialObjective({10*(game+1)}," in sources["DPTMinigameManager"]
for choice, flag in (("Accept", "True"), ("Decline", "False")):
    frag = sources["DPTDialogueProxy"].split(f"Function Fragment_RitualMG{choice}(",1)[1].split("EndFunction",1)[0]
    assert "Utility.Wait" not in frag and f"OnMinigameRitualChoice({flag})" in frag
print("Minigames: 5 entry IDs, both accept replies and decline reachable for 3 origins and 2 tones.")

# 3. Orgasm Permission / Reward Ritual (Kind=3, Subtype 0..2, Reason=0, Tone 0..1)
for sub in (0, 1, 2):
    for tone in (0, 1):
        verify_ritual_state(
            f"Reward(sub={sub},tone={tone})",
            mod_idx | 0x8C1,
            {G_CONTRACT: 1, G_MODE: 2, G_MGACT: 1, G_CONT: 0, G_RKIND: 3, G_RSUB: sub, G_RRSN: 0, G_TONE: tone},
        )
        ritual_states_checked += 1

# 4. Post-Round Continue / Rest Check-In Ritual (ContinueCheckPending=1, Mode=2, Tone 0..1)
for tone in (0, 1):
    verify_ritual_state(
        f"ContinueCheckIn(tone={tone})",
        mod_idx | 0x835,
        {G_CONTRACT: 1, G_MODE: 2, G_MGACT: 1, G_CONT: 1, G_RKIND: 0, G_RSUB: 0, G_RRSN: 0, G_TONE: tone},
    )
    ritual_states_checked += 1
print(f"Dialogue Reachability: all {ritual_states_checked} ritual state combinations verified (non-Goodbye -> selectable -> Goodbye).")

# Deep check hidden DPTDomSpeechTopic (xEdit-compliant SNAM, DNAM=0, NO FULL, Force Subtitle, 1:1 JSON NAM1! Fixes #16, #21, #22)
speech_dlbr = dict(by_fid[mod_idx | 0x830][2])
assert struct.unpack("<I", speech_dlbr[b"DNAM"])[0] == 0, "DPTBranchDomSpeechHidden must NOT be top-level"
assert struct.unpack("<I", speech_dlbr[b"SNAM"])[0] == (mod_idx | 0x831), "DPTBranchDomSpeechHidden SNAM must point to DPTDomSpeechTopic (#21)"

speech_dial = dict(by_fid[mod_idx | 0x831][2])
assert b"FULL" not in speech_dial, "DPTDomSpeechTopic must NOT have FULL prompt"
assert struct.unpack("<I", speech_dial[b"TIFC"])[0] == expected_dom_infos

expected_speech_nam1 = {}
for ev_idx, ev_name in enumerate(dom_events, start=1):
    for tone_idx, prefix in ((0, "playful"), (1, "strict")):
        for var_idx, raw_line in enumerate(en_dlg[f"{prefix}.{ev_name}"]):
            expected_speech_nam1[(ev_idx, tone_idx, var_idx)] = sanitize_ascii(raw_line)

prev_fid = 0
cur_fid = mod_idx | 0x900
seen_keys = set()
for i in range(expected_dom_infos):
    flist = by_fid[cur_fid][2]
    fdict = dict(flist)
    assert struct.unpack("<I", fdict[b"PNAM"])[0] == prev_fid, f"Broken PNAM chain at 0x{cur_fid:08X}"
    assert len(fdict[b"TRDT"]) == 24
    enam_flags, _ = struct.unpack("<HH", fdict[b"ENAM"])
    assert (enam_flags & 0x0200) != 0, f"Spoken INFO 0x{cur_fid:08X} missing Force Subtitle (0x0200) flag (#16)!"
    nam1 = fdict[b"NAM1"].rstrip(b"\0").decode("ascii")
    assert 0 < len(nam1) <= 180 and "{" not in nam1, f"Bad spoken NAM1 at 0x{cur_fid:08X}: {nam1}"
    ctdas = []
    for st, sv in flist:
        if st == b"CTDA":
            op, _p, val, fn, _p2, p1, p2, runon, ref, p3 = struct.unpack("<B3sfH2sIIIIi", sv)
            assert op == 0 and fn == 74 and runon == 0 and p3 == -1
            assert val == float(int(val)), f"Non-integer speech CTDA value {val} on 0x{cur_fid:08X}"
            ctdas.append((p1, int(val)))
    assert len(ctdas) == 3
    assert ctdas[0][0] == (mod_idx | 0x80D) and ctdas[1][0] == (mod_idx | 0x80E) and ctdas[2][0] == (mod_idx | 0x80F)
    triple = (ctdas[0][1], ctdas[1][1], ctdas[2][1])
    assert triple in expected_speech_nam1, f"Out-of-range/unmapped Dom speech triple {triple} at 0x{cur_fid:08X}"
    assert triple not in seen_keys, f"Duplicate Dom speech condition triple {triple}"
    assert nam1 == expected_speech_nam1[triple], (
        f"Spoken NAM1 mismatch for {triple} at 0x{cur_fid:08X}:\n  ESP:  {nam1}\n  JSON: {expected_speech_nam1[triple]}"
    )
    seen_keys.add(triple)
    prev_fid = cur_fid
    cur_fid += 1
assert seen_keys == set(expected_speech_nam1.keys()), "Missing spoken Dom speech triples in ESP!"

# Verify empty subtitle-flush topic (0x83E / 0x83F)
clear_dial = dict(by_fid[mod_idx | 0x83E][2])
assert b"FULL" not in clear_dial, "DPTDomSpeechClearTopic must NOT have FULL prompt"
assert struct.unpack("<I", clear_dial[b"TIFC"])[0] == 1
clear_info = dict(by_fid[mod_idx | 0x83F][2])
assert clear_info[b"NAM1"].rstrip(b"\0") == b"", "DPTDomSpeechClearTopic INFO must have empty NAM1"
assert (struct.unpack("<HH", clear_info[b"ENAM"])[0] & 0x0200) == 0, "DPTDomSpeechClearTopic INFO must NOT force subtitle"

# Verify all 3 SPEL records contain required DESC before SPIT (#21)
for sfid in (mod_idx | 0x802, mod_idx | 0x804, mod_idx | 0x806):
    tags = [t for t, _ in by_fid[sfid][2]]
    assert b"DESC" in tags and b"SPIT" in tags, f"SPEL 0x{sfid:08X} missing required DESC or SPIT"
    assert tags.index(b"DESC") < tags.index(b"SPIT"), f"SPEL 0x{sfid:08X} DESC must precede SPIT"

# Deep check all 8 MESG records button counts
expected_mesgs = {
    mod_idx | 0x808: 4,
    mod_idx | 0x809: 2,
    mod_idx | 0x80A: 2,
    mod_idx | 0x820: 2,
    mod_idx | 0x821: 8,
    mod_idx | 0x822: 7,
    mod_idx | 0x823: 8,
    mod_idx | 0x824: 6,
}
for mfid, btn_cnt in expected_mesgs.items():
    assert sum(1 for t, _ in by_fid[mfid][2] if t == b"ITXT") == btn_cnt

# Verify ALL 3 MGEF archetypes (0=kValueModifier, 1=kScript; NEVER 17=kBoundWeapon!)
b_mgef = dict(by_fid[mod_idx | 0x801][2])
assert struct.unpack_from("<ii", b_mgef[b"DATA"], 64) == (0, 157), "Breathless MGEF must be kValueModifier (0) on AV 157"
f_mgef = dict(by_fid[mod_idx | 0x803][2])
assert struct.unpack_from("<ii", f_mgef[b"DATA"], 64) == (1, -1), "Flushed Sensitivity MGEF must be kScript (1) with AV -1"
p_mgef = dict(by_fid[mod_idx | 0x805][2])
assert struct.unpack_from("<ii", p_mgef[b"DATA"], 64) == (1, -1), "Public Tremor MGEF must be kScript (1) with AV -1"

seq_fid, = struct.unpack("<I", (MOD / "Seq/DeviousPlaytime.seq").read_bytes())
assert seq_fid == quest_fid
print(
    f"ESP/SEQ: {len(by_fid)-1} typed records, 6 masters, ALL 9 QUST scripts + PlayerAlias, "
    f"{len(all_dials)-1} player DIALs / {len(player_infos)} tree INFOs ({tclt_link_count} TCLT links, {len(bound_frag_names)} fragments) "
    f"+ {expected_dom_infos} spoken Dom INFOs, 8 MESGs, and SEQ all verified."
)
