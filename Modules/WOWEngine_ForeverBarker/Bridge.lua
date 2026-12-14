local addonName, subNS = ...

-- Thin private-namespace bridge for WOWEngine_ForeverBarker sub-addon (WOWEngine v1.61.15+)
-- Links this sub-addon's private NS table transparently onto WOWEngine's host NS
-- while keeping ForeverBarkerData.lua, ForeverBarkerCore.lua, ForeverBarkerUI.lua & ForeverBarkerStatsUI.lua
-- 100% SHA-256 byte-identical with standalone ForeverBarker (zero CurseForge folder collision;
-- auto-yields cleanly whenever standalone ForeverBarker is installed).
local hostNS = _G.WOWEngineNS or _G.WOWEngine
if type(hostNS) == "table" and type(subNS) == "table" and subNS ~= hostNS then
    setmetatable(subNS, {
        __index = hostNS,
        __newindex = hostNS,
    })
    hostNS.subAddonLoaded = hostNS.subAddonLoaded or {}
    hostNS.subAddonLoaded[addonName or "WOWEngine_ForeverBarker"] = true
end
