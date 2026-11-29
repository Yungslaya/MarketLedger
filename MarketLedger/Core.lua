--[[ Market Ledger - base
  Everything the ledger needs to run on its own: saved settings, a small window kit, and the
  links to other addons. None of those addons is required.

    ProfessionPal (optional)  - holds back materials your profession guide needs, offers crafts,
                                gives the Farm tab its picks and Map buttons, and shares its theme.
    TradeSkillMaster (optional) and Shortest Path Forever (optional) are reached from Ledger.lua
    and through ProfessionPal's map guide.
    RestedXP Guides (optional) - quest items its running guide still needs are kept (RXP.lua).

  Market Ledger began as a part of ProfessionPal. Saved prices, plans and settings are copied
  over from ProfessionPal the first time this addon loads.
]]

local _, ML = ...
_G.MarketLedger = ML

local Pal = _G.ProfessionPal   -- loads first when installed (OptionalDeps)
ML.Pal = Pal

-- ---------- small helpers ----------

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local results = { pcall(fn, ...) }
    if results[1] then return unpack(results, 2, table.maxn(results)) end
    return nil
end
ML.safe = safe

local function isNumber(value)
    if type(value) ~= "number" then return false end
    if issecretvalue and safe(issecretvalue, value) then return false end
    return true
end

function ML:Print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Market Ledger:|r " .. tostring(message))
    end
end

function ML:InCombat() return safe(InCombatLockdown) and true or false end

function ML:PlayerLevel()
    local level = safe(UnitLevel, "player")
    return isNumber(level) and level or 1
end

-- How many of an item you hold. bagsOnly = leave the bank out.
function ML:Count(item, bagsOnly)
    if item == nil then return 0 end
    local count
    if C_Item and C_Item.GetItemCount then
        count = safe(C_Item.GetItemCount, item, not bagsOnly, false, false, not bagsOnly)
        if count == nil then count = safe(C_Item.GetItemCount, item, not bagsOnly) end
    end
    if count == nil and GetItemCount then count = safe(GetItemCount, item, not bagsOnly) end
    return isNumber(count) and count or 0
end

-- ---------- look ----------
-- With ProfessionPal installed, its colours, fonts and window kit are used as they are, so both
-- addons always match (themes included). Without it, the same look is built here.

if Pal and Pal.UIWindow and Pal.UIButton and Pal.UIText and Pal.Skin then
    ML.C, ML.THEME, ML.Skin = Pal.C, Pal.THEME, Pal.Skin
    ML.UIText, ML.UIButton, ML.UIWindow = Pal.UIText, Pal.UIButton, Pal.UIWindow
    -- ProfessionPal sets its font when its theme loads, so read it at the time of use.
    setmetatable(ML, { __index = function(_, key)
        if key == "FONT" or key == "TITLE_FONT" then return Pal[key] end
    end })
else
    ML.FONT, ML.TITLE_FONT = DragbagEmporiumTheme.body, DragbagEmporiumTheme.title
    -- The addon family shares one look: every window is a big WoW tooltip.
    ML.C = {
        gold = { 0.85, 0.71, 0.42 }, white = { 0.94, 0.93, 0.90 }, green = { 0.250, 0.880, 0.250 },
        red = { 1, 0.290, 0.240 }, orange = { 1.00, 0.55, 0.15 }, gray = { 0.71, 0.71, 0.74 },
        yellow = { 0.900, 0.820, 0.120 },
    }
    ML.THEME = {
        tooltip = true,
        bg = { 0.030, 0.040, 0.090, 0.94 }, band = { 0.030, 0.040, 0.090, 0 },
        border = { 0.730, 0.740, 0.780, 1 }, line = { 0.200, 0.230, 0.330, 1 },
        inset = { 0.070, 0.085, 0.160, 0.92 },
        btn = { 0.420, 0.070, 0.040, 1 }, btnHover = { 0.580, 0.110, 0.070, 1 },
        btnSel = { 0.300, 0.050, 0.030, 1 }, btnBorder = { 0.850, 0.710, 0.420, 1 },
        selBorder = { 1, 0.820, 0, 1 }, btnText = { 1, 0.820, 0 },
    }
    local WHITE = "Interface\\Buttons\\WHITE8X8"
    local C, T = ML.C, ML.THEME

    -- Dark panel with a thin border. bandHeight adds the lighter header strip.
    -- The family look (EmporiumTheme.lua): windows get the ornate frame, boxes become steel cards.
    function ML.Skin(frame, bandHeight, colors, opts)
        local E = DragbagEmporiumTheme
        if E then
            if bandHeight or opts then return E.Window(frame, bandHeight, opts) end
            -- buttons: UIButton styles them when built
            if colors and colors.bg == ML.THEME.btn and frame.IsObjectType and frame:IsObjectType("Button") then return end
            return E.Card(frame)
        end
        colors = colors or {}
        -- Windows (anything with a header strip) wear the tooltip border from the game.
        local tip = T.tooltip and bandHeight
        if tip and frame.SetBackdrop then
            frame:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 } })
            frame:SetBackdropColor(unpack(colors.bg or T.bg))
            frame:SetBackdropBorderColor(unpack(colors.border or T.border))
        elseif frame.SetBackdrop then
            frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 } })
            frame:SetBackdropColor(unpack(colors.bg or T.bg))
            frame:SetBackdropBorderColor(unpack(colors.border or T.border))
        end
        if bandHeight and not frame.band then
            local band = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
            band:SetTexture(WHITE)
            band:SetVertexColor(unpack(T.band))
            local e = tip and 5 or 1
            band:SetPoint("TOPLEFT", frame, "TOPLEFT", e, -e)
            band:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -e, -e)
            band:SetHeight(bandHeight)
            frame.band = band
            local line = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
            line:SetTexture(WHITE)
            line:SetVertexColor(unpack(T.line or T.border))
            line:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 0, 0)
            line:SetPoint("TOPRIGHT", band, "BOTTOMRIGHT", 0, 0)
            line:SetHeight(1)
            frame.bandLine = line
        end
    end

    function ML.UIText(parent, size, color, justify)
        local text = parent:CreateFontString(nil, "OVERLAY")
        size = math.max(14, size)
        DragbagEmporiumTheme.Font(text, size, size >= 18 and "bold" or "body")   -- the title font is for window titles only
        text:SetShadowOffset(1, -1)
        text:SetShadowColor(0, 0, 0, 1)
        text:SetTextColor(unpack(color or C.white))
        text:SetJustifyH(justify or "LEFT")
        return text
    end

    function ML.UIButton(parent, label, width, height, onClick)
        local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
        button:SetSize(width, height or 30)
        ML.Skin(button, nil, { bg = T.btn, border = T.btnBorder })
        local text = ML.UIText(button, 15, C.white, "CENTER")
        text:SetPoint("LEFT", button, "LEFT", 4, 0)
        text:SetPoint("RIGHT", button, "RIGHT", -4, 0)
        button:SetFontString(text)
        button:SetText(label)
        button.selected = false
        local function paint(self, hover)
            if DragbagEmporiumTheme then
                if rawget(self, "emKind") == "tab" then DragbagEmporiumTheme.Select(self, self.selected) end
                return
            end
            if not self.SetBackdropColor then return end
            self:SetBackdropColor(unpack(self.selected and T.btnSel or (hover and T.btnHover or T.btn)))
            self:SetBackdropBorderColor(unpack(self.selected and T.selBorder or T.btnBorder))
        end
        button:SetScript("OnEnter", function(self) if self:IsEnabled() then paint(self, true) end end)
        button:SetScript("OnLeave", function(self) paint(self, false) end)
        function button:SetSelected(on)
            self.selected = on and true or false
            if DragbagEmporiumTheme then DragbagEmporiumTheme.Select(self, self.selected) else paint(self, false) end
        end
        button:SetScript("OnClick", onClick)
        if DragbagEmporiumTheme then DragbagEmporiumTheme.Button(button, "ruby") end   -- last: SetScript would drop its hooks
        return button
    end

    function ML.UIWindow(name, width, title)
        local window = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
        window:SetSize(width, 300)
        window:SetFrameStrata("MEDIUM")
        window:SetClampedToScreen(true)
        window.title = ML.UIText(window, 18, C.gold, "CENTER")
        window.title:SetPoint("TOPLEFT", window, "TOPLEFT", 18, -11)
        window.title:SetText(title)
        local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -10, -8)
        ML.Skin(window, 40, nil, { title = window.title, close = close })
        window:EnableMouse(true)
        window:SetMovable(true)
        window:RegisterForDrag("LeftButton")
        window:SetScript("OnDragStart", function(self) self:StartMoving() end)
        window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        window:Hide()
        if UISpecialFrames then table.insert(UISpecialFrames, name) end
        return window
    end
end

-- ---------- ProfessionPal link ----------
-- Each of these answers "nothing" when ProfessionPal is not installed, so the ledger never has to ask.

ML.professions = Pal and Pal.professions or {}
ML.byKey = Pal and Pal.byKey or {}
ML.ZONE_MAP = Pal and Pal.ZONE_MAP or {}
ML.ZONE_LEVEL = Pal and Pal.ZONE_LEVEL or {}
ML.NODES = Pal and Pal.NODES or {}
ML.FARMABLE = Pal and Pal.FARMABLE or {}

function ML:GetSkill(def) if Pal then return Pal:GetSkill(def) end end
function ML:StepFor(def, skill) if Pal then return Pal:StepFor(def, skill) end end
function ML.CraftsFor(...) return Pal and Pal.CraftsFor(...) or 0 end
function ML:ZoneOptions(def, st) return Pal and Pal:ZoneOptions(def, st) or {} end
function ML:NodeCount(name, map) return Pal and Pal.NodeCount and Pal:NodeCount(name, map) or 0 end
function ML:BestZoneRank(item, map) if Pal and Pal.BestZoneRank then return Pal:BestZoneRank(item, map) end end
function ML:EnemyHome(map) if Pal and Pal.EnemyHome then return Pal:EnemyHome(map) end end
function ML:GearMats(item) if Pal then return Pal:GearMats(item) end end
function ML:MatsReady(item) if Pal then return Pal:MatsReady(item) end end
function ML:CraftGear(item, amount)
    if Pal then return Pal:CraftGear(item, amount) end
    self:Print("Install ProfessionPal to craft from here.")
end

-- Recipes this character knows (name -> recipe ID). ProfessionPal collects them.
function ML.KnownRecipes(character)
    local known = Pal and Pal.db and Pal.db.recipeIDs
    return known and known[character]
end

-- Opens the world map on a zone with the farm spots drawn (ProfessionPal's map guide).
if Pal and Pal.ShowZoneOnMap then
    function ML:ShowZoneOnMap(st, zone) return Pal:ShowZoneOnMap(st, zone) end
end

-- Tools every gatherer and crafter should keep one of, used when ProfessionPal is not there to say.
ML.BASIC_TOOLS = { [2901] = true, [5956] = true, [7005] = true, [6256] = true, [6219] = true }

-- ---------- saved settings ----------

-- Everything Market Ledger kept inside ProfessionPal's saved settings before it became its own addon.
local MOVED = { "auctionTestPercent", "ledgerAdviceExport", "ledgerBlacklist", "ledgerExportScan", "ledgerHeight",
    "ledgerPastedPlan", "ledgerPlanProgress", "ledgerPrices", "ledgerScale", "ledgerScanAt", "ledgerStockPlans",
    "ledgerWidth" }

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, inner in pairs(value) do out[key] = copy(inner) end
    return out
end

-- ---------- realm name ----------

-- The game sometimes answers a blank realm name. Prices and price history are saved per realm, so a
-- blank name made them start over ("1 day scanned" for everything). A blank answer now uses the realm
-- this character had before.
local function plainText(fn, ...)
    if not fn then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) and type(value) == "string" and value ~= "" then return value end
end

local PER_CHARACTER = { "ledgerStockPlans", "ledgerPlanProgress" }
local PER_REALM = { "ledgerHistory", "ledgerPrices", "ledgerPriceAt" }

-- The realm this character's saved plans are filed under, else the only realm that has saved prices.
local function realmFromSaved(db, who)
    for _, field in ipairs(PER_CHARACTER) do
        for key in pairs(type(db[field]) == "table" and db[field] or {}) do
            if type(key) == "string" and #key > #who + 1 and key:sub(1, #who + 1) == who .. "-" then
                return key:sub(#who + 2)
            end
        end
    end
    local found
    for _, field in ipairs(PER_REALM) do
        for key in pairs(type(db[field]) == "table" and db[field] or {}) do
            local realm = type(key) == "string" and key:match("^(.+):[^:]+$")
            if realm then
                if found and found ~= realm then return nil end
                found = realm
            end
        end
    end
    return found
end

local guessed = {}

-- Never changes saved settings; the name is remembered at login (below).
function ML.Realm()
    local name = plainText(GetRealmName)
    if name then return name end
    local db, who = ML.db, plainText(UnitName, "player")
    if type(db) ~= "table" or not who then return "" end
    local saved = type(db.ledgerRealms) == "table" and db.ledgerRealms[who]
    if type(saved) == "string" and saved ~= "" then return saved end
    if guessed[who] == nil then guessed[who] = realmFromSaved(db, who) or false end
    return guessed[who] or ""
end

-- Anything saved while the realm name was blank goes back with the rest. The newer price wins.
local function foldBlankRealm(db, realm, who)
    local faction = plainText(UnitFactionGroup, "player")
    local function take(field, blankKey, realKey)
        local all = db[field]
        local blank = type(all) == "table" and all[blankKey]
        if type(blank) ~= "table" then return end
        all[blankKey] = nil
        if type(all[realKey]) ~= "table" then all[realKey] = {} end
        return blank, all[realKey]
    end
    if faction then
        local blankKey, realKey = ":" .. faction, realm .. ":" .. faction
        local blankAt = take("ledgerPriceAt", blankKey, realKey)
        local blankPrices, realPrices = take("ledgerPrices", blankKey, realKey)
        if blankPrices and next(blankPrices) then
            if type(db.ledgerPriceAt) ~= "table" then db.ledgerPriceAt = {} end
            if type(db.ledgerPriceAt[realKey]) ~= "table" then db.ledgerPriceAt[realKey] = {} end
            local realAt = db.ledgerPriceAt[realKey]
            for signature, price in pairs(blankPrices) do
                local at, had = blankAt and blankAt[signature], realAt[signature]
                if realPrices[signature] == nil or type(had) ~= "number" or (type(at) == "number" and at >= had) then
                    realPrices[signature], realAt[signature] = price, at or had
                end
            end
        end
        local blankFakes, realFakes = take("ledgerFakeAsks", blankKey, realKey)
        for signature, fake in pairs(blankFakes or {}) do realFakes[signature] = fake end
        local blankHistory, realHistory = take("ledgerHistory", blankKey, realKey)
        for signature, points in pairs(blankHistory or {}) do
            local byDay, days = {}, {}
            local function add(list)
                for _, point in ipairs(type(list) == "table" and list or {}) do
                    if type(point) == "table" and type(point[1]) == "number" and type(point[2]) == "number" then
                        if byDay[point[1]] == nil then days[#days + 1] = point[1] end
                        byDay[point[1]] = point[2]
                    end
                end
            end
            add(realHistory[signature]); add(points)      -- same day: the blank-realm scan is the later one
            table.sort(days)
            local merged = {}
            for i = math.max(1, #days - 29), #days do merged[#merged + 1] = { days[i], byDay[days[i]] } end
            realHistory[signature] = merged
        end
    end
    local blankKey, realKey = who .. "-", who .. "-" .. realm
    local plans = db.ledgerStockPlans
    if type(plans) == "table" and plans[blankKey] ~= nil then
        if plans[realKey] == nil then plans[realKey] = plans[blankKey] end
        plans[blankKey] = nil
    end
    local progress = db.ledgerPlanProgress
    if type(progress) == "table" and type(progress[blankKey]) == "table" then
        local blank, real = progress[blankKey], progress[realKey]
        if type(real) ~= "table" or (tonumber(blank.at) or 0) >= (tonumber(real.at) or 0) then progress[realKey] = blank end
        progress[blankKey] = nil
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    if type(MarketLedgerDB) ~= "table" then MarketLedgerDB = {} end
    ML.db = MarketLedgerDB
    local old = _G.ProfessionPalDB
    if not ML.db.movedFromProfessionPal and type(old) == "table" then
        for _, key in ipairs(MOVED) do
            if ML.db[key] == nil and old[key] ~= nil then ML.db[key] = copy(old[key]) end
        end
        ML.db.movedFromProfessionPal = true
    end
    local realm, who = ML.Realm(), plainText(UnitName, "player")
    if realm ~= "" and who then
        if type(ML.db.ledgerRealms) ~= "table" then ML.db.ledgerRealms = {} end
        ML.db.ledgerRealms[who] = realm
        foldBlankRealm(ML.db, realm, who)
    end
end)
