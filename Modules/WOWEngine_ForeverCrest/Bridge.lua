local addonName, subNS = ...

-- Thin private-namespace bridge for WOWEngine_ForeverCrest sub-addon (WOWEngine v1.64.0+)
-- Links this sub-addon's private NS table transparently onto WOWEngine's host NS
-- while keeping ForeverCrestCore.lua, ForeverCrestUI.lua & Media/ForeverCrest-Icon.tga
-- 100% SHA-256 byte-identical with standalone ForeverCrest (zero CurseForge folder collision;
-- auto-yields cleanly whenever standalone ForeverCrest is installed).
local hostNS = _G.WOWEngineNS or _G.WOWEngine
if type(hostNS) == "table" and type(subNS) == "table" and subNS ~= hostNS then
    setmetatable(subNS, {
        __index = hostNS,
        __newindex = hostNS,
    })
    hostNS.subAddonLoaded = hostNS.subAddonLoaded or {}
    hostNS.subAddonLoaded[addonName or "WOWEngine_ForeverCrest"] = true
end
