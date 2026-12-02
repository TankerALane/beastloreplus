-- Beast Lore Plus: your own map pins, saved account-wide, with labels.
--
-- Add one with /blp pin <label> where you stand, or Alt+click the world map. Pins show on the world
-- map as a gold marker with their label, and a legend lists the pins that are inside the map you are
-- looking at (a pin in The Barrens shows on Kalimdor and The Barrens, not on Ashenvale or Eastern
-- Kingdoms). Click a pin or its legend row to set the game's map pin (and a TomTom arrow);
-- right-click to rename or delete it.
--
-- BLP.db.pins = { { id, label, mapID, x, y, zone, created }, ... }  (x, y: 0-1 on mapID)
local _, BLP = ...

local Pins = {}
BLP.Pins = Pins

local MAX_PINS = 200
local MAX_LABEL = 40
local GOLD = BLP.COLORS.gold

local function db()
    local d = BLP.db
    if not d then return nil end
    if type(d.pins) ~= "table" then d.pins = {} end
    return d
end

function Pins.MapsAvailable()
    return C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and C_Map.GetMapInfo
        and CreateVector2D and true or false
end

local function mapName(mapID)
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    return ok and type(info) == "table" and BLP.Plain(info.name) or nil
end

local function cleanLabel(label)
    label = type(label) == "string" and label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "")
        :gsub("^%s+", ""):gsub("%s+$", "") or ""
    if #label > MAX_LABEL then label = label:sub(1, MAX_LABEL) end
    return label
end

local function worldPos(mapID, x, y)
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    cont = ok and BLP.Plain(cont) or nil
    if cont and type(pos) == "table" and pos.x and pos.y then return cont, pos end
    return nil
end

-- Where a pin is on another map (x, y 0-1), or nil when it is not inside that map: a different
-- continent, or outside the map's area. On its own map it is always where it was put.
function Pins.PositionOn(pin, mapID)
    if not (pin and mapID) then return nil end
    if pin.mapID == mapID then return pin.x, pin.y end
    if not Pins.MapsAvailable() then return nil end
    local cont, pos = worldPos(pin.mapID, pin.x, pin.y)
    if not cont then return nil end
    local viewCont = worldPos(mapID, 0.5, 0.5)
    if viewCont and viewCont ~= cont then return nil end
    local ok, _, mp = pcall(C_Map.GetMapPosFromWorldPos, cont, pos, mapID)
    if not ok or type(mp) ~= "table" then return nil end
    local x, y = BLP.Plain(mp.x), BLP.Plain(mp.y)
    if type(x) ~= "number" or type(y) ~= "number" or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

-- Pins inside a map, sorted by label: { { pin, x, y }, ... }
function Pins.VisibleOn(mapID)
    local out = {}
    for _, pin in ipairs(Pins.List()) do
        local x, y = Pins.PositionOn(pin, mapID)
        if x then out[#out + 1] = { pin = pin, x = x, y = y } end
    end
    table.sort(out, function(a, b)
        local la, lb = a.pin.label:lower(), b.pin.label:lower()
        if la ~= lb then return la < lb end
        return a.pin.id < b.pin.id
    end)
    return out
end

function Pins.List()
    local d = db()
    return d and d.pins or {}
end

function Pins.Get(id)
    for i, pin in ipairs(Pins.List()) do
        if pin.id == id then return pin, i end
    end
    return nil
end

-- A spot on a continent (or any map with zones on it) is stored on the zone it falls in, so the
-- legend can name the zone.
local function toZone(mapID, x, y)
    if not (C_Map.GetMapInfoAtPosition and Pins.MapsAvailable()) then return mapID, x, y end
    local ok, info = pcall(C_Map.GetMapInfoAtPosition, mapID, x, y)
    local zone = ok and type(info) == "table" and BLP.Plain(info.mapID) or nil
    if not zone or zone == mapID then return mapID, x, y end
    local pin = { mapID = mapID, x = x, y = y }
    local zx, zy = Pins.PositionOn(pin, zone)
    if zx then return zone, zx, zy end
    return mapID, x, y
end

-- Add a pin. Returns the pin, or nil and a reason.
function Pins.Add(label, mapID, x, y)
    local d = db()
    if not d then return nil, "not loaded yet" end
    mapID, x, y = BLP.Plain(mapID), BLP.Plain(x), BLP.Plain(y)
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number"
        or x < 0 or x > 1 or y < 0 or y > 1 then
        return nil, "no map position here (the game hides it in some places, such as instances)"
    end
    if #d.pins >= MAX_PINS then return nil, ("you have %d pins, the most it keeps: delete some first"):format(MAX_PINS) end
    mapID, x, y = toZone(mapID, x, y)
    label = cleanLabel(label)
    d.nextPinId = (tonumber(d.nextPinId) or 0) + 1
    local zone = mapName(mapID) or ("map " .. mapID)
    local pin = { id = d.nextPinId, label = label ~= "" and label or ("Pin " .. d.nextPinId), mapID = mapID,
                  x = math.floor(x * 10000 + 0.5) / 10000, y = math.floor(y * 10000 + 0.5) / 10000,
                  zone = zone, created = time() }
    d.pins[#d.pins + 1] = pin
    Pins.Refresh()
    return pin
end

function Pins.AddHere(label)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then
        return nil, "map positions are not available on this client"
    end
    local mapID = BLP.Plain(C_Map.GetBestMapForUnit("player"))
    local pos = mapID and BLP.Plain(C_Map.GetPlayerMapPosition(mapID, "player"))
    return Pins.Add(label, mapID, pos and BLP.Plain(pos.x), pos and BLP.Plain(pos.y))
end

function Pins.Rename(id, label)
    local pin = Pins.Get(id)
    label = cleanLabel(label)
    if not pin or label == "" then return false end
    pin.label = label
    Pins.Refresh()
    return true
end

function Pins.Remove(id)
    local _, i = Pins.Get(id)
    if not i then return false end
    table.remove(db().pins, i)
    Pins.Refresh()
    return true
end

function Pins.Describe(pin)
    return ("%s \226\128\148 %s %.1f, %.1f"):format(pin.label, pin.zone or "?", pin.x * 100, pin.y * 100)
end

-- Click: the game's map pin (and a TomTom arrow) on it.
function Pins.Go(pin)
    if not (BLP.Waypoint and BLP.Waypoint.SetPin) then return end
    local pinned, arrow = BLP.Waypoint.SetPin({ mapID = pin.mapID, x = pin.x, y = pin.y }, pin.label)
    local how = {}
    if pinned then how[#how + 1] = "map pin" end
    if arrow then how[#how + 1] = "TomTom arrow" end
    BLP.Print(Pins.Describe(pin) .. (#how > 0 and (" \226\128\148 " .. table.concat(how, " + ") .. " set")
        or " \226\128\148 could not place the game's map pin here"))
end

function Pins.PrintList()
    local list = Pins.List()
    if #list == 0 then
        BLP.Print("no pins yet. /blp pin <label> saves one where you stand; Alt+click the world map saves one there.")
        return
    end
    BLP.Print(("%d pin(s), for every character on this account:"):format(#list))
    for _, pin in ipairs(list) do DEFAULT_CHAT_FRAME:AddMessage("   " .. Pins.Describe(pin)) end
end

function Pins.Shown()
    return BLP.db and BLP.db.showPins ~= false and BLP.Active()
end

---------------------------------------------------------------------------
-- Label box (new pin from the map, rename)
---------------------------------------------------------------------------
local function askLabel(title, initial, onAccept)
    if not (StaticPopupDialogs and StaticPopup_Show) then return end
    StaticPopupDialogs.BEASTLOREPLUS_PIN_LABEL = {
        text = "%s",
        button1 = ACCEPT or "Accept",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = MAX_LABEL,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnShow = function(self)
            local box = self.editBox or self.EditBox
            if box then box:SetText(self.data.initial or "") box:HighlightText() box:SetFocus() end
        end,
        OnAccept = function(self)
            local box = self.editBox or self.EditBox
            self.data.onAccept(box and box:GetText() or "")
        end,
        EditBoxOnEnterPressed = function(box)
            local parent = box:GetParent()
            parent.data.onAccept(box:GetText())
            parent:Hide()
        end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    }
    StaticPopup_Show("BEASTLOREPLUS_PIN_LABEL", title, nil, { initial = initial, onAccept = onAccept })
end

local function pinMenu(owner, pin)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        Pins.Go(pin)
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(pin.label)
        root:CreateButton("Set map pin here", function() Pins.Go(pin) end)
        root:CreateButton("Rename", function()
            askLabel("Rename this pin:", pin.label, function(text) Pins.Rename(pin.id, text) end)
        end)
        root:CreateButton("Delete", function() Pins.Remove(pin.id) end)
    end)
end

---------------------------------------------------------------------------
-- World map: markers and legend
---------------------------------------------------------------------------
local overlay, legend
local markers, rows = {}, {}
local lastMap, lastScale, lastCount

local function pinTooltip(self)
    local pin = self.pin
    if not pin then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(pin.label, GOLD[1], GOLD[2], GOLD[3])
    GameTooltip:AddLine(("%s %.1f, %.1f"):format(pin.zone or "?", pin.x * 100, pin.y * 100), 1, 1, 1)
    GameTooltip:AddLine("Click: set the map pin here. Right-click: rename or delete.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function onPinClick(self, button)
    if not self.pin then return end
    if button == "RightButton" then pinMenu(self, self.pin) else Pins.Go(self.pin) end
end

local function getMarker(i)
    local m = markers[i]
    if m then return m end
    m = CreateFrame("Button", nil, overlay)
    m:SetSize(16, 16)
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local tex = m:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints()
    tex:SetTexture(BLP.MEDIA .. "dot")
    tex:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    local ring = m:CreateTexture(nil, "ARTWORK")
    ring:SetPoint("CENTER")
    ring:SetSize(20, 20)
    ring:SetTexture(BLP.MEDIA .. "dot")
    ring:SetVertexColor(0, 0, 0, 0.8)
    m.text = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    m.text:SetPoint("LEFT", m, "RIGHT", 2, 0)
    m.text:SetShadowOffset(1, -1)
    m:SetScript("OnEnter", pinTooltip)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m:SetScript("OnClick", onPinClick)
    markers[i] = m
    return m
end

local function getRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, legend)
    r:SetHeight(16)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.dot = r:CreateTexture(nil, "OVERLAY")
    r.dot:SetSize(10, 10)
    r.dot:SetPoint("LEFT", 0, 0)
    r.dot:SetTexture(BLP.MEDIA .. "dot")
    r.dot:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.dot, "RIGHT", 5, 0)
    r.text:SetJustifyH("LEFT")
    r:SetScript("OnEnter", pinTooltip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", onPinClick)
    rows[i] = r
    return r
end

local function canvasScale()
    local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
    if sc and sc.GetCanvasScale then
        local ok, s = pcall(sc.GetCanvasScale, sc)
        if ok and type(s) == "number" and s > 0 then return s end
    end
    return 1
end

local function draw()
    if not (overlay and WorldMapFrame and WorldMapFrame.GetMapID) then return end
    local mapID = Pins.Shown() and BLP.Plain(WorldMapFrame:GetMapID()) or nil
    local visible = mapID and Pins.VisibleOn(mapID) or {}
    local w, h = overlay:GetWidth(), overlay:GetHeight()
    -- markers keep the same size on screen when the map is zoomed
    local s = 1 / canvasScale()
    for i, e in ipairs(visible) do
        local m = getMarker(i)
        m.pin = e.pin
        m:SetScale(s)
        m:ClearAllPoints()
        m:SetPoint("CENTER", overlay, "TOPLEFT", e.x * w / s, -e.y * h / s)
        m.text:SetText(e.pin.label)
        m:Show()
    end
    for i = #visible + 1, #markers do markers[i]:Hide() markers[i].pin = nil end

    -- Legend: the pins inside this map
    local width = 120
    for i, e in ipairs(visible) do
        local r = getRow(i)
        r.pin = e.pin
        r.text:SetText(("%s  |cffaaaaaa%s %.1f, %.1f|r"):format(e.pin.label, e.pin.zone or "?", e.pin.x * 100, e.pin.y * 100))
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", legend, "TOPLEFT", 10, -26 - (i - 1) * 16)
        width = math.max(width, r.text:GetStringWidth() + 20)
        r:SetWidth(r.text:GetStringWidth() + 20)
        r:Show()
    end
    for i = #visible + 1, #rows do rows[i]:Hide() rows[i].pin = nil end
    legend:SetSize(width + 20, 32 + #visible * 16)
    legend:SetShown(#visible > 0)
end

function Pins.Refresh()
    lastMap = nil
    if overlay and overlay:IsVisible() then draw() end
end

local function setupMap()
    if overlay or not (WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child) then return end
    local sc = WorldMapFrame.ScrollContainer
    overlay = CreateFrame("Frame", nil, sc.Child)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(sc.Child:GetFrameLevel() + 50)
    -- Redraw when the map, its zoom or the pins change (only while the map is open).
    overlay:SetScript("OnUpdate", function()
        local mapID = BLP.Plain(WorldMapFrame:GetMapID())
        local scale = canvasScale()
        local count = #Pins.List()
        if mapID ~= lastMap or scale ~= lastScale or count ~= lastCount then
            lastMap, lastScale, lastCount = mapID, scale, count
            draw()
        end
    end)

    legend = CreateFrame("Frame", nil, sc, BackdropTemplateMixin and "BackdropTemplate" or nil)
    legend:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 8, 8)
    legend:SetFrameLevel(sc:GetFrameLevel() + 100)
    if legend.SetBackdrop then
        legend:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                             edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                             insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        legend:SetBackdropColor(0.08, 0.05, 0.02, 0.85)
        legend:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
    end
    local title = legend:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 10, -9)
    title:SetText("Your pins on this map")
    legend:Hide()

    -- Alt+click the map: a new pin there. The spot is read when the button goes down, before a
    -- click on a continent zooms the map into the zone.
    local pressed
    sc:HookScript("OnMouseDown", function(self, button)
        pressed = nil
        if button ~= "LeftButton" or not IsAltKeyDown or not IsAltKeyDown() or not Pins.Shown() then return end
        if not self.GetNormalizedCursorPosition then return end
        local ok, x, y = pcall(self.GetNormalizedCursorPosition, self)
        local mapID = BLP.Plain(WorldMapFrame:GetMapID())
        if ok and mapID then pressed = { mapID = mapID, x = BLP.Plain(x), y = BLP.Plain(y) } end
    end)
    sc:HookScript("OnMouseUp", function(_, button)
        local spot = pressed
        pressed = nil
        if button ~= "LeftButton" or not spot then return end
        local mapID, x, y = spot.mapID, spot.x, spot.y
        askLabel("Label for the new pin:", "", function(text)
            local pin, why = Pins.Add(text, mapID, x, y)
            if pin then BLP.Print("pin saved: " .. Pins.Describe(pin)) else BLP.Print("pin not saved: " .. why) end
        end)
    end)
end

BLP.OnInit(function()
    db()
    if WorldMapFrame then
        setupMap()
    else
        BLP.On("ADDON_LOADED", function(name)
            if name == "Blizzard_WorldMap" then setupMap() end
        end)
    end
end)
