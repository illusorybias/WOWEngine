local addonName, subNS = ...

-- Thin private-namespace bridge for WOWEngine_ForeverPort sub-addon (WOWEngine v1.61.14+)
-- Links this sub-addon's private NS table transparently onto WOWEngine's host NS
-- while keeping ForeverPortInns.lua, ForeverPortCore.lua, ForeverPortUI.lua & ForeverPortStatsUI.lua
-- 100% SHA-256 byte-identical with standalone ForeverPort (zero CurseForge folder collision;
-- auto-yields cleanly whenever standalone ForeverPort is installed).
local hostNS = _G.WOWEngineNS or _G.WOWEngine
if type(hostNS) == "table" and type(subNS) == "table" and subNS ~= hostNS then
    setmetatable(subNS, {
        __index = hostNS,
        __newindex = hostNS,
    })
    hostNS.subAddonLoaded = hostNS.subAddonLoaded or {}
    hostNS.subAddonLoaded[addonName or "WOWEngine_ForeverPort"] = true
end
