-- PersianFA: show Project A-Life Creator labels/buttons in Persian.
-- Wraps ProjectALife.UI2Theme.humanLabel (used only to build the *displayed* caption);
-- the original English label is kept in baseTitle, so styles, tooltips and logic are untouched.
-- Translations come from A-Life's own key system (IGUI_ALifeUI_<hash>) via ProjectALife.Text.ui.
-- ASCII only: this file must not contain non-ASCII text.

local function patch()
    local A = ProjectALife
    local Theme = A and A.UI2Theme
    if type(Theme) ~= "table" or type(Theme.humanLabel) ~= "function" or Theme.pfaPatched then return end
    local original = Theme.humanLabel
    Theme.humanLabel = function(label, button)
        local out = original(label, button)
        if type(out) == "string" and out ~= "" and A.Text ~= nil and type(A.Text.ui) == "function" then
            local ok, translated = pcall(A.Text.ui, out)
            if ok and type(translated) == "string" and translated ~= "" then return translated end
        end
        return out
    end
    Theme.pfaPatched = true
    print("PersianFA: A-Life label hook installed")
end

patch()
Events.OnGameBoot.Add(patch)
Events.OnMainMenuEnter.Add(patch)
Events.OnGameStart.Add(patch)
