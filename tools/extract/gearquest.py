"""Pull the dungeon-quest list from GearQuestForever's generated data."""
import re, json, sys
src = open(sys.argv[1], encoding="utf-8").read()
blk = src.split("fill(GQ.Data.instanceQuest, {", 1)[1].split("})", 1)[0]
ids = [int(x) for x in re.findall(r"\d+", blk)]
json.dump({"instanceQuest": {str(i): True for i in ids}}, open(sys.argv[2], "w"))
print("instance quests", len(ids))
