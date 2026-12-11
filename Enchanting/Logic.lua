local _, ns = ...
ns = ns or {}

local M = { key = "enchanting", label = "Enchants" }
ns.enchant = M

ns.DEFAULTS.enchantInviteMsg = "Inviting you for %s. Please trade me the mats first, then put your item in the 'will not be traded' slot. Tips appreciated!"
ns.DEFAULTS.enchantDoneMsg = "All done, thanks!"
M.OLD_DEFAULTS = {
    enchantInviteMsg = "Inviting you for %s. Please trade me the mats first, then put your item in the 'will not be traded' slot.",
    enchantDoneMsg = "All done, thanks! Any tip is appreciated.",
}

M.WORDS = { "ench", "enchant", "enchants", "enchanter", "chanter", "chant" }
local SKIP_WORDS = { "wts", "selling", "ty", "thx", "thanks", "thank" }

M.SLOTS = {
    { "Bracer", { "bracer", "bracers", "wrist" } },
    { "Boots", { "boots", "boot", "feet" } },
    { "Gloves", { "gloves", "glove", "hands" } },
    { "Chest", { "chest" } },
    { "Cloak", { "cloak", "back" } },
    { "Shield", { "shield" } },
    { "2H Weapon", { "2h" } },
    { "Weapon", { "weapon", "wep" } },
}

M.STATS = {
    Strength = { "strength", "str" },
    Agility = { "agility", "agi" },
    Stamina = { "stamina", "stam" },
    Intellect = { "intellect", "int" },
    Spirit = { "spirit", "spi" },
    Health = { "health", "hp" },
    Mana = { "mana" },
    Defense = { "defense", "def" },
    Resistance = { "resistance", "res" },
}

M.RANKS = { "minor", "lesser", "greater", "superior", "major" }

M.NICKNAMES = {
    { "crusader", "Enchant Weapon - Crusader" },
    { "fiery", "Enchant Weapon - Fiery Weapon" },
    { "lifestealing", "Enchant Weapon - Lifestealing" },
    { "icy", "Enchant Weapon - Icy Chill" },
    { "unholy", "Enchant Weapon - Unholy Weapon" },
    { "15 agi", "Enchant Gloves - Superior Agility" },
}

local function wordSet(msg)
    local words = {}
    for w in msg:lower():gmatch("%w+") do words[w] = true end
    return words
end

local function hasAny(words, list)
    for _, w in ipairs(list) do
        if words[w] then return true end
    end
    return false
end

local function slotOf(name) return name:match("^Enchant (.-) %- ") end
local function effectOf(name) return name:match(" %- (.+)$") or name end

local function sameSet(a, b)
    if #a ~= #b then return false end
    local seen = {}
    for _, x in ipairs(a) do seen[x] = true end
    for _, x in ipairs(b) do
        if not seen[x] then return false end
    end
    return true
end

function M.match(msg, recipes)
    local words, lower, groups = wordSet(msg), msg:lower(), {}
    local named = {}
    for _, slot in ipairs(M.SLOTS) do
        if hasAny(words, slot[2]) and not (slot[1] == "Weapon" and named["2H Weapon"]) then named[slot[1]] = true end
    end
    local function add(g)
        for _, old in ipairs(groups) do
            if sameSet(old, g) then return end
        end
        groups[#groups + 1] = g
    end
    for _, nick in ipairs(M.NICKNAMES) do
        local hit = nick[1]:find(" ") and lower:find(nick[1], 1, true) or words[nick[1]]
        local statPhrase = false
        for w in nick[1]:gmatch("%w+") do
            for _, list in pairs(M.STATS) do
                if hasAny({ [w] = true }, list) then statPhrase = true end
            end
        end
        local otherSlot = statPhrase and next(named) ~= nil and not named[slotOf(nick[2])]
        if hit and recipes[nick[2]] and not otherSlot then add({ nick[2] }) end
    end
    local rank
    for _, r in ipairs(M.RANKS) do
        if words[r] then rank = r:sub(1, 1):upper() .. r:sub(2) break end
    end
    local stats = {}
    for stat, list in pairs(M.STATS) do
        if hasAny(words, list) then stats[#stats + 1] = stat end
    end
    if #stats > 0 then
        for _, slot in ipairs(M.SLOTS) do
            if named[slot[1]] then
                local g = {}
                for name in pairs(recipes) do
                    local effect = effectOf(name)
                    if slotOf(name) == slot[1] and (not rank or effect:find(rank, 1, true)) then
                        for _, stat in ipairs(stats) do
                            if effect:find(stat, 1, true) then g[#g + 1] = name break end
                        end
                    end
                end
                table.sort(g)
                if #g > 0 then add(g) end
            end
        end
    end
    local single, out = {}, {}
    for _, g in ipairs(groups) do
        if #g == 1 then single[g[1]] = true end
    end
    for _, g in ipairs(groups) do
        local covered = false
        if #g > 1 then
            for _, name in ipairs(g) do
                if single[name] then covered = true end
            end
        end
        if not covered then out[#out + 1] = g end
    end
    return out
end

local function newJob(g)
    if #g == 1 then return { module = "enchanting", recipe = g[1], status = "waiting" } end
    return { module = "enchanting", candidates = g, status = "waiting" }
end

function M.jobs(msg, ctx)
    local words = wordSet(msg)
    if not ctx.nearby or hasAny(words, SKIP_WORDS) then return nil end
    if not ctx.whispered and not hasAny(words, M.WORDS) then return nil end
    local jobs = {}
    for _, g in ipairs(M.match(msg, ctx.recipes)) do jobs[#jobs + 1] = newJob(g) end
    if #jobs == 0 then return nil end
    return jobs
end

function M.pick(job, name)
    job.recipe, job.candidates = name, nil
end

function M.merge(c, msg, ctx, canAdd)
    if hasAny(wordSet(msg), SKIP_WORDS) then return false end
    local changed = false
    for _, g in ipairs(M.match(msg, ctx.recipes)) do
        local known, settle = false, nil
        for _, job in ipairs(c.jobs) do
            if job.module == "enchanting" then
                if #g == 1 and job.recipe == g[1] or job.candidates and sameSet(job.candidates, g) then known = true end
                if #g == 1 and job.candidates and not settle then
                    for _, name in ipairs(job.candidates) do
                        if name == g[1] then settle = job end
                    end
                end
            end
        end
        if settle then
            M.pick(settle, g[1])
            changed = true
        elseif not known and canAdd then
            c.jobs[#c.jobs + 1] = newJob(g)
            changed = true
        end
    end
    return changed
end

local function subtract(have, reagents)
    for id, n in pairs(reagents) do have[id] = (have[id] or 0) - n end
end

local function usedUp(c, ctx, have)
    for _, job in ipairs(c.jobs) do
        if job.module == "enchanting" and job.status == "done" then
            subtract(have, ctx.recipes[job.recipe] and ctx.recipes[job.recipe].reagents or {})
        end
    end
    return have
end

local function positive(have)
    local out = {}
    for id, n in pairs(have) do
        if n > 0 then out[id] = n end
    end
    return out
end

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

function M.remaining(c, ctx)
    local have = copy(c.mats)
    if ctx.trader and ctx.trader == c.name then
        for id, n in pairs(ctx.tradeItems or {}) do have[id] = (have[id] or 0) + n end
    end
    return usedUp(c, ctx, have)
end

function M.owed(c, ctx)
    return positive(usedUp(c, ctx, copy(c.mats)))
end

function M.needs(c, job, ctx)
    local recipe = ctx.recipes[job.recipe]
    local have, missing = M.remaining(c, ctx), {}
    for id, n in pairs(recipe and recipe.reagents or {}) do
        if (have[id] or 0) < n then missing[id] = n - (have[id] or 0) end
    end
    return missing
end

function M.ready(c, job, ctx)
    return job.recipe ~= nil and job.status == "waiting" and ctx.recipes[job.recipe] ~= nil
        and next(M.needs(c, job, ctx)) == nil
end

function M.extra(c, ctx)
    local have = M.remaining(c, ctx)
    for _, job in ipairs(c.jobs) do
        if job.module == "enchanting" and job.recipe and job.status == "waiting" and ctx.recipes[job.recipe] then
            subtract(have, ctx.recipes[job.recipe].reagents)
        end
    end
    return positive(have)
end

function M.paid(c, job) return job.status == "done" end
function M.done(c, job, now, ctx) return job.status == "done" and next(M.owed(c, ctx)) == nil end

function M.macro(name, id)
    if id then return "/run C_TradeSkillUI.CraftRecipe(" .. id .. ", 1)\n/click TradeRecipientItem7ItemButton" end
    return "/cast " .. name .. "\n/click TradeRecipientItem7ItemButton"
end

function M.cast(customers, now, ctx)
    if not ctx.slotItem or not ctx.trader or ctx.craftOpen == false then return nil end
    for _, c in ipairs(customers) do
        if c.name == ctx.trader and ns.ACTIVE[c.state] then
            for _, job in ipairs(c.jobs) do
                if job.module == "enchanting" and M.ready(c, job, ctx) then
                    return { macro = M.macro(job.recipe, ctx.recipes[job.recipe].id), label = effectOf(job.recipe) }
                end
            end
        end
    end
end

function M.finish(c, name)
    for _, job in ipairs(c.jobs) do
        if job.module == "enchanting" and job.recipe == name and job.status == "waiting" then
            job.status = "done"
            return job
        end
    end
end

function M.jobLabel(job)
    if job.recipe then return effectOf(job.recipe) end
    return (slotOf(job.candidates[1]) or "?") .. " enchant"
end

function M.canInvite() return true end

ns.register(M)

return ns
