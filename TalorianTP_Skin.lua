-- TalorianTP_Skin.lua - Делегирует фирменный скин WoW Prime в AttuneParser.Skin
local AP = rawget(_G, "AttuneParser")
if not (AP and AP.Skin) then return end

TalorianTP = TalorianTP or {}
TalorianTP.Skin = AP.Skin
