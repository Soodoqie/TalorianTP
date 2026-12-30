-- TalorianTP_Skin.lua - Делегирует фирменный скин WoW Prime в AttuneParser.Skin
local AP = rawget(_G, "AttuneParser")
if not (AP and AP.Skin and (tonumber(AP.TTP_API) or 0) >= 2) then return end

TalorianTP = TalorianTP or {}
TalorianTP.Skin = AP.Skin
