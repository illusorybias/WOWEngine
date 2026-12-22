local addonName, subNS = ...

-- Thin private-namespace bridge for WOWEngine_ForeverNemesis sub-addon (WOWEngine v1.72.0+)
-- Links this sub-addon's private NS table transparently onto WOWEngine's host NS
-- while keeping ForeverNemesisCore.lua, ForeverNemesisUI.lua & Media/ForeverNemesis-Icon.tga
-- 100% SHA-256 byte-identical with standalone ForeverNemesis (zero CurseForge folder collision;
-- auto-yields cleanly whenever standalone ForeverNemesis is installed).
local hostNS = _G.WOWEngineNS or _G.WOWEngine
if type(hostNS) == "table" and type(subNS) == "table" and subNS ~= hostNS then
    setmetatable(subNS, {
        __index = hostNS,
        __newindex = hostNS,
    })
    hostNS.subAddonLoaded = hostNS.subAddonLoaded or {}
    hostNS.subAddonLoaded[addonName or "WOWEngine_ForeverNemesis"] = true
end
