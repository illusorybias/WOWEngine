local addonName, subNS = ...

-- Thin private-namespace bridge for WOWEngine_Waves sub-addon (WOWEngine v1.61.9+)
-- Links this sub-addon's private NS table transparently onto WOWEngine's host NS
-- while keeping WavePlannerEngine.lua & WaveGanttUI.lua 100% byte-identical
-- with standalone ForeverWaves (zero CurseForge folder collision; auto-yields if standalone ForeverWaves loads).
local hostNS = _G.WOWEngineNS or _G.WOWEngine
if type(hostNS) == "table" and type(subNS) == "table" and subNS ~= hostNS then
    setmetatable(subNS, {
        __index = hostNS,
        __newindex = hostNS,
    })
    hostNS.subAddonLoaded = hostNS.subAddonLoaded or {}
    hostNS.subAddonLoaded[addonName or "WOWEngine_Waves"] = true
end
