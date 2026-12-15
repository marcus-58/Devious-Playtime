"""Exercise Playtime's compiled equipment decisions with simulated DD inventory.
Run python -B Source/Build/test_tease_gear.py <Mechanics Source/Build> [candidate]
"""
from pathlib import Path
import sys

sys.path.insert(0, sys.argv[1])
from test_meter import parse, execute

root = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parents[2]
types = {}
code = {}
for script in ("DPTDeviceManager", "DPTMinigameManager"):
    info = {}
    methods = parse(root / "Scripts" / (script + ".pex"), locals_by_method=info)[0]
    types.update(info)
    code.update(methods)

# Preserve None on object casts in the numeric PEX interpreter.
for key, ops in code.items():
    for i, (op, args) in enumerate(ops):
        if op == 14 and types.get(key, {}).get(args[0]) not in ("bool", "float", "int", "string"):
            ops[i] = 13, args

V, A, N, P = ("zad_devious" + name for name in
              ("plugvaginal", "pluganal", "piercingsnipple", "piercingsvaginal"))
SUIT = "zad_devioussuit"
SLOTS = (A, N, P)
FIXED = dict(plugsoulgemvag=V, plugsoulgeman=A, piercingnsoul=N, piercingvsoul=P)


class Gear:
    def __init__(self, strategy=0, start=0):
        self.strategy = strategy
        self.start = start
        self.epoch = 7
        self.worn = set()
        self.excluded = set()
        self.locked = []
        self.permit = False
        self.full = False
        self.cancel = False
        self.fixed_only = False
        self.blocked = set()
        self.reserve = []
        self.suit_from = SUIT
        self.roll = 100

    def run(self, name, *args):
        key = ":" + name
        env = dict.fromkeys(types[key])
        env.update(zip(types[key], args))
        env.update({"::playerref_var": "@player", "_appliedstate": [0]*24})
        return execute(code[key], env, self.call)

    def call(self, obj, n, a):
        if n.startswith("zad_"): return n
        if n in FIXED: return FIXED[n]
        if n in ("ctrl", "libs", "getdevicemgr", "getconfig", "contractdomref"): return "@"+n
        if n == "sessionepoch": return self.epoch
        if n == "strategy": return self.strategy
        if n == "sessionmode": return 2
        if n in ("allowheavybondage", "cancontinuetamperequip"): return True
        if n == "dommood": return 1
        if n == "getiniint": return a[-1]
        if n == "randomint":
            if a==[0,2]: return self.start
            return self.roll if a==[1,100] else a[0]
        if n == "appendtag": return a[1]
        if n == "wornhaskeyword": return a[0] in self.worn
        if n == "getworndeviceany": return a[0] if a[0] in self.worn else None
        if n == "isarmorvibratingtoy": return a[0] in (*SLOTS,V)
        if n == "ischannelblockedbybelt": return (A if a[0] else V) in self.blocked
        if n == "isbreastblockedbybra": return N in self.blocked
        if n == "pullfromdomcache": return None
        if n == "pickdevicewithprefs": return None if self.fixed_only or a[0] in self.excluded else a[0]
        if n == "iscandidatecompliant": return a[0] not in self.excluded
        if n == "getrenderdevice": return "@render"
        if n == "devicehaskw": return a[0]==self.suit_from and a[2]==SUIT
        if n == "haskeyword": return self.permit and a[0]=="zad_permitvaginal"
        if n == "getitemcount": return 0
        if n == "reserveappliedslot":
            self.reserve.append(a[0])
            return -1 if self.full else 0
        if n == "lockdevice":
            assert a[1] not in self.worn and a[1] not in self.excluded
            assert self.reserve[-1]==a[1]
            self.locked.append(a[1])
            self.worn.add(a[1])
            if self.cancel: self.epoch+=1
            return True
        if n == "isdeviceactuallyworn": return a[0] in self.worn
        if n == "safeunlockdevice":
            self.worn.remove(a[0])
            return True
        if n in ("wait", "clearslot"): return None
        if ":"+n in code: return self.run(n,*a)
        raise AssertionError((obj,n,a))


def check():
    for i, expected in enumerate(SLOTS):
        for method in ("equipopeningoutfitblueprint","ensureoutdoorvibratingtoys","ensurevibratingtoy"):
            g=Gear(start=i)
            g.run(method,7)
            assert g.locked[0]==expected and V not in g.worn
    for i in range(3):
        g=Gear(start=i)
        g.roll=1
        g.run("equipopeningoutfitblueprint",7)
        assert set(SLOTS)<=g.worn and SUIT not in g.worn and V not in g.worn
    for strategy in (1,2):
        g=Gear(strategy)
        g.run("equipopeningoutfitblueprint",7)
        assert g.locked[0]==V
        g=Gear(strategy)
        g.run("ensurevibratingtoy",7)
        assert g.locked==[V]
    print("PASS opening, outdoor and regular top-ups across three starts, unchanged other openings and minigames")
    for i in range(8):
        g=Gear()
        g.fixed_only=True
        g.excluded={s for bit,s in enumerate(SLOTS) if i & (1<<bit)}
        assert g.run("equipteasetoy",7,False)
        assert g.locked==[next((s for s in SLOTS if s not in g.excluded),V)]
    g=Gear()
    g.blocked={V,A,N}
    assert not g.run("equipteasetoy",7,False) and not g.locked
    g=Gear()
    g.excluded=set((*SLOTS,V))
    assert not g.run("equipteasetoy",7,False) and not g.locked
    g=Gear()
    g.worn={A}
    g.run("ensurevibratingtoy",7)
    assert not g.locked
    g.worn.update(["zad_deviousgag","zad_deviousblindfold"])
    assert g.run("equipphase2escalationgear",7)==0 and g.locked==[N]
    g.worn.add(P)
    assert not g.run("equipfromtier",0,7) and V not in g.worn
    g=Gear()
    g.worn={V}
    g.run("equipopeningoutfitblueprint",7)
    assert V in g.worn and not g.locked
    print("PASS eight availability masks, device blocks, exclusions, phase 2, existing toys and no optional vaginal top-up")
    for strategy, permit in ((0,False),(0,True),(1,False),(2,False)):
        for kw in (SUIT,"zad_deviousharness","zad_deviouscorset"):
            g=Gear(strategy)
            g.suit_from=kw
            g.permit=permit
            assert bool(g.run("equipkeyworddevice",kw,"",False,False,False,False,7))==(permit or strategy!=0)
            if not permit and not strategy: assert not g.reserve
    for flag in ("full","cancel"):
        g=Gear()
        g.fixed_only=True
        setattr(g,flag,True)
        assert not g.run("equipteasetoy",7,False) and not g.worn
        if flag=="cancel": assert g.locked==[A]
    print("PASS suit and combined slots, full ledger and in-flight cancellation")


if __name__=="__main__":
    check()
