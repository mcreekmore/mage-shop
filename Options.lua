local _, ns = ...

local FIELDS = {
    { key = "minPayment", label = "Minimum payment in silver (0 = any amount)", silver = true },
    { key = "inviteTimeout", label = "Drop invites not accepted after (seconds)" },
    { key = "payTimeout", label = "Offer to kick non-payers after (seconds)" },
    { key = "portalSeconds", label = "Portal lasts (seconds)" },
    { key = "runeWarn", label = "Warn when Runes of Portals are at or below" },
    { key = "maxCustomers", label = "Max customers in the group (1-4)", min = 1, max = 4 },
    { key = "inviteMsg", label = "Invite whisper (%s = city)", text = true },
    { key = "askMsg", label = "Invite whisper when they didn't name a city (no %s)", text = true, noArgs = true },
    { key = "paidMsg", label = "Payment received whisper (%s = city)", text = true },
}

local function display(f)
    local v = ns.cfg[f.key]
    return f.silver and tostring(v / 100) or tostring(v)
end

local function parse(f, text)
    if f.text then
        local ok
        if f.noArgs then ok = pcall(string.format, text) else ok = pcall(string.format, text, "Orgrimmar") end
        if text ~= "" and ok then return text end
        return nil
    end
    local n = tonumber(text)
    if not n or n < (f.min or 0) or (f.max and n > f.max) then return nil end
    return math.floor(n * (f.silver and 100 or 1) + 0.5)
end

local panel = CreateFrame("Frame")
panel.name = "MageShop"
panel:Hide()

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("MageShop")

local profitText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
profitText:SetPoint("TOPLEFT", 16, -42)

local CHECKS = {
    { key = "inviteAnywhere", label = "Invite from anywhere (any Trade or global request, skip the same-zone check)" },
    { key = "soundOnInvite", label = "Play a sound and flash the taskbar when a buyer is invited" },
    { key = "showProfit", label = "Show profit on the panel" },
}

local y = -66
for _, f in ipairs(CHECKS) do
    local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", 12, y)
    check:SetScript("OnClick", function(self) ns.cfg[f.key] = self:GetChecked() end)
    local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    label:SetText(f.label)
    f.check = check
    y = y - 30
end

y = y - 14
for _, f in ipairs(FIELDS) do
    local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 16, y)
    label:SetText(f.label)

    local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", 22, y - 18)
    box:SetSize(f.text and 520 or 80, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(255)
    local function save()
        local v = parse(f, box:GetText())
        if v ~= nil then ns.cfg[f.key] = v end
        box:SetText(display(f))
        box:ClearFocus()
    end
    box:SetScript("OnEnterPressed", save)
    box:SetScript("OnEditFocusLost", save)
    box:SetScript("OnEscapePressed", function()
        box:SetText(display(f))
        box:ClearFocus()
    end)
    f.box = box
    y = y - 50
end

panel:SetScript("OnShow", function()
    local p, now = MageShopDB.profit, time()
    profitText:SetText(("Profit  -  Today: %s    Last 7 days: %s    Total: %s"):format(
        ns.coins(ns.sumDays(p, now, 1)), ns.coins(ns.sumDays(p, now, 7)), ns.coins(p.total)))
    for _, f in ipairs(CHECKS) do f.check:SetChecked(ns.cfg[f.key]) end
    for _, f in ipairs(FIELDS) do f.box:SetText(display(f)) end
end)

if Settings and Settings.RegisterCanvasLayoutCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
    ns.openOptions = function() Settings.OpenToCategory(category.ID) end
else
    InterfaceOptions_AddCategory(panel)
    ns.openOptions = function() InterfaceOptionsFrame_OpenToCategory(panel) end
end
