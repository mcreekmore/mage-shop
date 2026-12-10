local _, ns = ...
ns = ns or {}

local M = {}
ns.portal = M

local D = ns.DEFAULTS
D.minPayment = 0
D.portalSeconds = 60
D.runeWarn = 5
D.announceCast = true
D.inviteMsg = "Inviting you for a portal to %s. Please trade me your payment first, then I'll cast it."
D.askMsg = "Inviting you for a portal. Where would you like to go? Please trade me your payment first."
D.partyMsg = "Casting a portal to %s. If you asked for a different city, please wait for yours."
D.paidMsg = "Thanks! Casting your portal to %s now."

M.DESTS = {
    Alliance = {
        { "Stormwind", 10059, { "sw", "storm", "stormwind" } },
        { "Darnassus", 11419, { "darn", "darna", "darnassus" } },
        { "Exodar", 32266, { "exo", "exodar" } },
        { "Shattrath", 33691, { "shat", "shatt", "shattrath" } },
        { "Ironforge", 11416, { "if", "ironforge" } },
    },
    Horde = {
        { "Orgrimmar", 11417, { "org", "og", "orgri", "orgrimmar" } },
        { "Undercity", 11418, { "uc", "undercity" } },
        { "Thunder Bluff", 11420, { "tb", "thunder", "bluff", "thunderbluff" } },
        { "Silvermoon", 32267, { "smc", "silvermoon" } },
        { "Shattrath", 35717, { "shat", "shatt", "shattrath" } },
    },
}

local PORTAL_WORDS = { "port", "ports", "portal", "portals", "mage", "tele" }
local REQUEST_WORDS = { "port", "ports", "portal", "portals" }
local BUY_WORDS = { "wtb", "lf", "lfm", "need", "want", "buy", "buying", "can", "could", "pls", "plz", "please", "any", "anyone", "sell", "how", "get", "me" }
local SKIP_WORDS = { "wts", "selling", "ty", "thx", "thanks", "thank" }

local function hasAny(words, list)
    for _, w in ipairs(list) do
        if words[w] then return true end
    end
    return false
end

function M.parse(msg, faction, whispered)
    local words = {}
    local count = 0
    for w in msg:lower():gmatch("%a+") do
        if not words[w] then count = count + 1 end
        words[w] = true
    end
    if hasAny(words, SKIP_WORDS) then return nil end
    if not whispered and not hasAny(words, PORTAL_WORDS) then return nil end
    for _, d in ipairs(M.DESTS[faction] or {}) do
        for _, k in ipairs(d[3]) do
            if words[k] then return d[1], true end
        end
    end
    if hasAny(words, REQUEST_WORDS) and (hasAny(words, BUY_WORDS) or count == 1) then return nil, true end
end

local ORIGIN_WORDS = { from = true, ["in"] = true, at = true }

function M.parseRoute(msg, faction, here)
    if not M.parse(msg, faction, false) then return nil end
    local city = {}
    for _, d in ipairs(M.DESTS[faction] or {}) do
        for _, k in ipairs(d[3]) do
            if k ~= "if" then city[k] = d[1] end
        end
    end
    local prev, origin, dest = nil, false, nil
    for w in msg:lower():gmatch("%a+") do
        local c = city[w]
        if c == here then
            origin = origin or ORIGIN_WORDS[prev] or dest == nil
        elseif c then
            if dest and dest ~= c then return nil end
            dest = c
        end
        prev = w
    end
    return origin and dest or nil
end

function M.spell(faction, dest)
    for _, d in ipairs(M.DESTS[faction] or {}) do
        if d[1] == dest then return d[2] end
    end
end

function M.dest(faction, spellID)
    for _, d in ipairs(M.DESTS[faction] or {}) do
        if d[2] == spellID then return d[1] end
    end
end

function M.runeAlert(before, after, threshold)
    return before ~= nil and before > threshold and after <= threshold
end

return ns
