local _, ns = ...

local M = ns.enchant

function M.charKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

local function itemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local APIS = {
    { num = "GetNumTradeSkills", info = "GetTradeSkillInfo", icon = "GetTradeSkillIcon", numReagents = "GetTradeSkillNumReagents",
        reagent = "GetTradeSkillReagentInfo", link = "GetTradeSkillReagentItemLink" },
    { num = "GetNumCrafts", info = "GetCraftInfo", icon = "GetCraftIcon", numReagents = "GetCraftNumReagents",
        reagent = "GetCraftReagentInfo", link = "GetCraftReagentItemLink" },
}

local function scanWith(fns)
    local a = {}
    for k, fn in pairs(fns) do a[k] = _G[fn] end
    if not a.num then return false end
    local old = MageShopDB.recipes[M.charKey()] or {}
    local store, any = {}, false
    for i = 1, a.num() do
        local name = a.info(i)
        if name and name:find("^Enchant ") then
            local reagents, names, complete = {}, {}, true
            for j = 1, a.numReagents(i) do
                local rname, _, count = a.reagent(i, j)
                local id = itemID(a.link(i, j))
                if id and count then
                    reagents[id], names[id] = count, rname
                else
                    complete = false
                end
            end
            if complete then
                store[name] = { icon = a.icon(i), reagents = reagents, names = names }
            else
                store[name] = old[name]
            end
            any = true
        end
    end
    if not any then return false end
    MageShopDB.recipes[M.charKey()] = store
    ns.ctx.recipes = store
    ns.refresh()
    return true
end

function M.scan()
    for _, fns in ipairs(APIS) do
        if scanWith(fns) then return end
    end
end
