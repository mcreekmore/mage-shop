local _, ns = ...

local M = ns.enchant

function M.charKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

local function itemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

local function itemName(id)
    if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(id) end
    return GetItemInfo(id)
end

local LEGACY = {
    { num = "GetNumTradeSkills", info = "GetTradeSkillInfo", icon = "GetTradeSkillIcon", numReagents = "GetTradeSkillNumReagents",
        reagent = "GetTradeSkillReagentInfo", link = "GetTradeSkillReagentItemLink" },
    { num = "GetNumCrafts", info = "GetCraftInfo", icon = "GetCraftIcon", numReagents = "GetCraftNumReagents",
        reagent = "GetCraftReagentInfo", link = "GetCraftReagentItemLink" },
}

local function legacy(fns)
    local a = {}
    for k, fn in pairs(fns) do a[k] = _G[fn] end
    if not a.num then return end
    local out = {}
    for i = 1, a.num() do
        local name = a.info(i)
        if name then
            local reagents = {}
            for j = 1, a.numReagents(i) do
                local rname, _, count = a.reagent(i, j)
                reagents[j] = { id = itemID(a.link(i, j)), n = count, name = rname }
            end
            out[#out + 1] = { name = name, icon = a.icon(i), reagents = reagents }
        end
    end
    return out
end

local function modernReagents(id)
    local T, reagents = C_TradeSkillUI, {}
    if T.GetRecipeSchematic then
        local s = T.GetRecipeSchematic(id, false)
        for _, slot in ipairs(s and s.reagentSlotSchematics or {}) do
            if slot.required ~= false and slot.reagents and slot.reagents[1] then
                local rid = slot.reagents[1].itemID
                reagents[#reagents + 1] = { id = rid, n = slot.quantityRequired, name = rid and itemName(rid) }
            end
        end
    else
        for j = 1, T.GetRecipeNumReagents(id) do
            local rname, _, count = T.GetRecipeReagentInfo(id, j)
            reagents[j] = { id = itemID(T.GetRecipeReagentItemLink(id, j)), n = count, name = rname }
        end
    end
    return reagents
end

local function modern()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs) then return end
    local out = {}
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info and info.learned and info.name then
            out[#out + 1] = { id = id, name = info.name, icon = info.icon, reagents = modernReagents(id) }
        end
    end
    return out
end

local function save(list)
    local old = MageShopDB.recipes[M.charKey()] or {}
    local store, any = {}, false
    for _, r in ipairs(list or {}) do
        if r.name:find("^Enchant ") then
            local reagents, names, complete = {}, {}, #r.reagents > 0
            for _, x in ipairs(r.reagents) do
                if x.id and x.n and x.name then
                    reagents[x.id], names[x.id] = x.n, x.name
                else
                    complete = false
                    if x.id and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(x.id) end
                end
            end
            store[r.name] = complete and { id = r.id, icon = r.icon, reagents = reagents, names = names } or old[r.name]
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
    if save(modern()) then
        ns.ctx.craftOpen = true
        ns.refresh()
        return
    end
    for _, fns in ipairs(LEGACY) do
        if save(legacy(fns)) then return end
    end
end
