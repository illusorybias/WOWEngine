local addonName, subNS = ...

-- Thin private-namespace bridge for WOWEngine_ForeverSense sub-addon (WOWEngine v1.63.0+)
-- Links this sub-addon's private NS table transparently onto WOWEngine's host NS
-- while keeping ForeverSenseCore.lua, ForeverSenseUI.lua, Bindings.xml & Media/ForeverSense-Icon.tga
-- 100% SHA-256 byte-identical with standalone ForeverSense (zero CurseForge folder collision;
-- auto-yields cleanly whenever standalone ForeverSense is installed).
local hostNS = _G.WOWEngineNS or _G.WOWEngine
if type(hostNS) == "table" and type(subNS) == "table" and subNS ~= hostNS then
    setmetatable(subNS, {
        __index = hostNS,
        __newindex = hostNS,
    })
    hostNS.subAddonLoaded = hostNS.subAddonLoaded or {}
    hostNS.subAddonLoaded[addonName or "WOWEngine_ForeverSense"] = true
end
