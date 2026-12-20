-- PersianFA: the right line order for long Persian texts.
--
-- The game has no right-to-left layout, so Persian texts are stored ready for display: shaped and
-- in reverse. One line looks right that way, but when the game broke a long text into lines by
-- itself, the first line held the END of the text. Here every line breaker gets the words in
-- reading order, breaks them as usual, and each finished line is turned back for display.
-- Texts without Persian pass through unchanged. ASCII only: no non-ASCII text in this file.

local Lines = {}
PersianFA_Lines = Lines

-- Arabic presentation forms, the letters every displayed Persian text is made of
local function isPersian(word)
    for i = 1, #word do
        local c = string.byte(word, i)
        if c ~= nil and c >= 64336 and c <= 65276 then return true end
    end
    return false
end

-- Reverses the word order, keeping runs of other words ("Knox Country") as they are. Doing it twice
-- gives the text back, so it turns display order into reading order and the other way round.
function Lines.flip(text)
    if type(text) ~= "string" or text == "" then return text end
    local groups, persian, open = {}, false, false
    for word in string.gmatch(text, "%S+") do
        if isPersian(word) then
            groups[#groups + 1] = word
            persian, open = true, false
        elseif open then
            groups[#groups] = groups[#groups] .. " " .. word
        else
            groups[#groups + 1] = word
            open = true
        end
    end
    if not persian or #groups < 2 then
        if persian then return groups[1] end
        return text
    end
    local out = {}
    for i = #groups, 1, -1 do out[#out + 1] = groups[i] end
    return table.concat(out, " ")
end

local function flipEach(text)
    if type(text) ~= "string" then return text end
    if string.find(text, "\n", 1, true) == nil then return Lines.flip(text) end
    local out, at = {}, 1
    while true do
        local nl = string.find(text, "\n", at, true)
        if nl == nil then out[#out + 1] = Lines.flip(string.sub(text, at)) break end
        out[#out + 1] = Lines.flip(string.sub(text, at, nl - 1))
        at = nl + 1
    end
    return table.concat(out, "\n")
end
Lines.flipEach = flipEach

-- A line breaker that runs out of room cuts the last word and adds "...". Persian letters are stored
-- last first, so the cut takes the START of the word: show only the dots instead of that stump.
local function tidyCut(line, whole)
    if type(line) ~= "string" or string.sub(line, -3) ~= "..." then return line end
    local word = string.match(line, "%S+$")
    if word == nil or word == "..." or not isPersian(word) then return line end
    if string.find(whole, word, 1, true) ~= nil then return line end   -- the text's own dots
    return string.sub(line, 1, #line - #word) .. "..."
end

-- rich text: words between <TAGS> are flipped, the tags stay where they are
local function flipRich(text)
    local out, at = {}, 1
    while true do
        local first = string.find(text, "[<\n]", at)
        local plain = string.sub(text, at, first and first - 1 or #text)
        if plain ~= "" then
            local turned = Lines.flip(plain)
            if turned ~= plain then
                if string.sub(plain, 1, 1) == " " then turned = " " .. turned end
                if string.sub(plain, -1) == " " then turned = turned .. " " end
            end
            out[#out + 1] = turned
        end
        if first == nil then break end
        local last = first
        if string.sub(text, first, first) == "<" then last = string.find(text, ">", first, true) or #text end
        out[#out + 1] = string.sub(text, first, last)
        at = last + 1
    end
    return table.concat(out)
end
Lines.flipRich = flipRich

local busy = false   -- inside one line breaker: one that it calls gets the words as they are

local function patchRich(class)
    if type(class) ~= "table" or type(class.paginate) ~= "function" or rawget(class, "pfaLines") then return end
    local original = class.paginate
    class.pfaLines = true
    class.paginate = function(self, ...)
        local text = self.text
        if busy or type(text) ~= "string" then return original(self, ...) end
        local fine, turned = pcall(flipRich, text)
        if not fine or turned == text then return original(self, ...) end
        self.text = turned
        local ok, err = pcall(original, self, ...)
        self.text = text
        if not ok then
            print("PersianFA: line order: " .. tostring(err))
            return original(self, ...)
        end
        if type(self.lines) == "table" then
            for i, line in pairs(self.lines) do self.lines[i] = Lines.flip(line) end
        end
    end
end

-- a function that takes a text (argument number at) and gives back its lines: a list, or one string
local function patchBreaker(owner, name, at)
    if type(owner) ~= "table" or type(owner[name]) ~= "function" then return end
    local mark = "pfaLines_" .. name
    if owner[mark] then return end
    owner[mark] = true
    local original = owner[name]
    owner[name] = function(a, b, c, d, e, f)
        local text = at == 1 and a or at == 2 and b or c
        if busy or type(text) ~= "string" then return original(a, b, c, d, e, f) end
        local turned = flipEach(text)
        if turned == text then return original(a, b, c, d, e, f) end
        if at == 1 then a = turned elseif at == 2 then b = turned else c = turned end
        busy = true
        local ok, result = pcall(original, a, b, c, d, e, f)
        busy = false
        if not ok then error(result) end
        if type(result) == "string" then return flipEach(tidyCut(result, turned)) end
        if type(result) == "table" then
            for i = 1, #result do result[i] = flipEach(tidyCut(result[i], turned)) end
        end
        return result
    end
end

local function patchTextManager()
    if __classmetatables == nil or TextManager == nil or TextManager.class == nil then return end
    local meta = __classmetatables[TextManager.class]
    local index = meta and meta.__index
    if type(index) ~= "table" or type(index.WrapText) ~= "function" or index.pfaLines then return end
    local original = index.WrapText
    index.pfaLines = true
    index.WrapText = function(self, font, text, width, maxLines, suffix)
        local turned = busy and text or flipEach(text)
        local result
        if maxLines == nil then result = original(self, font, turned, width)
        else result = original(self, font, turned, width, maxLines, suffix) end
        if turned == text then return result end
        return flipEach(tidyCut(result, turned))
    end
end

local function patchMods()
    local A = ProjectALife
    if type(A) == "table" then
        patchBreaker(A.SpeechBubbleLayout, "wrap", 1)
        patchBreaker(A.TalkCinema, "wrap", 2)
        patchBreaker(A.TalkCinema, "hardWrap", 1)
        patchBreaker(A.UI2Kit, "wrap", 2)
        patchBreaker(A.UI2Answer, "wrap", 2)
        patchBreaker(A.UI2Rows, "wrap", 2)
        patchBreaker(A.UiMetrics, "wrap", 2)
        patchBreaker(A.EndingCard, "wrap", 1)
        patchBreaker(A.FieldRadio, "wrap", 2)
        patchBreaker(A.RepScreen, "lines", 1)
    end
    local J = ProjectALifeJimmy
    if type(J) == "table" then
        patchBreaker(J.BaseManagerLayout, "wrap", 2)
        patchBreaker(J.GiftWindow, "wrap", 1)
        patchBreaker(J.FactionCards, "wrap", 1)
    end
end

local function patchAll()
    local ok, err = pcall(function()
        patchRich(ISRichTextPanel)
        patchRich(ISRichTextLayout)
        patchRich(ISPrintMediaTextPanel)
        patchTextManager()
        patchMods()
    end)
    if not ok then print("PersianFA: line order left as it was (" .. tostring(err) .. ")") end
end

patchAll()
Events.OnGameBoot.Add(patchAll)
Events.OnMainMenuEnter.Add(patchAll)
Events.OnGameStart.Add(patchAll)
