local _, ns = ...

local M = ns.enchant

local RANKS = { 7411, 7412, 7413, 13920, 28029 }

local function hasEnchanting()
    for _, id in ipairs(RANKS) do
        if IsSpellKnown(id) then return true end
    end
    return false
end

function M.available()
    return hasEnchanting() or MageShopDB.recipes[M.charKey()] ~= nil
end

function M.login()
    for k, v in pairs(M.OLD_DEFAULTS) do
        if ns.cfg[k] == v then ns.cfg[k] = ns.DEFAULTS[k] end
    end
    ns.ctx.recipes = MageShopDB.recipes[M.charKey()] or {}
    if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe then ns.ctx.craftOpen = false end
end

function M.status()
    if next(ns.ctx.recipes) == nil then return "|cffffd100Open your enchanting window once|r" end
    if ns.ctx.craftOpen == false then return "|cffffd100Open your enchanting window to enchant|r" end
end

local function itemName(ctx, id)
    for _, r in pairs(ctx.recipes) do
        if r.names[id] then return r.names[id] end
    end
    return C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or "item " .. id
end

local function list(ctx, items)
    local parts = {}
    for id, n in pairs(items) do parts[#parts + 1] = n .. " " .. itemName(ctx, id) end
    table.sort(parts)
    return table.concat(parts, ", ")
end

function M.button(c, job, ctx)
    if c.state == "left" then return {} end
    if job.candidates then
        local out = {}
        for _, name in ipairs(job.candidates) do
            local r = ctx.recipes[name]
            out[#out + 1] = {
                icon = r and r.icon,
                tooltip = "Pick " .. name,
                onClick = function()
                    M.pick(job, name)
                    ns.refresh()
                end,
            }
        end
        return out
    end
    local r = ctx.recipes[job.recipe]
    local needs = job.status == "waiting" and M.needs(c, job, ctx) or {}
    local tip = job.recipe .. (job.status == "done" and "\nDone" or next(needs) and ("\nNeeds " .. list(ctx, needs)) or "")
    return { {
        icon = r and r.icon,
        macro = M.macro(job.recipe, r and r.id),
        lit = M.ready(c, job, ctx) and ctx.trader == c.name and ctx.slotItem and ctx.craftOpen ~= false,
        tooltip = tip,
    } }
end

function M.rowText(c, ctx)
    local parts = {}
    for _, job in ipairs(c.jobs) do
        if job.module == "enchanting" and job.recipe and job.status == "waiting" then
            local needs = M.needs(c, job, ctx)
            if next(needs) then
                parts[#parts + 1] = M.jobLabel(job) .. " needs " .. list(ctx, needs)
                break
            end
        end
    end
    local extra = M.extra(c, ctx)
    if next(extra) then parts[#parts + 1] = "extra: " .. list(ctx, extra) end
    if #parts > 0 then return table.concat(parts, "  ") end
end

local function bagSlots(bag)
    return (C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots)(bag)
end

local function bagItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.stackCount, info.isLocked end
        return nil
    end
    local _, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
    return id, count, locked
end

local function fillTrade(items, ctx)
    if next(items) == nil then print("MageShop: nothing left to return") return end
    if CursorHasItem() then ClearCursor() end
    local split = C_Container and C_Container.SplitContainerItem or SplitContainerItem
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    local taken = {}
    for i = 1, 6 do taken[i] = GetTradePlayerItemInfo(i) ~= nil end
    local function nextFree()
        for i = 1, 6 do
            if not taken[i] then
                taken[i] = true
                return i
            end
        end
    end
    for id, left in pairs(items) do
        for bag = 0, 4 do
            for s = 1, bagSlots(bag) do
                local bid, count, locked = bagItem(bag, s)
                if left > 0 and bid == id and not locked then
                    local free = nextFree()
                    if not free then
                        print("MageShop: not enough trade slots, return the rest in another trade")
                        return
                    end
                    local take = math.min(count, left)
                    if take == count then pickup(bag, s) else split(bag, s, take) end
                    ClickTradeButton(free)
                    left = left - take
                end
            end
        end
        if left > 0 then print(("MageShop: couldn't find %d %s in your bags"):format(left, itemName(ctx, id))) end
    end
end

local function stillOwed(c, ctx)
    local owed = M.owed(c, ctx)
    if ctx.trader == c.name then
        for id, n in pairs(ctx.givenItems or {}) do
            if owed[id] then
                owed[id] = owed[id] - n
                if owed[id] <= 0 then owed[id] = nil end
            end
        end
    end
    return owed
end

M.rowButton = {
    text = "Return",
    shown = function(c, ctx) return next(M.owed(c, ctx)) ~= nil end,
    enabled = function(c, ctx) return ctx.trader == c.name and next(stillOwed(c, ctx)) ~= nil end,
    onClick = function(c, ctx) fillTrade(stillOwed(c, ctx), ctx) end,
}

function M.tradeDone(c)
    if not c.enchantCast then return end
    local job = M.finish(c, c.enchantCast)
    c.enchantCast = nil
    if not job then return end
    for _, j in ipairs(c.jobs) do
        if j.module == "enchanting" and j.status ~= "done" then return end
    end
    ns.whisper(c.name, ns.cfg.enchantDoneMsg)
end

function M.inviteWhisper(jobs)
    local labels = {}
    for _, job in ipairs(jobs) do
        if job.module == "enchanting" then labels[#labels + 1] = M.jobLabel(job) end
    end
    return ns.cfg.enchantInviteMsg, table.concat(labels, ", ")
end

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and GetSpellInfo(id)
end

M.events = {
    CRAFT_SHOW = M.scan,
    CRAFT_UPDATE = M.scan,
    TRADE_SKILL_SHOW = M.scan,
    TRADE_SKILL_UPDATE = M.scan,
    TRADE_SKILL_LIST_UPDATE = M.scan,
    TRADE_SKILL_DATA_SOURCE_CHANGED = M.scan,
    TRADE_SKILL_CLOSE = function()
        if ns.ctx.craftOpen then
            ns.ctx.craftOpen = false
            ns.refresh()
        end
    end,
    UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
        if unit ~= "player" or not ns.ctx.trader then return end
        local name = spellName(spellID)
        local c = name and ns.ctx.recipes[name] and ns.find(ns.ctx.trader)
        if c then
            c.enchantCast = name
            ns.refresh()
        end
    end,
}

M.fields = {
    { key = "enchantInviteMsg", label = "Invite whisper (%s = enchants)", text = true },
    { key = "enchantDoneMsg", label = "Whisper when all their enchants are done (no %s)", text = true, noArgs = true },
}
