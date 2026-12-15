"""Build DeviousPlaytime.esp (Skyrim SE 1.5.97 legacy FormIDs), speech_events.json, and Seq/DeviousPlaytime.seq."""
import json
from pathlib import Path
from struct import pack, pack_into

MOD = Path(__file__).resolve().parents[2]
PLUGIN = "DeviousPlaytime"
MASTERS = (
    "Skyrim.esm",
    "Devious Devices - Integration.esm",
    "Devious Devices - Contraptions.esm",
    "SkyUI_SE.esp",
    "SexLab.esm",
    "DeviousMechanics.esp",
)
MOD_INDEX = len(MASTERS) << 24

# Vanilla Skyrim.esm FormIDs
PLAYER = 0x00000014
CURRENT_FOLLOWER_FACTION = 0x0005C84E
ACTOR_TYPE_NPC = 0x00013794
VOICE_FEMALE_YOUNG_EAGER = 0x00013AD2

# CTDA comparison operator flags (high 3 bits + bit 0 OR flag)
OP_EQ = 0x00
OP_NE = 0x20
OP_OR = 0x01
FUNC_GET_PLAYER_TEAMMATE = 453

# Local legacy FormIDs (0x06000800+) - existing IDs preserved for mid-save compatibility
QUEST = MOD_INDEX | 0x800
MGEF_BREATHLESS = MOD_INDEX | 0x801
SPEL_BREATHLESS = MOD_INDEX | 0x802
MGEF_FLUSHED = MOD_INDEX | 0x803
SPEL_FLUSHED = MOD_INDEX | 0x804
MGEF_PUBLIC = MOD_INDEX | 0x805
SPEL_PUBLIC = MOD_INDEX | 0x806
GLOB_PUBLIC_SHOW = MOD_INDEX | 0x807
MESG_OOC = MOD_INDEX | 0x808
MESG_CONTINUE = MOD_INDEX | 0x809
MESG_REACTION = MOD_INDEX | 0x80A
FACT_CONTRACT_DOM = MOD_INDEX | 0x80B
GLOB_CONTRACT_ACTIVE = MOD_INDEX | 0x80C

# Globals driving Actor.Say(DPTDomSpeechTopic) condition selection
GLOB_SPEECH_EVENT = MOD_INDEX | 0x80D
GLOB_SPEECH_TONE = MOD_INDEX | 0x80E
GLOB_SPEECH_VARIANT = MOD_INDEX | 0x80F

# Top-level Branches & Entry Topics
DLBR_ARRANGE = MOD_INDEX | 0x810
DIAL_ARRANGE = MOD_INDEX | 0x811
INFO_ARRANGE_UNBOUND = MOD_INDEX | 0x812

DLBR_PLAYTIME = MOD_INDEX | 0x813
DIAL_PLAYTIME = MOD_INDEX | 0x814
INFO_PLAYTIME = MOD_INDEX | 0x815

DLBR_PUBLIC_SHOW = MOD_INDEX | 0x816
DIAL_PUBLIC_SHOW = MOD_INDEX | 0x817
INFO_PUBLIC_SHOW = MOD_INDEX | 0x818

# Vanilla MessageBox fallback menus (0x820..0x824 preserved; SubMenu & Minigame used if UIExtensions is absent)
MESG_FB_CONTRACT = MOD_INDEX | 0x820
MESG_FB_ARRANGE = MOD_INDEX | 0x821
MESG_FB_NEGOTIATE = MOD_INDEX | 0x822
MESG_FB_SUBMENU = MOD_INDEX | 0x823
MESG_FB_MINIGAME = MOD_INDEX | 0x824

# Dialogue Tree State Globals (synced live by DPTController.SyncGlobals())
GLOB_SESSION_MODE = MOD_INDEX | 0x828      # 0=Idle, 1=Travel, 2=Dedicated
GLOB_MINIGAME_ACTIVE = MOD_INDEX | 0x829   # 0=None, 1=Active minigame/punishment
GLOB_TONE = MOD_INDEX | 0x82A              # 0=Playful, 1=Strict
GLOB_STRATEGY = MOD_INDEX | 0x82B          # 0=Tease & Flirt, 1=Bound & Exposed, 2=Chastity & Discipline
GLOB_RULE_MODE = MOD_INDEX | 0x82C         # 0=Sub-Managed, 1=Dom-Managed
GLOB_SAFEWORD = MOD_INDEX | 0x82D          # 0=Red, 1=Mercy, 2=Sovngarde
GLOB_TITLE_CUSTOM = MOD_INDEX | 0x82E      # 0=Default (Mistress/Master), 1=Custom Name
GLOB_DOM_MOOD = MOD_INDEX | 0x82F          # 0=Pleased, 1=Neutral, 2=Pressuring

# Hidden Dom Spoken Dialogue Topic (invoked non-blocking via TalkingActivator.Say(DomSpeechTopic, Dom))
DLBR_DOM_SPEECH = MOD_INDEX | 0x830
DIAL_DOM_SPEECH = MOD_INDEX | 0x831
TACT_SPEECH_PROXY = MOD_INDEX | 0x832
DIAL_DOM_SPEECH_CLEAR = MOD_INDEX | 0x83E
INFO_DOM_SPEECH_CLEAR = MOD_INDEX | 0x83F

# Native Blocking Dialogue Check-In after orgasm / punishment / 2 minigames (replaces MessageBox!)
GLOB_CONTINUE_PENDING = MOD_INDEX | 0x833
DLBR_CONTINUE_CHECK = MOD_INDEX | 0x834
DIAL_CONTINUE_GREET = MOD_INDEX | 0x835
INFO_CONTINUE_GREET_PLAYFUL = MOD_INDEX | 0x836
INFO_CONTINUE_GREET_STRICT = MOD_INDEX | 0x837
DIAL_CONTINUE_YES = MOD_INDEX | 0x838
INFO_CONTINUE_YES = MOD_INDEX | 0x839
DIAL_CONTINUE_REST_STRIP = MOD_INDEX | 0x83A
INFO_CONTINUE_REST_STRIP = MOD_INDEX | 0x83B
DIAL_CONTINUE_REST_KEEP = MOD_INDEX | 0x83C
INFO_CONTINUE_REST_KEEP = MOD_INDEX | 0x83D

# Unified Blocking Ritual State Globals (0x8A0..0x8A2)
GLOB_RITUAL_KIND = MOD_INDEX | 0x8A0      # 0=None, 1=Punishment, 2=Minigame, 3=Reward
GLOB_RITUAL_SUBTYPE = MOD_INDEX | 0x8A1   # Punish(0..2) / Minigame(0,2,3,4) / RewardReason(0..2)
GLOB_RITUAL_REASON = MOD_INDEX | 0x8A2    # PunishTrigger: 0=OrgasmViolation, 1=MinigameLoss

# Blocking Branch 1: Punishment Sentencing Ritual (0x8A4..0x8A8, INFOs 0xB00..0xB15)
DLBR_PUNISH_RITUAL = MOD_INDEX | 0x8A4
DIAL_PUNISH_GREET = MOD_INDEX | 0x8A5
DIAL_PUNISH_REACT_CALM = MOD_INDEX | 0x8A6
DIAL_PUNISH_REACT_PLEAD = MOD_INDEX | 0x8A7
DIAL_PUNISH_REACT_EAGER = MOD_INDEX | 0x8A8

# Blocking Branch 2: Director Minigame Proposal Ritual (0x8B0..0x8B6, INFOs 0xB20..0xB2D, 0xB40..0xB4F)
DLBR_MG_RITUAL = MOD_INDEX | 0x8B0
DIAL_MG_GREET = MOD_INDEX | 0x8B1
DIAL_MG_ACCEPT_OBEDIENT = MOD_INDEX | 0x8B2
DIAL_MG_ACCEPT_NERVOUS = MOD_INDEX | 0x8B3
DIAL_MG_DECLINE_TEASE = MOD_INDEX | 0x8B4
DIAL_MG_ASK_RULES = MOD_INDEX | 0x8B5
DIAL_MG_REPEAT_RULES = MOD_INDEX | 0x8B6

# Blocking Branch 3: Orgasm Permission / Reward Ritual (0x8C0..0x8C4, INFOs 0xB30..0xB3B)
DLBR_REWARD_RITUAL = MOD_INDEX | 0x8C0
DIAL_REWARD_GREET = MOD_INDEX | 0x8C1
DIAL_REWARD_SEXLAB = MOD_INDEX | 0x8C2
DIAL_REWARD_TOYS = MOD_INDEX | 0x8C3
DIAL_REWARD_DENY_MORE = MOD_INDEX | 0x8C4

# Dedicated Repeatable Active Trial Quest Tracker (0x8E0..0x8E2 - replaces noisy N/M notifications!)
GLOB_TRIAL_PROGRESS = MOD_INDEX | 0x8E0
GLOB_TRIAL_TARGET = MOD_INDEX | 0x8E1
QUEST_ACTIVE_TRIAL = MOD_INDEX | 0x8E2

# Native Arrangement & Contract Dialogue Tree (0x840..0x858)
INFO_ARRANGE_BOUND = MOD_INDEX | 0x840
DIAL_CONTRACT_AGREE = MOD_INDEX | 0x841
INFO_CONTRACT_AGREE = MOD_INDEX | 0x842
DIAL_BACK_EXIT = MOD_INDEX | 0x843
INFO_BACK_EXIT = MOD_INDEX | 0x844
DIAL_START_DEDICATED = MOD_INDEX | 0x845
INFO_START_DEDICATED = MOD_INDEX | 0x846
DIAL_END_DEDICATED = MOD_INDEX | 0x847
INFO_END_DEDICATED = MOD_INDEX | 0x848
DIAL_START_TRAVEL = MOD_INDEX | 0x849
INFO_START_TRAVEL = MOD_INDEX | 0x84A
DIAL_STOP_TRAVEL = MOD_INDEX | 0x84B
INFO_STOP_TRAVEL = MOD_INDEX | 0x84C
DIAL_NEGOTIATE_HUB = MOD_INDEX | 0x84D
INFO_NEGOTIATE_HUB = MOD_INDEX | 0x84E
DIAL_PROPOSE_MG_HUB = MOD_INDEX | 0x84F
INFO_PROPOSE_MG_HUB = MOD_INDEX | 0x850
DIAL_END_ARRANGEMENT_HUB = MOD_INDEX | 0x851
INFO_END_ARRANGEMENT_HUB = MOD_INDEX | 0x852
DIAL_TERM_KEEP = MOD_INDEX | 0x853
INFO_TERM_KEEP = MOD_INDEX | 0x854
DIAL_TERM_STRIP = MOD_INDEX | 0x855
INFO_TERM_STRIP = MOD_INDEX | 0x856
DIAL_HUB_BACK = MOD_INDEX | 0x857
INFO_HUB_BACK = MOD_INDEX | 0x858

# Native Negotiation Sub-Tree (0x860..0x87A)
DIAL_TONE_TO_STRICT = MOD_INDEX | 0x860
INFO_TONE_TO_STRICT = MOD_INDEX | 0x861
DIAL_TONE_TO_PLAYFUL = MOD_INDEX | 0x862
INFO_TONE_TO_PLAYFUL = MOD_INDEX | 0x863
DIAL_STRAT_FLIRT = MOD_INDEX | 0x864
INFO_STRAT_FLIRT_DENY = MOD_INDEX | 0x865
INFO_STRAT_FLIRT_OK = MOD_INDEX | 0x866
DIAL_STRAT_EXPOSED = MOD_INDEX | 0x867
INFO_STRAT_EXPOSED_DENY = MOD_INDEX | 0x868
INFO_STRAT_EXPOSED_OK = MOD_INDEX | 0x869
DIAL_STRAT_CHASTITY = MOD_INDEX | 0x86A
INFO_STRAT_CHASTITY_DENY = MOD_INDEX | 0x86B
INFO_STRAT_CHASTITY_OK = MOD_INDEX | 0x86C
DIAL_RULE_TO_DOM = MOD_INDEX | 0x86D
INFO_RULE_TO_DOM = MOD_INDEX | 0x86E
DIAL_RULE_TO_SUB = MOD_INDEX | 0x86F
INFO_RULE_TO_SUB = MOD_INDEX | 0x870
DIAL_TITLE_NAME = MOD_INDEX | 0x871
INFO_TITLE_NAME = MOD_INDEX | 0x872
DIAL_TITLE_DEFAULT = MOD_INDEX | 0x873
INFO_TITLE_DEFAULT = MOD_INDEX | 0x874
DIAL_SW_TO_MERCY = MOD_INDEX | 0x875
INFO_SW_TO_MERCY = MOD_INDEX | 0x876
DIAL_SW_TO_SOVNGARDE = MOD_INDEX | 0x877
INFO_SW_TO_SOVNGARDE = MOD_INDEX | 0x878
DIAL_SW_TO_RED = MOD_INDEX | 0x879
INFO_SW_TO_RED = MOD_INDEX | 0x87A

# Native Minigame Proposal Sub-Tree (0x880..0x889)
DIAL_MG_ESCAPE = MOD_INDEX | 0x880
INFO_MG_ESCAPE = MOD_INDEX | 0x881
DIAL_MG_TRAVEL = MOD_INDEX | 0x882
INFO_MG_TRAVEL = MOD_INDEX | 0x883
DIAL_MG_SURF = MOD_INDEX | 0x884
INFO_MG_SURF = MOD_INDEX | 0x885
DIAL_MG_RGL = MOD_INDEX | 0x886
INFO_MG_RGL = MOD_INDEX | 0x887
DIAL_MG_PUBLIC = MOD_INDEX | 0x888
INFO_MG_PUBLIC = MOD_INDEX | 0x889

# Native Active Playtime Dialogue Sub-Tree (0x890..0x89B)
DIAL_ACT_BEG = MOD_INDEX | 0x890
INFO_ACT_BEG = MOD_INDEX | 0x891
DIAL_ACT_PERM = MOD_INDEX | 0x892
INFO_ACT_PERM = MOD_INDEX | 0x893
DIAL_ACT_BRAT = MOD_INDEX | 0x894
INFO_ACT_BRAT = MOD_INDEX | 0x895
DIAL_ACT_SERVE = MOD_INDEX | 0x896
INFO_ACT_SERVE = MOD_INDEX | 0x897
DIAL_ACT_STATUS = MOD_INDEX | 0x898
INFO_ACT_STATUS = MOD_INDEX | 0x899
DIAL_ACT_SAFEWORD = MOD_INDEX | 0x89A
INFO_ACT_SAFEWORD = MOD_INDEX | 0x89B

# Base FormID for 438+ spoken Dom INFOs (0x900+)
INFO_DOM_SPEECH_BASE = MOD_INDEX | 0x900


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


def zstring(value: str) -> bytes:
    return value.encode("ascii") + b"\0"


def vm_string(value: str) -> bytes:
    raw = value.encode("ascii")
    return pack("<H", len(raw)) + raw


def sub(tag: str, data: bytes = b"") -> bytes:
    return pack("<4sH", tag.encode("ascii"), len(data)) + data


def uint(tag: str, number: int) -> bytes:
    return sub(tag, pack("<I", number))


def flt(tag: str, number: float) -> bytes:
    return sub(tag, pack("<f", number))


def string(tag: str, value: str) -> bytes:
    return sub(tag, zstring(value))


def record(tag: str, form: int, fields: list[bytes], flags: int = 0) -> bytes:
    body = b"".join(fields)
    return pack("<4sIIIIHH", tag.encode("ascii"), len(body), flags, form, 0, 44, 0) + body


def group(tag: str, records: list[bytes]) -> bytes:
    body = b"".join(records)
    return pack("<4sI4sIHHHH", b"GRUP", len(body) + 24, tag.encode("ascii"), 0, 0, 0, 0, 0) + body


def topic_children_group(dial_form: int, infos: list[bytes]) -> bytes:
    body = b"".join(infos)
    return pack("<4sIIIHHHH", b"GRUP", len(body) + 24, dial_form, 7, 0, 0, 0, 0) + body


def vm_object(form: int, alias: int = -1) -> bytes:
    return pack("<HhI", 0, alias, form)


def script(name: str, **properties) -> bytes:
    bindings = []
    for prop_name, value in properties.items():
        if isinstance(value, str):
            prop_type, encoded = 2, vm_string(value)
        else:
            prop_type, encoded = 1, vm_object(value)
        bindings.append(vm_string(prop_name) + pack("<BB", prop_type, 1) + encoded)
    return vm_string(name) + pack("<BH", 0, len(bindings)) + b"".join(bindings)


def info_vmad(script_name: str, fragment_fn: str, on_end: bool = True) -> bytes:
    frag_flags = 0x02 if on_end else 0x01
    frag_extra = (
        pack("<BB", 2, frag_flags)
        + vm_string(script_name)
        + pack("<B", 1)
        + vm_string(script_name)
        + vm_string(fragment_fn)
    )
    return sub("VMAD", pack("<HHH", 5, 2, 1) + script(script_name) + frag_extra)


def ctda(func_id: int, comp_val: float, param1: int = 0, param2: int = 0, run_on: int = 0, op: int = OP_EQ) -> bytes:
    return sub("CTDA", pack("<B3sfH2sIIIIi", op, b"\x00\x00\x00", comp_val, func_id, b"\x00\x00", param1, param2, run_on, 0, -1))


def faction(form: int, editor_id: str, name: str) -> bytes:
    return record("FACT", form, [
        string("EDID", editor_id),
        string("FULL", name),
        uint("DATA", 0x00000001),  # Hidden from PC UI
        sub("CRVA", b"\x01\x01" + bytes(18)),
        sub("VENV", bytes(12)),
    ])


def global_var(form: int, editor_id: str, value: float = 0.0) -> bytes:
    return record("GLOB", form, [
        string("EDID", editor_id),
        sub("FNAM", b"f"),
        flt("FLTV", value),
    ])


def effect(form: int, editor_id: str, name: str, desc: str, flags: int, archetype: int, actor_value: int) -> bytes:
    data = bytearray(152)
    pack_into("<I", data, 0, flags)
    pack_into("<ii", data, 12, -1, -1)
    pack_into("<f", data, 52, 0.5)
    pack_into("<7i", data, 64, archetype, actor_value, 0, 0, 0, 0, -1)
    pack_into("<f", data, 112, 1.0)
    return record("MGEF", form, [
        string("EDID", editor_id),
        string("FULL", name),
        sub("DATA", bytes(data)),
        sub("SNDD"),
        string("DNAM", desc),
    ])


def ability(form: int, editor_id: str, name: str, effect_form: int, magnitude: float = 0.0) -> bytes:
    return record("SPEL", form, [
        string("EDID", editor_id),
        sub("OBND", bytes(12)),
        string("FULL", name),
        string("DESC", ""),
        sub("SPIT", pack("<9I", 0, 0, 4, 0, 0, 0, 0, 0, 0)),
        uint("EFID", effect_form),
        sub("EFIT", pack("<fII", magnitude, 0, 0)),
    ])


def talking_activator(form: int, editor_id: str, voice_form: int) -> bytes:
    # Invisible non-colliding EditorMarker TACT (flags=0x00800000 IsMarker, matches vanilla VoiceCastMarker 0x6B51D!)
    return record("TACT", form, [
        string("EDID", editor_id),
        sub("OBND", bytes(12)),
        string("MODL", "MarkerX.nif"),
        uint("PNAM", 0),
        sub("FNAM", pack("<H", 0)),
        uint("VNAM", voice_form),
    ], flags=0x00800000)


def message_box(form: int, editor_id: str, title: str, body: str, buttons: list[str]) -> bytes:
    fields = [
        string("EDID", editor_id),
        string("DESC", body),
        string("FULL", title),
        uint("INAM", 0),
        uint("DNAM", 1),
    ]
    for btn in buttons:
        fields.append(string("ITXT", btn))
    return record("MESG", form, fields)


def dialogue_branch(form: int, editor_id: str, start_dial: int | None, branch_flags: int = 1) -> bytes:
    # branch_flags (DNAM): 0=Non-top-level/Hidden, 1=Top-Level, 2=Blocking
    fields = [
        string("EDID", editor_id),
        uint("QNAM", QUEST),
        uint("TNAM", 0),
        uint("DNAM", branch_flags),
    ]
    if start_dial is not None:
        fields.append(uint("SNAM", start_dial))
    return record("DLBR", form, fields)


def make_info(
    info_form: int,
    response_text: str,
    conditions: list[bytes],
    prev_form: int = 0,
    fragment_fn: str | None = None,
    on_end: bool = True,
    goodbye: bool = True,
    links: list[int] | None = None,
    force_subtitle: bool = False,
) -> bytes:
    trdt = pack("<IIIB3sIB3s", 0, 50, 0, 1, b"\x00\x00\x00", 0, 1, b"\x00\x00\x00")
    assert len(trdt) == 24
    enam_flags = (0x0001 if goodbye else 0x0000) | (0x0200 if force_subtitle else 0x0000)
    fields: list[bytes] = []
    if fragment_fn:
        fields.append(info_vmad("DPTDialogueProxy", fragment_fn, on_end=on_end))
    fields.append(sub("ENAM", pack("<HH", enam_flags, 0)))
    fields.append(uint("PNAM", prev_form))
    fields.append(sub("CNAM", b"\x00"))
    if links:
        for child_dial in links:
            fields.append(uint("TCLT", child_dial))
    fields.append(sub("TRDT", trdt))
    fields.append(string("NAM1", sanitize_ascii(response_text)))
    fields.append(string("NAM2", ""))
    fields.append(string("NAM3", ""))
    fields.extend(conditions)
    return record("INFO", info_form, fields)


def make_topic(
    dial_form: int,
    dial_edid: str,
    prompt: str | None,
    branch_form: int,
    infos: list[bytes],
    priority: float = 50.0,
) -> tuple[list[bytes], int]:
    fields = [string("EDID", dial_edid)]
    if prompt is not None:
        fields.append(string("FULL", sanitize_ascii(prompt)))
    fields.extend([
        flt("PNAM", priority),
        uint("BNAM", branch_form),
        uint("QNAM", QUEST),
        sub("DATA", b"\x00\x00\x00\x00"),
        sub("SNAM", b"CUST"),
        uint("TIFC", len(infos)),
    ])
    dial = record("DIAL", dial_form, fields)
    # 1 DIAL + 1 topic_children GRUP + N INFO records
    return [dial, topic_children_group(dial_form, infos)], 2 + len(infos)


def build_dom_speech_topic() -> tuple[list[bytes], int, int]:
    """Bake all Dom spoken lines from dialogue_en.json into DPTDomSpeechTopic INFO records."""
    dlg_path = MOD / "SKSE/Plugins/StorageUtilData/DeviousPlaytime/dialogue_en.json"
    dlg = json.loads(dlg_path.read_text(encoding="utf-8"))["stringList"]

    events = sorted(k[len("playful."):] for k in dlg if k.startswith("playful."))
    event_map: dict[str, int] = {}
    infos: list[bytes] = []
    prev_fid = 0
    cur_fid = INFO_DOM_SPEECH_BASE

    for ev_idx, ev_name in enumerate(events, start=1):
        p_lines = dlg[f"playful.{ev_name}"]
        s_lines = dlg[f"strict.{ev_name}"]
        assert len(p_lines) == len(s_lines) and len(p_lines) > 0, f"Variant mismatch for {ev_name}"
        event_map[f"event.{ev_name}"] = ev_idx
        event_map[f"count.{ev_name}"] = len(p_lines)

        for tone_idx, lines in ((0, p_lines), (1, s_lines)):
            for var_idx, raw_line in enumerate(lines):
                clean_line = sanitize_ascii(raw_line)
                assert len(clean_line) <= 180, f"Spoken line too long ({len(clean_line)}): {ev_name}"
                infos.append(
                    make_info(
                        cur_fid,
                        clean_line,
                        [
                            ctda(74, float(ev_idx), GLOB_SPEECH_EVENT),
                            ctda(74, float(tone_idx), GLOB_SPEECH_TONE),
                            ctda(74, float(var_idx), GLOB_SPEECH_VARIANT),
                        ],
                        prev_form=prev_fid,
                        fragment_fn=None,
                        goodbye=False,
                        force_subtitle=True,
                    )
                )
                prev_fid = cur_fid
                cur_fid += 1

    recs, count = make_topic(DIAL_DOM_SPEECH, "DPTDomSpeechTopic", None, DLBR_DOM_SPEECH, infos)

    speech_json = MOD / "SKSE/Plugins/StorageUtilData/DeviousPlaytime/speech_events.json"
    speech_json.write_text(json.dumps({"int": event_map}, indent=2) + "\n", encoding="utf-8")

    return recs, len(infos), count


def build() -> None:
    factions = [
        faction(FACT_CONTRACT_DOM, "DPTContractDomFaction", "Devious Playtime Contracted Dom"),
    ]

    globals_recs = [
        global_var(GLOB_PUBLIC_SHOW, "DPTPublicShowActive", 0.0),
        global_var(GLOB_CONTRACT_ACTIVE, "DPTContractActive", 0.0),
        global_var(GLOB_SPEECH_EVENT, "DPTSpeechEventId", 0.0),
        global_var(GLOB_SPEECH_TONE, "DPTSpeechToneId", 0.0),
        global_var(GLOB_SPEECH_VARIANT, "DPTSpeechVariantId", 0.0),
        global_var(GLOB_SESSION_MODE, "DPTSessionMode", 0.0),
        global_var(GLOB_MINIGAME_ACTIVE, "DPTMinigameActive", 0.0),
        global_var(GLOB_TONE, "DPTTone", 0.0),
        global_var(GLOB_STRATEGY, "DPTStrategy", 0.0),
        global_var(GLOB_RULE_MODE, "DPTRuleMode", 0.0),
        global_var(GLOB_SAFEWORD, "DPTSafewordId", 0.0),
        global_var(GLOB_TITLE_CUSTOM, "DPTTitleCustom", 0.0),
        global_var(GLOB_DOM_MOOD, "DPTDomMood", 1.0),
        global_var(GLOB_CONTINUE_PENDING, "DPTContinueCheckPending", 0.0),
        global_var(GLOB_RITUAL_KIND, "DPTRitualKind", 0.0),
        global_var(GLOB_RITUAL_SUBTYPE, "DPTRitualSubtype", 0.0),
        global_var(GLOB_RITUAL_REASON, "DPTRitualReason", 0.0),
        global_var(GLOB_TRIAL_PROGRESS, "DPTTrialProgress", 0.0),
        global_var(GLOB_TRIAL_TARGET, "DPTTrialTarget", 1.0),
    ]

    effects = [
        effect(
            MGEF_BREATHLESS,
            "DPTBreathlessEffect",
            "Breathless",
            "Your breathing is ragged from teasing; stamina recovers 35% slower.",
            0x00000A06,  # Recover | Detrimental | NoArea | NoDuration (matches zad_effPenaltyStamRegen)
            0,           # kValueModifier
            157,         # StaminaRateMult
        ),
        effect(
            MGEF_FLUSHED,
            "DPTFlushedZoneEffect",
            "Flushed Sensitivity",
            "Repeated attention has left an intimate zone flushed and 25% more sensitive.",
            0x00000E00,  # NoArea | NoMagnitude | NoDuration
            1,           # kScript (NEVER 17 kBoundWeapon, which crashes with null AssociatedItem!)
            -1,
        ),
        effect(
            MGEF_PUBLIC,
            "DPTPublicTremorEffect",
            "Public Tremor",
            "Concealing your arousal in public makes every hidden pulse 15% harder to endure.",
            0x00000E00,  # NoArea | NoMagnitude | NoDuration
            1,           # kScript
            -1,
        ),
    ]

    spells = [
        ability(SPEL_BREATHLESS, "DPTBreathlessSpell", "Breathless", MGEF_BREATHLESS, 35.0),
        ability(SPEL_FLUSHED, "DPTFlushedZoneSpell", "Flushed Sensitivity", MGEF_FLUSHED, 0.0),
        ability(SPEL_PUBLIC, "DPTPublicTremorSpell", "Public Tremor", MGEF_PUBLIC, 0.0),
    ]

    quest_scripts = b"".join([
        script(
            "DPTController",
            PlayerRef=PLAYER,
            BreathlessSpell=SPEL_BREATHLESS,
            FlushedZoneSpell=SPEL_FLUSHED,
            PublicTremorSpell=SPEL_PUBLIC,
            ContractDomFaction=FACT_CONTRACT_DOM,
            PublicShowGlobal=GLOB_PUBLIC_SHOW,
            ContractActiveGlobal=GLOB_CONTRACT_ACTIVE,
            SessionModeGlobal=GLOB_SESSION_MODE,
            MinigameActiveGlobal=GLOB_MINIGAME_ACTIVE,
            ToneGlobal=GLOB_TONE,
            StrategyGlobal=GLOB_STRATEGY,
            RuleModeGlobal=GLOB_RULE_MODE,
            SafewordGlobal=GLOB_SAFEWORD,
            TitleCustomGlobal=GLOB_TITLE_CUSTOM,
            DomMoodGlobal=GLOB_DOM_MOOD,
            ContinueCheckPendingGlobal=GLOB_CONTINUE_PENDING,
            RitualKindGlobal=GLOB_RITUAL_KIND,
            RitualSubtypeGlobal=GLOB_RITUAL_SUBTYPE,
            RitualReasonGlobal=GLOB_RITUAL_REASON,
            ActiveTrialQuest=QUEST_ACTIVE_TRIAL,
            TrialProgressGlobal=GLOB_TRIAL_PROGRESS,
            TrialTargetGlobal=GLOB_TRIAL_TARGET,
            DomSpeechTopic=DIAL_DOM_SPEECH,
            DomSpeechClearTopic=DIAL_DOM_SPEECH_CLEAR,
            SpeechProxyActivator=TACT_SPEECH_PROXY,
            SpeechEventGlobal=GLOB_SPEECH_EVENT,
            SpeechToneGlobal=GLOB_SPEECH_TONE,
            SpeechVariantGlobal=GLOB_SPEECH_VARIANT,
            OOCEmergencyMsg=MESG_OOC,
            ContinuePromptMsg=MESG_CONTINUE,
            ReactionChoiceMsg=MESG_REACTION,
            FallbackContractMsg=MESG_FB_CONTRACT,
            FallbackArrangeMsg=MESG_FB_ARRANGE,
            FallbackNegotiateMsg=MESG_FB_NEGOTIATE,
            FallbackSubMenuMsg=MESG_FB_SUBMENU,
            FallbackMinigameMsg=MESG_FB_MINIGAME,
        ),
        script("DPTConfigLoader"),
        script("DPTMCM", ModName="Devious Playtime"),
        script("DPTDeviceManager", PlayerRef=PLAYER),
        script("DPTActionExecutor", PlayerRef=PLAYER),
        script("DPTPlayerMenu", PlayerRef=PLAYER),
        script("DPTDirector", PlayerRef=PLAYER),
        script("DPTMinigameManager", PlayerRef=PLAYER),
        script("DPTAnimationAdapter", PlayerRef=PLAYER),
    ])

    player_alias_vmad = vm_object(QUEST, 0) + pack("<HHH", 5, 2, 1) + script("DPTPlayerAlias")
    quest_extra = b"\x02\x00\x00\x00\x00" + pack("<H", 1) + player_alias_vmad
    quest_vmad = sub("VMAD", pack("<HHH", 5, 2, 9) + quest_scripts + quest_extra)

    quest = record("QUST", QUEST, [
        string("EDID", "DPTMainQuest"),
        quest_vmad,
        string("FULL", "Devious Playtime"),
        sub("DNAM", pack("<HBBII", 0x11, 50, 255, 0, 0)),
        sub("NEXT"),
        uint("ANAM", 1),
        uint("ALST", 0),
        string("ALID", "Player"),
        uint("FNAM", 0),
        uint("ALFR", PLAYER),
        uint("VTCK", 0),
        sub("ALED"),
    ])

    # Dedicated repeatable tracker Quest (NOT StartGameEnabled; uses QTGL + QOBJ <Global=...> live objectives!)
    trial_objectives = [
        (10, "Escape Wager: Remove vibrating toys (<Global=DPTTrialProgress> / <Global=DPTTrialTarget>)"),
        (20, "Adventure Endurance: Endure surprise surges (<Global=DPTTrialProgress> / <Global=DPTTrialTarget>)"),
        (30, "Edge Surfing: Hold the brink (<Global=DPTTrialProgress> / <Global=DPTTrialTarget>s)"),
        (40, "Red Light, Green Light: Obey your Dom (<Global=DPTTrialProgress> / <Global=DPTTrialTarget> rounds)"),
        (50, "Public Show: Tease townsfolk (<Global=DPTTrialProgress> / <Global=DPTTrialTarget>)"),
        (60, "Punishment - Denial: Endure the Black Soul Gem"),
        (70, "Punishment - Forced Overload: Survive forced orgasms (<Global=DPTTrialProgress> / <Global=DPTTrialTarget>)"),
        (80, "Punishment - Contraption Display: Wait in your restraints"),
    ]
    trial_quest_fields = [
        string("EDID", "DPTActiveTrialQuest"),
        string("FULL", "Devious Playtime - Active Trial"),
        # flags=0x0008 (AllowRepeatedStages, NOT StartGameEnabled), priority=60, unused=0, unk=0, questType=6 (Side/Misc)
        sub("DNAM", pack("<HBBII", 0x0008, 60, 0, 0, 6)),
        # Skyrim REQUIRES QTGL subrecords BEFORE NEXT so <Global=...> text replacement registers!
        uint("QTGL", GLOB_TRIAL_PROGRESS),
        uint("QTGL", GLOB_TRIAL_TARGET),
        sub("NEXT"),
        # Stage 0: StartUp Stage (INDX flags=0x02) + QSDT(0x00)
        sub("INDX", pack("<HBB", 0, 0x02, 0)),
        sub("QSDT", b"\x00"),
        # Stage 10: Active Trial Stage with CNAM log entry so Skyrim shows Quest Started banner & journal entry!
        sub("INDX", pack("<HBB", 10, 0x00, 0)),
        sub("QSDT", b"\x00"),
        string("CNAM", "Your partner has set a trial for you. Endure and obey."),
        # Stage 100: Complete Quest (QSDT=0x01)
        sub("INDX", pack("<HBB", 100, 0x00, 0)),
        sub("QSDT", b"\x01"),
        string("CNAM", "You completed your partner's trial."),
        # Stage 200: Fail Quest (QSDT=0x02)
        sub("INDX", pack("<HBB", 200, 0x00, 0)),
        sub("QSDT", b"\x02"),
        string("CNAM", "You failed your partner's trial."),
    ]
    for obj_idx, obj_text in trial_objectives:
        trial_quest_fields.extend([
            sub("QOBJ", pack("<H", obj_idx)),
            uint("FNAM", 0),
            string("NNAM", sanitize_ascii(obj_text)),
        ])
    trial_quest_fields.append(uint("ANAM", 0))
    trial_quest = record("QUST", QUEST_ACTIVE_TRIAL, trial_quest_fields)

    branches = [
        dialogue_branch(DLBR_ARRANGE, "DPTBranchArrangement", DIAL_ARRANGE, branch_flags=1),
        dialogue_branch(DLBR_PLAYTIME, "DPTBranchPlaytime", DIAL_PLAYTIME, branch_flags=1),
        dialogue_branch(DLBR_PUBLIC_SHOW, "DPTBranchPublicShow", DIAL_PUBLIC_SHOW, branch_flags=1),
        dialogue_branch(DLBR_DOM_SPEECH, "DPTBranchDomSpeechHidden", DIAL_DOM_SPEECH, branch_flags=0),
        dialogue_branch(DLBR_CONTINUE_CHECK, "DPTBranchContinueCheckBlocking", DIAL_CONTINUE_GREET, branch_flags=2),
        dialogue_branch(DLBR_PUNISH_RITUAL, "DPTBranchPunishRitualBlocking", DIAL_PUNISH_GREET, branch_flags=2),
        dialogue_branch(DLBR_MG_RITUAL, "DPTBranchMinigameRitualBlocking", DIAL_MG_GREET, branch_flags=2),
        dialogue_branch(DLBR_REWARD_RITUAL, "DPTBranchRewardRitualBlocking", DIAL_REWARD_GREET, branch_flags=2),
    ]

    # Shared condition lists (matches runtime IsDomValidFollower: CurrentFollowerFaction OR IsPlayerTeammate)
    cond_follower = [
        ctda(71, 1.0, CURRENT_FOLLOWER_FACTION, op=OP_EQ | OP_OR),
        ctda(FUNC_GET_PLAYER_TEAMMATE, 1.0, 0, op=OP_EQ),
        ctda(560, 1.0, ACTOR_TYPE_NPC),
        ctda(365, 0.0, 0),
    ]
    cond_bound_dom = [
        ctda(71, 1.0, CURRENT_FOLLOWER_FACTION, op=OP_EQ | OP_OR),
        ctda(FUNC_GET_PLAYER_TEAMMATE, 1.0, 0, op=OP_EQ),
        ctda(71, 1.0, FACT_CONTRACT_DOM),
    ]

    # Reusable TCLT link lists for native dialogue tree hubs
    bound_hub_links = [
        DIAL_START_DEDICATED,
        DIAL_END_DEDICATED,
        DIAL_START_TRAVEL,
        DIAL_STOP_TRAVEL,
        DIAL_NEGOTIATE_HUB,
        DIAL_PROPOSE_MG_HUB,
        DIAL_END_ARRANGEMENT_HUB,
        DIAL_BACK_EXIT,
    ]
    negotiate_links = [
        DIAL_TONE_TO_STRICT,
        DIAL_TONE_TO_PLAYFUL,
        DIAL_STRAT_FLIRT,
        DIAL_STRAT_EXPOSED,
        DIAL_STRAT_CHASTITY,
        DIAL_RULE_TO_DOM,
        DIAL_RULE_TO_SUB,
        DIAL_TITLE_NAME,
        DIAL_TITLE_DEFAULT,
        DIAL_SW_TO_MERCY,
        DIAL_SW_TO_SOVNGARDE,
        DIAL_SW_TO_RED,
        DIAL_START_DEDICATED,
        DIAL_HUB_BACK,
    ]
    minigame_links = [
        DIAL_MG_ESCAPE,
        DIAL_MG_TRAVEL,
        DIAL_MG_SURF,
        DIAL_MG_RGL,
        DIAL_MG_PUBLIC,
        DIAL_HUB_BACK,
    ]
    playtime_action_links = [
        DIAL_ACT_BEG,
        DIAL_ACT_PERM,
        DIAL_ACT_BRAT,
        DIAL_ACT_SERVE,
        DIAL_PROPOSE_MG_HUB,
        DIAL_ACT_STATUS,
        DIAL_ACT_SAFEWORD,
        DIAL_BACK_EXIT,
    ]

    dials: list[bytes] = []
    dial_record_count = 0

    def add_topic(
        dial_form: int,
        edid: str,
        prompt: str | None,
        branch: int,
        infos: list[bytes],
        priority: float = 50.0,
    ) -> None:
        nonlocal dial_record_count
        recs, cnt = make_topic(dial_form, edid, prompt, branch, infos, priority=priority)
        dials.extend(recs)
        dial_record_count += cnt

    # --- 1. Top-level Arrangement Topic (Branches cleanly between Unbound vs Bound Dom!) ---
    add_topic(
        DIAL_ARRANGE,
        "DPTTalkArrangementTopic",
        "About our private playtime arrangement...",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_ARRANGE_UNBOUND,
                "Private playtime? The Dragonborn wants to put herself in my hands? Tell me if you truly mean it.",
                cond_follower + [ctda(71, 0.0, FACT_CONTRACT_DOM)],
                prev_form=0,
                goodbye=False,
                links=[DIAL_CONTRACT_AGREE, DIAL_BACK_EXIT],
            ),
            make_info(
                INFO_ARRANGE_BOUND,
                "Listening, Dovah. Ready to play, or do you want to talk over our rules?",
                cond_follower + [ctda(71, 1.0, FACT_CONTRACT_DOM)],
                prev_form=INFO_ARRANGE_UNBOUND,
                goodbye=False,
                links=bound_hub_links,
            ),
        ],
    )

    # Contract & Hub Sub-topics (Begin Fragment on ContractAgree so globals/faction update before TCLT!)
    add_topic(
        DIAL_CONTRACT_AGREE,
        "DPTContractAgreeTopic",
        "I trust you. Bind our arrangement and set our rules.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_CONTRACT_AGREE,
                "Then it is settled - you are in my hands when we play. Want to tune our rules first, or begin right away?",
                cond_follower,
                fragment_fn="Fragment_ContractAgree",
                on_end=False,
                goodbye=False,
                links=bound_hub_links,
            ),
        ],
    )
    add_topic(
        DIAL_BACK_EXIT,
        "DPTBackExitTopic",
        "Never mind, maybe another time.",
        DLBR_ARRANGE,
        [
            make_info(INFO_BACK_EXIT, "Whenever you are ready.", cond_follower, goodbye=True),
        ],
    )
    add_topic(
        DIAL_START_DEDICATED,
        "DPTStartDedicatedTopic",
        "We are alone and safe here. Let us begin a dedicated session.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_START_DEDICATED,
                "Good. Stand still and hand yourself over.",
                cond_bound_dom + [
                    ctda(74, 2.0, GLOB_SESSION_MODE, op=OP_NE),
                    ctda(74, 0.0, GLOB_MINIGAME_ACTIVE, op=OP_EQ),
                ],
                fragment_fn="Fragment_StartDedicated",
                on_end=True,
                goodbye=True,
            ),
        ],
    )
    add_topic(
        DIAL_END_DEDICATED,
        "DPTEndDedicatedTopic",
        "Let us pause our dedicated session and rest for now.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_END_DEDICATED,
                "Alright. Catch your breath - we can pick this up later.",
                cond_bound_dom + [ctda(74, 2.0, GLOB_SESSION_MODE, op=OP_EQ)],
                fragment_fn="Fragment_EndSessionKeep",
                on_end=True,
                goodbye=True,
            ),
        ],
    )
    add_topic(
        DIAL_START_TRAVEL,
        "DPTStartTravelTopic",
        "Fasten something humming on me before we hit the road. Test me as we travel.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_START_TRAVEL,
                "A road trial it is. Try keeping a straight face out there, hero.",
                cond_bound_dom + [
                    ctda(74, 1.0, GLOB_SESSION_MODE, op=OP_NE),
                    ctda(74, 0.0, GLOB_MINIGAME_ACTIVE, op=OP_EQ),
                ],
                fragment_fn="Fragment_StartTravel",
                on_end=True,
                goodbye=True,
            ),
        ],
    )
    add_topic(
        DIAL_STOP_TRAVEL,
        "DPTStopTravelTopic",
        "Shall we wrap up our road trial and give me a breather?",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_STOP_TRAVEL,
                "Fair enough. You can relax on the road for now.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_SESSION_MODE, op=OP_EQ)],
                fragment_fn="Fragment_EndSessionKeep",
                on_end=True,
                goodbye=True,
            ),
        ],
    )
    add_topic(
        DIAL_NEGOTIATE_HUB,
        "DPTNegotiateHubTopic",
        "Let us talk over our terms - tone, style, control, and safeword.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_NEGOTIATE_HUB,
                "Speak up then. What rules do you want to settle?",
                cond_bound_dom,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_PROPOSE_MG_HUB,
        "DPTProposeMinigameHubTopic",
        "Set me a challenge. Give me a wager to earn my release.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_PROPOSE_MG_HUB,
                "Eager to prove your self-control? Pick the trial you dare attempt.",
                cond_bound_dom + [ctda(74, 0.0, GLOB_MINIGAME_ACTIVE, op=OP_EQ)],
                goodbye=False,
                links=minigame_links,
            ),
        ],
    )
    add_topic(
        DIAL_END_ARRANGEMENT_HUB,
        "DPTEndArrangementHubTopic",
        "I want to end our playtime arrangement.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_END_ARRANGEMENT_HUB,
                "You want to dissolve our arrangement? Should I leave your gear on or take off everything I locked on you?",
                cond_bound_dom,
                goodbye=False,
                links=[DIAL_TERM_KEEP, DIAL_TERM_STRIP, DIAL_HUB_BACK],
            ),
        ],
    )
    add_topic(
        DIAL_TERM_KEEP,
        "DPTTerminateKeepTopic",
        "End our arrangement, but leave my current devices on.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_TERM_KEEP,
                "Done. Our arrangement is ended, and I will leave your gear as it is.",
                cond_bound_dom,
                fragment_fn="Fragment_TerminateKeep",
                on_end=True,
                goodbye=True,
            ),
        ],
    )
    add_topic(
        DIAL_TERM_STRIP,
        "DPTTerminateStripTopic",
        "End our arrangement and remove the devices you locked on me.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_TERM_STRIP,
                "Alright. Hold still while I unlock everything I fastened on you.",
                cond_bound_dom,
                fragment_fn="Fragment_TerminateStrip",
                on_end=True,
                goodbye=True,
            ),
        ],
    )
    add_topic(
        DIAL_HUB_BACK,
        "DPTHubBackTopic",
        "Let us go back to our main arrangement options.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_HUB_BACK,
                "Alright. What else did you have in mind?",
                cond_bound_dom,
                goodbye=False,
                links=bound_hub_links,
            ),
        ],
    )

    # --- 2. Native Negotiation Sub-Tree (Begin Fragments update globals BEFORE TCLT re-evaluates!) ---
    add_topic(
        DIAL_TONE_TO_STRICT,
        "DPTToneToStrictTopic",
        "[Tone: Playful] Be stricter with me. Hold me firmly to the rules.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_TONE_TO_STRICT,
                "Strict discipline it is. Do not expect me to go easy just because you are Dragonborn.",
                cond_bound_dom + [ctda(74, 0.0, GLOB_TONE)],
                fragment_fn="Fragment_SetToneStrict",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_TONE_TO_PLAYFUL,
        "DPTToneToPlayfulTopic",
        "[Tone: Strict] Lighten up and tease me playfully instead.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_TONE_TO_PLAYFUL,
                "Missing my wicked grin already? Playful teasing it is.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_TONE)],
                fragment_fn="Fragment_SetTonePlayful",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )

    def add_strategy_topic(
        dial_fid: int,
        edid: str,
        prompt: str,
        strat_val: float,
        deny_info_fid: int,
        ok_info_fid: int,
        frag_fn: str,
        ok_reply: str,
    ) -> None:
        deny_conds = cond_bound_dom + [
            ctda(74, strat_val, GLOB_STRATEGY, op=OP_NE),
            ctda(74, 1.0, GLOB_RULE_MODE, op=OP_EQ),
            ctda(74, 2.0, GLOB_DOM_MOOD, op=OP_EQ),
        ]
        ok_conds = cond_bound_dom + [ctda(74, strat_val, GLOB_STRATEGY, op=OP_NE)]
        add_topic(
            dial_fid,
            edid,
            prompt,
            DLBR_ARRANGE,
            [
                make_info(
                    deny_info_fid,
                    "Not while I am in charge and my patience is wearing thin. Earn some goodwill before asking to change my rules.",
                    deny_conds,
                    prev_form=0,
                    fragment_fn=None,
                    goodbye=False,
                    links=negotiate_links,
                ),
                make_info(
                    ok_info_fid,
                    ok_reply,
                    ok_conds,
                    prev_form=deny_info_fid,
                    fragment_fn=frag_fn,
                    on_end=False,
                    goodbye=False,
                    links=negotiate_links,
                ),
            ],
        )

    add_strategy_topic(
        DIAL_STRAT_FLIRT,
        "DPTStratFlirtTopic",
        "Style: Tease & Flirt - keep bindings light and savor close teasing.",
        0.0,
        INFO_STRAT_FLIRT_DENY,
        INFO_STRAT_FLIRT_OK,
        "Fragment_SetStratFlirt",
        "Light bindings and close teasing - we will savor every shiver.",
    )
    add_strategy_topic(
        DIAL_STRAT_EXPOSED,
        "DPTStratExposedTopic",
        "Style: Bound & Exposed - bind my arms helpless, but leave me bare without chastity.",
        1.0,
        INFO_STRAT_EXPOSED_DENY,
        INFO_STRAT_EXPOSED_OK,
        "Fragment_SetStratExposed",
        "Bound helpless and left completely bare without chastity. Bold request, Dovah.",
    )
    add_strategy_topic(
        DIAL_STRAT_CHASTITY,
        "DPTStratChastityTopic",
        "Style: Chastity & Discipline - lock me in chastity and make me earn release.",
        2.0,
        INFO_STRAT_CHASTITY_DENY,
        INFO_STRAT_CHASTITY_OK,
        "Fragment_SetStratChastity",
        "Locked behind cold iron until you earn the key. I will hold you to it.",
    )

    add_topic(
        DIAL_RULE_TO_DOM,
        "DPTRuleToDomTopic",
        "[Control: Sub-Managed] Take full control over our rules and style.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_RULE_TO_DOM,
                "Bold choice. From now on, I decide how strict our rules get.",
                cond_bound_dom + [ctda(74, 0.0, GLOB_RULE_MODE)],
                fragment_fn="Fragment_SetRuleDom",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_RULE_TO_SUB,
        "DPTRuleToSubTopic",
        "[Control: Dom-Managed] Let me manage our rules and style directly.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_RULE_TO_SUB,
                "Very well. You hold the reins on our rule settings.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_RULE_MODE)],
                fragment_fn="Fragment_SetRuleSub",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_TITLE_NAME,
        "DPTTitleToNameTopic",
        "[Title: Mistress/Master] Let me call you by your name instead.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_TITLE_NAME,
                "My own name from your lips? I like the sound of that.",
                cond_bound_dom + [ctda(74, 0.0, GLOB_TITLE_CUSTOM)],
                fragment_fn="Fragment_SetTitleName",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_TITLE_DEFAULT,
        "DPTTitleToDefaultTopic",
        "[Title: Name] Let me address you formally as Mistress or Master.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_TITLE_DEFAULT,
                "Good. Proper respect suits you.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_TITLE_CUSTOM)],
                fragment_fn="Fragment_SetTitleDefault",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_SW_TO_MERCY,
        "DPTSafewordToMercyTopic",
        "[Safeword: Red] Change our safeword to 'Mercy'.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_SW_TO_MERCY,
                "Agreed. Say 'Mercy' and everything stops at once.",
                cond_bound_dom + [ctda(74, 0.0, GLOB_SAFEWORD)],
                fragment_fn="Fragment_SetSwMercy",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_SW_TO_SOVNGARDE,
        "DPTSafewordToSovngardeTopic",
        "[Safeword: Mercy] Change our safeword to 'Sovngarde'.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_SW_TO_SOVNGARDE,
                "Agreed. Say 'Sovngarde' and everything stops at once.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_SAFEWORD)],
                fragment_fn="Fragment_SetSwSovngarde",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )
    add_topic(
        DIAL_SW_TO_RED,
        "DPTSafewordToRedTopic",
        "[Safeword: Sovngarde] Change our safeword back to 'Red'.",
        DLBR_ARRANGE,
        [
            make_info(
                INFO_SW_TO_RED,
                "Agreed. Say 'Red' and everything stops at once.",
                cond_bound_dom + [ctda(74, 2.0, GLOB_SAFEWORD)],
                fragment_fn="Fragment_SetSwRed",
                on_end=False,
                goodbye=False,
                links=negotiate_links,
            ),
        ],
    )

    # --- 3. Native Minigame Proposal Sub-Tree (routes through shared Rule Briefing / Repeat Loop!) ---
    player_mg_brief_links = [
        DIAL_MG_ASK_RULES,
        DIAL_MG_ACCEPT_OBEDIENT,
        DIAL_MG_ACCEPT_NERVOUS,
        DIAL_MG_DECLINE_TEASE,
    ]
    for d_fid, i_fid, edid, prompt, reply, frag in (
        (
            DIAL_MG_ESCAPE,
            INFO_MG_ESCAPE,
            "DPTMinigameEscapeTopic",
            "Escape Wager: Keep my restraints on and turn on my vibrating toys - let me remove them before I cum.",
            "An escape wager? Ask if you want the rules explained first, or say when you are ready to begin.",
            "Fragment_StartMG0",
        ),
        (
            DIAL_MG_TRAVEL,
            INFO_MG_TRAVEL,
            "DPTMinigameTravelTopic",
            "Adventure Endurance: Send surprise surges as we travel Skyrim and test my composure.",
            "An endurance trial on the road? Ask for the rules if you want a reminder, or tell me to begin.",
            "Fragment_StartMG1",
        ),
        (
            DIAL_MG_SURF,
            INFO_MG_SURF,
            "DPTMinigameSurfTopic",
            "Edge Surfing: Keep me burning right on the brink without cooling off or cumming.",
            "Edge Surfing, is it? Ask if you want the rules laid out first, or say the word to begin.",
            "Fragment_StartMG2",
        ),
        (
            DIAL_MG_RGL,
            INFO_MG_RGL,
            "DPTMinigameRGLTopic",
            "Red Light, Green Light: Order me when to resist and when to soak up every pulse.",
            "Red Light, Green Light? Want me to explain the rules first, or are you ready to obey?",
            "Fragment_StartMG3",
        ),
        (
            DIAL_MG_PUBLIC,
            INFO_MG_PUBLIC,
            "DPTMinigamePublicTopic",
            "Public Show: Make me flirt with townsfolk while you trigger my hidden soulgems.",
            "A Public Show for the locals? Ask if you want the rules explained first, or say when to start.",
            "Fragment_StartMG4",
        ),
    ):
        add_topic(
            d_fid,
            edid,
            prompt,
            DLBR_ARRANGE,
            [
                make_info(
                    i_fid,
                    reply,
                    cond_bound_dom + [ctda(74, 0.0, GLOB_MINIGAME_ACTIVE, op=OP_EQ)],
                    fragment_fn=frag,
                    on_end=False,
                    goodbye=False,
                    links=player_mg_brief_links,
                ),
            ],
        )

    # --- 4. Top-level Active Playtime Dialogue Tree (Double-Insurance alongside UIWheelMenu Hotkey!) ---
    add_topic(
        DIAL_PLAYTIME,
        "DPTTalkPlaytimeTopic",
        "(Playtime) Speak to your Dom...",
        DLBR_PLAYTIME,
        [
            make_info(
                INFO_PLAYTIME,
                "Yes, Dovah? What do you have to say for yourself?",
                cond_bound_dom + [
                    ctda(74, 0.0, GLOB_SESSION_MODE, op=OP_NE | OP_OR),
                    ctda(74, 0.0, GLOB_MINIGAME_ACTIVE, op=OP_NE),
                ],
                goodbye=False,
                links=playtime_action_links,
            ),
        ],
    )
    for d_fid, i_fid, edid, prompt, reply, frag, run_on_end in (
        (
            DIAL_ACT_BEG,
            INFO_ACT_BEG,
            "DPTActBegTopic",
            "Please, slow down... ease up on me for a moment.",
            "Let me think about that...",
            "Fragment_ActBeg",
            True,
        ),
        (
            DIAL_ACT_PERM,
            INFO_ACT_PERM,
            "DPTActPermTopic",
            "I am right on the brink... may I have permission to cum?",
            "Asking nicely? Let me see how well you have held on...",
            "Fragment_ActPerm",
            True,
        ),
        (
            DIAL_ACT_BRAT,
            INFO_ACT_BRAT,
            "DPTActBratTopic",
            "Is that the best you have got? Making the Dragonborn fold takes more than that.",
            "Oh, feeling bold now?",
            "Fragment_ActBrat",
            True,
        ),
        (
            DIAL_ACT_SERVE,
            INFO_ACT_SERVE,
            "DPTActServeTopic",
            "Let me serve you properly and earn a little favor.",
            "Now that is a thoughtful offer. Come closer.",
            "Fragment_ActServe",
            True,
        ),
        (
            DIAL_ACT_STATUS,
            INFO_ACT_STATUS,
            "DPTActStatusTopic",
            "Tell me where we stand right now. (Check playtime status)",
            "Let us take stock of how you are holding up.",
            "Fragment_ActStatus",
            True,
        ),
        (
            DIAL_ACT_SAFEWORD,
            INFO_ACT_SAFEWORD,
            "DPTActSafewordTopic",
            "I am using my safeword - stop everything right now.",
            "Stopping immediately. Breathe slowly, I have got you.",
            "Fragment_ActSafeword",
            False,  # Begin Fragment so safeword halts everything IMMEDIATELY!
        ),
    ):
        add_topic(
            d_fid,
            edid,
            prompt,
            DLBR_PLAYTIME,
            [
                make_info(
                    i_fid,
                    reply,
                    cond_bound_dom,
                    fragment_fn=frag,
                    on_end=run_on_end,
                    goodbye=True,
                ),
            ],
        )

    # --- 5. Public Show Town NPC Flirt Topic ---
    add_topic(
        DIAL_PUBLIC_SHOW,
        "DPTPublicShowFlirtTopic",
        "Care to let me show you a good time?",
        DLBR_PUBLIC_SHOW,
        [
            make_info(
                INFO_PUBLIC_SHOW,
                "By the Eight... your face is burning red! Are you alright?",
                [
                    ctda(74, 1.0, GLOB_PUBLIC_SHOW),
                    ctda(71, 0.0, CURRENT_FOLLOWER_FACTION),
                    ctda(FUNC_GET_PLAYER_TEAMMATE, 0.0, 0),
                    ctda(560, 1.0, ACTOR_TYPE_NPC),
                    ctda(365, 0.0, 0),
                ],
                fragment_fn="Fragment_2",
                on_end=True,
                goodbye=True,
            ),
        ],
    )

    # --- 5.5 Blocking Post-Round Check-In Dialogue (Dom walks over and asks in native dialogue!) ---
    continue_choice_links = [
        DIAL_CONTINUE_YES,
        DIAL_CONTINUE_REST_STRIP,
        DIAL_CONTINUE_REST_KEEP,
    ]
    add_topic(
        DIAL_CONTINUE_GREET,
        "DPTContinueGreetTopic",
        None,
        DLBR_CONTINUE_CHECK,
        [
            make_info(
                INFO_CONTINUE_GREET_PLAYFUL,
                "Still catching your breath, Dovah? You look deliciously wrung out. Shall we keep going, or rest for now?",
                cond_bound_dom + [
                    ctda(74, 1.0, GLOB_CONTINUE_PENDING, op=OP_EQ),
                    ctda(74, 0.0, GLOB_TONE, op=OP_EQ),
                ],
                prev_form=0,
                goodbye=False,
                links=continue_choice_links,
            ),
            make_info(
                INFO_CONTINUE_GREET_STRICT,
                "Look at you, flushed and trembling. Speak plainly, Dovah - are you ready for another round, or do you need to rest for now?",
                cond_bound_dom + [
                    ctda(74, 1.0, GLOB_CONTINUE_PENDING, op=OP_EQ),
                    ctda(74, 1.0, GLOB_TONE, op=OP_EQ),
                ],
                prev_form=INFO_CONTINUE_GREET_PLAYFUL,
                goodbye=False,
                links=continue_choice_links,
            ),
        ],
        priority=80.0,
    )
    add_topic(
        DIAL_CONTINUE_YES,
        "DPTContinueYesTopic",
        "I can take more. Keep going with me.",
        DLBR_CONTINUE_CHECK,
        [
            make_info(
                INFO_CONTINUE_YES,
                "That is my Dragonborn. Catch your breath - we are just getting started again.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_CONTINUE_PENDING, op=OP_EQ)],
                fragment_fn="Fragment_ContinueRound",
                on_end=True,
                goodbye=True,
            ),
        ],
        priority=80.0,
    )
    add_topic(
        DIAL_CONTINUE_REST_STRIP,
        "DPTContinueRestStripTopic",
        "Let us rest for now... please unlock my restraints.",
        DLBR_CONTINUE_CHECK,
        [
            make_info(
                INFO_CONTINUE_REST_STRIP,
                "You did well, Dovah. Hold still while I unlock everything and let you breathe.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_CONTINUE_PENDING, op=OP_EQ)],
                fragment_fn="Fragment_ContinueRestStrip",
                on_end=True,
                goodbye=True,
            ),
        ],
        priority=80.0,
    )
    add_topic(
        DIAL_CONTINUE_REST_KEEP,
        "DPTContinueRestKeepTopic",
        "Let us rest for now, but leave my restraints locked on me.",
        DLBR_CONTINUE_CHECK,
        [
            make_info(
                INFO_CONTINUE_REST_KEEP,
                "Keeping them on while you rest? Suit yourself, hero - we can pick up anytime.",
                cond_bound_dom + [ctda(74, 1.0, GLOB_CONTINUE_PENDING, op=OP_EQ)],
                fragment_fn="Fragment_ContinueRestKeep",
                on_end=True,
                goodbye=True,
            ),
        ],
        priority=80.0,
    )

    # --- 5.6 Blocking Punishment Sentencing Ritual (Eval -> Sentence -> Sub 3-Way Reaction -> Dom Comment -> Commit) ---
    punish_react_links = [
        DIAL_PUNISH_REACT_CALM,
        DIAL_PUNISH_REACT_PLEAD,
        DIAL_PUNISH_REACT_EAGER,
    ]
    punish_greet_specs = [
        # (info_offset, reason(0=violation,1=loss), ptype(0=denial,1=overload,2=contraption), tone(0=playful,1=strict), line)
        (0xB00, 0, 0, 0, "Oh, little hero... did I tell you that you could cum? Since you cannot behave, I am locking a Black Soul Gem plug deep inside you to tease you mercilessly with no release."),
        (0xB01, 0, 0, 1, "You came without my leave, Dragonborn. Unacceptable. I am locking a Black Soul Gem plug inside you so you can burn against the brink without relief."),
        (0xB02, 0, 1, 0, "Lost control all on your own, Dovah? Fine - if you want to cum so badly, I am swapping in my strongest Soul Gems and driving you through wave after wave until you drop."),
        (0xB03, 0, 1, 1, "You broke discipline and spilled over without permission. Now I will swap in full-power Soul Gems and force orgasm after orgasm out of you until you learn."),
        (0xB04, 0, 2, 0, "Naughty Dragonborn, cumming without asking. That settles it - into the contraption you go, locked tight on display until I decide to let you out."),
        (0xB05, 0, 2, 1, "You disobeyed and gave in. Into the contraption with you - sealed and helpless until you have served your time."),
        (0xB06, 1, 0, 0, "Aww, you lost your wager, Dovah. A bet is a bet - I am locking a Black Soul Gem plug inside you to keep you right on the edge with no release."),
        (0xB07, 1, 0, 1, "You failed the trial, Dragonborn. Failures carry consequences: a Black Soul Gem plug goes inside you now, buzzing with zero release."),
        (0xB08, 1, 1, 0, "Lost the wager? Too bad for you - I am swapping in full-power Soul Gems to push you through forced orgasms until your knees buckle."),
        (0xB09, 1, 1, 1, "You failed to hold your composure and lost the wager. I am equipping full Soul Gem toys and forcing wave after wave out of you."),
        (0xB0A, 1, 2, 0, "Looks like I won that wager, hero. Into the contraption you go - locked tight on display while I admire my prize."),
        (0xB0B, 1, 2, 1, "You lost the wager, Dragonborn. Step into the contraption now - you stay sealed inside until your punishment is served."),
    ]
    punish_greet_infos: list[bytes] = []
    prev_p = 0
    for off, rsn, ptype, tn, line in punish_greet_specs:
        fid_cur = MOD_INDEX | off
        punish_greet_infos.append(
            make_info(
                fid_cur,
                line,
                cond_bound_dom + [
                    ctda(74, 1.0, GLOB_RITUAL_KIND, op=OP_EQ),
                    ctda(74, float(rsn), GLOB_RITUAL_REASON, op=OP_EQ),
                    ctda(74, float(ptype), GLOB_RITUAL_SUBTYPE, op=OP_EQ),
                    ctda(74, float(tn), GLOB_TONE, op=OP_EQ),
                ],
                prev_form=prev_p,
                goodbye=False,
                links=punish_react_links,
            )
        )
        prev_p = fid_cur
    add_topic(DIAL_PUNISH_GREET, "DPTPunishGreetTopic", None, DLBR_PUNISH_RITUAL, punish_greet_infos, priority=80.0)

    for d_fid, edid, prompt, off_p, reply_p, off_s, reply_s in (
        (
            DIAL_PUNISH_REACT_CALM,
            "DPTPunishReactCalmTopic",
            "I... I understand. I will take my punishment quietly.",
            0xB10,
            "Trying to keep a brave face now? Let us see how long that calm holds once it starts.",
            0xB11,
            "At least you know when to submit. Hold still and accept your discipline.",
        ),
        (
            DIAL_PUNISH_REACT_PLEAD,
            "DPTPunishReactPleadTopic",
            "N-no, please... not that! My body cannot take much more...",
            0xB12,
            "Aww, trembling already? Don't worry, Dovah - you will survive it, barely.",
            0xB13,
            "Pleading will not spare you now. You earned this - hold still.",
        ),
        (
            DIAL_PUNISH_REACT_EAGER,
            "DPTPunishReactEagerTopic",
            "Hhh... yes, do it. Lock me up and make me feel every second of it...",
            0xB14,
            "Shameless little Dragonborn, shivering for your own punishment? Gladly.",
            0xB15,
            "Eager to be pushed to your limit? Very well - I will give you every second of it.",
        ),
    ):
        fid_p = MOD_INDEX | off_p
        fid_s = MOD_INDEX | off_s
        add_topic(
            d_fid,
            edid,
            prompt,
            DLBR_PUNISH_RITUAL,
            [
                make_info(
                    fid_p,
                    reply_p,
                    cond_bound_dom + [
                        ctda(74, 1.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, 0.0, GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=0,
                    fragment_fn="Fragment_PunishCommit",
                    on_end=True,
                    goodbye=True,
                ),
                make_info(
                    fid_s,
                    reply_s,
                    cond_bound_dom + [
                        ctda(74, 1.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, 1.0, GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=fid_p,
                    fragment_fn="Fragment_PunishCommit",
                    on_end=True,
                    goodbye=True,
                ),
            ],
            priority=80.0,
        )

    # --- 5.7 Blocking Director Minigame Proposal Ritual (Announce -> Optional Rule Briefing / Repeat Loop -> Start / Decline!) ---
    mg_greet_choice_links = [
        DIAL_MG_ASK_RULES,
        DIAL_MG_ACCEPT_OBEDIENT,
        DIAL_MG_ACCEPT_NERVOUS,
        DIAL_MG_DECLINE_TEASE,
    ]
    mg_rules_choice_links = [
        DIAL_MG_REPEAT_RULES,
        DIAL_MG_ACCEPT_OBEDIENT,
        DIAL_MG_ACCEPT_NERVOUS,
        DIAL_MG_DECLINE_TEASE,
    ]
    mg_greet_specs = [
        (0xB20, 0, 0, "I have a fun little wager for you, Dovah: an Escape Wager. Want to hear the rules first, or are you ready to begin?"),
        (0xB21, 0, 1, "Time to test your composure, Dragonborn: an Escape Wager. Ask for the rules if you need them, or tell me when you are ready to start."),
        (0xB54, 1, 0, "Ready for an Adventure Endurance trial on the road, Dovah? Want me to explain the rules first, or shall we begin right away?"),
        (0xB55, 1, 1, "An Adventure Endurance trial awaits you on our travels, Dragonborn. Ask for the rules if needed, or confirm when you are ready to begin."),
        (0xB22, 2, 0, "Let us play a knife's-edge game, hero: Edge Surfing. Need me to walk you through the rules first, or shall we dive right in?"),
        (0xB23, 2, 1, "Your next trial is Edge Surfing, Dragonborn. Ask if you want the rules explained first, or confirm when you are ready to begin."),
        (0xB24, 3, 0, "How about a game of Red Light, Green Light, Dovah? Want me to explain how it works first, or are you ready to obey?"),
        (0xB25, 3, 1, "Your trial is Red Light, Green Light. Listen to the rules first if you are unsure, then tell me when you are ready to begin."),
        (0xB26, 4, 0, "Look at all these townsfolk nearby... how about a Public Show? Want the rules laid out first, or shall we start right away?"),
        (0xB27, 4, 1, "Time for a Public Show in front of these locals, Dragonborn. Ask for the rules if needed, or say the word to begin."),
    ]
    mg_greet_infos: list[bytes] = []
    prev_m = 0
    for off, mg_id, tn, line in mg_greet_specs:
        fid_cur = MOD_INDEX | off
        mg_greet_infos.append(
            make_info(
                fid_cur,
                line,
                cond_bound_dom + [
                    ctda(74, 2.0, GLOB_RITUAL_KIND, op=OP_EQ),
                    ctda(74, 1.0, GLOB_RITUAL_REASON, op=OP_NE),
                    ctda(74, float(mg_id), GLOB_RITUAL_SUBTYPE, op=OP_EQ),
                    ctda(74, float(tn), GLOB_TONE, op=OP_EQ),
                ],
                prev_form=prev_m,
                goodbye=False,
                links=mg_greet_choice_links,
            )
        )
        prev_m = fid_cur
    add_topic(DIAL_MG_GREET, "DPTMinigameRitualGreetTopic", None, DLBR_MG_RITUAL, mg_greet_infos, priority=80.0)

    # Rule Briefing & Repeatable Re-Explain Topics (covers ALL 5 minigames 0..4; pure TCLT loop until player confirms start!)
    mg_rules_first_specs = [
        (0xB40, 0, 0, "Simple enough, Dovah: your restraints stay on while your vibrating toys hum continuously. Work past your bindings and remove every vibrating toy before hitting your orgasm limit to win; otherwise, punishment awaits."),
        (0xB41, 0, 1, "The rules are clear: while your restraints hinder you and your vibrating toys run, you must remove every vibrating plug and piercing before reaching your orgasm limit. Succeed for release; fail and face punishment."),
        (0xB50, 1, 0, "While we travel Skyrim, I will trigger surprise surges out of combat whenever I please. Endure every scheduled surge before hitting your orgasm limit to win your reward."),
        (0xB51, 1, 1, "As we journey together, I will remotely activate your toys at unpredictable intervals. Survive the required number of surges before reaching your orgasm limit and you earn release."),
        (0xB42, 2, 0, "Here is how Edge Surfing works: once your arousal climbs to the brink, keep yourself hovering right there without cooling off or spilling over. Hold the edge until the trial finishes and release is yours."),
        (0xB43, 2, 1, "Edge Surfing demands precision. Let your toys bring you to the brink, then hold yourself right on that trembling edge for the full duration. Cool down too long or cum, and you fail."),
        (0xB44, 3, 0, "Listen for the chime and my voice: on Red Light, hold Resist and fight the pleasure back. On Green Light, let go of Resist and soak up every pulse without cumming. Survive every round to win."),
        (0xB45, 3, 1, "Pay close attention: when I call Red Light, hold Resist until I say otherwise. When I call Green Light, stop resisting and endure the waves without cumming. You get a few seconds on each switch."),
        (0xB46, 4, 0, "Walk around town and flirt with the locals using the teasing prompt. Every time you talk to someone new, I will crank your hidden toys up. Finish the target count without cumming and you win."),
        (0xB47, 4, 1, "Approach distinct townsfolk and tease them while your toys are hidden inside. Each encounter triggers a strong surge you must endure without cumming. Complete the target count to earn release."),
    ]
    mg_rules_repeat_specs = [
        (0xB48, 0, 0, "Once more, slowly: work through whatever restraints block you and remove every vibrating toy before you reach your orgasm limit. Clear them all to win; spill over first and you get punished."),
        (0xB49, 0, 1, "Again: remove every active vibrating plug and piercing while fighting past your restraints and continuous vibration. Finish before your orgasm limit, or punishment follows."),
        (0xB52, 1, 0, "Once more: keep adventuring with me and ride out every surprise surge I send your way until the objective completes, before hitting your orgasm limit."),
        (0xB53, 1, 1, "Again: endure every remote surge during our travels before reaching your orgasm limit. Survive the full count to claim your reward."),
        (0xB4A, 2, 0, "Once more: stay right on the edge - not too low, not over the top. Use Resist just enough to surf the brink until the timer completes, and do not cum."),
        (0xB4B, 2, 1, "Listen again: once warmed up, remain in the brink zone until the objective completes. Drop below for too long or orgasm, and the trial is lost."),
        (0xB4C, 3, 0, "One more time, hero: Red Light means hold Resist; Green Light means release Resist and take it. Never cum, wait a few seconds after each call, and finish all rounds to win."),
        (0xB4D, 3, 1, "Again, carefully: Red Light - hold Resist. Green Light - stop resisting. You have a short grace window after each chime. Do not cum, and endure every round to pass."),
        (0xB4E, 4, 0, "Once more: chat up different townsfolk in town or an inn using the Public Show prompt while I spike your toys each time. Hit the count without cumming to claim your reward."),
        (0xB4F, 4, 1, "Again: speak to different townsfolk and endure the hidden vibration surge each time without cumming. Reach the required number of locals to complete the trial."),
    ]
    for dial_fid, dial_edid, dial_prompt, specs in (
        (DIAL_MG_ASK_RULES, "DPTMinigameAskRulesTopic", "What are the rules? Explain how this trial works.", mg_rules_first_specs),
        (DIAL_MG_REPEAT_RULES, "DPTMinigameRepeatRulesTopic", "Could you explain the rules one more time?", mg_rules_repeat_specs),
    ):
        r_infos: list[bytes] = []
        prev_r_info = 0
        for off, mg_id, tn, line in specs:
            fid_cur = MOD_INDEX | off
            r_infos.append(
                make_info(
                    fid_cur,
                    line,
                    cond_bound_dom + [
                        ctda(74, 2.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, float(mg_id), GLOB_RITUAL_SUBTYPE, op=OP_EQ),
                        ctda(74, float(tn), GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=prev_r_info,
                    goodbye=False,
                    links=mg_rules_choice_links,
                )
            )
            prev_r_info = fid_cur
        add_topic(dial_fid, dial_edid, dial_prompt, DLBR_MG_RITUAL, r_infos, priority=80.0)

    # Claim the choice during the reply, before Goodbye closes the menu.
    for d_fid, edid, prompt, off_p, reply_p, off_s, reply_s, frag in (
        (
            DIAL_MG_ACCEPT_OBEDIENT,
            "DPTMinigameAcceptObedientTopic",
            "I understand. Set the trial - let us begin.",
            0xB28,
            "Now that is the spirit I love. Hold still - your trial starts now.",
            0xB29,
            "Good. Let your actions back up your words. Begin.",
            "Fragment_RitualMGAccept",
        ),
        (
            DIAL_MG_ACCEPT_NERVOUS,
            "DPTMinigameAcceptNervousTopic",
            "My legs are already shaking... alright, I am ready. Begin.",
            0xB2A,
            "Shaking before we even start? This is going to be delicious. Begin!",
            0xB2B,
            "Steady your breathing and focus. Your trial begins now.",
            "Fragment_RitualMGAccept",
        ),
        (
            DIAL_MG_DECLINE_TEASE,
            "DPTMinigameDeclineTeaseTopic",
            "Not a trial yet... just keep teasing me a little longer.",
            0xB2C,
            "Oh, begging to stay in my hands a little longer? Fine - we will save the wager for later.",
            0xB2D,
            "Backing down already? Very well - I will keep working you up the old-fashioned way.",
            "Fragment_RitualMGDecline",
        ),
    ):
        fid_p = MOD_INDEX | off_p
        fid_s = MOD_INDEX | off_s
        add_topic(
            d_fid,
            edid,
            prompt,
            DLBR_MG_RITUAL,
            [
                make_info(
                    fid_p,
                    reply_p,
                    cond_bound_dom + [
                        ctda(74, 2.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, 0.0, GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=0,
                    fragment_fn=frag,
                    on_end=False,
                    goodbye=True,
                ),
                make_info(
                    fid_s,
                    reply_s,
                    cond_bound_dom + [
                        ctda(74, 2.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, 1.0, GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=fid_p,
                    fragment_fn=frag,
                    on_end=False,
                    goodbye=True,
                ),
            ],
            priority=80.0,
        )

    # --- 5.8 Blocking Orgasm Permission / Reward Ritual (Praise -> Sub Chooses SexLab / Toys / Stay Denied!) ---
    reward_choice_links = [
        DIAL_REWARD_SEXLAB,
        DIAL_REWARD_TOYS,
        DIAL_REWARD_DENY_MORE,
    ]
    reward_greet_specs = [
        (0xB30, 0, 0, "Look at you trembling on the edge for me, Dovah... you have held out long enough. You have my permission to cum - tell me how you want your reward."),
        (0xB31, 0, 1, "You have endured my teasing with admirable restraint, Dragonborn. You have earned release - tell me how you wish to take it."),
        (0xB32, 1, 0, "You actually beat my wager, little hero! A promise is a promise - you have my permission to cum. How do you want to claim your prize?"),
        (0xB33, 1, 1, "Well done, Dragonborn. You passed the trial and earned your release. Tell me how you will claim it."),
        (0xB34, 2, 0, "Asking so sweetly when you are this close? Alright, Dovah - you have my permission. How do you want to fall apart for me?"),
        (0xB35, 2, 1, "You asked properly and held your discipline long enough. Permission granted - tell me how you wish to take your release."),
    ]
    reward_greet_infos: list[bytes] = []
    prev_r = 0
    for off, rsn, tn, line in reward_greet_specs:
        fid_cur = MOD_INDEX | off
        reward_greet_infos.append(
            make_info(
                fid_cur,
                line,
                cond_bound_dom + [
                    ctda(74, 3.0, GLOB_RITUAL_KIND, op=OP_EQ),
                    ctda(74, float(rsn), GLOB_RITUAL_SUBTYPE, op=OP_EQ),
                    ctda(74, float(tn), GLOB_TONE, op=OP_EQ),
                ],
                prev_form=prev_r,
                goodbye=False,
                links=reward_choice_links,
            )
        )
        prev_r = fid_cur
    add_topic(DIAL_REWARD_GREET, "DPTRewardRitualGreetTopic", None, DLBR_REWARD_RITUAL, reward_greet_infos, priority=80.0)

    for d_fid, edid, prompt, off_p, reply_p, off_s, reply_s, frag in (
        (
            DIAL_REWARD_SEXLAB,
            "DPTRewardSexLabTopic",
            "Please... take me yourself and make me cum.",
            0xB36,
            "Gladly, Dovah. Come here and let me push you right over the edge.",
            0xB37,
            "Come here then. Let me reward your obedience myself.",
            "Fragment_RewardSexLab",
        ),
        (
            DIAL_REWARD_TOYS,
            "DPTRewardToysTopic",
            "Turn up my toys and watch me fall apart...",
            0xB38,
            "Oh, I love watching you melt right where you stand. Full power it is - let go for me.",
            0xB39,
            "Very well. Stand right there while I turn your toys all the way up and watch you break.",
            "Fragment_RewardToys",
        ),
        (
            DIAL_REWARD_DENY_MORE,
            "DPTRewardDenyMoreTopic",
            "No... keep me burning a little longer. I am not done yet.",
            0xB3A,
            "Turning down permission just to ache for me longer? Oh, you are deliciously wicked. Back to teasing then.",
            0xB3B,
            "Choosing to stay denied on your own? Admirable devotion, Dragonborn. We will keep pushing you.",
            "Fragment_RewardStayDenied",
        ),
    ):
        fid_p = MOD_INDEX | off_p
        fid_s = MOD_INDEX | off_s
        add_topic(
            d_fid,
            edid,
            prompt,
            DLBR_REWARD_RITUAL,
            [
                make_info(
                    fid_p,
                    reply_p,
                    cond_bound_dom + [
                        ctda(74, 3.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, 0.0, GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=0,
                    fragment_fn=frag,
                    on_end=True,
                    goodbye=True,
                ),
                make_info(
                    fid_s,
                    reply_s,
                    cond_bound_dom + [
                        ctda(74, 3.0, GLOB_RITUAL_KIND, op=OP_EQ),
                        ctda(74, 1.0, GLOB_TONE, op=OP_EQ),
                    ],
                    prev_form=fid_p,
                    fragment_fn=frag,
                    on_end=True,
                    goodbye=True,
                ),
            ],
            priority=80.0,
        )

    # --- 6. Hidden Spoken Dom Speech Topic + Empty Subtitle-Flush Topic (TalkingActivator.Say) ---
    dom_speech_recs, dom_info_count, dom_dial_count = build_dom_speech_topic()
    dials.extend(dom_speech_recs)
    dial_record_count += dom_dial_count
    add_topic(
        DIAL_DOM_SPEECH_CLEAR,
        "DPTDomSpeechClearTopic",
        None,
        DLBR_DOM_SPEECH,
        [
            make_info(
                INFO_DOM_SPEECH_CLEAR,
                "",
                [],
                prev_form=0,
                fragment_fn=None,
                goodbye=False,
                force_subtitle=False,
            )
        ],
    )

    messages = [
        message_box(
            MESG_OOC,
            "DPTOOCEmergencyMsg",
            "Devious Playtime - OOC Safety Menu",
            "Choose an emergency action or cancel to resume play.",
            [
                "Cancel (Continue)",
                "Reset Stuck Locks & Animations",
                "End Session (Keep Devices)",
                "End Session & Remove Mod Devices",
            ],
        ),
        message_box(
            MESG_CONTINUE,
            "DPTContinuePromptMsg",
            "Devious Playtime",
            "Shall we keep going, or rest for now?",
            [
                "Keep going",
                "Let us rest for now",
            ],
        ),
        message_box(
            MESG_REACTION,
            "DPTReactionChoiceMsg",
            "How do you react?",
            "Choose how you respond to your Dom's punishment.",
            [
                "Plead / Recoil in dread",
                "Shiver in eager submission",
            ],
        ),
        message_box(
            MESG_FB_CONTRACT,
            "DPTFallbackContractMsg",
            "Devious Playtime - Arrangement",
            "Establish a consensual playtime arrangement with this follower?",
            [
                "Yes, bind our arrangement",
                "Not right now",
            ],
        ),
        message_box(
            MESG_FB_ARRANGE,
            "DPTFallbackArrangeMsg",
            "Devious Playtime - Arrangement",
            "Choose an action for your arrangement.",
            [
                "Start / End Dedicated Session",
                "Start / Pause Travel Loop",
                "Active Playtime Actions",
                "Negotiate Terms",
                "Propose a Minigame",
                "End Arrangement (Keep Devices)",
                "End Arrangement (Remove Mod Devices)",
                "Cancel",
            ],
        ),
        message_box(
            MESG_FB_NEGOTIATE,
            "DPTFallbackNegotiateMsg",
            "Devious Playtime - Negotiate Terms",
            "Adjust your tone, strategy, control mode, title, or safeword.",
            [
                "Switch Tone (Playful / Strict)",
                "Cycle Strategy",
                "Switch Control Mode (Sub / Dom)",
                "Toggle Title (Default / Name)",
                "Cycle Safeword (Red / Mercy / Sovngarde)",
                "Done (Start Dedicated Session)",
                "Cancel",
            ],
        ),
        message_box(
            MESG_FB_SUBMENU,
            "DPTFallbackSubMenuMsg",
            "Devious Playtime - Active Actions",
            "Speak or signal to your Dom.",
            [
                "Beg for mercy / lighter touch",
                "Ask permission to cum",
                "Talk back / Brat",
                "Offer to serve",
                "Propose a kinky minigame",
                "Check status",
                "Safeword (Stop Now)",
                "Cancel",
            ],
        ),
        message_box(
            MESG_FB_MINIGAME,
            "DPTFallbackMinigameMsg",
            "Devious Playtime - Propose Challenge",
            "Choose a kinky minigame to propose to your Dom.",
            [
                "Escape Before Orgasms Wager",
                "Adventure Endurance",
                "Edge Surfing (65%-95%)",
                "Red Light / Green Light",
                "Public Show (Townsfolk)",
                "Cancel",
            ],
        ),
    ]

    speech_proxy = talking_activator(TACT_SPEECH_PROXY, "DPTSpeechProxyActivator", VOICE_FEMALE_YOUNG_EAGER)

    groups = [
        ("FACT", factions),
        ("GLOB", globals_recs),
        ("MGEF", effects),
        ("SPEL", spells),
        ("TACT", [speech_proxy]),
        ("QUST", [quest, trial_quest]),
        ("DLBR", branches),
        ("DIAL", dials),
        ("MESG", messages),
    ]
    total_records = len(groups)
    for tag, recs in groups:
        if tag == "DIAL":
            total_records += dial_record_count
        else:
            total_records += len(recs)

    next_object_id = 0xB40 + 16
    header = [
        sub("HEDR", pack("<fII", 1.7, total_records, next_object_id)),
        string("CNAM", "Devious Playtime"),
    ]
    for master in MASTERS:
        header += [string("MAST", master), sub("DATA", bytes(8))]

    esp_bytes = record("TES4", 0, header) + b"".join(group(tag, recs) for tag, recs in groups)
    (MOD / f"{PLUGIN}.esp").write_bytes(esp_bytes)

    seq_dir = MOD / "Seq"
    seq_dir.mkdir(exist_ok=True)
    (seq_dir / f"{PLUGIN}.seq").write_bytes(pack("<I", QUEST))
    print(f"Built {PLUGIN}.esp ({len(esp_bytes)} bytes, {total_records} records/groups, {dom_info_count} Dom speech INFOs), speech_events.json, and Seq/{PLUGIN}.seq")


if __name__ == "__main__":
    build()
