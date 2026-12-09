-- Pure decision logic: no WoW API calls, so tests/test_logic.lua can run it in plain Lua.
local _, ns = ...
ns = ns or {}

-- Every user setting; MageShop.lua swaps ns.cfg for the saved copy once SavedVariables load.
ns.DEFAULTS = {
    minPayment = 0, -- copper; 0 = any amount counts
    inviteTimeout = 60,
    payTimeout = 90,
    portalSeconds = 60,
    maxCustomers = 4,
    inviteMsg = "Inviting you for a portal to %s. Please trade me your payment first, then I'll cast it.",
    paidMsg = "Thanks! Casting your portal to %s now.",
}
ns.cfg = ns.DEFAULTS

-- Ironforge last: "if" is an English word, so it only wins when no other city matched.
ns.DESTS = {
    Alliance = {
        { "Stormwind", { "sw", "storm", "stormwind" } },
        { "Darnassus", { "darn", "darna", "darnassus" } },
        { "Exodar", { "exo", "exodar" } },
        { "Shattrath", { "shat", "shatt", "shattrath" } },
        { "Ironforge", { "if", "ironforge" } },
    },
    Horde = {
        { "Orgrimmar", { "org", "og", "orgri", "orgrimmar" } },
        { "Undercity", { "uc", "undercity" } },
        { "Thunder Bluff", { "tb", "thunder", "bluff", "thunderbluff" } },
        { "Silvermoon", { "smc", "silvermoon" } },
        { "Shattrath", { "shat", "shatt", "shattrath" } },
    },
}

local PORTAL_WORDS = { "port", "ports", "portal", "portals", "mage", "tele" }
local SELLER_WORDS = { "wts", "selling" }

-- Returns the destination a buyer asked for, or nil. Public chat must also mention a portal.
function ns.parse(msg, faction, whispered)
    local words = {}
    for w in msg:lower():gmatch("%a+") do words[w] = true end
    for _, w in ipairs(SELLER_WORDS) do
        if words[w] then return nil end
    end
    if not whispered then
        local asked = false
        for _, w in ipairs(PORTAL_WORDS) do asked = asked or words[w] == true end
        if not asked then return nil end
    end
    for _, d in ipairs(ns.DESTS[faction] or {}) do
        for _, k in ipairs(d[2]) do
            if words[k] then return d[1] end
        end
    end
end

local ACTIVE = { invited = true, joined = true, paid = true, ported = true }

-- One customer per destination, and never while that portal is still open (they'd hop in free).
function ns.canInvite(customers, dest, now, portalUntil)
    if (portalUntil[dest] or 0) > now then return false end
    local n = 0
    for _, c in ipairs(customers) do
        if ACTIVE[c.state] then
            n = n + 1
            if c.dest == dest then return false end
        end
    end
    return n < ns.cfg.maxCustomers
end

-- What the big button should do next: cast for a paid customer, else kick a non-payer or a finished one.
function ns.nextAction(customers, now, portalUntil)
    for _, c in ipairs(customers) do
        if c.state == "paid" then
            return { macro = "/cast Portal: " .. c.dest, label = "Portal: " .. c.dest }
        end
    end
    for _, c in ipairs(customers) do
        local overdue = c.state == "joined" and now - c.t > ns.cfg.payTimeout
        local done = c.state == "ported" and (portalUntil[c.dest] or 0) <= now
        if overdue or done then
            return { macro = "/uninvite " .. c.name, label = "Kick " .. c.name .. (overdue and " (no pay)" or " (done)") }
        end
    end
end

return ns
