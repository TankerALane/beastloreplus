-- Pure-logic tests for Beast Lore Plus. Run from the repo root:  luajit tests/run_tests.lua
-- Stubs just enough of the WoW API to load the addon files' top level.

local failures, passes = 0, 0
local function check(cond, label)
    if cond then passes = passes + 1 else failures = failures + 1 print("FAIL: " .. label) end
end

-- WoW API stubs ------------------------------------------------------------
local stubFrame = setmetatable({}, { __index = function() return function() end end })
CreateFrame = function() return stubFrame end
C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
UnitClass = function() return "Hunter", "HUNTER" end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
time = os.time
date = os.date
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}
C_Timer = { After = function() end }

local BLP = {}
local function load(path)
    local chunk = assert(loadfile(path))
    chunk("BeastLorePlus", BLP)
end
load("Core.lua")
load("Data/Abilities.lua")
load("Data/Beasts.lua")
load("Data/Lore.lua")
load("Data/Families.lua")
load("Community.lua")
BLP.BuildIndexes()
BLP.isHunter = true
BLP.db = { community = { reports = {}, tames = {} }, showUnknown = true }
BLP.char = { known = {}, scanned = false }
BeastLorePlusCharDB = BLP.char

-- Version -----------------------------------------------------------------
check(BLP.version == "dev", "unsubstituted @project-version@ becomes dev")

-- GUIDs -------------------------------------------------------------------
check(BLP.NpcIdFromGUID("Creature-0-6825-1-57-3127-C230CEB5A4") == 3127, "creature GUID")
check(BLP.NpcIdFromGUID("Vehicle-0-6825-1-57-3127-C230CEB5A4") == 3127, "vehicle GUID")
check(BLP.NpcIdFromGUID("Player-1234-0ABCDEF") == nil, "player GUID ignored")
check(BLP.NpcIdFromGUID("Pet-0-6825-1-57-3127-0102030405") == nil, "pet GUID is not a creature")
check(BLP.NpcIdFromPetGUID("Pet-0-6825-1-57-3127-0102030405") == 3127, "pet GUID npc id")
check(BLP.NpcIdFromGUID(nil) == nil and BLP.NpcIdFromGUID(42) == nil, "junk GUIDs")

-- Data integrity ----------------------------------------------------------
local nBeasts, nAbilities = 0, 0
for key, ab in pairs(BLP.Abilities) do
    nAbilities = nAbilities + 1
    check(type(ab.name) == "string", key .. " has a name")
    for rank, r in pairs(ab.ranks) do
        check(type(r.spellIds) == "table", key .. " rank " .. rank .. " spellIds")
    end
end
for npcId, b in pairs(BLP.Beasts) do
    nBeasts = nBeasts + 1
    check(type(npcId) == "number" and npcId > 0, "npc id numeric")
    check(type(b.name) == "string" and type(b.zones) == "table", "beast " .. npcId .. " fields")
    check(b.conf == "confirmed" or b.conf == "unverified" or b.conf == "conflict", "beast " .. npcId .. " conf")
    for _, t in ipairs(b.teaches) do
        local ab = BLP.Abilities[t.ability]
        check(ab and ab.ranks[t.rank] ~= nil, ("beast %d teaches known %s %s"):format(npcId, tostring(t.ability), tostring(t.rank)))
    end
end
check(nAbilities > 0 and nBeasts > 0, "data loaded")

-- Ranks go up with level: no shipped beast teaching rank N is below every rank N-1 teacher.
do
    local byAb = {}
    for npcId, b in pairs(BLP.Beasts) do
        for _, t in ipairs(b.teaches) do
            byAb[t.ability] = byAb[t.ability] or {}
            local list = byAb[t.ability][t.rank] or {}
            byAb[t.ability][t.rank] = list
            list[#list + 1] = b
        end
    end
    for ability, ranks in pairs(byAb) do
        local ref
        for rank = 1, 20 do
            local list = ranks[rank]
            if list then
                local lowest
                for _, b in ipairs(list) do
                    local hi = b.maxLevel or b.minLevel
                    if ref and hi then
                        check(hi >= ref, ("%s rank %d: %s (level %d) is not below every rank %d teacher (%d)"):format(
                            ability, rank, b.name, hi, rank - 1, ref))
                    end
                    if b.minLevel and (not lowest or b.minLevel < lowest) then lowest = b.minLevel end
                end
                if lowest then ref = lowest end
            end
        end
    end
end

-- Spell resolution ---------------------------------------------------------
local k, r = BLP.ResolveSpell(17255)
check(k == "bite" and r == 2, "Bite rank 2 by spell id (17255)")
k, r = BLP.ResolveSpell(nil, "Bite", "Rank 5")
check(k == "bite" and r == 5, "Bite by name + Rank 5")
k, r = BLP.ResolveSpell(nil, "Claw III", nil)
check(k == "claw" and r == 3, "Claw III roman numeral")
check(BLP.ResolveSpell(nil, "Fireball", "Rank 1") == nil, "non-pet spell unresolved")
k, r = BLP.ResolveSpell(1265043, "Tendon Rip (Rank 1)", nil)
check(k == "tendon_rip" and r == 1, "Forever learn link 'Tendon Rip (Rank 1)' with hunter-side id")
k, r = BLP.ResolveSpell(nil, "Bite (Rank 6)", nil)
check(k == "bite" and r == 6, "'Bite (Rank 6)'")
check(BLP.ResolveSpell(nil, "Fireball (Rank 2)", nil) == nil, "non-pet '(Rank N)' unresolved")

-- Status ----------------------------------------------------------------------
check(BLP.Status("bite", 3) == "unknown", "unscanned is unknown")
BLP.char.scanned = true
BLP.char.known.bite = 3
check(BLP.Status("bite", 2) == "known", "lower taught rank is known")
check(BLP.Status("bite", 3) == "known", "same rank is known")
check(BLP.Status("bite", 4) == "upgrade", "higher taught rank is upgrade")
check(BLP.Status("claw", 1) == "missing", "unlearned is missing")
-- Ranks one by one: a higher rank does not teach the lower ones.
BLP.char.ranks, BLP.char.verified = { bite = { [1] = true, [3] = true } }, {}
check(BLP.Status("bite", 2) == "known", "lower rank stays green until Beast Training lists the ability")
BLP.char.verified.bite = true
check(BLP.Status("bite", 2) == "lower", "checked in Beast Training: missing lower rank is yellow")
check(BLP.Status("bite", 1) == "known", "checked: lower rank you have is green")
check(BLP.AddKnownRank("bite", 2) and BLP.Status("bite", 2) == "known", "learning the lower rank turns it green")
check(not BLP.AddKnownRank("bite", 2), "adding a known rank again is no change")
check(BLP.AddKnownRank("bite", 5) and BLP.char.known.bite == 5 and BLP.Status("bite", 4) == "lower",
    "learning a higher rank raises the top rank; skipped ranks are yellow")
BLP.char.known.bite, BLP.char.ranks, BLP.char.verified = 3, {}, {}
BLP.isHunter = false
check(BLP.Status("bite", 1) == nil, "non-hunter has no status")
BLP.isHunter = true

-- Codec -----------------------------------------------------------------------
local C = BLP.Community
local teaches = { { ability = "claw", rank = 2 }, { ability = "bite", rank = 1 } }
local sig = C.Signature(teaches)
check(sig == "bite:1,claw:2", "signature sorted")
check(C.Signature({}) == "-", "empty signature")
local msg = C.Encode(3127, "71037", "1.0.0", sig, "Venomtail Scorpid")
check(msg == "B1|3127|71037|1.0.0|bite:1,claw:2|Venomtail Scorpid", "encode")
local rep = C.Decode(msg, BLP.Abilities)
check(rep and rep.npcId == 3127 and rep.sig == sig and #rep.teaches == 2, "decode round trip")
check(C.Decode("B1|3127|71037|1.0.0|-|", BLP.Abilities).sig == "-", "decode teaches-nothing")
local junk = {
    "B2|3127|71037|1.0.0|bite:1|x",          -- unknown version
    "B1|abc|71037|1.0.0|bite:1|x",           -- bad npc
    "B1|3127|71037|1.0.0|bite:99|x",         -- rank out of range
    "B1|3127|71037|1.0.0|fireball:1|x",      -- unknown ability
    "B1|3127|71037|1.0.0|claw:2,bite:1|x",   -- not canonical order
    "B1|3127|71037|1.0.0|bite:1,bite:2|x",   -- duplicate ability
    "B1|3127|71037|1.0.0|growl:1|x",         -- trainer-only ability
    "B1|3127|7a|1.0.0|bite:1|x",             -- bad build
    "B1|3127|71037|1.0.0|bite:1|" .. ("x"):rep(300),
    "hello", "", "B1|||||",
}
for i, j in ipairs(junk) do check(C.Decode(j, BLP.Abilities) == nil, "junk rejected #" .. i) end
check(C.Decode(nil, BLP.Abilities) == nil, "nil rejected")

-- Trust rules ---------------------------------------------------------------------
local gapNpc = 999001 -- not in bundled data
BLP.db.community.reports = {}
local store = BLP.db.community.reports
C.AddReport(store, gapNpc, "bite:1", "A-Realm", "Test Wolf", 1)
C.AddReport(store, gapNpc, "bite:1", "A-Realm", "Test Wolf", 2) -- same sender twice
local t1, s1, n1 = C.GetGapReport(gapNpc)
check(s1 == "pending" and n1 == 1, "one sender is pending 1/3")
C.AddReport(store, gapNpc, "bite:1", "B-Realm", nil, 3)
C.AddReport(store, gapNpc, "claw:1", "X-Realm", nil, 3) -- disagreeing report
local _, s2, n2 = C.GetGapReport(gapNpc)
check(s2 == "pending" and n2 == 2, "two senders is pending 2/3")
C.AddReport(store, gapNpc, "bite:1", "C-Realm", nil, 4)
local t3, s3, n3 = C.GetGapReport(gapNpc)
check(s3 == "community" and n3 == 3 and t3[1].ability == "bite", "three senders confirm the gap")
-- Bundled data always wins
local someNpc, someBeast = next(BLP.Beasts)
for i = 1, 5 do C.AddReport(store, someNpc, "-", "S" .. i, nil, 10) end
local bt, bs = BLP.GetTeaches(someNpc)
check(bs == "bundled" and bt == someBeast.teaches, "community never overrides bundled data")
local conflicts = C.Conflicts()
local found = false
for _, c in ipairs(conflicts) do if c.npcId == someNpc and c.sig == "-" then found = true end end
check(found or C.Signature(someBeast.teaches) == "-", "disagreeing report stored as conflict")
-- "Teaches nothing" needs 2 different hunters before the hint goes away
local noneNpc = 999002
check(C.NothingConfirmations(noneNpc) == 0, "no 'nothing' reports yet")
C.AddReport(store, noneNpc, "-", "A-Realm", "Plain Beast", 20)
C.AddReport(store, noneNpc, "-", "A-Realm", "Plain Beast", 21)
check(C.NothingConfirmations(noneNpc) == 1, "same hunter twice counts once")
C.AddReport(store, noneNpc, "-", "B-Realm", nil, 22)
check(C.NothingConfirmations(noneNpc) == 2, "two hunters confirm 'nothing'")
local selfNpc = 999003
C.AddReport(store, selfNpc, "-", "A-Realm", nil, 23)
table.insert(BLP.db.community.tames, { npcId = selfNpc, sig = "-", manual = true })
check(C.NothingConfirmations(selfNpc) == 2, "your own (manual) tame counts as one of the two")
-- Export: agreeing reports for unverified bundled beasts are listed
GetBuildInfo = function() return "1.60.1", "71037", "", 16001 end
local unv
for npcId, b in pairs(BLP.Beasts) do if b.conf == "unverified" then unv = npcId break end end
for i = 1, 3 do C.AddReport(store, unv, C.Signature(BLP.Beasts[unv].teaches), "H" .. i, nil, 30) end
local text = C.ExportText()
check(text:find("confirm unverified bundled data", 1, true) ~= nil, "export has the confirmations section")
check(text:find("| " .. unv .. " |", 1, true) ~= nil and text:find("(ready to add)", 1, true) ~= nil,
    "agreeing report from 3 hunters is listed as ready to add")
-- Finder filters: level 27 hunter, Claw, "Can learn now" on, "Already learned" off
UnitLevel = function() return 27 end
load("Finder.lua")
BLP.db.finder = {}
local FT = BLP.Finder._test
FT.build()
FT.state.ability = "claw"
FT.state.show = { learnable = true, learned = false, later = false }
local rows, count, rankCounts = FT.collect()
local claw4, claw5 = 0, 0
for _, row in ipairs(rows) do
    if not row.header and not row.spacer then
        check((row.beast.minLevel or 0) <= 27, "Can learn now hides beasts above level 27 (" .. row.beast.name .. ")")
        if row.rank == 4 then claw4 = claw4 + 1 end
        if row.rank == 5 then claw5 = claw5 + 1 end
    end
end
check(claw4 >= 2, "Claw 4 keeps the beasts you can tame at 27 (got " .. claw4 .. ")")
check(claw5 == 0 and (rankCounts[5] or 0) == 0, "Claw 5 (lowest beast 34) hidden at 27")
check(count > 0, "some Claw results at 27")
FT.state.show = { learnable = true, learned = true, later = true }
local _, all = FT.collect()
check(all > count, "unticking Can learn now shows more")

-- Pet family filter
check(BLP.FamilyCanLearn("Wolf", "bite") and BLP.FamilyCanLearn("Wolf", "furious_howl"), "wolf learns Bite and Furious Howl")
check(not BLP.FamilyCanLearn("Wolf", "claw") and not BLP.FamilyCanLearn("Wolf", "dive"), "wolf cannot learn Claw or Dive")
check(BLP.FamilyCanLearn("Bat", "cower") and BLP.FamilyCanLearn("Bat", "growl"), "every family: Cower and trainer abilities")
check(not BLP.FamilyCanLearn("Bat", "bite"), "Bat Bite (one source) is not listed")
check(BLP.FamilyCanLearn(nil, "claw") and BLP.FamilyCanLearn("Core Hound", "claw"), "any or unknown family: no filter")
for fam, keys in pairs(BLP.Families) do
    local bc, dd = false, false
    for _, k in ipairs(keys) do
        check(BLP.Abilities[k] ~= nil, fam .. " ability " .. k .. " exists")
        if k == "bite" or k == "claw" then bc = true end
        if k == "dash" or k == "dive" then dd = true end
    end
    check(bc or fam == "Bat", fam .. " learns Bite or Claw")
    check(dd, fam .. " learns Dash or Dive")
end
FT.state.ability, FT.state.family = nil, "Wolf"
local wolfRows = FT.collect()
local wolfOk, wolfAny = true, 0
for _, row in ipairs(wolfRows) do
    if not row.header and not row.spacer then
        wolfAny = wolfAny + 1
        if not BLP.FamilyCanLearn("Wolf", row.ability) then wolfOk = false end
    end
end
check(wolfAny > 0 and wolfOk, "Wolf filter shows only abilities a wolf can learn")
UnitCreatureFamily = function(unit) return unit == "pet" and "Crab" or nil end
FT.state.family = "pet"
local crabRows = FT.collect()
local sawPinch = false
for _, row in ipairs(crabRows) do if row.ability == "pinch" then sawPinch = true end end
check(sawPinch, "My pet follows the pet you have out (Crab: Pinch)")
UnitCreatureFamily, FT.state.family = nil, nil
local clawFams = BLP.FamiliesFor("claw")
check(type(clawFams) == "table" and table.concat(clawFams, ",") == "Bear,Bird of Prey,Carrion Bird,Cat,Crab,Raptor,Scorpid",
    "Claw learned by (" .. (type(clawFams) == "table" and table.concat(clawFams, ",") or tostring(clawFams)) .. ")")
check(BLP.FamiliesFor("cower") == "all" and BLP.FamiliesFor("growl") == "all", "Cower and trainer abilities: every family")
check(#BLP.FamiliesFor("lava_breath") == 0, "Lava Breath: no family confirmed")
-- Nearest-first sort: player in The Barrens (Kalimdor); Eastern Kingdoms zones sort last.
do
    local KALIMDOR = { ["The Barrens"] = { 0, 0 }, ["Durotar"] = { 300, 0 }, ["Ashenvale"] = { 0, 600 },
        ["Mulgore"] = { -300, 100 }, ["Stonetalon Mountains"] = { -200, 500 }, ["Darkshore"] = { 0, 1200 },
        ["Teldrassil"] = { 0, 1500 }, ["Thousand Needles"] = { 0, -700 }, ["Dustwallow Marsh"] = { 300, -500 } }
    local maps, byId, id = {}, {}, 100
    for name, xy in pairs(KALIMDOR) do id = id + 1 maps[#maps + 1] = { mapID = id, name = name, mapType = 3 } byId[id] = { 1, xy } end
    for _, name in ipairs({ "Silverpine Forest", "Elwynn Forest", "Dun Morogh", "Tirisfal Glades", "Westfall",
                            "Loch Modan", "Redridge Mountains", "Duskwood", "Wetlands", "Hillsbrad Foothills" }) do
        id = id + 1 maps[#maps + 1] = { mapID = id, name = name, mapType = 3 } byId[id] = { 0, { 0, 0 } }
    end
    local barrens
    for _, m in ipairs(maps) do if m.name == "The Barrens" then barrens = m.mapID end end
    Enum = { UIMapType = { Zone = 3 } }
    CreateVector2D = function(x, y) return { x = x, y = y } end
    C_Map = {
        GetBestMapForUnit = function() return barrens end,
        GetMapInfo = function(m) return { mapID = m, parentMapID = (m == 1 and 0 or 1) } end,
        GetMapChildrenInfo = function() return maps end,
        GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end,
        GetWorldPosFromMapPos = function(m) local e = byId[m] if not e then return nil end return e[1], { x = e[2][1], y = e[2][2] } end,
    }
    FT.state.ability, FT.state.rank, FT.state.search = "bite", 3, ""
    FT.state.show = { learnable = true, learned = true, later = true }
    FT.state.sortKey, FT.state.asc = "zone", true
    local sorted = FT.collect()
    local seenEK, order = false, true
    for _, row in ipairs(sorted) do
        if not row.header and not row.spacer then
            local ek = byId[0] == nil and false
            local z = row.beast.zones and row.beast.zones[1]
            local kal = z and KALIMDOR[z] ~= nil
            if not kal and z and z ~= "" then
                for _, m in ipairs(maps) do if m.name == z and byId[m.mapID][1] == 0 then ek = true end end
            end
            if ek then seenEK = true elseif kal and seenEK then order = false end
        end
    end
    check(order, "nearest sort: Kalimdor beasts before Eastern Kingdoms beasts when in The Barrens")
    local firstZone
    for _, row in ipairs(sorted) do if not row.header and not row.spacer then firstZone = row.beast.zones[1] break end end
    check(firstZone ~= "Silverpine Forest", "nearest sort: first Bite 3 beast is not in Silverpine (" .. tostring(firstZone) .. ")")
    C_Map, CreateVector2D = nil, nil
end
-- Tooltip: details without casting Beast Lore (off by default)
do
    load("BeastLore.lua")
    local function mockTip(name, texts)
        local tip = { lines = {} }
        local function add(text, r, g, b)
            local fs = { text = text, c = { r or 1, g or 1, b or 1 } }
            function fs.GetText() return fs.text end
            function fs.GetTextColor() return fs.c[1], fs.c[2], fs.c[3] end
            tip.lines[#tip.lines + 1] = fs
            _G[name .. "TextLeft" .. #tip.lines] = fs
        end
        for _, t in ipairs(texts) do add(t) end
        function tip.GetName() return name end
        function tip.GetUnit() return texts[1], "mouseover" end
        function tip.NumLines() return #tip.lines end
        function tip.AddLine(_, text, r, g, b) add(text, r, g, b) end
        function tip.AddDoubleLine(_, text, right) add(text) tip.lines[#tip.lines].right = right end
        function tip.IsShown() return false end
        function tip.Show() end
        local function plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        function tip.has(text)
            for _, fs in ipairs(tip.lines) do if plain(fs.text) == text then return true end end
            return false
        end
        function tip.color(text)
            for _, fs in ipairs(tip.lines) do if plain(fs.text) == text then return fs.c, fs.text end end
        end
        return tip
    end
    local guid = "Creature-0-1-1-1-3255-00000001"  -- Sunscale Screecher, in the database
    BLP.db.lore, BLP.db.loreFamily = {}, {}
    local families = { ["Sunscale Screecher"] = "Tallstrider", ["Mottled Screecher"] = "Tallstrider" }
    UnitCreatureFamily = function() return nil end
    local function hoverAs(beastName) UnitCreatureFamily = function() return families[beastName] end end

    local plain = mockTip("TipA", { "Sunscale Screecher", "Level 13" })
    BLP.Lore.Process(plain, nil, guid, true)
    check(not plain.has("Pet Abilities"), "default: nothing shown without casting Beast Lore")

    local lored = mockTip("TipB", { "Sunscale Screecher", "Level 13", "Tameable", "Specialization: Cunning", "Diet: Meat" })
    hoverAs("Sunscale Screecher")
    BLP.Lore.Process(lored, nil, guid, true)
    local fam = BLP.db.loreFamily.Tallstrider
    check(fam and #fam.lines == 2 and fam.lines[1][1] == "Specialization: Cunning", "family Specialization / Diet remembered")
    check(lored.has("Pet Abilities"), "Beast Lore tooltip gets the section")
    local cached = BLP.db.lore[3255]
    check(cached and cached.tameable and #cached.lines == 3, "Beast Lore lines remembered")

    BLP.db.alwaysShow = true
    local hover = mockTip("TipC", { "Sunscale Screecher", "Level 13" })
    BLP.Lore.Process(hover, nil, guid, true)
    check(hover.has("Diet: Meat") and hover.has("Specialization: Cunning") and hover.has("Pet Abilities"),
        "toggle on: remembered Beast Lore lines and abilities shown on mouseover")

    local unseen = mockTip("TipD", { "Forest Spider", "Level 5" })
    hoverAs("Forest Spider")
    BLP.Lore.Process(unseen, nil, "Creature-0-1-1-1-30-00000002", true)
    check(unseen.has("Tameable") and unseen.has("Pet Abilities") and not unseen.has("Diet: Meat"),
        "toggle on: database beast never lored shows Tameable (no family seen)")

    local kin = mockTip("TipF", { "Mottled Screecher", "Level 16" })
    hoverAs("Mottled Screecher")
    BLP.Lore.Process(kin, nil, "Creature-0-1-1-1-1021-00000004", true)
    check(kin.has("Specialization: Cunning") and kin.has("Diet: Meat") and kin.has("Pet Abilities"),
        "toggle on: never-lored beast of a lored family shows the family's Specialization and Diet")
    check(BLP.Community.ExportText():find("| Tallstrider | Specialization: Cunning; Diet: Meat | 3255 |", 1, true),
        "export lists Beast Lore by family")
    local gold, raw = kin.color("Diet: Meat")
    check(gold and gold[1] == 1 and gold[2] == 0.82 and gold[3] == 0, "Specialization / Diet label in Blizzard yellow")
    check(raw == "Diet: |cffffffffMeat|r", "Specialization / Diet value in white (" .. tostring(raw) .. ")")

    -- Bundled lines (Data/Lore.lua): a beast never lored on this account.
    BLP.LoreData = { families = { Crocolisk = { "Specialization: Default", "Diet: Fish" } },
                     beasts = { [1417] = { tameable = true, lines = { "Specialization: Default", "Diet: Meat" } },
                                [3239] = { tameable = false } } }
    UnitCreatureFamily = function() return nil end
    local bundledTip = mockTip("TipH", { "Young Wetlands Crocolisk", "Level 25" })
    BLP.Lore.Process(bundledTip, nil, "Creature-0-1-1-1-1417-00000006", true)
    check(bundledTip.has("Tameable") and bundledTip.has("Diet: Meat"), "bundled Beast Lore lines for an NPC")
    UnitCreatureFamily = function() return "Crocolisk" end
    local famTip = mockTip("TipI", { "Some Crocolisk", "Level 30" })
    BLP.Lore.Process(famTip, nil, "Creature-0-1-1-1-1150-00000007", true)
    check(famTip.has("Diet: Fish"), "bundled family lines for a database beast")
    local noTame = mockTip("TipJ", { "Thunderhead", "Level 22" })
    BLP.Lore.Process(noTame, nil, "Creature-0-1-1-1-3239-00000008", true)
    check(noTame.has("Cannot Be Tamed") and not noTame.has("Pet Abilities"), "bundled untameable beast says so")

    -- Shared lines: shown once 2 different hunters agree.
    local C = BLP.Community
    local msg = C.EncodeLore(2000, "Wind Serpent", { "Specialization: Default", "Diet: Fish, Cheese, Bread" })
    check(msg == "L1|2000|Wind Serpent|Specialization: Default|Diet: Fish, Cheese, Bread", "lore message encodes")
    local rep = C.DecodeLore(msg)
    check(rep and rep.npcId == 2000 and rep.family == "Wind Serpent" and #rep.lines == 2, "lore message decodes")
    check(C.DecodeLore("L1|2000|Wind Serpent|Hacked: yes") == nil, "lore lines other than Specialization / Diet rejected")
    check(C.DecodeLore("B1|1|2|3|bite:1|x") == nil and C.Decode(msg, BLP.Abilities) == nil, "message types do not mix")
    check(C.EncodeLore(2000, "Wind Serpent", {}) == nil, "nothing to share without lines")
    BLP.db.community.lore, BLP.db.community.npcFamily = {}, {}
    C.AddLoreReport(rep, "A-Realm", 1)
    check(C.SharedLore("Wind Serpent") == nil, "one shared report is not enough")
    C.AddLoreReport(rep, "B-Realm", 2)
    local shared = C.SharedLore("Wind Serpent")
    check(shared and shared[2] == "Diet: Fish, Cheese, Bread", "two agreeing hunters: shared lines used")
    check(C.SharedNpcFamily(2000) == "Wind Serpent", "shared NPC family")
    UnitCreatureFamily = function() return nil end
    local sharedTip = mockTip("TipK", { "Unknown Serpent", "Level 40" })
    BLP.Lore.Process(sharedTip, nil, "Creature-0-1-1-1-2000-00000009", true)
    check(sharedTip.has("Tameable") and sharedTip.has("Diet: Fish, Cheese, Bread"), "shared lines shown on mouseover")
    check(C.ExportText():find("#### Beast Lore by beast", 1, true) and C.ExportText():find("| 3255 | Sunscale Screecher |", 1, true),
        "export lists Beast Lore by beast")
    BLP.LoreData = { families = {}, beasts = {} }

    -- No flicker: with complete tooltip data the lines are added in the same call (not a frame later).
    BLP.db.alwaysShow = true
    local now = mockTip("TipL", { "Forest Spider", "Level 5" })
    BLP.Lore.Process(now, { lines = { { leftText = "Forest Spider" }, { leftText = "Level 5" } } },
        "Creature-0-1-1-1-30-00000010", false)
    check(now.has("Pet Abilities"), "details added immediately when the tooltip data is complete")
    local loreComing = mockTip("TipM", { "Forest Spider", "Level 5" })
    BLP.Lore.Process(loreComing, { lines = { { leftText = "Forest Spider" }, { leftText = "Tameable" } } },
        "Creature-0-1-1-1-30-00000011", false)
    check(not loreComing.has("Pet Abilities"), "waits when the game's Beast Lore lines are still to be drawn")

    -- Hidden beasts (instances): list the zone's beasts from the database instead.
    local wc = BLP.Lore.ZoneBeasts("Wailing Caverns")
    check(#wc >= 1, "Wailing Caverns beasts listed (" .. #wc .. ")")
    for i = 2, #wc do check((wc[i - 1].beast.minLevel or 0) <= (wc[i].beast.minLevel or 0), "zone list sorted by level") end
    local printed = {}
    local realAdd = DEFAULT_CHAT_FRAME.AddMessage
    DEFAULT_CHAT_FRAME.AddMessage = function(_, m) printed[#printed + 1] = m end
    BLP.Lore.PrintZoneBeasts("Wailing Caverns")
    DEFAULT_CHAT_FRAME.AddMessage = realAdd
    check(#printed == #wc + 1 and printed[1]:find("Wailing Caverns", 1, true), "zone list printed with a header")

    -- Family remembered per NPC: hovering again works even when the game gives no family.
    UnitCreatureFamily = function() return nil end
    local again = mockTip("TipG", { "Mottled Screecher", "Level 16" })
    BLP.Lore.Process(again, nil, "Creature-0-1-1-1-1021-00000005", true)
    check(again.has("Diet: Meat"), "family remembered per NPC when the game gives none")
    UnitCreatureFamily = nil

    local other = mockTip("TipE", { "Defias Thug", "Level 9" })
    BLP.Lore.Process(other, nil, "Creature-0-1-1-1-38-00000003", true)
    check(#other.lines == 2, "toggle on: unknown NPCs get nothing")
    BLP.db.alwaysShow = false

    -- Other classes: details on mouseover (they cannot cast Beast Lore), with one of your hunters' dots
    local savage = BLP.AbilityName("savage_rend") .. " " .. BLP.L.RANK:format(1)
    local realChar = BeastLorePlusCharDB
    BLP.isHunter = false
    BeastLorePlusCharDB = { known = {} }
    BLP.db.hunters = nil
    check(BLP.Tracked() == nil and BLP.Status("bite", 1) == nil, "non-hunter, no hunter on the account: no status")
    local alt = mockTip("TipH", { "Sunscale Screecher", "Level 13" })
    BLP.Lore.Process(alt, nil, guid, true)
    check(alt.has("Pet Abilities") and alt.has(BLP.L.NO_HUNTER), "non-hunter: shown on mouseover without the toggle")
    check(alt.has(savage), "non-hunter without a hunter: abilities listed without dots")

    BLP.db.hunters = {
        ["Tarahawk-Realm"] = { name = "Tarahawk", realm = "Realm", lastSeen = 200, level = 30,
                               char = { scanned = true, known = { savage_rend = 1 }, ranks = {}, verified = {} } },
        ["Oldhunt-Realm"] = { name = "Oldhunt", realm = "Realm", lastSeen = 100, level = 12,
                              char = { scanned = true, known = {}, ranks = {}, verified = {} } },
        ["Broken"] = { name = "Broken" }, -- no char table: ignored
    }
    check(#BLP.Hunters() == 2, "hunters without training data are ignored")
    check(select(2, BLP.Tracked()) == "Tarahawk" and BLP.Status("savage_rend", 1) == "known",
        "non-hunter: dots for the most recently played hunter")
    check(BLP.StatusText("known") == "Tarahawk knows this rank", "status text names the hunter")
    check(BLP.TrackedLevel() == 30, "the hunter's level is used for 'can learn now'")
    BLP.db.viewHunter = "Oldhunt-Realm"
    check(select(2, BLP.Tracked()) == "Oldhunt" and BLP.Status("savage_rend", 1) == "missing", "the picked hunter wins")
    BLP.db.viewHunter = "Gone-Realm"
    check(select(2, BLP.Tracked()) == "Tarahawk", "a pick that no longer exists falls back to the most recent hunter")
    BLP.db.viewHunter = nil
    local alt2 = mockTip("TipI", { "Sunscale Screecher", "Level 13" })
    BLP.Lore.Process(alt2, nil, guid, true)
    local header
    for _, fs in ipairs(alt2.lines) do if fs.text == "Pet Abilities" then header = fs end end
    check(header and header.right == "for Tarahawk", "the section says whose dots they are")
    check(not alt2.has(BLP.L.NO_HUNTER) and not alt2.has(savage), "with a hunter: dots, no 'log in on a hunter' line")

    -- Off switches
    BeastLorePlusCharDB.off = true
    local offTip = mockTip("TipJ", { "Sunscale Screecher", "Level 13" })
    BLP.Lore.Process(offTip, nil, guid, true)
    check(not BLP.Active() and #offTip.lines == 2, "off on this character: nothing added")
    BeastLorePlusCharDB.off = nil
    BLP.db.otherClasses = false
    local allOff = mockTip("TipK", { "Sunscale Screecher", "Level 13" })
    BLP.Lore.Process(allOff, nil, guid, true)
    check(not BLP.Active() and #allOff.lines == 2, "non-hunters off account-wide: nothing added")
    BLP.isHunter = true
    BeastLorePlusCharDB = realChar
    check(BLP.Active(), "hunters stay on when non-hunters are off")
    check(BLP.Tracked() == realChar and select(2, BLP.Tracked()) == nil, "a hunter shows its own training")
    BLP.db.otherClasses = nil

    -- A hunter registers itself so its other characters can show its training
    UnitName = function() return "Me" end
    GetRealmName = function() return "Realm" end
    local realLevel = UnitLevel
    UnitLevel = function() return 42 end
    BLP.RegisterHunter()
    local me = BLP.db.hunters["Me-Realm"]
    check(me and me.char == BLP.char and me.level == 42 and me.name == "Me", "hunter registered account-wide")
    BLP.db.hunters = nil
    UnitName, GetRealmName, UnitLevel = nil, nil, realLevel
end
-- Map pins: account-wide, shown only on maps they are inside
do
    load("Pins.lua")
    local P = BLP.Pins
    -- world rectangles: { continent, x0, y0, width, height, name }
    local MAPS = {
        [1414] = { 1, 0, 0, 1000, 1000, "Kalimdor" },
        [1413] = { 1, 400, 400, 200, 200, "The Barrens" },
        [1440] = { 1, 300, 100, 200, 200, "Ashenvale" },
        [1415] = { 0, 0, 0, 1000, 1000, "Eastern Kingdoms" },
    }
    CreateVector2D = function(x, y) return { x = x, y = y } end
    C_Map = {
        GetMapInfo = function(id) return MAPS[id] and { mapID = id, name = MAPS[id][6] } end,
        GetWorldPosFromMapPos = function(id, v)
            local m = MAPS[id]
            if not m then return nil end
            return m[1], { x = m[2] + v.x * m[4], y = m[3] + v.y * m[5] }
        end,
        GetMapPosFromWorldPos = function(cont, pos, id)
            local m = MAPS[id]
            if not m or m[1] ~= cont then return nil end
            return id, { x = (pos.x - m[2]) / m[4], y = (pos.y - m[3]) / m[5] }
        end,
        GetMapInfoAtPosition = function(id, x, y)
            if id ~= 1414 then return { mapID = id } end
            local wx, wy = x * 1000, y * 1000
            for zid, m in pairs(MAPS) do
                if zid ~= 1414 and m[1] == 1 and wx >= m[2] and wx <= m[2] + m[4] and wy >= m[3] and wy <= m[3] + m[5] then
                    return { mapID = zid }
                end
            end
            return { mapID = id }
        end,
    }
    BLP.db.pins, BLP.db.nextPinId = {}, nil
    local wolf = P.Add("Rare wolf", 1413, 0.5, 0.5)
    check(wolf and wolf.id == 1 and wolf.zone == "The Barrens" and wolf.label == "Rare wolf", "pin added with label and zone")
    local kx, ky = P.PositionOn(wolf, 1414)
    check(kx == 0.5 and ky == 0.5, "Barrens pin is on the Kalimdor map at the right spot")
    check(P.PositionOn(wolf, 1413) == 0.5, "pin on its own map")
    check(P.PositionOn(wolf, 1440) == nil, "Barrens pin is not on the Ashenvale map")
    check(P.PositionOn(wolf, 1415) == nil, "Barrens pin is not on Eastern Kingdoms")
    check(#P.VisibleOn(1414) == 1 and #P.VisibleOn(1413) == 1 and #P.VisibleOn(1440) == 0 and #P.VisibleOn(1415) == 0,
        "legend lists pins only on maps they are inside")
    local fromContinent = P.Add("", 1414, 0.35, 0.15) -- clicked on the Kalimdor map, inside Ashenvale
    check(fromContinent and fromContinent.mapID == 1440 and fromContinent.zone == "Ashenvale"
        and math.abs(fromContinent.x - 0.25) < 1e-6 and math.abs(fromContinent.y - 0.25) < 1e-6,
        "a pin put on a continent is stored on the zone it falls in")
    check(fromContinent.label == "Pin 2", "a pin without a label gets a default one")
    local listed = P.VisibleOn(1414)
    check(#listed == 2 and listed[1].pin.label == "Pin 2", "legend sorted by label")
    local colored = P.Add("|cffff0000Red|r spot", 1413, 0.1, 0.1)
    check(colored and colored.label == "Red spot", "color codes stripped from labels")
    check(P.Rename(wolf.id, "Loque'nahak?") and P.Get(wolf.id).label == "Loque'nahak?", "pin renamed")
    check(not P.Rename(wolf.id, "   "), "empty rename refused")
    check(P.Remove(colored.id) and P.Get(colored.id) == nil and #P.List() == 2, "pin deleted")
    local bad, why = P.Add("x", 1413, 1.5, 0.2)
    check(bad == nil and type(why) == "string", "a position outside the map is refused")
    check(P.Add("x", nil, nil, nil) == nil, "no position (hidden in instances) is refused")
    check(P.Describe(wolf):find("The Barrens 50.0, 50.0", 1, true), "pin described with zone and coordinates")
    BLP.db.pins, BLP.db.nextPinId = nil, nil
    C_Map, CreateVector2D = nil, nil
end

-- Learn message without a rank: take the rank the pet knows
do
    load("Training.lua")
    ERR_LEARN_SPELL_S = "You have learned a new spell: %s."
    BLP.char.known.lightning_breath = nil
    local realRead = BLP.Community.ReadPetAbilities
    BLP.Community.ReadPetAbilities = function() return { { ability = "lightning_breath", rank = 2 } }, {} end
    BLP.Training.OnSystemMessage("You have learned a new spell: |cff71d5ff|Hspell:25013:0|h[Lightning Breath]|h|r.")
    check(BLP.char.known.lightning_breath == 2, "unranked learn message uses the pet's rank (" ..
        tostring(BLP.char.known.lightning_breath) .. ")")
    check(BLP.SpellIndex[25013] and BLP.SpellIndex[25013].rank == 2, "hunter spell ID cached with the pet's rank")
    BLP.Community.ReadPetAbilities = function() return nil end
    BLP.char.known.cower = nil
    BLP.Training.OnSystemMessage("You have learned a new spell: |cff71d5ff|Hspell:1747:0|h[Cower]|h|r.")
    check(BLP.char.known.cower == 1, "unranked learn message with no pet out: Rank 1")
    check(BLP.SpellIndex[1747] == nil, "assumed rank is not cached")
    BLP.Training.OnSystemMessage("You have learned a new spell: |cff71d5ff|Hspell:1748:0|h[Cower (Rank 2)]|h|r.")
    check(BLP.char.known.cower == 2, "ranked learn message")
    BLP.Community.ReadPetAbilities = realRead
end

-- Caps
local capStore = {}
for i = 1, 450 do C.AddReport(capStore, i, "bite:1", "S", nil, i) end
local count = 0
for _ in pairs(capStore) do count = count + 1 end
check(count <= 400, "NPC cap holds (" .. count .. ")")
check(capStore[1] == nil and capStore[450] ~= nil, "oldest NPC dropped first")
local sigStore = {}
for i = 1, 8 do C.AddReport(sigStore, 1, "bite:" .. math.min(i, 8), "S" .. i, nil, i) end
local sigs = 0
for _ in pairs(sigStore[1].sigs) do sigs = sigs + 1 end
check(sigs <= 4, "signature cap holds")
local senderStore = {}
for i = 1, 30 do C.AddReport(senderStore, 1, "bite:1", "S" .. i, nil, i) end
check(C.SenderCount(senderStore[1].sigs["bite:1"]) <= 10, "sender cap holds")

-- Ability Finder legend (format arguments match, with and without a named hunter)
do
    local okA, a = pcall(BLP.Finder.LegendText, {}, nil)
    check(okA and type(a) == "string" and a:find("open Beast Training", 1, true) ~= nil, "Finder legend builds")
    local okB, b = pcall(BLP.Finder.LegendText, {}, "Tarahawk")
    check(okB and type(b) == "string" and b:find("Tarahawk", 1, true) ~= nil, "Finder legend names the hunter")
    check(BLP.Finder.LegendText(nil) == BLP.L.NO_HUNTER, "Finder legend without a hunter")
end

print(("%d passed, %d failed (%d abilities, %d beasts)"):format(passes, failures, nAbilities, nBeasts))
os.exit(failures == 0 and 0 or 1)
