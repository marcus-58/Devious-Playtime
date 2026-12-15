"""Replay the installed PEX instructions with mocked SexLab and DD services.

Run with python -B Source/Build/test_interactions.py <Mechanics Source/Build> [candidate].
Uses the existing developer PEX reader without packaging it or any external assets.
"""
import json
from pathlib import Path
import sys

sys.path.insert(0, sys.argv[1])
from test_meter import parse, execute

root = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parents[2]
config = json.loads((root / "SKSE/Plugins/StorageUtilData/DeviousPlaytime/animations.json").read_text())
types, fields = {}, {}
code, _ = parse(root / "Scripts/DPTAnimationAdapter.pex", locals_by_method=types, declarations=fields)
controller = parse(root / "Scripts/DPTController.pex")[0]

# Adapt Array.Find and numeric event IDs for the small PEX runner.
for key, ops in code.items():
    for i, (op, a) in enumerate(ops):
        # Object casts preserve None. The meter runner otherwise coerces it to False.
        if op == 14 and types[key].get(a[0]) not in ("bool","int","string","float"):
            ops[i] = 13, a
        if op == 34:
            ops[i] = 25, ["array", "find", a[1], a[0], *a[2:]]
        if op == 14 and types[key].get(a[0]) in ("int","string"):
            ops[i] = 25, ["cast", types[key][a[0]], *a]


class Scene:
    def __init__(self, ff=True, fail=""):
        self.values = {k: {"bool": False, "float": 0., "int": 0, "string": ""}.get(v) for k,v in fields.items()}
        self.values.update({"::playerref_var": "player", "_rewardtid": -1, "_slicetid": -1})
        self.props = dict(isnativeloaded=True, ctrl="ctrl", getconfig="cfg", contractdomref="dom", sessionepoch=7,
                          useslapdabutt=False, sexlab="sl", layer2slicechance=100, randomint=50,
                          isincombat=False, isbusyaction=False, isresisting=False, clibs=None,
                          actorlib="actorlib", cananimate=True, isactoractive=False, getactorbase="base",
                          getsex=int(ff), allowstraponff=False, tid=4, stage=1, getorgasmmeter=50.,
                          hasorgasmpermission=False, ispunishmentoverload=False, getstate="making",
                          getmodbyname=1, getformfromfile="bs", criticalcheckpassed=True)
        self.fail = fail
        self.forbidden = {}
        self.required = {}
        self.props.update(managezadfilter=False,managezazfilter=False)
        self.trace = []
        self.hooks = []
        self.events = {}
        self.timer = 0
        self.deferred = False
        self.library = {"kiss": ("ff" if ff else "fm", 5, "kissing,foreplay,lesbian" if ff else "kissing,foreplay,mf")}
        self.strings = {k:v.lower() for k,v in config["string"].items()}

    def calls(self, name):
        return [a for n,a in self.trace if n == name]

    def run(self, name, *args):
        key = ":" + name
        env = {k:[] if v.endswith("[]") else None for k,v in types.get(key,{}).items()}
        env.update(self.values)
        env.update(zip(types.get(key,{}), args))
        def commit():
            self.values.update((k, env[k]) for k in self.values)
        def call(obj, n, a):
            self.trace.append((n, a))
            if n in ("domspeak", "presentlayer1event", "playplayermoanonly", "dobuttslap", "traceinteraction",
                     "addorgasmprogress", "clearexternalstimulation", "flushelapsedtime", "setstrip",
                     "disablebeduse", "disableleadin", "disableallorgasms", "terminatethreadormodel"):
                return None
            if n == "randomint" and a[0]==0: return a[1]
            if n in self.props:
                return self.props[n]
            if n == "int": return int(a[0])
            if n == "string": return str(a[0])
            if n == "find": return a[0].index(a[1]) if a[1] in a[0] else -1
            if n == "libs": return "libs"
            if n == "getinibool": return True
            if n == "getdirector": return "director"
            if n == "getteasephase": return 2
            if n == "config": return "ddconfig"
            if n == "useanimfilter": return True
            if n == "isblockedoral": return a[0]==getattr(self,"blocked_actor",None)
            if n == "wornstrapon": return None
            if n == "isusingstrapon": return False
            if n == "hasonetag": return bool(set(a[0]).intersection(self.library[obj][2].split(",")))
            if n.startswith("zad_"): return n
            if n == "wornhaskeyword": return a[0]=="zad_deviousheavybondage"
            if n == "actoralias": return a[0]
            if n == "getforbiddentags": return self.forbidden.get(obj,[])
            if n == "getrequiredtags": return self.required.get(obj,[])
            if n == "getrestricted": return bool(self.required.get(obj))
            if n == "mergestringarray": return list(dict.fromkeys(a[0]+a[1]))
            if n == "pushstring": return a[0]+[a[1]]
            if n == "hasalltag": return set(a[0])<=set(self.library[obj][2].split(","))
            if n == "gettags": return ["ff"]
            if n == "stringjoin": return a[1].join(a[0])
            if n == "stringsplit": return a[0].split(a[1])
            if n == "getgender": return 1 if a[0] == "player" else self.props["getsex"]
            if n == "getanimstring": return self.strings.get(a[0], a[1])
            if n == "getanimint": return config["int"].get(a[0], a[1])
            if n == "getactionfloat": return a[1]
            if n == "getanimationsbytags":
                count, req, suppress, all_tags = a
                assert count == 2 and all_tags
                return [k for k, (pair, stages, tags) in self.library.items()
                        if set(req.split(",")) <= set(tags.split(","))
                        and not set(tags.split(",")).intersection(suppress.split(","))]
            if n == "animationarray": return [None]*a[0]
            if n == "name": return obj
            if n == "positioncount": return len(self.library[obj][0])
            if n == "stagecount": return self.library[obj][1]
            if n == "fetchpositionstage": return "event" if self.fail != "missing-stage" else ""
            if n in ("femaleposition","maleposition"): return self.library[obj][0][a[0]] == n[0]
            if n == "newthread": return None if self.fail=="model" else "thread"
            if n == "sethook": self.hooks.append(a[0])
            elif n == "gethooks": return self.hooks
            elif n == "registerformodevent": self.events[a[0]]=a[1]
            elif n == "unregisterformodevent": self.events.pop(a[0], None)
            elif n == "addactor": return -1 if self.fail == a[0] else int(a[0]=="dom")
            elif n == "getposition": return int(a[0]=="dom") ^ int(self.fail=="reverse")
            elif n == "setanimations": self.props["getanimations"] = a[0]
            elif n == "setstartinganimation":
                assert a[0] in self.props["getanimations"]
                self.props.update(animation=a[0],leadin=False,getforcedanimations=[])
            elif n == "wait":
                assert abs(a[0]-0.1)<1e-6
                if self.fail=="publish": self.props["animation"]="kiss"
                if self.fail=="cancel": self.props["sessionepoch"]+=1
            elif n == "startthread":
                if self.fail=="start": return None
                self.props["getstate"]="prepare"
                if self.fail=="substitute":
                    self.props.update(getanimations=["other"]*64,animation="other")
                if "dpt_scene" in self.hooks:
                    self.props["animation"]=self.props["getanimations"][0]
                return "thread"
            elif n in ("endanimation","initialize"):
                assert self.hooks
                self.hooks.clear()
            elif n == "setslicetimer": self.timer = a[0]
            elif n == "clearslicetimer": self.timer = 0
            elif n == "setorgasmdeferred": self.deferred = bool(a[0])
            elif ":"+n in code:
                commit()
                result = self.run(n,*a)
                env.update(self.values)
                return result
            else:
                raise AssertionError((name,obj,n,a))

        result = execute(code[key], env, call)
        commit()
        return result

    def play(self, action="kiss_whisper"):
        return self.run("tryinteraction",action,10.,"line","notice",7,42)

    def event(self, prefix, sender="thread"):
        key = prefix+"_"+self.values["_slicehook"]
        self.run(self.events[key],key,"4",0.,sender)

    def clean(self, cooldown=0):
        assert not self.timer and not self.deferred and not self.events
        assert not self.run("hasactiveorpendingscene")
        assert self.values["_slicecooldownrem"] == cooldown


def check():
    for ff in (True,False):
        s = Scene(ff)
        assert s.play() and s.timer == 45 and s.deferred
        assert len(s.calls("getanimationsbytags")) == 1
        assert not s.values["_slicecooldownrem"]
        s.event("animationstart","other")
        assert not s.values["_slicestarted"]
        s.event("animationstart")
        assert s.timer == 1 and s.values["_slicecooldownrem"] == 60
        s.run("tickcooldown",5.)
        s.event("animationstart")
        s.run("tickslice")
        assert len(s.calls("domspeak")) == len(s.calls("addorgasmprogress")) == 1
        s.props["stage"]=2
        s.event("stageend")
        assert s.deferred and s.timer == 65 and len(s.calls("endanimation")) == 1
        s.event("animationend")
        s.clean(55)
        assert not s.play() and len(s.calls("newthread")) == 1
        s.run("tickcooldown",55.)
        assert s.play()
        s.event("animationstart")
        s.event("animationend")
        s.clean(60)
    s = Scene()
    s.library["kiss"]=("ff",5,"ff,kissing,foreplay")
    assert s.play() and len(s.calls("getanimationsbytags")) == 3
    s.run("tickslice")
    s.clean()
    assert len(s.calls("presentlayer1event")) == len(s.calls("addorgasmprogress")) == 1
    assert s.play()
    for event,method in (("animationstart","onslicestart"),("stageend","onslicestageend"),("animationend","onsliceend")):
        s.run(method,event+"_dpt_slice_1","4",0.,"thread")
    assert not s.values["_slicestarted"] and s.timer == 45 and s.deferred
    s.run("abortallmodscenes")
    s.clean()
    assert len(s.calls("addorgasmprogress")) == 1
    print("PASS FF/FM primary, FF alternative, timeout, retry, late/duplicate callbacks, stage and cooldown")
    for failure in ("model","dom","player","start","missing-stage"):
        s = Scene(fail=failure)
        assert not s.play()
        s.clean()
        assert not s.hooks and not s.calls("addorgasmprogress")
        s.fail=""
        assert s.play()
    for pair, stages, tags in (("fm",3,"kissing,lesbian"),("ff",1,"kissing,ff"),("ff",3,"ff,kissing,rough"),
                               ("ff",5,"foreplay,lesbian"),("ff",3,"ff,kissing,handjob")):
        s = Scene()
        s.library["kiss"] = pair, stages, tags
        assert not s.play() and not s.calls("newthread")
    s = Scene(False)
    s.library["kiss"] = "ff",5,"ff,kissing"
    assert not s.play()
    for flag,value in (("layer2slicechance",0),("isincombat",True),("isactoractive",True),("cananimate",False)):
        s=Scene()
        s.props[flag]=value
        assert not s.play() and not s.calls("getanimationsbytags")
    s=Scene()
    assert not s.play("tease_nipples") and not s.calls("getanimationsbytags")
    s.props.update(useslapdabutt=True,layer2slicechance=0)
    assert s.play("spank") and len(s.calls("dobuttslap"))==1 and not s.calls("getanimationsbytags")
    for gate,value in (("getmodbyname",255),("getformfromfile",None),("criticalcheckpassed",False),("isresisting",True)):
        s=Scene()
        s.props.update(useslapdabutt=True,layer2slicechance=0)
        s.props[gate]=value
        assert not s.play("spank") and not s.calls("dobuttslap")
    s = Scene()
    s.strings = {k:v for k,v in s.strings.items() if "_alt" not in k and "_mode" not in k}
    assert not s.play("tease_nipples")
    s.strings["anim.kiss_whisper.ff_req"]="personal,lesbian"
    s.library["kiss"]=("ff",4,"personal,lesbian")
    assert s.play() and len(s.calls("getanimationsbytags"))==2
    print("PASS old config with missing new keys and custom required tags")
    print("PASS no match, pair, stage, suppression, chance, actor gates, light, Slap, model/actor/start failure")
    for mode in ("reload","active","replaced","abort","reused","end","lost-end"):
        s=Scene()
        assert s.play()
        if mode=="lost-end":
            s.event("animationstart")
            s.props["stage"]=2
            s.event("stageend")
            s.run("tickslice")
            s.clean(60)
            continue
        if mode=="active":
            s.event("animationstart")
            s.run("ongamereloadreset")
            assert s.timer==1 and s.deferred
            s.event("animationend")
        elif mode=="reload": s.run("ongamereloadreset")
        elif mode=="replaced":
            s.props["animation"]="other"
            s.event("animationstart")
        elif mode=="end": s.event("animationend")
        else:
            if mode=="reused": s.hooks=["someone_else"]
            s.props["sessionepoch"]+=1
            s.run("abortallmodscenes")
            assert len(s.calls("endanimation")) == int(mode=="abort")
        s.clean()
        assert len(s.calls("addorgasmprogress")) == int(mode in ("replaced","end"))
    print("PASS reload, session abort, unrelated controller reuse, early end, substituted animation")


def dispatch():
    instructions = parse(root / "Scripts/DPTActionExecutor.pex")[0][":executedirectaction"]
    # Each case enters through the real action executor, then through the adapter when eligible.
    for action, phase, gate, expected in (
            ("spank",1,"","light"), ("spank",2,"","slap"),
            ("kiss_whisper",1,"","light"), ("verbal_tease",2,"","light"),
            ("kiss_whisper",2,"approach","light"), ("kiss_whisper",2,"isplayeroralblocked","light"),
            ("tease_nipples",2,"isbreastblockedbybra","light"),
            ("grope_genital",2,"ischannelblockedbybelt","light"),
            ("finger_vaginal",2,"ischannelblockedbybelt","dd"),
            ("kiss_whisper",2,"start","light"), ("kiss_whisper",2,"","pending")):
        s=Scene(fail=gate)
        s.props.update(useslapdabutt=True)
        calls=[]
        def route(obj,n,a):
            calls.append(n)
            if n=="tryinteraction": return s.run(n,*a)
            if n=="approachfortouch": return gate!="approach"
            if n in ("isbreastblockedbybra","ischannelblockedbybelt","isplayeroralblocked"): return n==gate
            if n=="sessionepoch": return 7
            if n=="sessionmode": return 2
            if n=="getactionint" or n=="getactionfloat": return a[1]
            if n in ("getsensitivity","masochismmultiplier"): return 1.
            if n in ("ctrl","libs","getconfig","getanimadapter","contractdomref","getdomname","getdevicemgr"): return n
            if n=="begininteraction": return 42
            if n=="executeddaction":
                assert a[0]=="vibrate_high"
                return True
            if n not in ("traceattempt","presentlayer1event","addorgasmprogress","checkstatustimers",
                         "zad_deviousblindfold","zad_deviousheavybondage","isresisting","wornhaskeyword"):
                raise AssertionError((action,n,a))
            return False
        env = dict(asactionid=action, aballowlayer2=phase==2, absuppressspeech=False, _publictremoractive=False)
        env.update(_lastspankwindowrem=0.,_recentspanks=0)
        env["::playerref_var"]="player"
        assert execute(instructions,env,route)
        assert calls.count("presentlayer1event")==calls.count("addorgasmprogress")==int(expected=="light")
        assert calls.count("executeddaction")==int(expected=="dd")
        assert s.deferred == (expected=="pending")
        assert len(s.calls("dobuttslap")) == int(expected=="slap")
        if action=="spank": assert not s.calls("getanimationsbytags")
        if expected=="light" and gate!="start": assert "tryinteraction" not in calls
    print("PASS action dispatch: warmup, verbal, approach, bra, belt, gag, synchronous rollback and pending scene")


def callback_selection():
    for case in ("ok","publish","never","cancel","replace","reverse","lost-hook","filtered","early"):
        s=Scene()
        s.props["tid"]=0
        s.library["second"]=s.library["kiss"]
        assert s.play()
        s.fail=case
        approved=s.values["_slicechoices"]
        assert s.props["getanimations"]==approved and s.props["getanimations"] is not approved
        hook=s.values["_slicehook"]
        event="animationstart_"+hook
        if case in ("publish","never","cancel"): s.props["animation"]=None
        if case=="replace":
            s.props["getanimations"][1]="unrelated"
            s.props["animation"]="unrelated"
        if case=="filtered": s.props.update(animation="kiss",getanimations=["kiss"])
        if case=="lost-hook": s.hooks=["other_quest"]
        if case=="early": s.values.update(_slicethread=None,_slicependingmodel="thread")
        s.run("onslicestart",event,"0",0.,"thread")
        assert "unrelated" not in approved
        assert len(s.calls("wait"))==int(case in ("publish","never","cancel"))
        if case in ("reverse","replace","never"):
            reason={"reverse":"unexpected positions","replace":"outside approved list","never":"missing animation"}[case]
            assert any(reason in args[1] for args in s.calls("traceinteraction"))
        if case=="cancel":
            assert not s.values["_slicestarted"] and not s.calls("domspeak")
            s.run("abortallmodscenes")
            s.clean()
        elif case in ("replace","reverse","never","lost-hook"):
            assert len(s.calls("presentlayer1event"))==len(s.calls("addorgasmprogress"))==1
            assert len(s.calls("endanimation"))==int(case!="lost-hook")
            assert not s.calls("domspeak")
            s.clean()
        else:
            assert s.values["_slicestarted"] and len(s.calls("domspeak"))==1
            assert not s.calls("presentlayer1event")
            s.run("onsliceend","animationend_"+hook,"0",0.,"thread")
            s.clean(60)
        s.run("onslicestart",event,"0",0.,"thread")
        assert not s.values["_slicestarted"]
    s=Scene()
    assert s.run("tryinteraction","kiss_whisper",10.,"line","notice",7,0)
    s.event("animationstart")
    s.event("animationend")
    s.clean(60)
    assert all(not s.calls(n) for n in ("gettags","getforcedanimations","wornhaskeyword","traceinteraction"))
    print("PASS thread 0, delayed publication, cancelled wait, swapped roles, hook loss, filtered and mutated lists")


def manual_ff():
    base = "lesbian,ff,vaginal,fingering,masturbation"
    for action in ("grope_genital","finger_vaginal"):
        s=Scene()
        s.library = {"match": ("ff",5,base), "wrong": ("fm",5,base), "short": ("ff",1,base)}
        for tag in ("fisting","penis","strapon","dildo","sextoy","futa","aggressive","rough","69",
                    "anal","cunnilingus","furniture","gore","handjob","blowjob","forced"):
            s.library["blocked-"+tag]=("ff",5,base+","+tag)
        assert s.play(action) and s.calls("setanimations")==[[["match"]]]
        assert len(s.calls("getanimationsbytags"))==2
        s.event("animationstart")
        assert s.values["_slicestarted"]
        s.event("animationend")
        s.clean(60)
        s=Scene()
        s.library={"alternate":("ff",5,"ff,fingering,vaginal")}
        assert s.play(action) and len(s.calls("getanimationsbytags"))==3
        s=Scene()
        s.library={"mixed":("ff",5,"ff,groping,vaginal")}
        s.strings["anim."+action+".ff_alt1"]="groping,ff"
        assert not s.play(action)
        for setting in ("anim.global_suppress","anim.ff_suppress_male"):
            s=Scene()
            s.library={"target":("ff",5,base)}
            s.strings[setting]="vaginal,rough"
            assert not s.play(action) and not s.calls("newthread")
    s=Scene()
    assert "vaginal" in s.run("buildsuppresstags",True).split(",")
    assert "vaginal" not in s.run("buildsuppresstags",False).split(",")
    s.library={"mixed":("ff",5,"lesbian,kissing,foreplay,vaginal")}
    assert not s.play()
    s=Scene(False)
    s.library={"fm":("fm",5,"fingering,foreplay,vaginal")}
    assert s.play("finger_vaginal")
    print("PASS FF manual primary/alternative, unrelated tags, custom exclusions, pair, stages and unchanged reward mask")


def equipment():
    def setup():
        s=Scene()
        s.props.update(managezadfilter=True,tid=0)
        s.library={str(i):("ff",5,"lesbian,ff,fingering,vaginal") for i in range(4)}
        return s
    for who in ("player","dom"):
        for conflict in ("blocked","required","both"):
            s=setup()
            if conflict!="blocked": s.required[who]=["bound"]
            if conflict!="required": s.forbidden[who]=["vaginal"]
            assert not s.play("finger_vaginal")
            assert len(s.calls("initialize"))==1
            assert not any(s.calls(n) for n in ("startthread","endanimation","domspeak","presentlayer1event","addorgasmprogress"))
            s.clean()
    s=setup()
    s.required["player"]=["bound"]
    s.library["ok"]=("ff",3,"lesbian,ff,fingering,bound")
    assert s.play("finger_vaginal") and s.props["getanimations"]==["ok"]
    s.run("onslicestart","animationstart_"+s.values["_slicehook"],"0",0.,"thread")
    assert s.values["_slicestarted"]
    s.run("onsliceend","animationend_"+s.values["_slicehook"],"0",0.,"thread")
    s.clean(60)
    s=setup()
    s.required["player"]=["bound"]
    s.forbidden["player"]=["vaginal"]
    s.library["unrelated"]=("ff",4,"ff,bound")
    s.library["compatible-alt"]=("ff",4,"ff,fingering,bound")
    s.library["bad-alt"]=("ff",4,"ff,fingering,bound,aggressive")
    assert s.play("finger_vaginal") and s.props["getanimations"]==["compatible-alt"]
    assert len(s.calls("newthread"))==len(s.calls("startthread"))==1
    s=setup()
    s.props["getmodbyname"]=255
    assert s.play("finger_vaginal") and not s.calls("actoralias")
    s=setup()
    s.fail="substitute"
    assert s.play("finger_vaginal")
    assert s.calls("endanimation")==[[1]]
    assert len(s.calls("presentlayer1event"))==len(s.calls("addorgasmprogress"))==1
    s.run("onslicestart","animationstart_dpt_slice_1","0",0.,"thread")
    assert len(s.calls("addorgasmprogress"))==1
    s.clean()
    for compatible in (True,False):
        s=setup()
        s.required["player"]=["bound"]
        s.library={"preferred":("ff",5,"cunnilingus,lesbian")}
        if compatible: s.library["backup"]=("ff",4,"lesbian,bound")
        assert bool(s.run("playrewardscene"))==compatible
        if compatible:
            assert s.props["getanimations"]==["backup"]
        else:
            assert len(s.calls("initialize"))==1 and not s.calls("startthread")
            assert not s.run("rewardsceneactive")
    print("PASS both actor restrictions, four blocked FF choices, safe subset, 64-item replacement in Prepare, plain SexLab and FF reward fallback")


def reward_ff():
    pref=("ff",4,"lesbian,cunnilingus,oral")
    wrong=("fm",5,"lesbian,cunnilingus")
    plain=("ff",3,"lesbian")
    for blocked in ("", "player", "dom"):
        s=Scene()
        s.props.update(tid=0)
        s.blocked_actor=blocked
        s.library={"male":wrong, "allowed":pref, "plain":plain}
        if blocked: s.library["blocked-kiss"]=("ff",4,"lesbian,kissing")
        for tag in ("strapon","strap-on","dildo"):
            s.library[tag]=("ff",4,pref[2]+","+tag)
        assert s.run("playrewardscene")
        assert s.props["getanimations"]==(["plain"] if blocked else ["allowed"])
        s.run("onotherscenestart",0,True)
        s.run("onrewardselection",0,True)
        assert not s.calls("endanimation") and s.run("rewardsceneactive")
        s.props["animation"]="male"
        s.props.update(getcontroller="thread")
        s.run("onrewardselection",1,True)
        s.run("onrewardselection",0,False)
        assert not s.calls("endanimation")
        s.run("onrewardselection",0,True)
        s.run("onrewardselection",0,True)
        assert s.calls("endanimation")==[[1]] and s.run("rewardsceneactive")
        s.run("onothersceneend",0,True)
        assert not s.run("rewardsceneactive")
    for replaced in ("strapon","male"):
        s=Scene()
        s.library={"male":wrong,"plain":plain,"strapon":("ff",4,"lesbian,strapon")}
        assert s.run("playrewardscene") and len(s.calls("getanimationsbytags"))==2
        assert s.props["getanimations"]==["plain"]
        s.props["animation"]=replaced
        s.hooks=["another_mod"]
        s.props["getcontroller"]="thread"
        s.run("onotherscenestart",1,True)
        s.run("onotherscenestart",4,True)
        assert not s.calls("endanimation")
        s.hooks=["dpt_scene"]
        s.run("onotherscenestart",4,True)
        assert s.calls("endanimation")==[[1]]
    s=Scene()
    s.library={"male":wrong}
    assert not s.run("playrewardscene") and not s.calls("newthread")
    s=Scene()
    s.library={"opt":pref,"plain":plain}
    s.blocked_actor="player"
    s.props.update(useanimfilter=False)
    assert s.run("playrewardscene") and s.props["animation"]=="opt"
    for ff in (True,False):
        s=Scene(ff)
        s.props.update(allowstraponff=ff,wornstrapon="equipped")
        s.library={"original":("fm",4,"lesbian,cunnilingus,strapon" if ff else "vaginal,mf,straight")}
        assert s.run("playrewardscene")
        s.run("onotherscenestart",4,True)
        s.run("onrewardselection",4,True)
        assert not s.calls("endanimation") and s.props["animation"]=="original"
    print("PASS reward FF positions, explicit exclusions, required-only retry, DD restrictions, scoped substitution and unchanged enabled/FM paths")


def arousal():
    for version in (-1, 0x01010000, 0x01010010, 0x01020000):
        for sample in (0., 50., 100.):
            calls=[]
            def call(obj, n, args):
                if n == "getpluginversion":
                    assert args == ["deviousmechanics"]
                    return version
                if n == "hasmechanicsrates":
                    return execute(controller[":hasmechanicsrates"], {}, call)
                assert (obj,n,args)==("bssnative","getplayerarousal",[])
                calls.append(n)
                return sample
            result=execute(controller[":getplayerarousal"],{},call)
            assert len(calls)==int(version>=0x01010010)
            assert result==(sample if calls else 50.)
    print("PASS compiled player arousal proxy, zero, absent/old Mechanics and 1.1.1+ guard")


if __name__ == "__main__":
    arousal()
    dispatch()
    manual_ff()
    callback_selection()
    reward_ff()
    equipment()
    check()
