local _, ns = ...
ns = ns or {}

local M = { key = "portals", label = "Portals" }
ns.portal = M

local D = ns.DEFAULTS
D.minPayment = 0
D.portalSeconds = 60
D.runeWarn = 5
D.announceCast = true
D.inviteMsg = "Inviting you for a portal to %s. Please trade me your payment first, then I'll cast it."
D.askMsg = "Which city would you like a portal to? Whisper me the name and I'll invite you."
D.partyMsg = "Casting a portal to %s. If you asked for a different city, please wait for yours."
M.OLD_DEFAULTS = {
    askMsg = "Inviting you for a portal. Where would you like to go? Please trade me your payment first.",
}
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
        if c == here and prev ~= "to" then
            origin = origin or ORIGIN_WORDS[prev] or dest == nil
        elseif c then
            if ORIGIN_WORDS[prev] then return nil end -- "from org": they're somewhere else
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

local function portalJob(c)
    for _, job in ipairs(c.jobs) do
        if job.module == "portals" then return job end
    end
end

function M.jobs(msg, ctx)
    local dest, asked = M.parseRoute(msg, ctx.faction, ctx.zone), false
    if not dest and ctx.nearby then dest, asked = M.parse(msg, ctx.faction, ctx.whispered) end
    dest = dest and ctx.sellable(dest)
    if not dest and not asked then return nil end
    return { { module = "portals", dest = dest, status = "waiting" } }
end

function M.merge(c, msg, ctx, canAdd)
    local job = portalJob(c)
    if job and job.dest and c.state ~= "queued" or not job and not canAdd then return false end
    local dest = M.parse(msg, ctx.faction, true)
    dest = dest and ctx.sellable(dest)
    if not dest then return false end
    if job then
        job.dest = dest
    else
        c.jobs[#c.jobs + 1] = { module = "portals", dest = dest, status = "waiting" }
    end
    return true
end

local function portalOpen(ctx, now)
    for _, untilT in pairs(ctx.portalUntil) do
        if untilT > now then return true end
    end
    return false
end

function M.ask(jobs)
    for _, job in ipairs(jobs) do
        if job.module == "portals" and not job.dest then return ns.cfg.askMsg end
    end
end

function M.canInvite(customers, jobs, now, ctx)
    if portalOpen(ctx, now) then return false end
    for _, new in ipairs(jobs) do
        if new.module == "portals" and new.dest then
            for _, c in ipairs(customers) do
                local job = ns.ACTIVE[c.state] and portalJob(c)
                if job and job.dest == new.dest then return false end
            end
        end
    end
    return true
end

function M.paid(c, job)
    return c.amount > 0 and c.amount >= ns.cfg.minPayment
end

function M.ready(c, job)
    return job.dest ~= nil and job.status == "paid"
end

function M.done(c, job, now, ctx)
    return job.status == "ported" and (ctx.portalUntil[job.dest] or 0) <= now
end

function M.cast(customers, now, ctx)
    for _, c in ipairs(customers) do
        local job = ns.ACTIVE[c.state] and portalJob(c)
        if job and M.ready(c, job) then
            return { macro = "/cast Portal: " .. job.dest, label = "Portal: " .. job.dest }
        end
    end
end

local PAYABLE = { queued = true, invited = true, pending = true, joined = true }

function M.onTrade(c)
    if not PAYABLE[c.state] then return nil end
    local job = portalJob(c)
    if job and job.status == "waiting" and M.paid(c, job) then
        job.status = "paid"
        return job.dest or "your city"
    end
end

function M.onCast(customers, spellID, ctx)
    local dest = M.dest(ctx.faction, spellID)
    if not dest then return nil end
    for _, c in ipairs(customers) do
        local job = portalJob(c)
        if job and job.dest == dest and job.status == "paid" then job.status = "ported" end
    end
    return dest
end

function M.wanders(c, job)
    return job.status ~= "waiting"
end

function M.stole(c, ctx)
    if not portalOpen(ctx, ctx.now) then return false end
    local job = portalJob(c)
    return not (job and job.status ~= "waiting")
end

function M.jobLabel(job)
    return job.dest or "where?"
end

ns.register(M)

return ns
