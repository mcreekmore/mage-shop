local _, ns = ...

local M = ns.enchant

function M.charKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

local function itemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

function M.scan()
    if not GetNumCrafts then return end
    local old = MageShopDB.recipes[M.charKey()] or {}
    local store, any = {}, false
    for i = 1, GetNumCrafts() do
        local name = GetCraftInfo(i)
        if name and name:find("^Enchant ") then
            local reagents, names, complete = {}, {}, true
            for j = 1, GetCraftNumReagents(i) do
                local rname, _, count = GetCraftReagentInfo(i, j)
                local id = itemID(GetCraftReagentItemLink(i, j))
                if id and count then
                    reagents[id], names[id] = count, rname
                else
                    complete = false
                end
            end
            if complete then
                store[name] = { icon = GetCraftIcon(i), reagents = reagents, names = names }
            else
                store[name] = old[name]
            end
            any = true
        end
    end
    if not any then return end
    MageShopDB.recipes[M.charKey()] = store
    ns.ctx.recipes = store
    ns.refresh()
end
