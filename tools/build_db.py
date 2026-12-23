"""Build QuestCompletionGuide's quest database by cross-referencing every source.

Inputs (JSON dumps made by the scripts in tools/extract/, in one folder):
  Quest.json, Npc.json, Object.json, Item.json   QuestieDB (Forever flavour)
  qc.json                                         QuestCompletist (Forever)
  att.json                                        AllTheThings (Forever / "Camelot" db)
  wowhead.json                                    Wowhead Forever quest list rows
  gq.json                                         GearQuestForever (optional)
  areaIdToUiMapId.lua                             QuestieDB's AreaID -> UiMapID table (Forever)
  dungeons.lua                                    QuestieDB's dungeons: names, areas, entrances (Forever)
  wowhead_xp.json                                 Wowhead Forever: quest -> [XP, level, type]
  classic_xp.json                                 CMaNGOS (Classic Era): quest -> XP, for those not in it

Outputs:
  Data/Quests.lua, Data/Npcs.lua, Data/Objects.lua, Data/Items.lua, Data/Zones.lua
  docs/data-report.md   what each source contributed and every disagreement

Precedence, field by field, is documented in docs/data-sources.md. In short:
QuestieDB is the base for structure (starters, enders, chains, objectives);
Wowhead (live Forever data) wins for rewards, levels and side; ATT and
QuestCompletist fill gaps and flag breadcrumbs, lockouts, quest items and tags.

Usage: python3 -I tools/build_db.py <sources-dir> <repo-dir>
"""
import collections
import functools
import json
import math
import os
import re
import sys

SRC, REPO = sys.argv[1], sys.argv[2]


def load(name, default=None):
    p = os.path.join(SRC, name)
    if not os.path.exists(p):
        return default
    with open(p, encoding="utf-8") as f:
        return json.load(f)


qdb = load("Quest.json")
npcs = load("Npc.json")
objs = load("Object.json")
# A table of spawns or paths with zone 1 (Dun Morogh) alone was packed as a plain list, being keyed 1 to n.
for ent in list(npcs.values()) + list(objs.values()):
    for key in ("spawns", "waypoints"):
        if isinstance(ent.get(key), list):
            ent[key] = {str(i): pts for i, pts in enumerate(ent[key], 1) if pts}


# Forever's own mobs were placed by players' sightings, so a mob led off or walking home has a few sightings
# where it doesn't live. A part of its places (nearer than PART to each other) with at most STRAY of what the
# largest has is left out, once that has ENOUGH to go by. Rares really are in several places.
SIGHTED, PART, STRAY, ENOUGH = 200000, 4.0, 0.2, 10


def without_strays(pts):
    left, parts = [p for p in pts if p and p[0] is not None], []
    while left:
        part = [left.pop(0)]
        for p in part:
            near = [o for o in left if (o[0] - p[0]) ** 2 + (o[1] - p[1]) ** 2 <= PART ** 2]
            left = [o for o in left if o not in near]
            part += near
        parts.append(part)
    most = max(map(len, parts), default=0)
    keep = [p for part in parts if most < ENOUGH or len(part) > STRAY * most for p in part]
    return [p for p in pts if p in keep] or pts


for nid, n in npcs.items():
    if int(nid) >= SIGHTED and n.get("rank") not in (2, 4):
        n["spawns"] = {z: without_strays(pts) for z, pts in (n.get("spawns") or {}).items()}
items = load("Item.json")
qc = load("qc.json", {})
att = load("att.json", {})
wh = load("wowhead.json", {})
gq = load("gq.json", {})
forever_xp, classic_xp = load("wowhead_xp.json", {}), load("classic_xp.json", {})
usual_xp = collections.defaultdict(list)  # by level, for a quest nobody has the XP of
for _xp, _level, _ in forever_xp.values():
    if _xp:
        usual_xp[_level].append(_xp)

# Dungeons and raids: the areas of each, and its entrances outside.
RAIDS = {16871, 16597, 2159, 1977, 2717, 16169, 2677, 3456, 3428, 3429}  # as Wowhead's Forever quest lists have them
OTHER_INSTANCES = {2257, 2597, 2917, 2918, 3277, 3358}  # the tram, battlegrounds, halls
dungeons, dungeon_of = {}, {}
dungeons_path = os.path.join(SRC, "dungeons.lua")
if os.path.exists(dungeons_path):
    # The table for Classic: what later expansions change comes after it.
    ztext = open(dungeons_path, encoding="utf-8").read().split("if Expansions.Current")[0]
    for line in ztext.splitlines():
        m = re.match(r'\s*\[(\d+)\] = \{"([^"]+)",(nil|\{[\d,]*\}),(\d+),\{(.*)\}\},?', line)
        if m and int(m[1]) not in OTHER_INSTANCES:
            area = int(m[1])
            doors = [(int(a), float(x), float(y)) for a, x, y in re.findall(r"\{(\d+),\s*([\d.]+),\s*([\d.]+)\}", m[5])]
            same = next((a for a, d in dungeons.items() if d["name"] == m[2]), area)  # the wings of one dungeon
            dungeon_of[area] = same
            if same == area:
                dungeons[area] = dict(name=m[2], doors=doors)
            for a in re.findall(r"\d+", m[3]):
                dungeon_of[int(a)] = same

qcdb = qc.get("qcQuestDatabase", {})
qcpre = qc.get("qcQuestPrereq", {})
qcprof = qc.get("qcQuestProfession", {})
qchol = qc.get("qcQuestHoliday", {})
qcinst = qc.get("qcQuestInstance", {})
qcunavail = qc.get("qcUnavailableQuests", {})
qcpvp = qc.get("qcQuestPvP", {})
qcstartitems = qc.get("qcQuestStartItems", {})

# ---------------------------------------------------------------- constants
# Category flag bits (field F.flags)
FL_DUNGEON, FL_RAID, FL_CLASS, FL_PROFESSION, FL_SEASONAL = 1, 2, 4, 8, 16
FL_PVP, FL_REPEATABLE, FL_UNAVAILABLE, FL_FOREVER_NEW, FL_BREADCRUMB = 32, 64, 128, 256, 512
FL_NOT_IN_QUESTIE = 1024

CLASS_SORTS = {-263, -262, -261, -162, -161, -141, -82, -81, -61, -372}
PROFESSION_SORTS = {-324, -304, -264, -201, -182, -181, -121, -101, -24}
SEASONAL_SORTS = {-22, -364, -366, -369, -370, -374, -375, -376, -1001, -1002, -1003, -1004, -1005, -1006, -1007, -1008}
# Raid areas (zoneOrSort): Molten Core, BWL, AQ20, AQ40, Zul'Gurub, Onyxia, Naxxramas
SKILL_LINES = {"alchemy": 171, "blacksmithing": 164, "cooking": 185, "enchanting": 333, "engineering": 202, "first aid": 129,
               "fishing": 356, "herbalism": 182, "leatherworking": 165, "mining": 186, "skinning": 393, "tailoring": 197}
RAID_AREAS = {2717, 2677, 3428, 3429, 1977, 2159, 3456}
QC_INSTANCE_RAID, QC_INSTANCE_DUNGEON = 62, 81

report = collections.defaultdict(list)
contrib = collections.Counter()


def ids(v):
    if not v:
        return []
    return sorted({int(x) for x in v if x})


def att_rec(qid):
    r = att.get(str(qid))
    return r[0] if r else {}


def flatten_cost(cost):
    out = []
    if not isinstance(cost, list):
        return out
    for c in cost:
        if isinstance(c, list) and len(c) >= 2 and c[0] == "i":
            out.append(int(c[1]))
    return out


quest_rewards = collections.defaultdict(list)
for _iid, _it in items.items():
    for _q in _it.get("questRewards") or []:
        quest_rewards[int(_q)].append(int(_iid))

# ---------------------------------------------------------------- merge
all_ids = set(map(int, qdb)) | set(map(int, qcdb)) | set(map(int, att)) | set(map(int, wh))
quests = {}
att_needs = {}  # what AllTheThings lists before each quest
weak_pre = set()  # quests QuestieDB has without a prerequisite, that got one from another source
for qid in sorted(all_ids):
    k = str(qid)
    q = qdb.get(k, {})
    c = qcdb.get(k)
    a = att_rec(qid)
    w = wh.get(k, {})
    src = (1 if q else 0) | (2 if c else 0) | (4 if a else 0) | (8 if w else 0)
    for bit, name in ((1, "QuestieDB"), (2, "QuestCompletist"), (4, "AllTheThings"), (8, "Wowhead (quests with item rewards)")):
        if src & bit:
            contrib[name] += 1

    name = w.get("name") or q.get("name") or (c[0] if c else None)
    if not name:
        report["no name"].append(qid)
        continue
    if q.get("name") and w.get("name") and q["name"] != w["name"]:
        report["name differs (Wowhead used)"].append(f"{qid}: QuestieDB '{q['name']}' / Wowhead '{w['name']}'")

    level = w.get("level") or q.get("questLevel") or (c[1] if c else 0) or 0
    req = w.get("reqlevel") or q.get("requiredLevel") or a.get("lvl") or 0
    if q.get("requiredLevel") and w.get("reqlevel") and q["requiredLevel"] != w["reqlevel"]:
        report["required level differs (Wowhead used)"].append(f"{qid} {name}: QuestieDB {q['requiredLevel']} / Wowhead {w['reqlevel']}")
    zone = q.get("zoneOrSort")
    if zone is None and c:
        zone = c[2]
    if zone is None and w:
        zone = w.get("category")

    # side: 1 Alliance, 2 Horde, 3 both. Wowhead side is the same encoding.
    # ATT uses r=1 Horde, r=2 Alliance; flip it to the Wowhead encoding.
    side = w.get("side") or {1: 2, 2: 1}.get(a.get("r")) or 3
    races = q.get("requiredRaces") or 0
    classes = q.get("requiredClasses") or w.get("reqclass") or 0

    flags = 0
    if not q:
        flags |= FL_NOT_IN_QUESTIE
    if zone in CLASS_SORTS or (classes and classes not in (0, 1535, 8191)):
        flags |= FL_CLASS
    if zone in PROFESSION_SORTS or q.get("requiredSkill") or k in qcprof or a.get("requireSkill"):
        flags |= FL_PROFESSION
    if zone in SEASONAL_SORTS or k in qchol or a.get("e"):
        flags |= FL_SEASONAL
    inst = qcinst.get(k)
    if inst or (gq.get("instanceQuest") and str(qid) in gq["instanceQuest"]):
        flags |= FL_RAID if (inst == QC_INSTANCE_RAID or zone in RAID_AREAS) else FL_DUNGEON
    if k in qcpvp or a.get("pvp"):
        flags |= FL_PVP
    if a.get("repeatable") or a.get("isDaily") or a.get("isWeekly") or ((q.get("specialFlags") or 0) & 1):
        flags |= FL_REPEATABLE
    if k in qcunavail or a.get("u") in (1, 2, 11) or "cat:NeverImplemented" in (a.get("path") or []) or name.startswith("<NYI>") or name.startswith("[UNUSED]"):
        flags |= FL_UNAVAILABLE
    if (w.get("envChange") or {}).get("status") == "new" or qid >= 90000:
        flags |= FL_FOREVER_NEW

    # starters / enders
    sb = q.get("startedBy") or {}
    if isinstance(sb, list):
        sb = {str(i + 1): v for i, v in enumerate(sb)}
    st_npc = ids(sb.get("1"))
    st_obj = ids(sb.get("2"))
    st_item = ids(sb.get("3"))
    fb = q.get("finishedBy") or {}
    if isinstance(fb, list):
        fb = {str(i + 1): v for i, v in enumerate(fb)}
    en_npc = ids(fb.get("1"))
    en_obj = ids(fb.get("2"))
    att_qgs = ids(a.get("qgs"))
    extra = [n for n in att_qgs if n not in st_npc]
    if q and extra:
        report["ATT lists extra quest givers (added)"].append(f"{qid} {name}: {extra}")
    st_npc = sorted(set(st_npc) | set(att_qgs))
    for p in ids(a.get("providers") and [x[1] for x in a["providers"] if isinstance(x, list) and x[0] == "i"]):
        if p not in st_item:
            st_item.append(p)

    _si = qcstartitems.get(k)
    for p in (_si if isinstance(_si, list) else [_si] if _si else []):
        p = p[0] if isinstance(p, list) and p else p
        if isinstance(p, int) and p not in st_item:
            st_item.append(p)

    # chains
    pre_all = ids(q.get("preQuestGroup"))
    pre_any = ids(q.get("preQuestSingle"))
    att_src = ids(a.get("sourceQuests"))
    known = set(pre_all) | set(pre_any)
    att_needs[qid] = att_src
    if att_src and not known:
        pre_all = att_src
        report["prerequisite only in ATT (used)"].append(f"{qid} {name}: {att_src}")
    elif att_src and not set(att_src) <= known:
        report["prerequisite differs QuestieDB vs ATT (QuestieDB used)"].append(f"{qid} {name}: QuestieDB {sorted(known)} / ATT {att_src}")
    qp = qcpre.get(k)
    if qp and not known and not att_src:
        def _flat(v):
            return [y for x in v for y in _flat(x)] if isinstance(v, list) else [v]
        pre_all = sorted({abs(int(x)) for x in _flat(qp)})
        report["prerequisite only in QuestCompletist (used)"].append(f"{qid} {name}: {qp}")

    bc_for = q.get("breadcrumbForQuestId") or 0
    bcs = ids(q.get("breadcrumbs"))
    if a.get("isBreadcrumb"):
        flags |= FL_BREADCRUMB
        if not bc_for:
            report["breadcrumb only in ATT (target unknown)"].append(f"{qid} {name}")
    if bc_for:
        flags |= FL_BREADCRUMB
    excl = sorted(set(ids(q.get("exclusiveTo"))) | set(ids(a.get("altQuests"))))
    lc = a.get("lc")
    lock_by = []
    if isinstance(lc, list) and "questID" in lc:
        for i, v in enumerate(lc):
            if v == "questID" and i + 1 < len(lc):
                lock_by.append(int(lc[i + 1]))
    if q.get("availableUntilCompleted"):
        lock_by.append(int(q["availableUntilCompleted"]))
    lock_by = sorted(set(lock_by))
    nxt = q.get("nextQuestInChain") or 0

    # objectives: QuestieDB groups {creature, object, item, reputation, killcredit, spell}
    ob = q.get("objectives") or {}
    if isinstance(ob, list):
        ob = {str(i + 1): v for i, v in enumerate(ob)}

    def pairs(group):
        out = []
        for e in group or []:
            if isinstance(e, list) and e:
                out.append([int(e[0]), int(e[1]) if len(e) > 1 and isinstance(e[1], (int, float)) else 1])
            elif isinstance(e, (int, float)):
                out.append([int(e), 1])
        return out

    obj_kill = pairs(ob.get("1"))
    obj_obj = pairs(ob.get("2"))
    obj_item = pairs(ob.get("3"))
    obj_text = q.get("objectivesText") or []
    # QuestieDB has no counts: read them from the objective text ("kill 15 Defias Trappers").
    text_all = " ".join(t for t in obj_text if isinstance(t, str))
    for group, table in ((obj_kill, npcs), (obj_obj, objs), (obj_item, items)):
        for e in group:
            ename = ((table or {}).get(str(e[0])) or {}).get("name") or ""
            stem = ename[:max(4, len(ename) - 2)]
            if stem:
                m = re.search(r"(\d+)\s+(?:of\s+(?:the\s+)?)?" + re.escape(stem), text_all, re.I)
                if m:
                    e[1] = int(m.group(1))

    # a place to go to or something to see happen there: text, then area, x, y of each place
    obj_go = []
    trigger = q.get("triggerEnd") or []
    if trigger and trigger[0]:
        obj_go = [trigger[0].strip()]
        places = trigger[1] if len(trigger) > 1 and trigger[1] else {}
        if isinstance(places, list): # the dump writes areas 1, 2, ... as a plain list
            places = {n + 1: p for n, p in enumerate(places) if p}
        for area, points in places.items():
            for p in points:
                if p and p[0] > 0:
                    obj_go += [int(area), p[0], p[1]]

    # quest items: everything a player picks up for this quest that is useless after
    qitems = set(i for i, _ in obj_item)
    if q.get("sourceItemId"):
        qitems.add(int(q["sourceItemId"]))
    qitems |= set(ids(q.get("requiredSourceItems")))
    qitems |= set(ids(a.get("qis")))
    qitems |= set(flatten_cost(a.get("cost")))
    qitems |= set(st_item)

    # rewards: Wowhead (knows fixed vs choice and counts), then QuestieDB, then ATT
    rew_fixed = [[int(x[0]), int(x[1]) if len(x) > 1 else 1] for x in (w.get("itemrewards") or [])]
    rew_choice = [[int(x[0]), int(x[1]) if len(x) > 1 else 1] for x in (w.get("itemchoices") or [])]
    q_rew = sorted(quest_rewards.get(qid, []))
    a_rew = sorted({int(i) for i in a.get("rewardItems") or []})
    w_rew = sorted({i for i, _ in rew_fixed + rew_choice})
    if w_rew:
        if q_rew and set(q_rew) != set(w_rew):
            report["rewards differ QuestieDB vs Wowhead (Wowhead used)"].append(f"{qid} {name}: QuestieDB {q_rew} / Wowhead {w_rew}")
    elif q_rew:
        rew_fixed = [[i, 1] for i in q_rew]
        if len(q_rew) > 1:
            report["rewards from QuestieDB only (fixed or choice not known)"].append(f"{qid} {name}: {q_rew}")
    elif a_rew:
        rew_fixed = [[i, 1] for i in a_rew]
        report["rewards from ATT only"].append(f"{qid} {name}: {a_rew}")
    money = w.get("money") or 0
    if k in forever_xp:
        xp = forever_xp[k][0]
    elif k in classic_xp:
        xp = classic_xp[k]
    else:
        same = usual_xp.get(level)
        xp = 0 if flags & (FL_REPEATABLE | FL_UNAVAILABLE) or not same else sorted(same)[len(same) // 2]
        report["XP not known (the usual for its level used)"].append(f"{qid} {name}: {xp}")
    rep = q.get("reputationReward") or w.get("reprewards") or []

    skill = q.get("requiredSkill") or []
    if not skill and a.get("requireSkill"):
        skill = [a["requireSkill"], a.get("learnedAt") or 0]
    minrep = q.get("requiredMinRep") or a.get("minReputation") or []
    maxrep = q.get("requiredMaxRep") or a.get("maxReputation") or []
    # What only AllTheThings' notes say. Several professions: any one of them will do.
    note = a.get("description") or ""
    asked = re.search(r"[Rr]equires you to earn a total of (\d+) Legacy Points", note)
    legacy = int(asked[1]) if asked else 0
    asked = re.search(r"Requires (\d+) skill in ([^.]+)", note)
    named = re.search(r"Requires (\w+(?: Aid)?) skill level:? (\d+)", note, re.I)
    ranks = [(p, int(asked[1])) for p in re.split(r", | or ", asked[2])] if asked else [(named[1], int(named[2]))] if named else []
    if ranks and all(p.lower() in SKILL_LINES for p, _ in ranks) and not (skill and len(skill) > 1 and skill[1]):
        skill = [x for p, rank in ranks for x in (SKILL_LINES[p.lower()], rank)]
        report["profession rank from AllTheThings' note"].append(f"{qid} {name}: {skill}")
    # A specialisation is a spell; numbers this small are the profession itself. Negative: not for who knows it.
    known_spell = q.get("requiredSpell") or 0
    special = q.get("requiredSpecialization") or 0
    if special > 1000 and not known_spell:
        known_spell = special

    quests[qid] = dict(
        name=name, level=level, req=req, maxlvl=q.get("requiredMaxLevel") or 0, side=side, races=races,
        classes=classes, zone=zone or 0, flags=flags, holiday=int(qchol.get(k) or 0) if not isinstance(qchol.get(k), list) else 0,
        st_npc=st_npc, st_obj=st_obj, st_item=sorted(st_item), en_npc=en_npc, en_obj=en_obj,
        pre_all=pre_all, pre_any=pre_any, bc_for=bc_for, bcs=bcs, excl=excl, lock_by=lock_by, nxt=nxt,
        unlocks=[], obj_kill=obj_kill, obj_obj=obj_obj, obj_item=obj_item, obj_text=obj_text,
        qitems=sorted(qitems), rew_fixed=rew_fixed, rew_choice=rew_choice, money=money, xp=xp, rep=rep,
        need=sorted(set(ids(q.get("requiredSourceItems"))) - {i for i, _ in obj_item} - {int(q.get("sourceItemId") or 0)}),
        skill=skill, minrep=minrep, maxrep=maxrep, src=src, swap=0,
        parent=q.get("parentQuest") or 0, after=q.get("availableStartingWith") or 0, off_by=q.get("disabledByQuest") or 0,
        spell=known_spell, legacy=legacy, obj_go=obj_go,
    )
    if known == set() and (pre_all or pre_any) and q:
        weak_pre.add(qid)

# hand fixes: tools/overrides.json {"<questId>": {"field": value, ...}}
_ov_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "overrides.json")
if os.path.exists(_ov_path):
    for _k, _fix in json.load(open(_ov_path, encoding="utf-8")).items():
        if _k.startswith("_"):
            continue
        if int(_k) in quests:
            quests[int(_k)].update(_fix)
            report["hand fixes applied"].append(f"{_k}: {sorted(_fix)}")

# "You must be on the quest 'X' to accept this quest", in AllTheThings' notes.
for qid, r in quests.items():
    asked = re.search(r"must be on the quest '([^']+)' to accept", att_rec(qid).get("description") or "")
    if asked and not r["parent"]:
        found = [p for p, x in quests.items() if x["name"] == asked[1] and x["side"] & r["side"] and not x["flags"] & FL_UNAVAILABLE]
        if len(found) == 1:
            r["parent"] = found[0]
        report["given only while another is in the log, from AllTheThings' note"].append(f"{qid} {r['name']}: {found}")

# breadcrumbs: make both directions consistent
for qid, r in quests.items():
    if r["bc_for"] and r["bc_for"] in quests and qid not in quests[r["bc_for"]]["bcs"]:
        quests[r["bc_for"]]["bcs"].append(qid)
for qid, r in quests.items():
    for b in r["bcs"]:
        if b in quests and not quests[b]["bc_for"]:
            quests[b]["bc_for"] = qid
            quests[b]["flags"] |= FL_BREADCRUMB

# A breadcrumb is never needed for the quest it leads to: AllTheThings lists them among a quest's sources.
# Nor can all of several quests be needed when they close each other: then any one of them will do.
for qid, r in quests.items():
    crumbs = [p for p in r["pre_all"] if p in r["bcs"]]
    if crumbs:
        r["pre_all"] = [p for p in r["pre_all"] if p not in crumbs]
        report["breadcrumb taken out of the prerequisites"].append(f"{qid} {r['name']}: {crumbs}")
    if any(o in quests[p]["excl"] for p in r["pre_all"] if p in quests for o in r["pre_all"]) and not r["pre_any"]:
        report["prerequisites close each other (any one will do)"].append(f"{qid} {r['name']}: {r['pre_all']}")
        r["pre_all"], r["pre_any"] = [], r["pre_all"]

# Who can take a quest: a race mask (its side's races, unless it names some) and a class mask.
ALLIANCE, HORDE = 1 << 32 | 77, 1 << 33 | 178
CLASSES = 1503  # there is no class 6


def audience(r):
    races = {1: ALLIANCE, 2: HORDE}.get(r["side"], ALLIANCE | HORDE)
    return races & (r["races"] or ALLIANCE | HORDE), r["classes"] or CLASSES


def shared(a, b):
    return a[0] & b[0] and a[1] & b[1]


def covers(a, b):
    """Everyone in b is in a too."""
    return a[0] & b[0] == b[0] and a[1] & b[1] == b[1]


def title(qid):
    return f"{qid} {quests[qid]['name']}"


# A prerequisite that is not in the game can't be needed for a quest that is.
for qid, r in quests.items():
    if not r["flags"] & FL_UNAVAILABLE:
        for f in ("pre_all", "pre_any"):
            gone = [p for p in r[f] if abs(p) in quests and quests[abs(p)]["flags"] & FL_UNAVAILABLE]
            if gone:
                r[f] = [p for p in r[f] if p not in gone]
                report["prerequisite is not in the game (dropped)"].append(f"{title(qid)}: {gone}")

# From a second source only, and it and a breadcrumb close each other: one more way in, not a prerequisite.
for qid in weak_pre:
    r = quests[qid]
    for f in ("pre_all", "pre_any"):
        ways_in = [p for p in r[f] if any(b in quests[p]["excl"] and p in quests[b]["excl"]
                                          for b in r["bcs"] if b in quests)] if r["bcs"] else []
        if ways_in:
            r[f] = [] if f == "pre_any" else [p for p in r[f] if p not in ways_in]
            report["another way in, not a prerequisite (dropped)"].append(f"{title(qid)}: {ways_in}")

# Of all quests needed, one that closes others counts as done once one of those is (as Questie has it), so
# any one of them will do. A negative number asks for that very quest.
for qid, r in quests.items():
    ways = {}
    for p in r["pre_all"]:
        if p > 0 and qid not in weak_pre:
            others = [o for o in quests.get(p, {}).get("excl", []) if o in quests and p in quests[o]["excl"] and o != qid]
            if others:
                ways[p] = sorted([p] + others)
    if len(ways) == 1 and not r["pre_any"]:
        p, either = next(iter(ways.items()))
        r["pre_all"] = [x for x in r["pre_all"] if x != p]
        r["pre_any"] = either
        report["prerequisite or one it closes (any one will do)"].append(f"{title(qid)}: {either}")
    elif ways:
        r["swap"] = 1  # for each of them, one that it closes will do
        report["several prerequisites, or for each one it closes"].append(f"{title(qid)}: {ways}")
    r["pre_all"] = [abs(p) for p in r["pre_all"]]

# The same quest given by someone else, or at another level, closes this one and opens the same quests:
# where a second source names it too, it will do.
for qid, r in quests.items():
    for f in ("pre_all", "pre_any"):
        for p in list(r[f]):
            same = [o for o in quests.get(p, {}).get("excl", []) if o in att_needs.get(qid, ()) and o in quests
                    and o not in r["pre_all"] + r["pre_any"] and p in quests[o]["excl"] and quests[o]["name"] == quests[p]["name"]]
            if same and (f == "pre_any" or len(r["pre_all"]) == 1 and not r["pre_any"]):
                r["pre_all"], r["pre_any"] = [] if f == "pre_all" else r["pre_all"], sorted(set(r["pre_any"] + [p] + same))
                report["another version of the prerequisite will do (AllTheThings)"].append(f"{title(qid)}: {p} or {same}")

# A quest can have a version for each faction, race or class. The sources often name only one of them as
# what comes before a quest that is for all of them: then the other versions will do too.
def leads_to(qid, seen):
    """Everything that comes before a quest."""
    for p in quests[qid]["pre_all"] + quests[qid]["pre_any"]:
        if p in quests and p not in seen:
            seen.add(p)
            leads_to(p, seen)
    return seen


by_name = {}
for qid, r in quests.items():
    if not r["flags"] & FL_UNAVAILABLE:
        by_name.setdefault(r["name"], []).append(qid)
for qid, r in quests.items():
    me = audience(r)
    for f in ("pre_all", "pre_any"):
        anyone = [audience(quests[p]) for p in r[f] if p in quests] if f == "pre_any" else []
        if anyone and covers(functools.reduce(lambda a, b: (a[0] | b[0], a[1] | b[1]), anyone), me):
            continue
        for p in list(r[f]):
            if p not in quests or covers(audience(quests[p]), me):
                continue
            twins = []
            for t in by_name.get(quests[p]["name"], []):
                if t in (p, qid) or t in r["pre_all"] or t in r["pre_any"] or not shared(audience(quests[t]), me):
                    continue
                if shared(audience(quests[t]), audience(quests[p])) or t in r["excl"] or qid in quests[t]["excl"]:
                    continue
                own = any(u != qid and t in quests[u]["pre_all"] + quests[u]["pre_any"] and shared(audience(quests[u]), audience(quests[t]))
                          for u in by_name.get(r["name"], []))
                if not own and qid not in leads_to(t, set()):
                    twins.append(t)
            # Of a chain that keeps its name, only the last.
            later = [leads_to(x, set()) for x in twins + r["pre_all"] + r["pre_any"] if x in quests]
            twins = [t for t in twins if not any(t in before for before in later)]
            if twins and (f == "pre_any" or len(r["pre_all"]) == 1 and not r["pre_any"]):
                if f == "pre_all":
                    r["pre_all"], r["pre_any"] = [], [p]
                r["pre_any"] = sorted(set(r["pre_any"] + twins))
                report["prerequisite has a version for others (either will do)"].append(f"{title(qid)}: {p} or {twins}")
            elif twins:
                report["prerequisite has a version for others (NOT handled)"].append(f"{title(qid)}: {r[f]}, {twins}")

# What is still needed by more characters than can do it. From a second source only: not a prerequisite.
# Otherwise the quest is only for those who can.
again = True
while again:
    again = False
    for qid, r in quests.items():
        if r["flags"] & FL_UNAVAILABLE or not (r["pre_all"] or r["pre_any"]):
            continue
        me = audience(r)
        ways = [audience(quests[abs(p)]) for p in r["pre_any"] if abs(p) in quests]
        needed = [audience(quests[abs(p)]) for p in r["pre_all"] if abs(p) in quests]
        races, classes = me
        if ways:
            races &= functools.reduce(lambda a, b: a | b, (w[0] for w in ways))
            classes &= functools.reduce(lambda a, b: a | b, (w[1] for w in ways))
        for w in needed:
            races, classes = races & w[0], classes & w[1]
        if (races, classes) == me:
            continue
        again = True
        if qid in weak_pre or not (races and classes):
            report["prerequisite that not everyone can do (dropped)"].append(f"{title(qid)}: {r['pre_all'] + r['pre_any']}")
            r["pre_all"], r["pre_any"] = [], []
            continue
        report["only for those who can do what it needs"].append(f"{title(qid)}: {r['pre_all'] + r['pre_any']}")
        if races != me[0]:
            r["races"] = races
            r["side"] = 1 if not races & HORDE else 2 if not races & ALLIANCE else r["side"]
        if classes != me[1]:
            r["classes"] = classes

# What each quest opens: the other way round from the prerequisites.
for qid, r in quests.items():
    for p in r["pre_all"] + r["pre_any"]:
        if p in quests and qid not in quests[p]["unlocks"] and not r["flags"] & FL_UNAVAILABLE:
            quests[p]["unlocks"].append(qid)

# chain heads: follow prerequisites back to a quest with none
def chain_head(qid, seen=None):
    seen = seen or set()
    r = quests.get(qid)
    if not r or qid in seen:
        return qid
    seen.add(qid)
    pre = r["pre_all"] or r["pre_any"] or r["bcs"]
    if not pre:
        return qid
    return chain_head(pre[0], seen)


for qid, r in quests.items():
    r["head"] = chain_head(qid)

# ---------------------------------------------------------------- the dungeon of each quest
def dungeons_of(ents, table):
    """For each mob or object: the dungeons it is in, if it is nowhere else."""
    out = []
    for e in ents:
        zones = [int(z) for z, pts in ((table.get(str(e)) or {}).get("spawns") or {}).items() if pts]
        if zones:
            out.append({dungeon_of[z] for z in zones} if all(z in dungeon_of for z in zones) else set())
    return out


for qid, r in quests.items():
    r["inst"] = dungeon_of.get(r["zone"], 0)
    if r["inst"]:
        continue
    # Listed elsewhere, but part of it can only be done in a dungeon: an objective of which every source is there.
    votes = collections.Counter()
    parts = [dungeons_of([n], npcs) for n, _ in r["obj_kill"]] + [dungeons_of([o], objs) for o, _ in r["obj_obj"]]
    for i, _ in r["obj_item"] + [[i, 1] for i in (r["st_item"] if not r["st_npc"] and not r["st_obj"] else [])]:
        it = items.get(str(i)) or {}
        if not it.get("vendors"):
            parts.append(dungeons_of(ids(it.get("npcDrops")), npcs) + dungeons_of(ids(it.get("objectDrops")), objs))
    if not votes and r["flags"] & (FL_DUNGEON | FL_RAID):
        parts += [dungeons_of(r["st_npc"], npcs), dungeons_of(r["en_npc"], npcs)]
    for part in parts:
        if part and all(part):
            for d in set.union(*part):
                votes[d] += 1
    if votes:
        r["inst"] = max(sorted(votes), key=lambda d: votes[d])
        report["quest listed elsewhere that is done in a dungeon"].append(f"{title(qid)}: {dungeons[r['inst']]['name']}")
    elif r["flags"] & (FL_DUNGEON | FL_RAID) and not r["flags"] & FL_UNAVAILABLE:
        report["dungeon quest of which the dungeon isn't known"].append(title(qid))

# ---------------------------------------------------------------- entities we need
need_npc, need_obj, need_item = set(), set(), set()
for r in quests.values():
    need_npc |= set(r["st_npc"]) | set(r["en_npc"]) | {n for n, _ in r["obj_kill"]}
    need_obj |= set(r["st_obj"]) | set(r["en_obj"]) | {o for o, _ in r["obj_obj"]}
    need_item |= set(r["qitems"]) | {i for i, _ in r["rew_fixed"]} | {i for i, _ in r["rew_choice"]}
item_out = {}
for iid in sorted(need_item):
    it = items.get(str(iid))
    if not it:
        report["item not in QuestieDB"].append(iid)
        continue
    drops = ids(it.get("npcDrops"))
    odrops = ids(it.get("objectDrops"))
    need_npc |= set(drops)
    need_obj |= set(odrops)
    item_out[iid] = dict(name=it.get("name", ""), drops=drops, odrops=odrops, flags=it.get("flags") or 0,
                         cls=it.get("class") if it.get("class") is not None else -1, vendors=ids(it.get("vendors"))[:3])
    need_npc |= set(item_out[iid]["vendors"])


# Mobs come in camps. Spawn points within CAMP_RADIUS (map percent) of a camp's first point join
# it; each camp is written as the middle of its points, biggest camps first, at most MAX_CAMPS.
CAMP_RADIUS, MAX_CAMPS = 4.0, 12


def camps(pts):
    groups = []
    for x, y in ((p[0], p[1]) for p in pts):
        for g in groups:
            if (x - g[0]) ** 2 + (y - g[1]) ** 2 <= CAMP_RADIUS ** 2:
                g[2].append((x, y))
                break
        else:
            groups.append([x, y, [(x, y)]])
    groups.sort(key=lambda g: -len(g[2]))
    out = []
    for g in groups[:MAX_CAMPS]:
        xs, ys = zip(*g[2])
        # The spawn point nearest the middle, so the spot is where a mob really stands.
        mx, my = sum(xs) / len(xs), sum(ys) / len(ys)
        out.append((*min(g[2], key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2), len(g[2])))
    return out


# QuestieDB's own "areas" for places that no zone's map shows: their positions are on a map of a
# continent or of the world. AreaID -> UiMapID; the addon turns them into places of the nearest zone.
wide_areas = {}
zone_src = os.path.join(SRC, "areaIdToUiMapId.lua")
if os.path.exists(zone_src):
    for a, m in re.findall(r"\[(\d+)\] = (\d+),\s*--[^\n]*\b(?:continent|world) map", open(zone_src, encoding="utf-8").read()):
        wide_areas[int(a)] = int(m)


def spawns(ent):
    out = {}
    sp = ent.get("spawns") or {}
    for zone, pts in sp.items():
        pts = [p for p in pts if isinstance(p, list) and len(p) >= 2 and p[0] is not None and p[1] is not None]
        if pts:
            fine = 2 if int(zone) in wide_areas else 1  # a percent of a continent is hundreds of yards
            out[int(zone)] = [c for p in camps(pts) for c in (round(p[0], fine), round(p[1], fine))]  # x1,y1,x2,y2,...
    return out


# How many spawn points each of those places stands for, where they differ.
def crowds(ent):
    out = {}
    for zone, pts in (ent.get("spawns") or {}).items():
        many = [p[2] for p in camps([p for p in pts if isinstance(p, list) and len(p) >= 2 and p[0] is not None and p[1] is not None])]
        if len(set(many)) > 1:
            out[int(zone)] = many
    return out


sought_npc, sought_obj = {n for r in quests.values() for n, _ in r["obj_kill"]}, {o for r in quests.values() for o, _ in r["obj_obj"]}
for r in quests.values():
    for i, _ in r["obj_item"]:
        sought_npc |= set(ids((items.get(str(i)) or {}).get("npcDrops")))
        sought_obj |= set(ids((items.get(str(i)) or {}).get("objectDrops")))


npc_out = {}
for nid in sorted(need_npc):
    n = npcs.get(str(nid))
    if n:
        npc_out[nid] = dict(name=n.get("name", ""), sub=n.get("subName") or "", spawns=spawns(n), react=n.get("friendlyToFaction") or "",
                            elite=1 if n.get("rank") in (1, 2, 3) else 0,  # elite, rare elite, boss
                            many=crowds(n) if nid in sought_npc else {})
    else:
        report["NPC not in QuestieDB"].append(nid)
obj_out = {}
for oid in sorted(need_obj):
    o = objs.get(str(oid))
    if o:
        obj_out[oid] = dict(name=o.get("name", ""), spawns=spawns(o), many=crowds(o) if oid in sought_obj else {})

# ---------------------------------------------------------------- write Lua
def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(int(v)) if float(v).is_integer() else repr(round(v, 2))
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'
    if isinstance(v, dict):
        return "{" + ",".join(f"[{lua(int(k)) if str(k).lstrip('-').isdigit() else lua(k)}]={lua(x)}" for k, x in v.items()) + "}"
    if isinstance(v, list):
        return "{" + ",".join(lua(x) for x in v) + "}"
    if v is None:
        return "nil"
    raise TypeError(type(v))


QFIELDS = ["name", "level", "req", "maxlvl", "side", "races", "classes", "zone", "flags", "holiday",
           "st_npc", "st_obj", "st_item", "en_npc", "en_obj", "pre_all", "pre_any", "bc_for", "bcs", "excl",
           "lock_by", "nxt", "unlocks", "head", "obj_kill", "obj_obj", "obj_item", "obj_text", "qitems",
           "rew_fixed", "rew_choice", "money", "xp", "rep", "skill", "minrep", "maxrep", "src",
           "parent", "after", "off_by", "spell", "swap", "legacy", "obj_go", "need", "inst"]
EMPTY = (0, "", None)

os.makedirs(os.path.join(REPO, "Data"), exist_ok=True)
HDR = ("-- GENERATED by tools/build_db.py. Do not edit; fix the data in tools/overrides.json and rebuild.\n"
       "-- Data derived from QuestieDB (GPLv3, the Questie team), AllTheThings (MIT), QuestCompletist and Wowhead.\n"
       "local _, QCG = ...\n")


# Lists of pairs ({id, count}, {x, y}) are written flat, id1,count1,id2,count2,..., which saves
# one Lua table per pair: Data/ costs about a quarter less memory in game.
PAIR_FIELDS = {"rew_fixed", "rew_choice", "rep", "obj_kill", "obj_obj", "obj_item"}


def flat_pairs(v):
    out = []
    for e in v or []:
        if isinstance(e, list):
            out += [e[0], e[1] if len(e) > 1 and e[1] is not None else 1]
        else:
            out += [e, 1]
    return out


def row(rec, fields):
    rec = {k: (flat_pairs(v) if k in PAIR_FIELDS else v) for k, v in rec.items()}
    vals = [rec.get(f) for f in fields]
    while vals and (vals[-1] in EMPTY or vals[-1] == [] or vals[-1] == {}):
        vals.pop()
    return "{" + ",".join("nil" if (v in EMPTY or v == [] or v == {}) else lua(v) for v in vals) + "}"


with open(os.path.join(REPO, "Data", "Quests.lua"), "w", encoding="utf-8") as f:
    f.write(HDR)
    f.write("QCG.QuestFields={" + ",".join(f"{n}={i + 1}" for i, n in enumerate(QFIELDS)) + "}\n")
    f.write("QCG.Quests={\n")
    for qid, r in quests.items():
        f.write(f"[{qid}]={row(r, QFIELDS)},\n")
    f.write("}\n")

for fname, var, data, fields in (
    ("Npcs.lua", "Npcs", npc_out, ["name", "sub", "spawns", "react", "elite", "many"]),
    ("Objects.lua", "Objects", obj_out, ["name", "spawns", "many"]),
    ("Items.lua", "Items", item_out, ["name", "drops", "odrops", "flags", "cls", "vendors"]),
):
    with open(os.path.join(REPO, "Data", fname), "w", encoding="utf-8") as f:
        f.write(HDR)
        f.write(f"QCG.{var}Fields={{" + ",".join(f"{n}={i + 1}" for i, n in enumerate(fields)) + "}\n")
        f.write(f"QCG.{var}={{\n")
        for i, r in data.items():
            f.write(f"[{i}]={row(r, fields)},\n")
        f.write("}\n")

# ---------------------------------------------------------------- zones
# Spawn points and quest zones are keyed by AreaID; the world map works in UiMapIDs. Only areas
# whose own map shows them are kept: QuestieDB's "dungeon pre-entrance" aliases are left out, so
# an instance's NPCs get no pin on the outdoor map (their coordinates are inside the instance).

area_map = {}
if os.path.exists(zone_src):
    ztext = open(zone_src, encoding="utf-8").read()
    for block in re.findall(r"ZoneDB\.private\.(areaIdToUiMapId\w*) = \[\[return \{(.*?)\}\]\]", ztext, re.S):
        name, body = block
        for a, m, comment in re.findall(r"\[(\d+)\] = (\d+),\s*--([^\n]*)", body):
            a, m = int(a), int(m)
            if name.endswith("Override"):
                if m == 0 or "dungeon" in comment.lower():
                    area_map[a] = 0
            elif a not in area_map:
                area_map[a] = m
used_areas = set()
for ent in list(npc_out.values()) + list(obj_out.values()):
    used_areas |= set(ent["spawns"])
used_areas |= {r["zone"] for r in quests.values() if isinstance(r.get("zone"), int) and r["zone"] > 0}
with open(os.path.join(REPO, "Data", "Zones.lua"), "w", encoding="utf-8") as f:
    f.write(HDR)
    f.write("-- AreaID -> UiMapID of the world map that shows it.\n")
    f.write("QCG.AreaToMap={" + ",".join(f"[{a}]={area_map[a]}" for a in sorted(used_areas) if area_map.get(a)) + "}\n")
    f.write("-- Not areas, but places no zone's map shows, on the map of a continent or the world.\n")
    f.write("QCG.WideAreas={" + ",".join(f"[{a}]={m}" for a, m in sorted(wide_areas.items()) if a in used_areas) + "}\n")
report["Area with no outdoor map"] = sorted(a for a in used_areas if not area_map.get(a))

with open(os.path.join(REPO, "Data", "Dungeons.lua"), "w", encoding="utf-8") as f:
    f.write(HDR)
    f.write("-- Dungeons and raids that have quests, by AreaID: { name, raid, then UiMapID, x, y of each entrance }.\nQCG.Dungeons={\n")
    for a in sorted({r["inst"] for r in quests.values() if r["inst"] and not r["flags"] & FL_UNAVAILABLE}):
        doors = [c for z, x, y in dungeons[a]["doors"] if area_map.get(z) for c in (area_map[z], x, y)]
        f.write(f"[{a}]={lua([dungeons[a]['name'], a in RAIDS] + doors)},\n")
    f.write("}\n")

# ---------------------------------------------------------------- flight masters
FLIGHT_MASTER = 8  # npcFlags bit in Classic Era
DRUID_ONLY = {11798, 11800}  # Nighthaven's, for druids only
with open(os.path.join(REPO, "Data", "Flights.lua"), "w", encoding="utf-8") as f:
    f.write(HDR)
    f.write("-- Flight masters: { UiMapID, x, y, name, factions they serve (A, H or AH) }.\nQCG.Flights={\n")
    for nid in sorted(npcs, key=int):
        n = npcs[nid]
        if not (n.get("npcFlags") or 0) & FLIGHT_MASTER or int(nid) in DRUID_ONLY or not n.get("friendlyToFaction"):
            continue
        for zone, pts in (n.get("spawns") or {}).items():
            if area_map.get(int(zone)) and pts:
                f.write(lua([area_map[int(zone)], pts[0][0], pts[0][1], n["name"], n["friendlyToFaction"]]) + ",\n")
    f.write("}\n")

AUCTIONEER = 4096
with open(os.path.join(REPO, "Data", "Flights.lua"), "a", encoding="utf-8") as f:
    f.write("-- Auctioneers, the same way.\nQCG.Auctions={\n")
    for nid in sorted(npcs, key=int):
        n = npcs[nid]
        if not (n.get("npcFlags") or 0) & AUCTIONEER or not n["name"].startswith("Auctioneer") and n.get("subName") != "Auctioneer":
            continue
        for zone, pts in (n.get("spawns") or {}).items():
            if area_map.get(int(zone)) and pts:
                f.write(lua([area_map[int(zone)], pts[0][0], pts[0][1], n["name"], n.get("friendlyToFaction") or "AH"]) + ",\n")
    f.write("}\n")

# ---------------------------------------------------------------- objective areas
# Where each objective mob or object spawns, as map squares: GRID x GRID per map (2% of the map a
# side, about 20-80 yards). The guide uses them to tell whether objectives really overlap a stop.
GRID = 50
CELL_CHARS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"


def cells_by_map(ent):
    out = collections.defaultdict(set)
    sp = ent.get("spawns") or {}
    for zone, pts in sp.items():
        m = area_map.get(int(zone))
        if not m:
            continue
        for p in pts:
            if isinstance(p, list) and len(p) >= 2 and p[0] is not None and p[1] is not None and p[0] >= 0 and p[1] >= 0:
                gx, gy = min(GRID - 1, int(p[0] / (100 / GRID))), min(GRID - 1, int(p[1] / (100 / GRID)))
                out[m].add(gx * GRID + gy)
    return {m: "".join(CELL_CHARS[c // 64] + CELL_CHARS[c % 64] for c in sorted(cs)) for m, cs in out.items()}


obj_npcs, obj_objs = set(), set()
for r in quests.values():
    obj_npcs |= {n for n, _ in r["obj_kill"]}
    obj_objs |= {o for o, _ in r["obj_obj"]}
    for i, _ in r["obj_item"]:
        it = items.get(str(i)) or {}
        obj_npcs |= set(ids(it.get("npcDrops"))[:6])
        obj_objs |= set(ids(it.get("objectDrops"))[:6])
with open(os.path.join(REPO, "Data", "Areas.lua"), "w", encoding="utf-8") as f:
    f.write(HDR)
    f.write(f"-- Map squares where objective NPCs (n) and objects (o) spawn: per UiMapID, a string of two-character\n"
            f"-- square numbers (x * {GRID} + y, in base 64 over QCG.AreaChars).\n")
    f.write(f"QCG.AreaGrid={GRID}\nQCG.AreaChars=\"{CELL_CHARS}\"\nQCG.Areas={{n={{\n")
    for nid in sorted(obj_npcs):
        c = cells_by_map(npcs.get(str(nid)) or {})
        if c:
            f.write(f"[{nid}]={lua(c)},\n")
    f.write("},o={\n")
    for oid in sorted(obj_objs):
        c = cells_by_map(objs.get(str(oid)) or {})
        if c:
            f.write(f"[{oid}]={lua(c)},\n")
    f.write("}}\n")

# ---------------------------------------------------------------- rares
# Every rare: where it spawns and walks, and what it drops. RareScanner knows more (where players saw
# them, the chance of each drop, how long they take to come back), but its data may not be passed on:
# that goes in a file of its own, which is in .gitignore. The addon works without it.
RARE_ELITE, RARE = 2, 4  # rank


def thinned(points, apart):
    """The points without those close to one already kept, in percent of the map."""
    kept = []
    for x, y in points:
        if x >= 0 and y >= 0 and all(abs(x - a) >= apart or abs(y - b) >= apart for a, b in kept):
            kept.append((round(x, 1), round(y, 1)))
    return kept


def flat(points):
    return [c for p in points for c in p]


def outdoor(by_zone):
    out = collections.defaultdict(list)
    for zone, pts in (by_zone or {}).items():
        if area_map.get(int(zone)):
            out[area_map[int(zone)]] += [p[:2] for p in pts if len(p) >= 2 and p[0] is not None and p[1] is not None]
    return out


def straightened(path, off=0.15):
    """A path without the points that are on the way anyway, within `off` percent of the map."""
    if len(path) < 3:
        return path
    (ax, ay), (bx, by) = path[0], path[-1]
    length = math.hypot(bx - ax, by - ay)
    far, at = max((abs((x - ax) * (by - ay) - (y - ay) * (bx - ax)) / length if length else math.hypot(x - ax, y - ay), i)
                  for i, (x, y) in enumerate(path[1:-1], 1))
    if far <= off:
        return [path[0], path[-1]]
    return straightened(path[:at + 1], off)[:-1] + straightened(path[at:], off)


rares_path = os.path.join(SRC, "rares.json")
seen_rares = json.load(open(rares_path, encoding="utf-8")) if os.path.exists(rares_path) else {}
drops = collections.defaultdict(list)
for iid, it in items.items():
    for n in ids(it.get("npcDrops")):
        drops[n].append(int(iid))
rare_out, rare_more = {}, {}
for nid in sorted(npcs, key=int):
    n = npcs[nid]
    if n.get("rank") not in (RARE, RARE_ELITE) or "DNT" in n["name"]:
        continue
    places = outdoor(n.get("spawns"))
    for m, pts in outdoor({z: [p for path in paths for p in path] for z, paths in (n.get("waypoints") or {}).items()}).items():
        places[m] += pts
    places = {m: flat(thinned(pts, 1.5)) for m, pts in places.items()}
    paths = collections.defaultdict(list)
    for zone, walks in (n.get("waypoints") or {}).items():
        for m, pts in ((m, outdoor({zone: walk})[m]) for walk in walks for m in outdoor({zone: walk})):
            if len(pts) > 1:
                paths[m].append(flat((round(x, 1), round(y, 1)) for x, y in straightened([tuple(p) for p in pts])))
    more = seen_rares.get(nid)
    level = n.get("maxLevel") or 0
    if not 0 < level < 100:
        level = more and more.get("level") or 0
    react = n.get("friendlyToFaction")
    if react == "AH" and not (more and len(more["friendly"]) == 2):
        react = None  # QuestieDB has wild animals down as friendly to both sides
    rare_out[int(nid)] = {"name": n["name"], "level": level, "elite": n["rank"] == RARE_ELITE or None,
                          "react": react, "places": {m: p for m, p in places.items() if p},
                          "drops": sorted(drops[int(nid)]), "paths": dict(paths)}
    if more:
        if places and more["seen"]:  # players also saw it where it was led away to
            more["seen"] = {m: pts for m, pts in more["seen"].items() if int(m) in places}
        rare_more[int(nid)] = {"places": {int(m): flat(thinned(pts, 1.5)) for m, pts in (more["seen"] or {}).items()} if more["seen"] else {},
                               "loot": " ".join(f"{i}:{c}" for i, c in sorted((more["loot"] or {}).items(), key=lambda e: (-e[1], int(e[0])))) if more["loot"] else None,
                               "min": more.get("min"), "max": more.get("max")}
report["Rare with no known place"] = [f"{i} {r['name']}" for i, r in rare_out.items()
                                      if not r["places"] and not rare_more.get(i, {}).get("places")]
report["Rare with no known loot"] = [f"{i} {r['name']}" for i, r in rare_out.items()
                                     if not r["drops"] and not rare_more.get(i, {}).get("loot")]
for fname, var, data, fields, about in (
    ("Rares.lua", "Rares", rare_out, ["name", "level", "elite", "react", "places", "drops", "paths"],
     "-- Rare mobs. places: { [UiMapID] = { x, y, ... } } where it spawns and walks. drops: item IDs.\n"
     "-- paths: { [UiMapID] = { { x, y, ... }, ... } } the ways it patrols.\n"),
    ("RaresSeen.lua", "RaresSeen", rare_more, ["places", "loot", "min", "max"],
     "-- From RareScanner (all rights reserved): not to be passed on, so it isn't in the repository.\n"
     "-- places: where players saw it. loot: \"item:chance in %\", the likeliest first. min, max: seconds until it is back.\n"),
):
    with open(os.path.join(REPO, "Data", fname), "w", encoding="utf-8") as f:
        f.write(HDR if var == "Rares" else HDR.split("\n")[0] + "\nlocal _, QCG = ...\n")
        f.write(about + f"QCG.{var}Fields={{" + ",".join(f"{n}={i + 1}" for i, n in enumerate(fields)) + "}\n")
        f.write(f"QCG.{var}={{\n")
        for i, r in data.items():
            f.write(f"[{i}]={row(r, fields)},\n")
        f.write("}\n")

# ---------------------------------------------------------------- places to discover
# What uncovers each zone's map. The levels say how dangerous a place is for each side: that of the mobs
# (and the other side's guards) round it, so the guide leaves it for later when they are too high.
NEAR_X, NEAR_Y = 4, 6  # percent of the map: a zone's map is half as wide again as it is high
explore_path = os.path.join(SRC, "explore.json")
explore = json.load(open(explore_path, encoding="utf-8")) if os.path.exists(explore_path) else {}
CAPITALS = {"A": {1519, 1537, 1657}, "H": {1637, 1638, 1497}}  # whose city it is
GUARDS = 55
hostile = {"A": collections.defaultdict(list), "H": collections.defaultdict(list)}
friends = {"A": collections.defaultdict(list), "H": collections.defaultdict(list)}
for nid, n in npcs.items():
    if n.get("rank") in (RARE, RARE_ELITE) or not 1 < (n.get("minLevel") or 0) < 100:
        continue
    for m, pts in outdoor(n.get("spawns")).items():
        for side in "AH":
            of = friends if side in (n.get("friendlyToFaction") or "") else hostile
            of[side][m] += [(x, y, n["minLevel"]) for x, y in pts]


def plain(name):
    return re.sub(r"[^a-z0-9]", "", name.lower())


def danger(side, m, p):
    if CAPITALS["H" if side == "A" else "A"] & set(p["areas"]):
        return GUARDS
    near, mates = (sorted(lvl for a, b, lvl in of[side][m] if abs(a - p["x"]) <= NEAR_X and abs(b - p["y"]) <= NEAR_Y)
                   for of in (hostile, friends))
    return near[len(near) * 3 // 4] if len(near) > len(mates) else 0  # else one of its own towns


# ExplorersMap has pieces of map Forever Explorer leaves out. It only knows the middle of each, which can be
# up a mountain, so the place to go is where the person or mob nearest to the middle stands. A piece with
# nobody in it is left out: nothing says that you can get there.
pieces_path = os.path.join(SRC, "explorersmap.json")
pieces = json.load(open(pieces_path, encoding="utf-8")) if os.path.exists(pieces_path) else {}
SAME = 8  # pixels of map art: two builds of the map can differ a little
for m, z in sorted(pieces.items(), key=lambda e: int(e[0])):
    have = explore.setdefault(m, {"places": []})["places"]
    known, added = {plain(p["name"]) for p in have}, []
    for p in z["places"]:
        if plain(p["name"]) in known or any(abs((q["ox"] or 0) - p["ox"]) <= SAME and abs((q["oy"] or 0) - p["oy"]) <= SAME for q in have):
            continue
        near = min((((x - p["x"]) ** 2 * 2.25 + (y - p["y"]) ** 2, x, y) for of in (hostile, friends) for side in "AH"
                    for x, y, _ in of[side][int(m)] if abs(x - p["x"]) <= p["w"] / 2 and abs(y - p["y"]) <= p["h"] / 2), default=None)
        if near or p.get("exact"):
            x, y = (p["x"], p["y"]) if p.get("exact") else near[1:]
            added.append({"name": p["name"], "x": x, "y": y, "areas": [], "files": [], "ox": p["ox"], "oy": p["oy"]})
        print(f"{'added' if near else 'nobody there'}: {p['name']} ({m})")
    have += added
    explore[m]["maps"] = [n for n in z["maps"] if str(n) != m]

places_out = {}
for m, z in sorted(explore.items(), key=lambda e: int(e[0])):
    places_out[int(m)] = [{"name": p["name"], "x": round(p["x"], 1), "y": round(p["y"], 1), "areas": p["areas"], "files": p["files"],
                           "ox": p["ox"], "oy": p["oy"], "lvlA": danger("A", int(m), p),
                           "lvlH": danger("H", int(m), p)} for p in z["places"]]
with open(os.path.join(REPO, "Data", "Explore.lua"), "w", encoding="utf-8") as f:
    fields = ["name", "x", "y", "areas", "files", "ox", "oy", "lvlA", "lvlH"]
    f.write("-- GENERATED by tools/build_db.py. Do not edit.\n"
            "-- Places and map pieces from OpenMap (MIT, (c) 2026 OpenMap contributors), by way of Forever Explorer and ExplorersMap.\n"
            "local _, QCG = ...\n"
            "-- What uncovers each map, by UiMapID. areas: AreaIDs. files, ox, oy: the piece of map art it uncovers.\n"
            "-- lvlA, lvlH: the level of what is hostile round it to the Alliance and the Horde.\n"
            "-- ExploreAlso: other maps of the same zone, which the game may use for it.\n")
    f.write("QCG.ExploreAlso={" + ",".join(f"[{m}]={{{','.join(map(str, z['maps']))}}}" for m, z in explore.items() if z.get("maps")) + "}\n")
    f.write("QCG.ExploreFields={" + ",".join(f"{n}={i + 1}" for i, n in enumerate(fields)) + "}\nQCG.Explore={\n")
    for m, places in places_out.items():
        f.write(f"[{m}]={{" + ",\n".join(row(p, fields) for p in places) + "},\n")
    f.write("}\n")

# ---------------------------------------------------------------- report
os.makedirs(os.path.join(REPO, "docs"), exist_ok=True)
fc = collections.Counter()
for r in quests.values():
    for bit, n in ((FL_DUNGEON, "dungeon"), (FL_RAID, "raid"), (FL_CLASS, "class"), (FL_PROFESSION, "profession"),
                   (FL_SEASONAL, "seasonal"), (FL_REPEATABLE, "repeatable"), (FL_PVP, "PvP"), (FL_UNAVAILABLE, "unavailable"),
                   (FL_FOREVER_NEW, "Forever-only"), (FL_BREADCRUMB, "breadcrumb"), (FL_NOT_IN_QUESTIE, "not in QuestieDB")):
        if r["flags"] & bit:
            fc[n] += 1
cov = collections.Counter()
for r in quests.values():
    if r["flags"] & FL_UNAVAILABLE:
        continue
    cov["available quests"] += 1
    cov["with a starter"] += bool(r["st_npc"] or r["st_obj"] or r["st_item"])
    cov["with a turn-in"] += bool(r["en_npc"] or r["en_obj"])
    cov["with item rewards"] += bool(r["rew_fixed"] or r["rew_choice"])
    cov["with reward data from Wowhead"] += bool(r["src"] & 8)
    cov["with quest items"] += bool(r["qitems"])
with open(os.path.join(REPO, "docs", "data-report.md"), "w", encoding="utf-8") as f:
    f.write("# Quest database build report\n\nGenerated by `tools/build_db.py`.\n\n")
    f.write(f"Quests in the database: **{len(quests)}**. NPCs: {len(npc_out)}. Objects: {len(obj_out)}. Items: {len(item_out)}. "
            f"Rares: {len(rare_out)}. Places to discover: {sum(len(p) for p in places_out.values())}.\n\n")
    f.write("## Quests seen in each source\n\n| Source | Quests |\n|---|---|\n")
    for n, v in contrib.most_common():
        f.write(f"| {n} | {v} |\n")
    f.write("\n## Coverage of available quests\n\n| | Quests |\n|---|---|\n")
    for n, v in cov.items():
        f.write(f"| {n} | {v} |\n")
    f.write("\n## Tags\n\n| Tag | Quests |\n|---|---|\n")
    for n, v in fc.most_common():
        f.write(f"| {n} | {v} |\n")
    f.write("\n## Known gaps\n\n"
            "- XP comes from Wowhead's quest lists (5,587 quests) and, for what they leave out, from Classic Era's own data.\n"
            "- Wowhead rewards were read from its quest lists; about 830 quests were not reached before Wowhead started throttling. Their rewards come from QuestieDB or ATT, where fixed and choice rewards are not told apart.\n"
            "- QuestieDB's faction, race and class specific corrections (applied in game by QuestieDB) are not folded in yet.\n"
            "- Quests with no name in any source are left out (listed below).\n")
    f.write("\n## Disagreements and gaps\n\nEach list shows at most 200 entries; the counts are complete.\n")
    for n, v in sorted(report.items()):
        f.write(f"\n### {n} ({len(v)})\n\n")
        for x in v[:200]:
            f.write(f"- {x}\n")
print("quests", len(quests), "npcs", len(npc_out), "objects", len(obj_out), "items", len(item_out))
print({k: len(v) for k, v in report.items()})
