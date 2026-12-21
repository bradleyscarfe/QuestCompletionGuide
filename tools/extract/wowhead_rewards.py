"""Turn the compact Wowhead reward lists into wowhead.json for build_db.py.

Input files hold `quest:item,itemxcount,...;quest:...` as produced in the browser
(see wowhead.js): one file for fixed rewards, one for choice rewards.
Usage: python3 -I wowhead_rewards.py fixed.txt choices.txt out.json
"""
import json, sys

def parse(path):
    out = {}
    for row in open(path, encoding="utf-8").read().strip().split(";"):
        if not row:
            continue
        q, items = row.split(":")
        lst = []
        for it in items.split(","):
            i, _, c = it.partition("x")
            lst.append([int(i), int(c or 1)])
        out[q] = lst
    return out

fixed, choice = parse(sys.argv[1]), parse(sys.argv[2])
wh = {}
for q in set(fixed) | set(choice):
    wh[q] = {"itemrewards": fixed.get(q, []), "itemchoices": choice.get(q, [])}
json.dump(wh, open(sys.argv[3], "w"))
print("quests with Wowhead rewards", len(wh))
