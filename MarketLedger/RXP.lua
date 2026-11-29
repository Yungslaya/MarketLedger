--[[ Market Ledger - quest items from RestedXP Guides (optional)

  With RestedXP Guides (RXP) running a guide, the ledger keeps what that guide still needs for
  quests: those items are never offered for auction, the vendor or a craft, and the AI report
  marks them as kept.

  Only RXP's own data is read, never changed:
    RXP.currentGuide.steps[i].elements[j]   the guide lines (tag, item, amount, quest)
    RXPCData.guideProgress / currentStep    the step you are on

  What counts as needed (from the step you are on to the end of the guide):
    .collect / .buy          that many of the item, until its quest is handed in
    .use, .bankdeposit,      every one you carry
    .bankwithdraw
    .equip, .bronzetube      one
  A .collect step you already passed still counts while its quest is waiting to be handed in.

  Your quest log counts too, with or without RXP: an item a quest you have asks for ("Bear Meat: 2/3")
  is kept, up to the amount the quest needs, until you hand it in. RXP reads only the guide running now,
  so a quest from an earlier guide (bought in Thelsamar, then the guide moved on to Westfall) was missed.
  Guide lines for the same item and quest are one need (the biggest); different quests add up.

  Nothing here runs in combat (the last answer is used), every read is checked, and with RXP
  missing, without a guide, or after RXP changes its data the answer is simply "nothing".
]]

local _, ML = ...
local Quest = {}
ML.Quest = Quest

local ALL = math.huge              -- "every one you carry"
Quest.ALL = ALL
local FAST, SLOW = 1, 10           -- seconds: soonest re-read after a change, and a re-read with no change seen
local MULTI = 9999999              -- RXP's own "add up the other lines" marker, not a real amount
local BRONZE_TUBE, BRONZE_TUBE_QUEST = 4371, 174

local needs, guideName = {}, nil
local signature = ""
local dirty, builtAt = true, nil
local clock = GetTime or os.time

local function plain(value, kind)
    if type(value) ~= kind then return nil end
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- A whole number above zero, or nil.
local function number(value)
    value = plain(value, "number")
    if value and value == value and value > 0 and value < ALL then return math.floor(value) end
end

local function questCheck(name, questID)
    local fn = (C_QuestLog and C_QuestLog[name]) or _G[name]
    if type(fn) ~= "function" then return false end
    local ok, answer = pcall(fn, questID)
    return ok and plain(answer, "boolean") == true
end
local function handedIn(questID) return questCheck("IsQuestFlaggedCompleted", questID) end
local function onQuest(questID) return questCheck("IsOnQuest", questID) end

-- The step you are on in this guide. Unknown = 1, so the whole guide counts.
local function currentStep(rxp, guide)
    local saved = plain(_G.RXPCData, "table")
    if saved then
        local progress = plain(saved.guideProgress, "table")
        local mine = progress and guide.key ~= nil and plain(progress[guide.key], "table")
        local step = mine and number(mine.step)
        if step then return step end
        if saved.currentGuideName == guide.name then
            step = number(saved.currentStep)
            if step then return step end
        end
    end
    if type(rxp.GetGuideProgress) == "function" then
        local ok, step = pcall(rxp.GetGuideProgress)
        if ok and number(step) then return number(step) end
    end
    return 1
end

-- Reads the running guide. Returns { [item ID] = amount to keep (ALL = every one) }, guide name.
local function read()
    local rxp = plain(_G.RXP, "table")
    local guide = rxp and plain(rxp.currentGuide, "table")
    local steps = guide and not guide.empty and plain(guide.steps, "table")
    if not steps then return {}, nil end
    local current = currentStep(rxp, guide)

    -- quests the guide still hands in from here on
    local handIns = {}
    for i = current, #steps do
        local step = plain(steps[i], "table")
        for _, element in ipairs(step and plain(step.elements, "table") or {}) do
            if type(element) == "table" and element.tag == "turnin" and number(element.questId) then
                handIns[element.questId] = true
            end
        end
    end

    local byItem = {}   -- [item ID] = { [quest ID or 0] = amount }
    local function want(id, amount, questID)
        id = number(tonumber(id))
        if not id or not amount then return end
        local quests = byItem[id]
        if not quests then quests = {}; byItem[id] = quests end
        local key = questID or 0
        if amount > (quests[key] or 0) then quests[key] = amount end
    end

    for i = 1, #steps do
        local step = plain(steps[i], "table")
        -- a step kept open beside the current one (RXP's "sticky" steps) is still to do
        local ahead = i >= current or (step and step.active == true)
        for _, element in ipairs(step and plain(step.elements, "table") or {}) do
            local tag = type(element) == "table" and element.tag
            if tag == "collect" or tag == "buy" or tag == "buyAll" then
                local amount = number(element.qty) or 1
                local questID = number(element.questId)
                local wanted = amount < MULTI
                if wanted and questID then
                    if handedIn(questID) and not element.ignoreTurnIn then wanted = false
                    elseif not ahead and not (handIns[questID] or onQuest(questID)) then wanted = false end
                elseif wanted then
                    wanted = ahead
                end
                if wanted then
                    -- Some amounts shrink as you go (a profession skill, quest progress). RXP works the
                    -- real number out for the step you are on; before that the full amount is kept.
                    if tag == "collect" and step.active == true and element.count ~= nil
                        and (element.subtract or element.profession) then
                        local live = plain(element.numRequired, "number")
                        if live and live >= 0 and live < amount then amount = math.ceil(live) end
                    end
                    if amount > 0 then
                        local ids = plain(element.ids, "string")
                        if ids and ids:find("%d") then
                            for id in ids:gmatch("%d+") do want(id, amount, questID) end
                        else
                            want(element.id, amount, questID)
                        end
                    end
                end
            elseif tag == "use" and ahead then
                for id in pairs(plain(element.activeItems, "table") or {}) do want(id, ALL) end
            elseif (tag == "bankdeposit" or tag == "bankwithdraw") and ahead then
                for _, id in pairs(plain(element.items, "table") or {}) do want(id, ALL) end
            elseif tag == "retrieveitem" and ahead then
                want(element.id, number(element.qty) or ALL)
            elseif tag == "equip" and ahead and not element.reverse then
                want(element.id, 1)
            elseif tag == "bronzetube" and ahead and not handedIn(BRONZE_TUBE_QUEST) then
                want(BRONZE_TUBE, 1, BRONZE_TUBE_QUEST)
            end
        end
    end

    local out = {}
    for id, quests in pairs(byItem) do
        local total = 0
        for _, amount in pairs(quests) do total = total + amount end
        out[id] = total
    end
    return out, plain(guide.name, "string") or plain(guide.displayName, "string")
end

-- ---------- your quest log ----------

-- "Bear Meat: 2/3" (older clients) or "2/3 Bear Meat" (newer) -> "Bear Meat", 3
local function objective(text)
    text = plain(text, "string")
    if not text then return end
    local name, need = text:match("^(.-):%s*%d+%s*/%s*(%d+)")
    if not name then need, name = text:match("^%d+%s*/%s*(%d+)%s+(.-)%s*$") end
    name = name and name:gsub("^%s+", ""):gsub("%s+$", "")
    if name and name ~= "" then return name, number(tonumber(need)) end
end

-- [item name] = how many the quests in your log ask for
local function logItems()
    local byName = {}
    local function add(text, kind, required)
        if kind ~= "item" then return end
        local name, need = objective(text)
        need = number(required) or need
        if name and need then byName[name] = (byName[name] or 0) + need end
    end
    local log = C_QuestLog
    local entries = (log and log.GetNumQuestLogEntries) or _G.GetNumQuestLogEntries
    if type(entries) ~= "function" then return byName end
    local ok, count = pcall(entries)
    count = ok and number(count) or 0
    for i = 1, math.min(count, 200) do
        local questID, header
        if log and type(log.GetInfo) == "function" then
            local fine, info = pcall(log.GetInfo, i)
            info = fine and plain(info, "table")
            if info then questID, header = number(info.questID), info.isHeader == true end
        elseif type(_G.GetQuestLogTitle) == "function" then
            local fine, _, _, _, isHeader, _, _, _, id = pcall(_G.GetQuestLogTitle, i)
            if fine then questID, header = number(id), isHeader == true or isHeader == 1 end
        end
        if not header then
            local objectives
            if questID and log and type(log.GetQuestObjectives) == "function" then
                local fine, list = pcall(log.GetQuestObjectives, questID)
                objectives = fine and plain(list, "table")
            end
            if objectives then
                for _, o in ipairs(objectives) do
                    if type(o) == "table" then add(o.text, o.type, o.numRequired) end
                end
            elseif type(_G.GetNumQuestLeaderBoards) == "function" and type(_G.GetQuestLogLeaderBoard) == "function" then
                local fine, n = pcall(_G.GetNumQuestLeaderBoards, i)
                for j = 1, (fine and number(n) or 0) do
                    local got, text, kind = pcall(_G.GetQuestLogLeaderBoard, j, i)
                    if got then add(text, kind) end
                end
            end
        end
    end
    return byName
end

-- The bag items those names are: [item ID] = amount.
local function logNeeds()
    local byName = logItems()
    if not next(byName) then return {} end
    local out = {}
    local bags = C_Container
    local slots = bags and bags.GetContainerNumSlots
    local info = bags and bags.GetContainerItemInfo
    if type(slots) ~= "function" or type(info) ~= "function" then return out end
    for bag = 0, (number(_G.NUM_BAG_SLOTS) or 4) + 1 do
        local ok, n = pcall(slots, bag)
        for slot = 1, (ok and number(n) or 0) do
            local fine, item = pcall(info, bag, slot)
            item = fine and plain(item, "table")
            local id = item and number(item.itemID)
            local link = item and plain(item.hyperlink, "string")
            local name = link and link:match("%[(.-)%]")
            if id and name and byName[name] then out[id] = byName[name] end
        end
    end
    return out
end

local function readAll()
    local list, name = read()
    local ok, fromLog = pcall(logNeeds)
    for id, amount in pairs(ok and type(fromLog) == "table" and fromLog or {}) do
        -- the guide and the log often name the same quest: the bigger number, never both added
        if amount > (list[id] or 0) then list[id] = amount end
    end
    return list, name
end

local function sign(list)
    local parts = {}
    for id, amount in pairs(list) do parts[#parts + 1] = id .. "=" .. tostring(amount) end
    table.sort(parts)
    return table.concat(parts, ",")
end

-- Reads RXP again when something changed. force = right now (still never in combat).
-- Returns true when the answer is different from the last one.
function Quest.Refresh(force)
    if ML:InCombat() then return false end
    local time = clock()
    if not force and builtAt then
        local age = time - builtAt
        if age < (dirty and FAST or SLOW) then return false end
    end
    dirty, builtAt = false, time
    local ok, list, name = pcall(readAll)
    if not ok or type(list) ~= "table" then list, name = {}, nil end
    local now = sign(list)
    local changed = now ~= signature
    needs, guideName, signature = list, name, now
    return changed
end

-- { [item ID] = how many the guide still needs (Quest.ALL = every one) }, guide name. Do not change the table.
function Quest.Needs()
    Quest.Listen()
    Quest.Refresh()
    return needs, guideName
end

function Quest.Need(id) return needs[id] or 0 end

-- ---------- when to look again ----------

local pending = false
local function changed()
    dirty = true
    if pending or not (C_Timer and C_Timer.After) then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        if Quest.Refresh(true) and Quest.OnChange then pcall(Quest.OnChange) end
    end)
end

-- RXP says when a step or guide changes (plain messages through the shared Ace library, when it is there).
local listening = false
function Quest.Listen()
    if listening or type(_G.RXP) ~= "table" then return end
    local stub = _G.LibStub
    if type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then return end
    local ok, ace = pcall(stub.GetLibrary, stub, "AceEvent-3.0", true)
    if not ok or type(ace) ~= "table" or type(ace.RegisterMessage) ~= "function" then return end
    listening = true
    local listener = {}
    for _, message in ipairs({ "RXP_STEP_ACTIVATED", "RXP_STEP_COMPLETE", "RXP_OBJECTIVE_COMPLETE", "RXP_GUIDE_LOADED" }) do
        pcall(ace.RegisterMessage, listener, message, changed)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "QUEST_REMOVED",
    "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_REGEN_ENABLED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    dirty = true
    if event == "PLAYER_ENTERING_WORLD" then pcall(Quest.Listen) end
end)
