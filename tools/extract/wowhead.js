// Collect Wowhead Forever quest list rows (rewards, money, XP, side, Forever status).
// Wowhead blocks scripted HTTP clients, so run this in a browser tab on
// https://www.wowhead.com/forever/ (paste into the console). It reads the
// same list pages a visitor sees, one category at a time, and leaves the rows
// in window.__whq (quest id -> row). Save them as wowhead.json for build_db.py:
//   copy(JSON.stringify(window.__whq))
//
// A list page shows at most 1000 rows, and an unknown category falls back to
// the full (capped) list, so capped results are ignored and the categories are
// walked per zone or quest sort. Pass the zone/sort ids from QuestieDB as CATS.
async function collectForeverQuests(CATS, workers = 5) {
  window.__whq = window.__whq || {};
  async function rows(u) {
    const t = await (await fetch(u)).text();
    const i = t.indexOf("template: 'quest'");
    if (i < 0) return [];
    const s = t.slice(i);
    const j = s.indexOf('data:[');
    const end = s.indexOf('}]});');
    try { return JSON.parse(s.slice(j + 5, end + 2)); } catch (e) { return []; }
  }
  const jobs = [];
  for (const top of [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) jobs.push(String(top));
  for (const top of [0, 1]) for (const z of CATS) if (z > 0) jobs.push(top + '.' + z);
  for (const top of [8, 10]) for (const z of CATS) if (z <= 0) jobs.push(top + '.' + z);
  async function worker() {
    while (jobs.length) {
      const j = jobs.shift();
      const r = await rows('/forever/quests=' + j);
      if (r.length < 1000) r.forEach(x => { window.__whq[x.id] = x; });
    }
  }
  await Promise.all(Array.from({ length: workers }, worker));
  return Object.keys(window.__whq).length;
}

// Quests still missing after the lists: read each quest page's g_quests row.
async function collectQuestPages(ids) {
  for (const id of ids) {
    const t = await (await fetch('/forever/quest=' + id)).text();
    const m = t.match(new RegExp('g_quests\\[' + id + '\\], (\\{[^\\n]*\\})\\);'));
    if (m) { try { window.__whq[id] = Object.assign({ fromPage: true }, JSON.parse(m[1])); } catch (e) {} }
  }
}
