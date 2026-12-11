local _, ns = ...

local M = ns.portal
local RUNE_OF_PORTALS = 17032
local runes

local function countRunes()
    local count = (C_Item and C_Item.GetItemCount or GetItemCount)(RUNE_OF_PORTALS)
    if M.runeAlert(runes, count, ns.cfg.runeWarn) then
        PlaySound(8960, "Master")
        UIErrorsFrame:AddMessage(("Low on Runes of Portals: %d left"):format(count), 1, 0.2, 0.2)
    end
    runes = count
end

function M.available()
    for _, d in ipairs(M.DESTS[UnitFactionGroup("player")] or {}) do
        if IsSpellKnown(d[2]) then return true end
    end
    return false
end

function M.login()
    for k, v in pairs(M.OLD_DEFAULTS) do
        if ns.cfg[k] == v then ns.cfg[k] = ns.DEFAULTS[k] end
    end
    ns.ctx.sellable = function(dest)
        if dest ~= GetRealZoneText() and IsSpellKnown(M.spell(ns.ctx.faction, dest)) then return dest end
    end
    countRunes()
end

function M.status()
    local text = ("Runes of Portals: %d"):format(runes or 0)
    if (runes or 0) <= ns.cfg.runeWarn then return "|cffff3333" .. text .. "|r" end
    return text
end

function M.button(c, job, ctx)
    if not job.dest or c.state == "left" then return {} end
    return { {
        icon = ns.spellIcon(M.spell(ctx.faction, job.dest)),
        macro = "/cast Portal: " .. job.dest,
        lit = M.paid(c, job),
        always = true,
        tooltip = "Portal: " .. job.dest,
    } }
end

function M.tradeDone(c)
    local dest = M.onTrade(c)
    if dest then ns.whisper(c.name, ns.cfg.paidMsg, dest) end
end

function M.inviteWhisper(jobs)
    local dest = jobs[1].dest
    if dest then return ns.cfg.inviteMsg, dest end
    return ns.cfg.askMsg
end

M.events = {
    BAG_UPDATE_DELAYED = function()
        countRunes()
        ns.refresh()
    end,
    UNIT_SPELLCAST_START = function(unit, _, spellID)
        if unit ~= "player" or not ns.cfg.announceCast or not ns.open[M.key] or not IsInGroup() then return end
        local dest = M.dest(ns.ctx.faction, spellID)
        if dest then SendChatMessage(ns.cfg.partyMsg:format(dest), "PARTY") end
    end,
    UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
        if unit ~= "player" then return end
        local dest = M.onCast(ns.customers, spellID, ns.ctx)
        if not dest then return end
        ns.ctx.portalUntil[dest] = time() + ns.cfg.portalSeconds
        ns.refresh()
    end,
}

M.checks = {
    { key = "announceCast", label = "Tell the party which portal you're casting" },
}

M.fields = {
    { key = "minPayment", label = "Minimum payment in silver (0 = any amount)", silver = true },
    { key = "portalSeconds", label = "Portal lasts (seconds)" },
    { key = "runeWarn", label = "Warn when Runes of Portals are at or below" },
    { key = "inviteMsg", label = "Invite whisper (%s = city)", text = true },
    { key = "askMsg", label = "Whisper when they didn't name a city (no %s)", text = true, noArgs = true },
    { key = "paidMsg", label = "Payment received whisper (%s = city)", text = true },
    { key = "partyMsg", label = "Party message when you start casting a portal (%s = city)", text = true },
}
