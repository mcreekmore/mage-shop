local function record(what)
    MageShopTrace = MageShopTrace or {}
    if #MageShopTrace >= 50 then return end
    MageShopTrace[#MageShopTrace + 1] = { t = GetTime(), what = what, stack = debugstack(3, 6, 0) }
end

local function hook(tbl, name, label)
    if tbl and type(tbl[name]) == "function" then
        hooksecurefunc(tbl, name, function(...) record(label .. " " .. table.concat({ tostringall(...) }, ",")) end)
    end
end

hook(_G, "UninviteUnit", "UninviteUnit")
hook(_G, "LeaveParty", "LeaveParty")
hook(C_PartyInfo, "LeaveParty", "C_PartyInfo.LeaveParty")
hook(C_PartyInfo, "UninviteUnit", "C_PartyInfo.UninviteUnit")
hook(C_PartyInfo, "ConvertToRaid", "ConvertToRaid")
hook(C_PartyInfo, "ConvertToParty", "ConvertToParty")
hook(_G, "PromoteToLeader", "PromoteToLeader")
hook(_G, "SetLootMethod", "SetLootMethod")
hook(_G, "SendChatMessage", "SendChatMessage")

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_SYSTEM")
f:SetScript("OnEvent", function(_, _, msg)
    if issecretvalue and issecretvalue(msg) then return end
    if msg == ERR_NOT_IN_GROUP or msg:find("aren't in a party") then record("MESSAGE " .. msg) end
end)
