-- PersianFA: Persian dialogue for the mod "Project A-Life" - only when that mod is running.
--
-- Nothing of A-Life is replaced or included. The Persian texts are in 42/media/persianfa_alife.txt,
-- one per line: a number made from the English line (see keyOf), TAB, Persian. Without A-Life that file is never opened and this script does nothing.
-- With it, English lines in A-Life's own text tables are swapped for the Persian ones. A line
-- that a newer or older A-Life worded differently is not in the list and simply stays English.
-- ASCII only: this file must not contain non-ASCII text.

local FILE = "media/persianfa_alife.txt"

-- the A-Life tables that hold spoken lines, questions and labels
local ROOTS = {
    "DialogueShards", "DoLineShards", "DialogueData", "VisitorDoLines", "DialogueRoles",
    "FactionTalk", "FactionTalkData", "FactionTalkLines", "HomeLeaveRows", "PartyRows",
    "Talk3React", "Talk4Ask", "Talk5Home", "Talk6", "Talk6Lines", "TalkGeneral",
    "TalkGestureRows", "TalkOrderRows", "TalkQuestionRows", "TalkRowLines", "TalkSituation",
    "TalkTreesData", "TalkWinterRows", "TalkIntents", "TreeRegistry", "TreeTasks", "VoiceCatalog",
}

-- fields A-Life compares in its logic: never touched, nor anything inside them
local SKIP = {
    words = true, professions = true, tags = true, sound = true, extraTabs = true,
    adapters = true, metrics = true,
}
-- the same when they hold a plain string (a dialogue step may also be *named* "kind" or "job")
local SKIP_TEXT = { id = true, topic = true, kind = true, job = true, sit = true, after = true, item = true }

local function modRunning()
    return type(ProjectALife) == "table"
end

-- the translation sits in the Argentine Spanish slot: any other language keeps A-Life's English
local function persianChosen()
    if Translator == nil or Translator.getLanguage == nil then return true end
    local ok, name = pcall(function() return Translator.getLanguage():name() end)
    return not ok or name == nil or tostring(name) == "AR"
end

local function unescape(s)
    if string.find(s, "\\", 1, true) == nil then return s end
    local out, i, n = "", 1, #s
    while i <= n do
        local c = string.sub(s, i, i)
        if c == "\\" and i < n then
            i = i + 1
            c = string.sub(s, i, i)
            if c == "n" then c = "\n" elseif c == "t" then c = "\t" end
        end
        out = out .. c
        i = i + 1
    end
    return out
end

-- the number that stands for an English line: two running sums packed into one (below 2^53)
local function keyOf(s)
    local a, b = 5381, 52711
    for i = 1, #s do
        local c = string.byte(s, i)
        a = (a * 33 + c) % 2147483647
        b = (b * 131 + c) % 2147483629
    end
    return a * 4194304 + b % 4194304
end

-- the Persian for an English line, or nil
local function persianFor(map, s)
    if #s < 2 then return nil end
    -- ids and sound names (one word with "_" or digits) are never lines: skip the sums
    if string.find(s, " ", 1, true) == nil and string.find(s, "[_%d]") ~= nil then return nil end
    return map[keyOf(s)]
end

local function readTexts()
    if type(getModFileReader) ~= "function" then return nil end
    local reader = getModFileReader("PersianFA", FILE, false) or getModFileReader("\\PersianFA", FILE, false)
    if reader == nil then return nil end
    local map, count = {}, 0
    local line = reader:readLine()
    while line ~= nil do
        local tab = string.find(line, "\t", 1, true)
        local key = tab ~= nil and tonumber(string.sub(line, 1, tab - 1)) or nil
        if key ~= nil then
            map[key] = unescape(string.sub(line, tab + 1))
            count = count + 1
        end
        line = reader:readLine()
    end
    reader:close()
    if count == 0 then return nil end
    return map
end

-- short captions that A-Life also uses as ids elsewhere: only swapped where they are shown
local CAPTIONS = { "Info", "Trade", "Tasks", "Visit", "[Charm] " }

local function takeCaptions(map)
    local captions = {}
    for _, en in ipairs(CAPTIONS) do
        local key = keyOf(en)
        captions[en] = map[key]
        map[key] = nil
    end
    return captions
end

-- swaps texts in place, without recursion (the tables are deep and refer to each other)
local function translate(root, map, seen)
    local changed = 0
    local stack, top = { root }, 1
    seen[root] = true
    while top > 0 do
        local t = stack[top]
        stack[top] = nil
        top = top - 1
        local edits = nil
        for k, v in pairs(t) do
            if not SKIP[k] then
                if type(v) == "string" then
                    local fa = not SKIP_TEXT[k] and persianFor(map, v) or nil
                    if fa ~= nil and fa ~= v then
                        edits = edits or {}
                        edits[k] = fa
                    end
                elseif type(v) == "table" and not seen[v] then
                    seen[v] = true
                    top = top + 1
                    stack[top] = v
                end
            end
        end
        if edits ~= nil then
            for k, fa in pairs(edits) do
                t[k] = fa
                changed = changed + 1
            end
        end
    end
    return changed
end

-- a few captions are written inside A-Life's functions, not in its tables
local function wrapCaptions(A, map)
    local ui = A.UI2TalkTrees
    if type(ui) == "table" and type(ui.labels) == "table" then
        for k, v in pairs(ui.labels) do
            if map[v] ~= nil then ui.labels[k] = map[v] end
        end
    end
    local menu, visit = A.TalkMenu, map["Visit"]
    if type(menu) == "table" and type(menu.groups) == "function" and visit ~= nil and not menu.pfaGroups then
        local original = menu.groups
        menu.pfaGroups = true
        menu.groups = function(...)
            local groups = original(...)
            if type(groups) == "table" and type(groups[1]) == "table" and groups[1].visitor == true
                    and groups[1].label == "Visit" then
                groups[1].label = visit
            end
            return groups
        end
    end
    local engine, charmWord = A.TreeEngine, map["[Charm] "]
    if type(engine) == "table" and type(engine.label) == "function" and charmWord ~= nil and not engine.pfaLabel then
        local original = engine.label
        engine.pfaLabel = true
        engine.label = function(text, charm)
            local out = original(text, charm)
            if charm == true and type(out) == "string" and type(text) == "string" and out == "[Charm] " .. text then
                return charmWord .. text
            end
            return out
        end
    end
end

-- The dialogue trees are read (and tidied up) on first use: have them read now, each file put
-- into Persian on its way in.
local function treesInPersian(registry, map, seen)
    if type(registry) ~= "table" or registry.loaded == true then return 0 end
    if type(registry.fetch) ~= "function" or type(registry.ensure) ~= "function" then return 0 end
    local changed, original = 0, registry.fetch
    registry.fetch = function(...)
        local data = original(...)
        if type(data) == "table" and not seen[data] then changed = changed + translate(data, map, seen) end
        return data
    end
    local ok, err = pcall(registry.ensure)
    registry.fetch = original
    if not ok then print("PersianFA: A-Life dialogue trees: " .. tostring(err)) end
    return changed
end

local function apply()
    if not modRunning() or not persianChosen() then return end
    local map = readTexts()
    if map == nil then return end
    local captions = takeCaptions(map)
    local A = ProjectALife
    local seen, changed = {}, 0
    local startMs = type(getTimestampMs) == "function" and getTimestampMs() or 0
    changed = changed + treesInPersian(A.TreeRegistry, map, seen)
    for _, name in ipairs(ROOTS) do
        local root = A[name]
        if type(root) == "table" and not seen[root] then changed = changed + translate(root, map, seen) end
    end
    wrapCaptions(A, captions)
    local tookMs = type(getTimestampMs) == "function" and getTimestampMs() - startMs or 0
    print("PersianFA: A-Life texts shown in Persian: " .. tostring(changed) .. " (" .. tostring(tookMs) .. " ms)")
end

-- a problem here must never disturb the game: A-Life just stays English
local function safely()
    local ok, err = pcall(apply)
    if not ok then print("PersianFA: A-Life texts left in English (" .. tostring(err) .. ")") end
end

Events.OnGameStart.Add(safely)
