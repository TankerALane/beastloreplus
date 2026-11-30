"""Bundle the Beast Lore lines (Specialization, Diet) seen in game into Data/Lore.lua.

Usage (from the repo root):
  python tools/import_lore.py "<WoW>/_forever_/WTF/Account/<ACCOUNT>/SavedVariables/BeastLorePlus.lua" [...]
      Reads BeastLorePlusDB from each saved variables file, merges what it saw into
      tools/data/ingame_lore.json, and regenerates Data/Lore.lua.
  python tools/import_lore.py
      Regenerates Data/Lore.lua from tools/data/ingame_lore.json only.
  python tools/import_lore.py --check
      Fails if Data/Lore.lua is out of date with tools/data/ingame_lore.json (used by CI).

Only lines read from the game are bundled (Beast Lore casts, and the family of tamed pets), so
everything here counts as confirmed in game. Newer values replace older ones.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JSON_PATH = os.path.join(ROOT, "tools", "data", "ingame_lore.json")
LUA_PATH = os.path.join(ROOT, "Data", "Lore.lua")

FAMILY_LINE = re.compile(r"^(specialization|diet):", re.I)
TAMEABLE_TEXT = "tameable"
NOT_TAMEABLE_TEXT = "cannot be tamed"


# --- A small reader for WoW SavedVariables (Lua table constructors) --------------------------
class LuaReader:
    def __init__(self, text):
        self.s = text
        self.i = 0

    def ws(self):
        s = self.s
        while self.i < len(s):
            c = s[self.i]
            if c in " \t\r\n,;":
                self.i += 1
            elif s.startswith("--", self.i):
                j = s.find("\n", self.i)
                self.i = len(s) if j < 0 else j + 1
            else:
                break

    def value(self):
        self.ws()
        s, c = self.s, self.s[self.i]
        if c == "{":
            return self.table()
        if c == '"':
            return self.string()
        m = re.compile(r"-?\d+(\.\d+)?([eE][-+]?\d+)?").match(s, self.i)
        if m and m.group(0):
            self.i = m.end()
            t = m.group(0)
            return float(t) if any(ch in t for ch in ".eE") else int(t)
        for word, val in (("true", True), ("false", False), ("nil", None)):
            if s.startswith(word, self.i):
                self.i += len(word)
                return val
        raise ValueError("unexpected %r at %d" % (s[self.i:self.i + 20], self.i))

    def string(self):
        s = self.s
        self.i += 1
        out = []
        while s[self.i] != '"':
            c = s[self.i]
            if c == "\\":
                n = s[self.i + 1]
                if n.isdigit():
                    m = re.compile(r"\d{1,3}").match(s, self.i + 1)
                    out.append(chr(int(m.group(0))))
                    self.i = m.end()
                    continue
                out.append({"n": "\n", "t": "\t", "r": "\r"}.get(n, n))
                self.i += 2
            else:
                out.append(c)
                self.i += 1
        self.i += 1
        return "".join(out)

    def table(self):
        self.i += 1
        result, n = {}, 1
        while True:
            self.ws()
            if self.s[self.i] == "}":
                self.i += 1
                return result
            if self.s[self.i] == "[":
                self.i += 1
                key = self.value()
                self.ws()
                assert self.s[self.i] == "]"
                self.i += 1
                self.ws()
                assert self.s[self.i] == "="
                self.i += 1
                result[key] = self.value()
            else:
                m = re.compile(r"([A-Za-z_]\w*)\s*=").match(self.s, self.i)
                if m:
                    self.i = m.end()
                    result[m.group(1)] = self.value()
                else:
                    result[n] = self.value()
                    n += 1


def read_saved(path):
    text = open(path, encoding="utf-8", errors="replace").read()
    m = re.search(r"^BeastLorePlusDB\s*=\s*", text, re.M)
    if not m:
        return {}
    r = LuaReader(text)
    r.i = m.end()
    return r.value() or {}


def as_list(t):
    if isinstance(t, list):
        return t
    if isinstance(t, dict):
        return [t[k] for k in sorted(k for k in t if isinstance(k, int))]
    return []


def line_texts(lines):
    out = []
    for line in as_list(lines):
        text = as_list(line)[0] if as_list(line) else None
        if isinstance(text, str) and text.strip():
            out.append(text.strip())
    return out


# --- Merge ------------------------------------------------------------------------------------
def load_json():
    if os.path.exists(JSON_PATH):
        return json.load(open(JSON_PATH, encoding="utf-8"))
    return {"families": {}, "beasts": {}}


def merge(data, db):
    families, beasts = data.setdefault("families", {}), data.setdefault("beasts", {})
    changed = 0
    npc_family = {int(k): v for k, v in (db.get("npcFamily") or {}).items() if isinstance(v, str)}
    for tame in as_list((db.get("community") or {}).get("tames")):
        if isinstance(tame, dict) and tame.get("npcId") and isinstance(tame.get("family"), str):
            npc_family[int(tame["npcId"])] = tame["family"]
    for family, entry in (db.get("loreFamily") or {}).items():
        lines = [t for t in line_texts((entry or {}).get("lines")) if FAMILY_LINE.match(t)]
        if isinstance(family, str) and lines and families.get(family) != lines:
            families[family] = lines
            changed += 1
    for npc, entry in (db.get("lore") or {}).items():
        texts = line_texts((entry or {}).get("lines"))
        lows = [t.lower() for t in texts]
        if TAMEABLE_TEXT in lows:
            tameable = True
        elif NOT_TAMEABLE_TEXT in lows:
            tameable = False
        else:
            continue
        rec = {"tameable": tameable, "lines": [t for t in texts if FAMILY_LINE.match(t)]}
        name = (entry or {}).get("name")
        if isinstance(name, str) and name:
            rec["name"] = name
        family = npc_family.get(int(npc))
        if family:
            rec["family"] = family
        key = str(int(npc))
        old = beasts.get(key, {})
        for k in ("name", "family"):  # keep what an older import knew
            if k not in rec and k in old:
                rec[k] = old[k]
        if old != rec:
            beasts[key] = rec
            changed += 1
    for npc, family in npc_family.items():
        key = str(npc)
        if key in beasts and beasts[key].get("family") != family:
            beasts[key]["family"] = family
            changed += 1
        elif key not in beasts:
            beasts[key] = {"tameable": True, "lines": [], "family": family}
            changed += 1
    return changed + merge_shared(data, db)


def best_sig(entry):
    """The value most players agreed on in a shared report ({sigs = {value = {senders}}})."""
    sigs = (entry or {}).get("sigs") or {}
    ranked = sorted(sigs.items(), key=lambda kv: -len((kv[1] or {}).get("senders") or {}))
    if not ranked or (len(ranked) > 1 and len(ranked[0][1].get("senders") or {}) == len(ranked[1][1].get("senders") or {})):
        return None  # nothing, or a tie between different values
    return ranked[0][0]


def merge_shared(data, db):
    """Fill gaps with Beast Lore lines other players shared over the addon channel.
    Only tameable beasts are shared, and the player's own lines always win."""
    families, beasts = data["families"], data["beasts"]
    com = db.get("community") or {}
    changed = 0
    for key, entry in (com.get("npcFamily") or {}).items():
        family = best_sig(entry)
        rec = beasts.setdefault(str(int(key)), {"tameable": True, "lines": []})
        if isinstance(family, str) and not rec.get("family"):
            rec["family"] = family
            changed += 1
    for key, entry in (com.get("lore") or {}).items():
        sig = best_sig(entry)
        if not isinstance(key, str) or not isinstance(sig, str):
            continue
        lines = [t.strip() for t in sig.split("\n") if FAMILY_LINE.match(t.strip())]
        if not lines:
            continue
        if key.startswith("#"):
            rec = beasts.setdefault(str(int(key[1:])), {"tameable": True, "lines": []})
            if rec.get("tameable") and not rec.get("lines"):
                rec["lines"] = lines
                changed += 1
        elif key not in families:
            families[key] = lines
            changed += 1
    return changed


# --- Tames (tools/data/ingame_tames.json) -----------------------------------------------------
TAMES_PATH = os.path.join(ROOT, "tools", "data", "ingame_tames.json")
BEASTS_LUA = os.path.join(ROOT, "Data", "Beasts.lua")


def shipped_beasts():
    """npcId -> (English name, first zone) from the generated Data/Beasts.lua."""
    out = {}
    if os.path.exists(BEASTS_LUA):
        for m in re.finditer(r'\[(\d+)\] = \{ name = "([^"]*)"[^\n]*?zones = \{ "([^"]*)"', open(BEASTS_LUA, encoding="utf-8").read()):
            out[int(m.group(1))] = (m.group(2), m.group(3))
    return out


def sig_teaches(sig):
    if sig == "-":
        return []
    out = []
    for part in sig.split(","):
        ability, _, rank = part.partition(":")
        if not re.match(r"^[a-z_]+$", ability) or not rank.isdigit():
            return None
        out.append({"ability": ability, "rank": int(rank)})
    return out


def import_tames(dbs):
    """Add tames from the saved files to ingame_tames.json: the player's own tames (not manual
    captures) and tames other players shared over the addon channel. Beasts already listed are
    left alone; a disagreement with them is printed for review."""
    import datetime
    doc = json.load(open(TAMES_PATH, encoding="utf-8"))
    have = {}
    for t in doc["tames"]:
        have.setdefault(t["npcId"], set()).add(",".join("%s:%d" % (x["ability"], x["rank"]) for x in sorted(t["teaches"], key=lambda x: x["ability"])) or "-")
    names = shipped_beasts()
    found = {}  # npcId -> {sig, name, level, zone, time, by}
    for db in dbs:
        com = db.get("community") or {}
        for t in as_list(com.get("tames")):
            if isinstance(t, dict) and t.get("npcId") and not t.get("manual") and isinstance(t.get("sig"), str):
                found.setdefault(int(t["npcId"]), {"sig": t["sig"], "name": t.get("name"), "level": t.get("level"),
                                                  "zone": t.get("zone"), "time": t.get("time"),
                                                  "by": "addon user (own tame), client %s" % t.get("build", "?")})
        for npc, entry in (com.get("reports") or {}).items():
            sig = best_sig(entry)
            if isinstance(sig, str) and int(npc) not in found:
                found[int(npc)] = {"sig": sig, "name": entry.get("name"), "time": entry.get("last"),
                                   "by": "shared by another addon user"}
    added = 0
    for npc, f in sorted(found.items()):
        teaches = sig_teaches(f["sig"])
        if teaches is None:
            continue
        norm = ",".join("%s:%d" % (x["ability"], x["rank"]) for x in sorted(teaches, key=lambda x: x["ability"])) or "-"
        if npc in have:
            if norm not in have[npc]:
                print("review: NPC %d %s tamed with %s, ingame_tames.json has %s" % (npc, f["name"], norm, sorted(have[npc])))
            continue
        name, zone = names.get(npc, (f["name"], None))
        row = {"npcId": npc, "name": name}
        if f.get("level"):
            row["level"] = f["level"]
        if f.get("zone") or zone:
            row["zone"] = f.get("zone") or zone
        row["teaches"] = teaches
        if f.get("time"):
            row["date"] = datetime.datetime.fromtimestamp(f["time"], datetime.timezone.utc).strftime("%Y-%m-%d")
        row["by"] = f["by"]
        doc["tames"].append(row)
        have[npc] = {norm}
        added += 1
        print("tame added: NPC %d %s: %s" % (npc, name, norm))
    if added:
        text = json.dumps(doc, indent=2, ensure_ascii=False)
        # keep one tame per line, like the hand-written file
        text = re.sub(r"\{\n\s+\"npcId\"[\s\S]*?\n    \}", lambda m: json.dumps(json.loads(m.group(0)), ensure_ascii=False), text)
        with open(TAMES_PATH, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text + "\n")
    return added


# --- Lua output ---------------------------------------------------------------------------------
def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def render(data):
    out = [
        "-- GENERATED by tools/import_lore.py from tools/data/ingame_lore.json.",
        "-- Beast Lore lines seen in game; do not edit by hand.",
        "",
        "local _, BLP = ...",
        "BLP.LoreData = {",
        "  -- creature family -> Specialization / Diet lines",
        "  families = {",
    ]
    for family in sorted(data.get("families", {})):
        lines = ", ".join(lua_str(t) for t in data["families"][family])
        out.append("    [%s] = { %s }," % (lua_str(family), lines))
    out.append("  },")
    out.append("  -- npcId -> { tameable, family, lines }")
    out.append("  beasts = {")
    beasts = data.get("beasts", {})
    for key in sorted(beasts, key=int):
        b = beasts[key]
        parts = ["tameable = %s" % ("true" if b.get("tameable") else "false")]
        if b.get("family"):
            parts.append("family = %s" % lua_str(b["family"]))
        if b.get("lines"):
            parts.append("lines = { %s }" % ", ".join(lua_str(t) for t in b["lines"]))
        comment = ("  -- " + b["name"]) if b.get("name") else ""
        out.append("    [%d] = { %s },%s" % (int(key), ", ".join(parts), comment))
    out.append("  },")
    out.append("}")
    return "\n".join(out) + "\n"


def main(argv):
    check = "--check" in argv
    paths = [a for a in argv if not a.startswith("--")]
    data = load_json()
    if paths and not check:
        total = 0
        dbs = [read_saved(p) for p in paths]
        for db in dbs:
            total += merge(data, db)
        tames = import_tames(dbs)
        if tames:
            print("added %d tame(s) to tools/data/ingame_tames.json: run python tools/build_data.py" % tames)
        os.makedirs(os.path.dirname(JSON_PATH), exist_ok=True)
        with open(JSON_PATH, "w", encoding="utf-8", newline="\n") as f:
            json.dump(data, f, indent=2, sort_keys=True)
            f.write("\n")
        print("imported %d change(s): %d families, %d beasts" % (
            total, len(data.get("families", {})), len(data.get("beasts", {}))))
    lua = render(data)
    if check:
        current = open(LUA_PATH, encoding="utf-8").read() if os.path.exists(LUA_PATH) else ""
        if current != lua:
            print("Data/Lore.lua is out of date: run python tools/import_lore.py")
            return 1
        print("Data/Lore.lua is up to date")
        return 0
    with open(LUA_PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write(lua)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
