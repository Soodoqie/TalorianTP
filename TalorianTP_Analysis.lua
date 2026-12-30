-- TalorianTP_Analysis.lua - Модуль анализа поглощения/ковки и окно "Атлас и Топ" (на базе AttuneParser)
local AP = rawget(_G, "AttuneParser")
local TTP = rawget(_G, "TalorianTP")
local NS = TTP and TTP._ns
if not (AP and NS) then return end

local ADDON_PREFIX = NS.ADDON_PREFIX
local RAID_DESTS = NS.RAID_DESTS
local DUNGEONS_WOTLK = NS.DUNGEONS_WOTLK
local DUNGEONS_TBC = NS.DUNGEONS_TBC
local DUNGEONS_VANILLA = NS.DUNGEONS_VANILLA
local PS = NS.PS
local FindDestByName = NS.FindDestByName
local FormatStatValue = AP.FormatStatValue
local IsInstanceLocked = NS.IsInstanceLocked
local RaiseFrameFront = AP.RaiseFrameFront
local RegisterSpecialFrame = AP.RegisterSpecialFrame
local ResolveIcon = AP.ResolveIcon
local ShowDestTooltip = NS.ShowDestTooltip
local TalorianTP_Norm = AP.NormWords
local Utf8CropChars = AP.Utf8CropChars

---------------------------------------------------------------------------
-- Модуль анализа поглощенных предметов и ковки
---------------------------------------------------------------------------
local function SetupFloatingFrame(f, name, w, h, center, trackUserMoved)
    f:SetSize(w, h)
    if center then f:SetPoint("CENTER", 0, 0) end
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    if trackUserMoved then
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); self._userMoved = true end)
    else
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    end
    PS.ApplyWindow(f)
    RegisterSpecialFrame(name)
    return f
end

local analysisFrame = nil
local parsedData = {
    total = 0,
    absorbedCount = 0,
    basic = 0,
    epic = 0,
    legendary = 0,
    titanic = 0,
    byLevel = {},
    flatList = {},
}

local itemForgeCache = {}
function TalorianTP_GetItemForgeInfo(itemId)
    return itemForgeCache[tonumber(itemId)]
end

local function GetItemForgeTier(itemName, itemLink)
    local name = itemName or ""
    if name == "" and itemLink then
        name = itemLink:match("%[(.-)%]") or ""
    end
    -- Сопоставление суффикса названия только в квадратных скобках, чтобы исключить ложные совпадения в описании предметов
    if name:find("%[Титанический%]") or name:find("%[титанический%]") then
        return 4, "Титанический", "00ffff"
    elseif name:find("%[Легендарный%]") or name:find("%[легендарный%]") then
        return 3, "Легендарный", "ff8000"
    elseif name:find("%[Эпический%]") or name:find("%[эпический%]") then
        return 2, "Эпический", "a335ee"
    else
        return 1, "Базовый", "ffffff"
    end
end

local function UpdateItemForgeCache(itemId, tierNum, isAbs, pct, hasForgeLine, absorbedTier, ilvl, isHeroic)
    if not itemId then return end
    local prev = itemForgeCache[itemId]
    local prevTier = prev and prev.tier or 1
    local prevAbsTier = prev and prev.absTier or 0
    local newTier = math.max(tierNum or 1, prevTier)
    local newAbsTier = math.max(absorbedTier or 0, prevAbsTier)
    local newAbs = (isAbs and true) or (prev and prev.isAbs) or false
    local newPct = math.max(pct or 0, prev and prev.pct or 0)
    local newHf = (hasForgeLine and true) or (prev and prev.hasForgeLine) or false
    local newIlvl = (ilvl and ilvl > 0 and ilvl) or (prev and prev.ilvl) or 0
    local newHeroic = (isHeroic and true) or (prev and prev.isHeroic) or false
    itemForgeCache[itemId] = {
        tier = newTier,
        absTier = newAbsTier,
        isAbs = newAbs,
        pct = newPct,
        hasForgeLine = newHf,
        ilvl = newIlvl,
        isHeroic = newHeroic,
    }
    local pac = rawget(_G, "PrimeAttuneCore")
    if pac and (newAbs or newAbsTier > 1) then
        if pac.forgeTierCache then pac.forgeTierCache[itemId] = newAbsTier end
        if pac.absorbedCache and newAbs then pac.absorbedCache[itemId] = true end
    end
    return itemForgeCache[itemId]
end

-- Быстрый неблокирующий сбор данных поглощенных и кованых предметов через AttuneParser
local lastScanKey = nil
function TalorianTP_ScanAbsorbedItems(force)
    if AP.IsAttuneReady then AP:IsAttuneReady() end
    local curScanKey = tostring(AP and AP._ownedEpoch or 0) .. ":" .. tostring(AP and AP._dataEpoch or 0) .. ":" .. tostring(TalorianTP and TalorianTP._ownedRev or 0)
    if not force and lastScanKey == curScanKey then
        return parsedData
    end
    lastScanKey = nil
    itemForgeCache = {}
    parsedData = {
        total = 0,
        absorbedCount = 0,
        basic = 0,
        epic = 0,
        legendary = 0,
        titanic = 0,
        byLevel = {},
        flatList = {},
    }

    local recordsByItem = {}
    local waitingForItem = false
    local tierPct = AP.TIER_PCT or { [0] = 20, [1] = 30, [2] = 50, [3] = 90 }

    local function uiTierFromServer(doneTier)
        if doneTier == 3 then return 4, "Титанический", "00ffff"
        elseif doneTier == 2 then return 3, "Легендарный", "ff8000"
        elseif doneTier == 1 then return 2, "Эпический", "a335ee"
        else return 1, "Без ковки", "ffffff" end
    end

    local function upsertRecord(itemId, link, inBagOrGear, srvInstTier)
        if not itemId or itemId <= 0 then return end
        local sfx = (link and AP.ExtractSuffix and AP.ExtractSuffix(link)) or 0
        local recMeta = (AP.ParseItemRecord) and AP.ParseItemRecord(itemId) or nil
        local stSrv = (AP.GetItemServerStatus) and AP:GetItemServerStatus(itemId, sfx) or nil
        local doneTier = stSrv and stSrv.doneTier or -1
        local effPct = stSrv and stSrv.curPct or 0
        if not stSrv then
            local fnAbsTier = rawget(_G, "CustomAttuneAbsorbedTier")
            if type(fnAbsTier) == "function" then
                local ok, at = pcall(fnAbsTier, itemId, sfx)
                if ok and type(at) == "number" and at >= 0 then
                    doneTier = math.min(3, at)
                    effPct = tierPct[doneTier] or 100
                end
            end
        end
        local heldTier = srvInstTier or (AP.forgeByEntry and AP.forgeByEntry[itemId]) or nil

        if not inBagOrGear and doneTier < 0 then
            return
        end

        local iName, _, iQual, iIlvl, iReqLvl, _, _, _, iEquip, iTex = GetItemInfo(itemId)
        local equipLoc = (recMeta and (tonumber(recMeta.inv) or 0) > 0) or (iEquip and iEquip ~= "")
        if not equipLoc and doneTier < 0 then
            if not iName and (heldTier or 0) > 0 then waitingForItem = true end
            return
        end
        if recMeta and recMeta.noAttune then return end

        if inBagOrGear and doneTier < 0 and link then
            local hdrTier = select(1, GetItemForgeTier(iName, link))
            if (hdrTier or 1) <= 1 and effPct <= 0 and (not heldTier or heldTier <= 0) then
                return
            end
        end

        -- A higher forge in a bag is a candidate for absorption, not proof
        -- that the account has already completed that tier.
        local uiTier, tierName, tierCol = uiTierFromServer(math.max(0, doneTier, heldTier or -1))
        local absorbedTier = math.max(0, doneTier + 1)
        local isDoneMax = doneTier >= 3
        if doneTier >= 0 then effPct = math.max(effPct, tierPct[doneTier] or 0) end

        local ilvl = (recMeta and recMeta.ilvl and recMeta.ilvl > 0 and recMeta.ilvl) or iIlvl or 0
        local reqLvl = (recMeta and recMeta.req and recMeta.req > 0 and recMeta.req) or iReqLvl or 80
        local srcLabel = nil
        if recMeta and recMeta.primaryZone and recMeta.primaryZone > 0 and AP.Data and AP.Data.Zones and AP.Data.Zones[recMeta.primaryZone] then
            srcLabel = AP.Data.Zones[recMeta.primaryZone].name
        end

        local displayName = iName or (recMeta and recMeta.name ~= "" and recMeta.name) or ("Предмет #" .. itemId)
        UpdateItemForgeCache(itemId, uiTier, isDoneMax, effPct, uiTier > 1, absorbedTier, ilvl, false)

        local prev = recordsByItem[itemId]
        if prev then
            if uiTier > prev.tier then
                prev.tier, prev.tierName, prev.tierCol = uiTier, tierName, tierCol
            end
            prev.absTier = math.max(prev.absTier, absorbedTier)
            if absorbedTier > 0 then prev.hasAbsorption = true end
            if effPct > (prev.pct or 0) then prev.pct = effPct end
            if isDoneMax then prev.isAbsorbed = true end
            if link and link:find("item:%d+:") then prev.link = link end
            if iName and (prev.name:find("^Предмет #") or prev.name:find("^#")) then prev.name = iName end
            if iTex then prev.icon = iTex end
            return
        end

        recordsByItem[itemId] = {
            id = itemId,
            name = displayName,
            link = link or ("item:" .. itemId),
            tier = uiTier,
            absTier = absorbedTier,
            tierName = tierName,
            tierCol = tierCol,
            level = reqLvl,
            quality = (recMeta and recMeta.quality and recMeta.quality > 0 and recMeta.quality) or iQual or 4,
            icon = iTex or "Interface\\Icons\\INV_Misc_QuestionMark",
            isAbsorbed = isDoneMax,
            pct = effPct,
            hasAbsorption = (doneTier >= 0) or (effPct > 0),
            sourceLabel = srcLabel,
        }
    end

    -- 1. Экипировка и открытые сумки (с тирами ковки из AttuneParser)
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local t = AP.forgeEquip and AP.forgeEquip[slot] or nil
            upsertRecord(tonumber(link:match("item:(%d+)")), link, true, t)
        end
    end
    for bag = 0, 4 do
        local num = GetContainerNumSlots(bag) or 0
        for slot = 1, num do
            local link = GetContainerItemLink(bag, slot)
            if link then
                local t = AP.forgeBag and AP.forgeBag[bag] and AP.forgeBag[bag][slot] or nil
                upsertRecord(tonumber(link:match("item:(%d+)")), link, true, t)
            end
        end
    end

    -- 2. Поглощенные предметы аккаунта (без синхронных вызовов GameTooltip:SetHyperlink)
    local g = rawget(_G, "CustomAttuneAbsorbedSet")
    if g and type(g) == "table" then
        for entry, isAbsVal in pairs(g) do
            if isAbsVal and type(entry) == "number" and entry > 0 then
                upsertRecord(entry, "item:" .. entry, false)
            end
        end
    end

    for _, rec in pairs(recordsByItem) do
        parsedData.total = parsedData.total + 1
        if rec.tier == 4 then
            parsedData.titanic = parsedData.titanic + 1
        elseif rec.tier == 3 then
            parsedData.legendary = parsedData.legendary + 1
        elseif rec.tier == 2 then
            parsedData.epic = parsedData.epic + 1
        else
            parsedData.basic = parsedData.basic + 1
        end
        if rec.isAbsorbed then
            parsedData.absorbedCount = parsedData.absorbedCount + 1
        end
        local lvl = rec.level or 80
        parsedData.byLevel[lvl] = parsedData.byLevel[lvl] or {}
        table.insert(parsedData.byLevel[lvl], rec)
    end

    local lvls = {}
    for lvl in pairs(parsedData.byLevel) do
        table.insert(lvls, lvl)
    end
    table.sort(lvls, function(a, b) return a > b end)

    parsedData.flatList = {}
    for _, lvl in ipairs(lvls) do
        local items = parsedData.byLevel[lvl]
        table.sort(items, function(a, b)
            if a.tier ~= b.tier then return a.tier > b.tier end
            if a.pct ~= b.pct then return a.pct > b.pct end
            return (a.name or "") < (b.name or "")
        end)
        table.insert(parsedData.flatList, { isHeader = true, level = lvl, count = #items })
        for _, it in ipairs(items) do
            table.insert(parsedData.flatList, it)
        end
    end

    if AP.GetOwnedUpgradeCandidates then
        local ready = AP:GetOwnedUpgradeCandidates()
        parsedData.readyCount = #ready
        local rSum = 0
        for _, it in ipairs(ready) do rSum = rSum + (it.gainNowStats or 0) end
        parsedData.readyStats = rSum
    end

    if not waitingForItem then lastScanKey = curScanKey end
    return parsedData
end

function TalorianTP_PrintAnalysisToChat()
    local d = TalorianTP_ScanAbsorbedItems()
    TTP.Chat("|cff38bdf8[TalorianTP]|r Сводка поглощения и ковки:")
    TTP.Chat(string.format("  Всего найдено: |cff40ff40%d|r шт. (Завершено на Титаническом 90%%: |cffffd200%d|r)", d.total, d.absorbedCount))
    TTP.Chat(string.format("  |cff00ffffТитанических:|r %d | |cffff8000Легендарных:|r %d | |cffa335eeЭпических:|r %d | |cffffffffОбычных:|r %d",
        d.titanic, d.legendary, d.epic, d.basic))
end

do
    local EXP_KIND_BTNS = {
        { id = "all",     label = "Все",        w = 44 },
        { id = "raid",    label = "Рейды", w = 54 },
        { id = "dungeon", label = "Данжи", w = 54 },
    }
    local EXP_ERA_BTNS = {
        { id = "all",     label = "Все эры", w = 54 },
        { id = "WotLK",   label = "WotLK",   w = 46 },
        { id = "TBC",     label = "TBC",     w = 36 },
        { id = "Classic", label = "Классика", w = 58 },
    }
    if AP.isHardmode then
        for _, name in ipairs({"Cata","MoP","WoD"}) do
            EXP_ERA_BTNS[#EXP_ERA_BTNS + 1] = {id=name, label=name, w=39}
        end
    end
    local EXP_DIFF_BTNS = {
        { id = 0, label = "Все реж.",              w = 62 },
        { id = 1, label = "|cff7dd3fc10 об|r", w = 48, dungeon = "|cff7dd3fcОб|r",
            mixed = "|cff7dd3fcОб/10|r", mode = "|cff7dd3fcОбычный|r" },
        { id = 2, label = "|cff7dd3fc25 об|r", w = 48, dungeon = "|cfffbbf24Гер|r",
            mixed = "|cfffbbf24Гер|r/|cff7dd3fc25|r", mode = "|cfffbbf24Героический|r" },
        { id = 3, label = "|cfffbbf2410 гер|r",    w = 52 },
        { id = 4, label = "|cfffbbf2425 гер|r",    w = 52 },
    }
    local EXP_STATUS_BTNS = {
        { id = "need",  label = "Нужные",    w = 64 },
        { id = "new",   label = "Новые",     w = 60 },
        { id = "forge", label = "Ковка",     w = 58 },
        { id = "owned", label = "В наличии", w = 78 },
        { id = "done",  label = "Готово 90%", w = 84 },
        { id = "all",   label = "Все",       w = 46 },
    }
    local TIER_UI = {
        [3] = { name = "Титанический", short = "Тит. 90%",    col = "00ffff", hex = "|cff00ffff" },
        [2] = { name = "Легендарный", short = "Легенд. 50%", col = "ff8000", hex = "|cffff8000" },
        [1] = { name = "Эпический",   short = "Эпик 30%",    col = "a335ee", hex = "|cffa335ee" },
        [0] = { name = "Обычный",     short = "Обыч. 20%",   col = "ffd200", hex = "|cffffd200" },
    }
    local QUAL_HEX = {
        [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00",
        [3] = "|cff0070dd", [4] = "|cffa335ee", [5] = "|cffff8000", [6] = "|cffe6cc80",
    }
    local EXP_LABELS = { WotLK = "WotLK", TBC = "Burning Crusade", Classic = "Классика", MoP = "MoP" }
    local ZONE_ROW_H = 32
    local ITEM_ROW_H = 34
    local VIS_ZONES = 11
    local VIS_ITEMS = 9

    local expState = {
        kind = "all",
        era = "all",
        diff = 0,
        status = "need",
        query = "",
        selZoneName = nil,
        zones = {},
        items = {},
        selMeta = nil,
        ownedMap = {},
        scrollToSel = false,
        targetItemId = nil,
        hlItemId = nil,
    }

    -- The analysis catalogue also includes raids with an entrance NPC only.
    -- Keep these out of the teleporter's destination list.
    local explorerZones, byZone, byName = {}, {}, {}
    local function indexZone(d)
        explorerZones[#explorerZones + 1] = d
        if d.attune and not byZone[d.attune] then byZone[d.attune] = d end
        for _, label in ipairs({ d.name, d.short }) do
            local key = TalorianTP_Norm(label)
            if key ~= "" and not byName[key] then byName[key] = d end
        end
    end
    for _, pool in ipairs({ RAID_DESTS, DUNGEONS_WOTLK, DUNGEONS_TBC, DUNGEONS_VANILLA }) do
        for _, d in ipairs(pool) do indexZone(d) end
    end
    local expansions = AP.Rules.Eras
    for id, zone in pairs(AP.Data and AP.Data.Zones or {}) do
        if not byZone[id] and AP.Data.ZoneItems[id] and AP.IsZoneInstance and AP:IsZoneInstance(id)
            and (not AP.Data.TopMap[id] or AP.Data.TopMap[id] == id) then
            indexZone({ name = zone.name, short = zone.short, gate = zone.gate, analysisOnly = true,
                isRaid = zone.isRaid, exp = expansions[zone.exp] or "Classic", attune = id,
                icon = "Interface\\Icons\\INV_Misc_Map_01" })
        end
    end

    -- Use the same zone index for routing. Analysis-only entries never select
    -- an unrelated destination even if its display name is similar.
    function TTP.TeleportDestination(zoneId, zoneName)
        local entry = byZone[zoneId]
        if entry and entry.analysisOnly then return end
        if zoneName and zoneName ~= "" then
            local match = FindDestByName(zoneName)
            if match and (not entry or match.attune == zoneId) then return match end
        end
        return entry
    end

    local function FindExplorerDest(zoneId, zoneName)
        local data = AP.Data
        local topId = (data and data.TopMap and data.TopMap[zoneId]) or zoneId
        local dest = byZone[topId] or byZone[zoneId]
        if zoneId then return dest end
        local key = TalorianTP_Norm(zoneName or "")
        if key == "" then return nil end
        if byName[key] then return byName[key] end
        for _, d in ipairs(explorerZones) do
            local name = TalorianTP_Norm(d.name)
            if name ~= "" and (name:find(key, 1, true) or key:find(name, 1, true)) then return d end
        end
    end

    local function BuildOwnedMap()
        if AP.BuildOwnedItemsIndex then
            local idx = AP:BuildOwnedItemsIndex()
            if idx and type(idx.byEid) == "table" then
                return idx.byEid
            end
        end
        return {}
    end

    local function CollectZoneItems(zoneDesc, firstMatch)
        local ap = AP
        local items = {}
        local owned = expState.ownedMap or {}
        local effDiff = (expState.diff > 0) and expState.diff or nil
        local stFilter = expState.status
        local rawQ = (expState.query ~= "") and TalorianTP_Norm(expState.query) or nil
        local zoneMatchedQuery = rawQ and zoneDesc and TalorianTP_Norm(zoneDesc.name .. " " .. (zoneDesc.short or "")):find(rawQ, 1, true)
        local qNorm = (rawQ and not zoneMatchedQuery) and rawQ or nil

        if not (ap.Data and ap.Data.ZoneItems and zoneDesc and zoneDesc.attune) then
            return items, nil
        end

        local topId = (ap.Data.TopMap and ap.Data.TopMap[zoneDesc.attune]) or zoneDesc.attune
        local za = TTP.GetZoneAnalysisCached(zoneDesc, effDiff, ap, nil, false, expState.scope, expState.runZone)
        if not za or not za.members or za.modeAvailable == false then return items, za end
        local isSingleDiff = za.isSingleDiff
        for _, member in ipairs(za.members) do
            local eid, doneTier = member.id, member.tier
            local cat = doneTier >= 3 and "done" or (doneTier < 0 and "new" or "forge")
            local ownLbl = owned[eid]
            local passSt = (stFilter == "all")
                or (stFilter == "need" and (cat == "new" or cat == "forge"))
                or (stFilter == "owned" and ownLbl ~= nil)
                or (cat == stFilter)
            if passSt then
                local tag = (not isSingleDiff and not effDiff) and ap:GetItemDiffTag(eid, topId, member.diffMask, false) or ""
                if not qNorm or ap.ZoneItemMatches(member, topId, tag, qNorm) then
                    if firstMatch then return true end
                    local row = ap.ZoneItemRow(member, topId, cat, tag)
                    row.ownedLabel = ownLbl
                    items[#items + 1] = row
                end
            end
        end

        if firstMatch then return false end
        table.sort(items, AP.CompareZoneItems)

        return items, za
    end

    local function ZoneInfo(d, za)
        local kind = d.isRaid and "Рейд" or "Подземелье"
        local info = "|cff94a3b8" .. kind .. " - " .. (EXP_LABELS[d.exp] or d.exp or "") .. "|r"
        if not za or za.modeAvailable == false then return info end
        local def = EXP_DIFF_BTNS[expState.diff + 1]
        if def and expState.diff > 0 and not za.isSingleDiff then
            local mode = d.isRaid and def.label or def.mode
            if mode then info = info .. "  |  " .. mode end
        end
        if za.runLoot then info = info .. "  |  |cff4ade80За проход|r" end
        return info
    end

    local RefreshExplorerAll
    local function RefreshExplorerItems()
        if not analysisFrame or not analysisFrame:IsShown() then return end
        local f = analysisFrame
        local sel = nil
        for _, z in ipairs(expState.zones) do
            if z.dest.name == expState.selZoneName then sel = z; break end
        end
        if not sel and expState.zones[1] then
            sel = expState.zones[1]
            expState.selZoneName = sel.dest.name
        end

        local items, za = {}, nil
        if sel then
            items, za = CollectZoneItems(sel.dest)
            local ap = rawget(_G, "AttuneParser")
            if ap and type(ap.WarmZoneUncachedStubs) == "function" and sel.dest and sel.dest.attune then
                ap:WarmZoneUncachedStubs(sel.dest.attune, function()
                    if analysisFrame and analysisFrame:IsShown() then
                        RefreshExplorerAll(false)
                    end
                end)
            end
        end
        expState.items = items
        expState.selMeta = sel

        -- Баннер выбранного инста
        local showTarget = sel and (not sel.dest.analysisOnly or sel.dest.gate)
        if showTarget then f.targetBtn:Show() else f.targetBtn:Hide() end
        local width = f.bannerTextWidth - (showTarget and (f.targetBtn:GetWidth() + 8) or 0)
        f.selTitle:SetWidth(width)
        f.selInfo:SetWidth(width)
        if sel then
            local d = sel.dest
            f.selIcon:SetTexture(ResolveIcon(d.icon))
            f.selTitle:SetText("|cfffce08c" .. d.name .. "|r")
            f.selInfo:SetText(ZoneInfo(d, za))
            if za and za.modeAvailable == false then
                f.selSub:SetText("|cffff7070Выбранная сложность отсутствует для этого инста|r")
            elseif za and za.totalPool and za.totalPool > 0 then
                local doneCnt = za.completedCount or 0
                local pct = AP.Rules.Progress(doneCnt, za.totalPool)
                local label = expState.scope == "account" and "Аккаунт · все классы" or UnitClass("player") or "Герой"
                local gain = AP.FilteredGainText(items, za.progressReady)
                f.selSub:SetText(string.format("%s | Освоено %d/%d (%d%%) | Показано %d | По списку |cff38bdf8%s|r стат.",
                    label, doneCnt, za.totalPool, pct, #items, gain))
            else
                f.selSub:SetText(string.format("Показано предметов: |cffffffff%d|r", #items))
            end

            local curTgt = TalorianTP_DB and TalorianTP_DB.targetRaid
            if d.gate then
                PS.PaintBtn(f.targetBtn, "gold")
                f.targetBtn.txt:SetText("Вход в Даларане")
            elseif curTgt == d.name then
                PS.PaintBtn(f.targetBtn, "green")
                f.targetBtn.txt:SetText("Выбрано целью")
            else
                PS.PaintBtn(f.targetBtn, "gold")
                f.targetBtn.txt:SetText("Цель Талориана")
            end
        else
            f.selIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            f.selTitle:SetText("|cff94a3b8Нет подходящих инстов|r")
            f.selInfo:SetText("")
            f.selSub:SetText("Измените фильтр эры, типа или поиска.")
        end

        local sf = f.itemScroll
        local rows = f.itemRows
        if expState.targetItemId then
            local targetIdx = nil
            for idx, it in ipairs(items) do
                if it.id == expState.targetItemId then targetIdx = idx; break end
            end
            expState.hlItemId = expState.targetItemId
            expState.targetItemId = nil
            if targetIdx and sf and sf.SetTotal then
                local tOff = math.max(0, math.min(math.max(0, #items - #rows), targetIdx - 3))
                sf._skipRender = true
                sf:SetTotal(#items, false)
                if tOff > 0 and sf._ScrollTo then sf._ScrollTo(tOff) end
                sf._skipRender = false
            elseif sf and sf.SyncCount then
                sf:SyncCount(#items)
            end
        elseif sf and sf.SyncCount then
            sf:SyncCount(#items)
        else
            FauxScrollFrame_Update(sf, #items, #rows, ITEM_ROW_H)
        end
        local offset = math.min((sf and sf.offset) or (sf and sf._offset) or 0, math.max(0, #items - #rows))
        if sf then sf._offset = offset end

        for i = 1, #rows do
            local r = rows[i]
            local it = items[i + offset]
            if it then
                AP.FillZoneItemRow(it)
                r.itemData = it
                r.zoneDest = sel and sel.dest or nil
                r.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local dStr = (it.diffTag and it.diffTag ~= "") and ("|cff94a3b8[" .. it.diffTag .. "]|r ") or ""
                local ilStr = (it.ilvl and it.ilvl > 0) and (" |cff94a3b8[" .. it.ilvl .. "]|r") or ""
                local ownStr = it.ownedLabel and (" |cff40ff80[" .. it.ownedLabel .. "]|r") or ""
                local qCol = QUAL_HEX[it.quality or 4] or "|cffffffff"
                r.name:SetText(dStr .. qCol .. (it.name or "?") .. "|r" .. ilStr .. ownStr)

                local srcPart = it.srcText and ("|cffc8bea8" .. it.srcText .. "|r") or "|cff78716cИсточник уточняется...|r"
                local statPart = (it.coreStats and it.coreStats > 0) and ("  |cff64748b(база статов: " .. FormatStatValue(it.coreStats) .. ")|r") or ""
                r.source:SetText(srcPart .. statPart)

                if it.variantText then
                    r.status:SetText("|cffffd200" .. it.variantText .. "|r")
                    r.gain:SetText("|cff38bdf8" .. AP.ItemGainText(it, FormatStatValue) .. "|r")
                elseif it.cat == "done" then
                    r.status:SetText("|cff00ffffТитанич. 90%|r")
                    r.gain:SetText("|cff40ff40Готово|r")
                elseif it.cat == "forge" then
                    local ti = TIER_UI[it.doneTier or 0] or TIER_UI[0]
                    r.status:SetText(ti.hex .. ti.short .. "|r -> |cff00ffff90%|r")
                    r.gain:SetText("|cffffd200" .. AP.ItemGainText(it, FormatStatValue) .. "|r")
                else
                    r.status:SetText("|cff40ff40Новый (0%)|r")
                    r.gain:SetText("|cff38bdf8" .. AP.ItemGainText(it, FormatStatValue) .. "|r")
                end

                local isHl = (expState.hlItemId and it.id == expState.hlItemId)
                if r.bar then
                    if isHl then
                        r.bar:SetVertexColor(0.96, 0.78, 0.28, 0.95)
                    elseif it.cat == "new" then
                        r.bar:SetVertexColor(0.28, 0.86, 0.48, 0.78)
                    elseif it.cat == "forge" then
                        r.bar:SetVertexColor(0.96, 0.72, 0.22, 0.72)
                    else
                        r.bar:SetVertexColor(0.24, 0.68, 0.90, 0.55)
                    end
                end
                if isHl then
                    r.bg:SetVertexColor(0.24, 0.18, 0.06, 0.72)
                else
                    r.bg:SetVertexColor(0.055, 0.062, 0.085, (i % 2 == 1) and 0.44 or 0.16)
                end
                r:Show()
            else
                r.itemData = nil
                r.zoneDest = nil
                r:Hide()
            end
        end
        if f._emptyBox then
            if #items == 0 then f._emptyBox:Show() else f._emptyBox:Hide() end
        end
    end

    local function RenderZoneList()
        if not analysisFrame or not analysisFrame:IsShown() then return end
        local f = analysisFrame
        local zones = expState.zones
        local rows = f.zoneRows
        local sf = f.zoneScroll
        if expState.scrollToSel and expState.selZoneName then
            local selIdx = nil
            for idx, z in ipairs(zones) do
                if z.dest.name == expState.selZoneName then selIdx = idx; break end
            end
            expState.scrollToSel = false
            if selIdx and sf and sf.SetTotal then
                local zOff = math.max(0, math.min(math.max(0, #zones - #rows), selIdx - 4))
                sf._skipRender = true
                sf:SetTotal(#zones, false)
                if zOff > 0 and sf._ScrollTo then sf._ScrollTo(zOff) end
                sf._skipRender = false
            elseif sf and sf.SyncCount then
                sf:SyncCount(#zones)
            end
        elseif sf and sf.SyncCount then
            sf:SyncCount(#zones)
        else
            FauxScrollFrame_Update(sf, #zones, #rows, ZONE_ROW_H)
        end
        local offset = math.min((sf and sf.offset) or (sf and sf._offset) or 0, math.max(0, #zones - #rows))
        if sf then sf._offset = offset end

        for i = 1, #rows do
            local r = rows[i]
            local z = zones[i + offset]
            if z then
                r.zoneRec = z
                local d = z.dest
                r.icon:SetTexture(ResolveIcon(d.icon))
                local isSel = (d.name == expState.selZoneName)
                local kdTag = z.locked and " |cff40ff40[КД]|r" or ""
                r.name:SetText((isSel and "|cffffd200" or "|cffe8dfc8") .. d.name .. "|r" .. kdTag)

                if z.modeAvailable == false then
                    r.sub:SetText("|cff666666Нет сложности|r")
                    r.pctTxt:SetText("|cff666666-|r")
                    r.fill:Hide()
                elseif z.total > 0 then
                    local pCol = (z.pct >= 100) and "|cff40ff40" or (z.pct >= 60 and "|cffa3e635" or "|cff60a5fa")
                    local remTxt = (z.newCnt + z.forgeCnt == 0) and "|cff40ff40100%|r"
                        or string.format("|cff40ff40%dн|r |cffffd200%dк|r", z.newCnt, z.forgeCnt)
                    r.sub:SetText(string.format("%d/%d - %s", z.done, z.total, remTxt))
                    r.pctTxt:SetText(string.format("%s%d%%|r", pCol, z.pct))
                    local fw = math.max(1, math.floor((r._barW or 224) * math.min(100, z.pct) / 100))
                    r.fill:SetWidth(fw)
                    if z.pct >= 100 then r.fill:SetVertexColor(0.22, 0.88, 0.42, 0.9)
                    elseif z.pct >= 50 then r.fill:SetVertexColor(0.95, 0.76, 0.20, 0.9)
                    else r.fill:SetVertexColor(0.24, 0.68, 0.98, 0.9) end
                    r.fill:Show()
                else
                    r.sub:SetText(d.exp or "")
                    r.pctTxt:SetText("")
                    r.fill:Hide()
                end

                r._isSel = isSel
                PS.PaintCardRow(r, isSel, false)
                r:Show()
            else
                r.zoneRec = nil
                r:Hide()
            end
        end
    end

    RefreshExplorerAll = function(rescanOwned, forceRebuild)
        if not analysisFrame or not analysisFrame:IsShown() then return end
        local f = analysisFrame
        if AP.Cancel then
            AP.Cancel("ttp_exp_search")
            AP.Cancel("ttp_exp_prune")
        end
        if f.searchPending then f.ResetScrolls() end
        local ap = rawget(_G, "AttuneParser")
        if ap.IsAttuneReady then ap:IsAttuneReady() end
        local ownedKey = tostring(ap and ap._ownedEpoch or 0) .. ":" .. tostring(TalorianTP and TalorianTP._ownedRev or 0)
        if forceRebuild or expState.builtOwnedKey ~= ownedKey then
            expState.ownedMap = BuildOwnedMap()
            expState.builtOwnedKey = ownedKey
        end

        if expState.kind == "dungeon" and (expState.diff or 0) > 2 then
            expState.diff = 0
        end
        local effDiff = (expState.diff > 0) and expState.diff or nil
        local qNorm = (expState.query ~= "") and TalorianTP_Norm(expState.query) or nil
        local zEpoch = (ap and ap._zoneEpoch) or 0
        local lEpoch = (TalorianTP and TalorianTP._lockEpoch) or 0
        local exclGreen = (ap and ap.GetSetting and ap:GetSetting("excludeGreen") == true) and true or false
        local exclHeavy = not (ap and ap.GetSetting) or ap:GetSetting("excludeHeavyQuests") ~= false
        local filterSig = table.concat({
            expState.scope or "hero", expState.kind or "all",
            expState.era or "all",
            tostring(expState.diff or 0), tostring(expState.runZone or 0),
            expState.query or "",
            qNorm and expState.status or "",
            qNorm and expState.status == "owned" and ownedKey or "",
            qNorm and tostring(ap._sourceEpoch or 0) or "",
            qNorm and tostring(ap._aliasEpoch or 0) or "",
            tostring(ap.serverAttuneLoaded == true),
            tostring(zEpoch),
            tostring(lEpoch),
            exclGreen and "1" or "0",
            exclHeavy and "1" or "0",
        }, "|")

        local list, totDone, totPool, totNew, totForge, totStats
        if not forceRebuild and expState.builtFilterSig == filterSig and expState.zones then
            list = expState.zones
            totDone, totPool, totNew, totForge, totStats = expState.totDone or 0, expState.totPool or 0, expState.totNew or 0, expState.totForge or 0, expState.totStats or 0
        else
            list = {}
            totDone, totPool, totNew, totForge, totStats = 0, 0, 0, 0, 0

            local summary = AP.NewDropSummary()
            for _, d in ipairs(explorerZones) do
                local kOk = (expState.kind == "all")
                    or (expState.kind == "raid" and d.isRaid)
                    or (expState.kind == "dungeon" and not d.isRaid)
                local eOk = (expState.era == "all") or (d.exp == expState.era)
                if kOk and eOk then
                    local za = TTP.GetZoneAnalysisCached(d, effDiff, ap, nil, true, expState.scope, expState.runZone)
                    local modeAvail = (not za) or (za.modeAvailable ~= false)
                    local done = (za and za.completedCount) or 0
                    local total = (za and za.totalPool) or 0
                    local newCnt = (za and za.newCount) or 0
                    local forgeCnt = (za and za.forgeCount) or 0
                    local pct = AP.Rules.Progress(done, total)
                    local remStats = (za and za.totalRemainStats) or 0

                    local includeZone = (not qNorm) or (TalorianTP_Norm(d.name .. " " .. (d.short or "")):find(qNorm, 1, true) ~= nil)
                    if not includeZone and qNorm then
                        includeZone = CollectZoneItems(d, true) == true
                    end
                    if includeZone then
                        if modeAvail and total > 0 then
                            AP.AddUniqueDrops(summary, za)
                        end
                        table.insert(list, {
                            dest = d, modeAvailable = modeAvail, done = done, total = total,
                            newCnt = newCnt, forgeCnt = forgeCnt, pct = pct, remainStats = remStats, high = za and za.totalHigh,
                            locked = IsInstanceLocked(d.name, effDiff, d.isRaid, d.exp, d.aliases),
                        })
                    end
                end
            end
            totDone, totPool, totNew, totForge, totStats = summary.done, summary.total, summary.new, summary.forge, summary.low
            expState.totHigh, expState.pendingStats = summary.high, summary.pending
            expState.builtFilterSig = filterSig
            expState.totDone, expState.totPool, expState.totNew, expState.totForge, expState.totStats = totDone, totPool, totNew, totForge, totStats
        end

        -- Если при поиске введен текст названия инста, подберем подходящий инст
        if qNorm and not expState.preserveSel then
            local exactZone
            for _, z in ipairs(list) do
                if TalorianTP_Norm(z.dest.name .. " " .. (z.dest.short or "")):find(qNorm, 1, true) then
                    exactZone = z.dest.name
                    break
                end
            end
            if exactZone and not TalorianTP_Norm(expState.selZoneName or ""):find(qNorm, 1, true) then
                expState.selZoneName = exactZone
            end
        end
        expState.preserveSel = false
        local selFound = false
        for _, z in ipairs(list) do
            if z.dest.name == expState.selZoneName then selFound = true; break end
        end
        if not selFound and list[1] then
            expState.selZoneName = list[1].dest.name
        end
        expState.zones = list

        for _, b in ipairs(f.kindBtns) do PS.PaintBtn(b, (b.id == expState.kind) and "gold" or "dark") end
        for _, b in ipairs(f.eraBtns) do PS.PaintBtn(b, (b.id == expState.era) and "gold" or "dark") end
        for i, b in ipairs(f.diffBtns) do
            PS.PaintBtn(b, (b.id == expState.diff) and "gold" or "dark")
            local def = EXP_DIFF_BTNS[i]
            if def.mixed then
                b.txt:SetText(expState.kind == "all" and def.mixed or expState.kind == "dungeon" and def.dungeon or def.label)
            elseif b.id >= 3 then
                if expState.kind == "dungeon" then b:Hide() else b:Show() end
            end
        end
        for _, b in ipairs(f.statusBtns) do PS.PaintBtn(b, (b.id == expState.status) and "gold" or "dark") end
        if f.noGreenBtn then
            PS.PaintBtn(f.noGreenBtn, exclGreen and "green" or "dark")
        end

        if expState.pendingStats then
            f.summaryTxt:SetText("Загружается прогресс поглощения...")
        elseif totPool > 0 then
            local allPct = AP.Rules.Progress(totDone, totPool)
            f.summaryTxt:SetText(string.format("Выборка |cff4ade80%d/%d (%d%%)|r  |cff475569-|r  Новых |cff4ade80%d|r  |cff475569-|r  Ковка |cfffbbf24%d|r  |cff475569-|r  Ост. |cff38bdf8+%s стат.|r",
                totDone, totPool, allPct, totNew, totForge, AP.GainText(totStats, expState.totHigh, FormatStatValue)))
        else
            f.summaryTxt:SetText("Выберите рейд или подземелье слева для просмотра предметов и источников.")
        end

        RenderZoneList()
        RefreshExplorerItems()
    end

    local function CreateFilterRow(parent, defs, curY, startX, onSelect)
        local out = {}
        local x = startX
        for _, fd in ipairs(defs) do
            local btn = CreateFrame("Button", nil, parent)
            btn:SetSize(fd.w, 21)
            btn:SetPoint("TOPLEFT", x, curY)
            PS.StylePill(btn, "dark")
            local bt = PS.MakeText(btn, "B", 11.5)
            bt:SetPoint("CENTER", 0, 0)
            bt:SetText(fd.label)
            btn.txt = bt
            btn.id = fd.id
            btn:SetScript("OnClick", function() onSelect(fd.id) end)
            table.insert(out, btn)
            x = x + fd.w + 2
        end
        return out, x
    end

    local function CreateAnalysisWindow()
        if analysisFrame then return analysisFrame end

        local f = SetupFloatingFrame(CreateFrame("Frame", "TalorianAnalysisFrame", UIParent), "TalorianAnalysisFrame", 808, 554, true, false)
        f:HookScript("OnShow", function(self)
            PlaySound("igCharacterInfoOpen")
            RaiseFrameFront(self)
        end)

        local anEmb = PS.MakeMedallion(f, 22, "ii_world", "Interface\\Icons\\INV_Misc_Map_01", false)
        anEmb:SetPoint("TOPLEFT", 14, -10)
        f._emblem = anEmb

        local title = PS.MakeText(f, "H", 15, "GameFontHighlight")
        title:SetPoint("TOPLEFT", 42, -12)
        title:SetText("|cfffce08cВещи по рейдам и подземельям|r")

        local closeBtn = CreateFrame("Button", nil, f)
        closeBtn:SetSize(24, 24)
        closeBtn:SetPoint("TOPRIGHT", -10, -10)
        local cbTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cbTxt:SetPoint("CENTER", 0, 0)
        cbTxt:SetText("|cffff6060X|r")
        PS.StyleClose(closeBtn, 24)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local refreshHdrBtn = CreateFrame("Button", nil, f)
        refreshHdrBtn:SetSize(86, 22)
        refreshHdrBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        PS.StyleBtn(refreshHdrBtn, "dark")
        local rht = PS.MakeText(refreshHdrBtn, "B", 11.5)
        rht:SetPoint("CENTER", 0, 0)
        rht:SetText("Обновить")
        refreshHdrBtn:SetScript("OnClick", function()
            local ap = rawget(_G, "AttuneParser")
            local sel = expState.selMeta
            if ap and type(ap.InvalidateZoneCache) == "function" then
                ap:InvalidateZoneCache(sel and sel.dest and sel.dest.attune or nil)
            end
            TalorianTP_ScanAbsorbedItems(true)
            RefreshExplorerAll(true, true)
        end)

        local chatBtn = CreateFrame("Button", nil, f)
        chatBtn:SetSize(88, 22)
        chatBtn:SetPoint("RIGHT", refreshHdrBtn, "LEFT", -6, 0)
        PS.StyleBtn(chatBtn, "dark")
        local cbt = PS.MakeText(chatBtn, "B", 11.5)
        cbt:SetPoint("CENTER", 0, 0)
        cbt:SetText("Сводка в чат")
        chatBtn:SetScript("OnClick", function()
            local sel = expState.selMeta
            if not sel or not expState.items then
                TalorianTP_PrintAnalysisToChat()
                return
            end
            TTP.Chat(string.format("|cff38bdf8[Talorian]|r %s: %d/%d (%d%%) | Новых: %d | Ковка: %d (+%s стат.)",
                sel.dest.name, sel.done, sel.total, sel.pct, sel.newCnt, sel.forgeCnt, AP.GainText(sel.remainStats, sel.high, FormatStatValue)))
            local shown = 0
            for _, it in ipairs(expState.items) do
                if it.cat ~= "done" and shown < 5 then
                    TTP.Chat(string.format("  %s [%s] %s",
                        it.link or it.name or "?",
                        (it.cat == "new") and "Новый" or ((it.curPct or 20) .. "% ковка"),
                        it.srcText or ""))
                    shown = shown + 1
                end
            end
        end)

        local summaryTxt = PS.MakeText(f, "R", 11.5)
        summaryTxt:SetPoint("TOPLEFT", 16, -33)
        summaryTxt:SetPoint("RIGHT", -16, 0)
        summaryTxt:SetJustifyH("LEFT")
        f.summaryTxt = summaryTxt

        -- Строки фильтров
        local function ResetExplorerScrolls()
            f.searchPending = nil
            if f.zoneScroll then
                f.zoneScroll.offset = 0
                f.zoneScroll._offset = 0
                if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.zoneScroll, 0) end
            end
            if f.itemScroll then
                f.itemScroll.offset = 0
                f.itemScroll._offset = 0
                if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.itemScroll, 0) end
            end
        end
        f.ResetScrolls = ResetExplorerScrolls

        local kindBtns, nextX = CreateFilterRow(f, EXP_KIND_BTNS, -52, 16, function(id)
            expState.kind = id
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end)
        f.kindBtns = kindBtns

        local eraBtns, eraEndX = CreateFilterRow(f, EXP_ERA_BTNS, -52, nextX + 8, function(id)
            expState.era = id
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end)
        f.eraBtns = eraBtns

        local diffBtns = CreateFilterRow(f, EXP_DIFF_BTNS, -52, eraEndX + 8, function(id)
            -- Filter the selected run's drops, including items shared with other zones.
            local runZone, sel = expState.runZone, expState.selMeta
            if runZone and (not sel or sel.dest.attune ~= runZone or id > AP:GetZoneMaxDiffs(runZone)) then
                expState.runZone = nil
            end
            expState.diff = id
            ResetExplorerScrolls()
            expState.scrollToSel = expState.runZone ~= nil
            RefreshExplorerAll(false)
        end)
        f.diffBtns = diffBtns
        for i, b in ipairs(diffBtns) do
            local def = EXP_DIFF_BTNS[i]
            if def.mixed then
                b:SetScript("OnEnter", function(self)
                    if expState.kind ~= "all" then return end
                    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                    GameTooltip:SetText("Подземелья: " .. def.mode)
                    GameTooltip:AddLine("Рейды: " .. def.label)
                    GameTooltip:Show()
                end)
                b:SetScript("OnLeave", function(self)
                    if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
                end)
            end
        end

        local statusBtns, stEndX = CreateFilterRow(f, EXP_STATUS_BTNS, -77, 16, function(id)
            expState.status = id
            for _, b in ipairs(f.statusBtns or {}) do
                PS.PaintBtn(b, (b.id == expState.status) and "gold" or "dark")
            end
            if f.itemScroll then
                f.itemScroll.offset = 0
                f.itemScroll._offset = 0
                if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.itemScroll, 0) end
            end
            if expState.query ~= "" then RefreshExplorerAll(false) else RefreshExplorerItems() end
        end)
        f.statusBtns = statusBtns

        local noGreenBtn = CreateFrame("Button", nil, f)
        noGreenBtn:SetSize(78, 21)
        noGreenBtn:SetPoint("TOPLEFT", stEndX + 4, -77)
        PS.StylePill(noGreenBtn, "dark")
        local ngTxt = PS.MakeText(noGreenBtn, "R", 11.5)
        ngTxt:SetPoint("CENTER", 0, 0)
        ngTxt:SetText("Без зелени")
        noGreenBtn.txt = ngTxt
        noGreenBtn.label = ngTxt
        noGreenBtn:SetScript("OnClick", function()
            local ap = rawget(_G, "AttuneParser")
            if ap and ap.SetSetting then
                ap:SetSetting("excludeGreen", not (ap:GetSetting("excludeGreen") == true))
            end
            ResetExplorerScrolls()
            RefreshExplorerAll(false, true)
        end)
        noGreenBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("|cffffd200Фильтр зелени (Необычные)|r")
            GameTooltip:AddLine("Скрывает зеленые предметы необычного качества из списка добычи и счетчиков инстов (например, мировую зелень с треша в рейдах).", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        noGreenBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.noGreenBtn = noGreenBtn
        local searchStartX = stEndX + 4 + 78 + 4

        -- Поле поиска
        local searchEdit = CreateFrame("EditBox", "TalorianExplorerSearchBox", f)
        searchEdit:SetSize(792 - searchStartX, 21)
        searchEdit:SetPoint("TOPLEFT", searchStartX, -77)
        PS.StyleInput(searchEdit)
        PS.WireEditBox(searchEdit)
        PS.ApplyFont(searchEdit, "R", 12)
        if searchEdit.SetTextInsets then searchEdit:SetTextInsets(8, 22, 0, 0) end
        local ph = PS.MakeText(searchEdit, "R", 11.5, "GameFontDisableSmall")
        ph:SetPoint("LEFT", 8, 0)
        ph:SetText("Поиск вещи или инста...")
        local clearSearchBtn = CreateFrame("Button", nil, searchEdit)
        clearSearchBtn:SetSize(16, 16)
        clearSearchBtn:SetPoint("RIGHT", -3, 0)
        if clearSearchBtn.SetFrameLevel and searchEdit.GetFrameLevel then
            clearSearchBtn:SetFrameLevel((searchEdit:GetFrameLevel() or 1) + 2)
        end
        local csT = clearSearchBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        csT:SetPoint("CENTER", 0, 0)
        csT:SetText("|cff94a3b8x|r")
        clearSearchBtn:Hide()
        clearSearchBtn:SetScript("OnClick", function()
            f._suppressSearch = true
            searchEdit:SetText("")
            f._suppressSearch = false
            expState.query = ""
            ph:Show()
            clearSearchBtn:Hide()
            if searchEdit.ClearFocus then searchEdit:ClearFocus() end
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end)
        local function ApplySearch()
            if not f:IsShown() then return end
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end
        searchEdit:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
        searchEdit:SetScript("OnEnterPressed", function(self)
            if self.ClearFocus then self:ClearFocus() end
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end)
        searchEdit:SetScript("OnTextChanged", function(self, isUserInput)
            local txt = self:GetText() or ""
            -- SetText может прислать событие уже после прокрутки к выбранной зоне.
            if f._suppressSearch or txt == expState.query then return end
            expState.query = txt
            if txt ~= "" then ph:Hide(); clearSearchBtn:Show() else ph:Show(); clearSearchBtn:Hide() end
            if isUserInput == true and txt ~= "" then
                f.searchPending = true
                AP.After(0.16, ApplySearch, "ttp_exp_search")
            else
                ApplySearch()
            end
        end)
        f.searchPh = ph
        f.clearSearchBtn = clearSearchBtn
        f:HookScript("OnHide", function()
            f.searchPending = nil
            if AP.Cancel then
                AP.Cancel("ttp_exp_search")
                AP.Cancel("ttp_exp_prune")
            end
            if searchEdit.ClearFocus then searchEdit:ClearFocus() end
            PlaySound("igCharacterInfoClose")
        end)
        f.searchEdit = searchEdit

        -- Левая панель: список рейдов и подземелий
        local leftBox = CreateFrame("Frame", nil, f)
        leftBox:SetPoint("TOPLEFT", 16, -104)
        leftBox:SetSize(256, 404)
        leftBox:SetBackdrop(PS.BD_SOLID_1)
        leftBox:SetBackdropColor(0.022, 0.026, 0.036, 0.30)
        leftBox:SetBackdropBorderColor(0.45, 0.42, 0.34, 0.10)

        local zsf
        zsf = PS.AttachScroll(leftBox, VIS_ZONES * ZONE_ROW_H, ZONE_ROW_H, VIS_ZONES, function(off)
            if zsf and not zsf._skipRender then
                zsf._offset = off
                RenderZoneList()
            end
        end, "TalorianExplorerZoneScroll")
        zsf:SetPoint("TOPLEFT", leftBox, "TOPLEFT", 2, -3)
        zsf:SetPoint("BOTTOMRIGHT", leftBox, "BOTTOMRIGHT", -4, 3)
        zsf._offset = 0
        f.zoneScroll = zsf

        leftBox:EnableMouseWheel(true)
        leftBox:SetScript("OnMouseWheel", function(_, delta)
            if zsf._OnWheel then zsf:_OnWheel(delta) end
        end)

        local zoneRows = {}
        for i = 1, VIS_ZONES do
            local r = CreateFrame("Button", nil, leftBox)
            r:SetSize(226, ZONE_ROW_H - 2)
            r:SetPoint("TOPLEFT", 4, -(i - 1) * ZONE_ROW_H - 4)
            r:SetBackdrop(PS.BD_SOLID_1)
            PS.StyleCardRow(r)
            local ic = r:CreateTexture(nil, "ARTWORK")
            ic:SetSize(22, 22)
            ic:SetPoint("LEFT", 4, 1)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.icon = ic

            local nm = PS.MakeText(r, "B", 12)
            nm:SetPoint("TOPLEFT", ic, "TOPRIGHT", 5, 0)
            nm:SetPoint("RIGHT", r, "RIGHT", -38, 0)
            nm:SetJustifyH("LEFT")
            if nm.SetWordWrap then nm:SetWordWrap(false) end
            r.name = nm

            local pt = PS.MakeText(r, "B", 11.5)
            pt:SetPoint("TOPRIGHT", -4, -3)
            pt:SetJustifyH("RIGHT")
            r.pctTxt = pt

            local sub = PS.MakeText(r, "R", 10.5, "GameFontDisableSmall")
            sub:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 5, 2)
            sub:SetPoint("RIGHT", r, "RIGHT", -4, 0)
            sub:SetJustifyH("LEFT")
            if sub.SetWordWrap then sub:SetWordWrap(false) end
            r.sub = sub

            local barBg = r:CreateTexture(nil, "BACKGROUND")
            barBg:SetHeight(2)
            barBg:SetPoint("BOTTOMLEFT", 6, 2)
            barBg:SetPoint("BOTTOMRIGHT", -6, 2)
            barBg:SetTexture(0.06, 0.06, 0.09, 0.8)
            local fill = r:CreateTexture(nil, "OVERLAY")
            fill:SetHeight(2)
            fill:SetPoint("BOTTOMLEFT", 6, 2)
            fill:SetTexture(PS.PbgTex("bar_fill", "Interface\\Buttons\\WHITE8X8"))
            r.fill = fill
            r._barW = 214

            r:RegisterForClicks("LeftButtonUp")
            r:SetScript("OnClick", function(self)
                if not self.zoneRec then return end
                expState.selZoneName = self.zoneRec.dest.name
                expState.hlItemId = nil
                if f.itemScroll then
                    f.itemScroll.offset = 0
                    f.itemScroll._offset = 0
                    if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.itemScroll, 0) end
                end
                RenderZoneList()
                RefreshExplorerItems()
            end)
            r:SetScript("OnEnter", function(self)
                if not self._isSel and not self._psRowBg then
                    self:SetBackdropColor(0.14, 0.12, 0.08, 0.78)
                    self:SetBackdropBorderColor(0.75, 0.60, 0.28, 0.35)
                end
            end)
            r:SetScript("OnLeave", function(self)
                PS.PaintCardRow(self, self._isSel, false)
            end)
            zoneRows[i] = r
        end
        f.zoneRows = zoneRows

        -- Правая панель: шапка выбранного инста + список вещей
        local banner = CreateFrame("Frame", nil, f)
        banner:SetPoint("TOPLEFT", leftBox, "TOPRIGHT", 8, 0)
        banner:SetSize(512, 60)
        banner:SetBackdrop(PS.BD_FILL)
        banner:SetBackdropColor(0.035, 0.040, 0.055, 0.44)
        do
            local bl = banner:CreateTexture(nil, "BORDER")
            bl:SetHeight(1)
            bl:SetPoint("BOTTOMLEFT", 6, 0)
            bl:SetPoint("BOTTOMRIGHT", -6, 0)
            bl:SetTexture("Interface\\Buttons\\WHITE8X8")
            bl:SetVertexColor(0.62, 0.52, 0.28, 0.16)
        end

        local selIcon = banner:CreateTexture(nil, "ARTWORK")
        selIcon:SetSize(32, 32)
        selIcon:SetPoint("TOPLEFT", 8, -4)
        selIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.selIcon = selIcon

        local targetBtn = CreateFrame("Button", nil, banner)
        targetBtn:SetSize(118, 24)
        targetBtn:SetPoint("TOPRIGHT", -8, -8)
        PS.StyleBtn(targetBtn, "gold")
        local tbt = PS.MakeText(targetBtn, "B", 11.5)
        tbt:SetPoint("CENTER", 0, 0)
        tbt:SetText("Цель Талориана")
        targetBtn.txt = tbt
        targetBtn:SetScript("OnClick", function()
            local dest = expState.selMeta and expState.selMeta.dest
            if dest and dest.analysisOnly and not dest.gate then return end
            if dest and dest.gate then
                TTP.Print(dest.name .. " - " .. dest.gate .. ". Нужны уровень 80 и 64-битный клиент. Сложность 1-4 выбирается у входа.")
                return
            end
            if expState.selZoneName and TalorianTP_SetTarget then
                TalorianTP_SetTarget(expState.selZoneName)
                RefreshExplorerItems()
            end
        end)
        f.targetBtn = targetBtn

        -- Только верхние строки делят место с иконкой и кнопкой цели.
        local function BannerLine(x, y, role, size, template)
            local line = PS.MakeText(banner, role, size, template)
            line:SetPoint("TOPLEFT", x, -y)
            line:SetJustifyH("LEFT")
            if line.SetWordWrap then line:SetWordWrap(false) end
            return line
        end
        f.bannerTextWidth = banner:GetWidth() - 48 - 8
        f.selTitle = BannerLine(48, 4, "H", 14, "GameFontHighlight")
        f.selInfo = BannerLine(48, 23, "R", 11.5)
        f.selSub = BannerLine(8, 41, "R", 11.5)
        f.selSub:SetWidth(banner:GetWidth() - 16)

        local rightBox = CreateFrame("Frame", nil, f)
        rightBox:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -6)
        rightBox:SetPoint("BOTTOMRIGHT", -16, 46)
        rightBox:SetBackdrop(PS.BD_SOLID_1)
        rightBox:SetBackdropColor(0.022, 0.026, 0.036, 0.24)
        rightBox:SetBackdropBorderColor(0.45, 0.42, 0.34, 0.09)
        do
            local eb = CreateFrame("Frame", nil, rightBox)
            eb:SetSize(330, 74)
            eb:SetPoint("CENTER", rightBox, "CENTER", 0, 8)
            eb:Hide()
            local et = PS.MakeText(eb, "R", 11.5)
            et:SetPoint("TOP", eb, "TOP", 0, -4)
            et:SetWidth(320)
            et:SetJustifyH("CENTER")
            et:SetText("|cff94a3b8В этом фильтре предметов не найдено.|r")
            local rb = CreateFrame("Button", nil, eb)
            rb:SetSize(148, 22)
            rb:SetPoint("BOTTOM", eb, "BOTTOM", 0, 4)
            PS.StyleBtn(rb, "dark")
            local rbt = PS.MakeText(rb, "B", 11)
            rbt:SetPoint("CENTER", 0, 0)
            rbt:SetText("Сбросить фильтры")
            rb:SetScript("OnClick", function()
                expState.kind = "all"
                expState.era = "all"
                expState.diff, expState.runZone = 0, nil
                expState.status = "need"
                expState.query = ""
                f._suppressSearch = true
                if f.searchEdit then f.searchEdit:SetText("") end
                f._suppressSearch = false
                if f.searchPh then f.searchPh:Show() end
                if f.clearSearchBtn then f.clearSearchBtn:Hide() end
                ResetExplorerScrolls()
                RefreshExplorerAll(false)
            end)
            f._emptyBox = eb
        end

        local isf
        isf = PS.AttachScroll(rightBox, VIS_ITEMS * ITEM_ROW_H, ITEM_ROW_H, VIS_ITEMS, function(off)
            if isf and not isf._skipRender then
                isf._offset = off
                RefreshExplorerItems()
            end
        end, "TalorianExplorerItemScroll")
        isf:SetPoint("TOPLEFT", rightBox, "TOPLEFT", 2, -3)
        isf:SetPoint("BOTTOMRIGHT", rightBox, "BOTTOMRIGHT", -4, 3)
        isf._offset = 0
        f.itemScroll = isf

        rightBox:EnableMouseWheel(true)
        rightBox:SetScript("OnMouseWheel", function(_, delta)
            if isf._OnWheel then isf:_OnWheel(delta) end
        end)

        local itemRows = {}
        for i = 1, VIS_ITEMS do
            local r = CreateFrame("Button", nil, rightBox)
            r:SetSize(482, ITEM_ROW_H - 2)
            r:SetPoint("TOPLEFT", 4, -(i - 1) * ITEM_ROW_H - 5)

            local rbg = r:CreateTexture(nil, "BACKGROUND")
            rbg:SetPoint("TOPLEFT", 1, -1)
            rbg:SetPoint("BOTTOMRIGHT", -1, 1)
            rbg:SetTexture("Interface\\Buttons\\WHITE8X8")
            rbg:SetVertexColor(0.055, 0.062, 0.085, (i % 2 == 1) and 0.44 or 0.16)
            r.bg = rbg

            local sep = r:CreateTexture(nil, "BORDER")
            sep:SetHeight(1)
            sep:SetPoint("BOTTOMLEFT", 6, 0)
            sep:SetPoint("BOTTOMRIGHT", -6, 0)
            sep:SetTexture("Interface\\Buttons\\WHITE8X8")
            sep:SetVertexColor(0.42, 0.46, 0.56, 0.09)

            local bar = r:CreateTexture(nil, "OVERLAY")
            bar:SetWidth(2)
            bar:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -4)
            bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 1, 4)
            bar:SetTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetVertexColor(0.38, 0.72, 0.92, 0.65)
            r.bar = bar

            local hl = r:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(r)
            hl:SetTexture("Interface\\Buttons\\WHITE8X8")
            hl:SetVertexColor(0.95, 0.78, 0.36, 0.14)
            r:SetHighlightTexture(hl)

            local ric = r:CreateTexture(nil, "ARTWORK")
            ric:SetSize(26, 26)
            ric:SetPoint("LEFT", 6, 0)
            ric:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.icon = ric

            local rname = PS.MakeText(r, "B", 11.5)
            rname:SetPoint("TOPLEFT", ric, "TOPRIGHT", 6, -1)
            rname:SetPoint("RIGHT", r, "RIGHT", -124, 0)
            rname:SetJustifyH("LEFT")
            if rname.SetWordWrap then rname:SetWordWrap(false) end
            r.name = rname

            local rsrc = PS.MakeText(r, "R", 10.5, "GameFontDisableSmall")
            rsrc:SetPoint("BOTTOMLEFT", ric, "BOTTOMRIGHT", 6, 1)
            rsrc:SetPoint("RIGHT", r, "RIGHT", -124, 0)
            rsrc:SetJustifyH("LEFT")
            if rsrc.SetWordWrap then rsrc:SetWordWrap(false) end
            r.source = rsrc

            local rstat = PS.MakeText(r, "R", 11)
            rstat:SetPoint("TOPRIGHT", -6, -3)
            rstat:SetJustifyH("RIGHT")
            r.status = rstat

            local rgain = PS.MakeText(r, "B", 11)
            rgain:SetPoint("BOTTOMRIGHT", -6, 3)
            rgain:SetJustifyH("RIGHT")
            r.gain = rgain

            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r:SetScript("OnEnter", function(self)
                local it = self.itemData
                if not it then return end
                if TTP.IsCombatLocked() then return end
                local ap = rawget(_G, "AttuneParser")
                PS.AnchorSideTooltip(GameTooltip, self, f)
                if ap and type(ap.BuildItemTooltip) == "function" then
                    local ex = it.ownedLabel and ("|cff4ade80Местонахождение: " .. it.ownedLabel .. "|r") or nil
                    ap:BuildItemTooltip(GameTooltip, it.id, {
                        link = it.link,
                        zoneId = self.zoneDest and self.zoneDest.attune or nil,
                        diffMask = it.diffMask, variants = it.variants,
                        extraLine = ex,
                        hint = "|cff64748bЛКМ: осмотр  |  Shift+ЛКМ: в чат  |  Ctrl+ЛКМ: примерить  |  ПКМ: источник|r",
                    })
                elseif it.link then
                    GameTooltip:ClearLines()
                    pcall(GameTooltip.SetHyperlink, GameTooltip, it.link)
                end
                GameTooltip:Show()
                if ap and type(ap.CanHeroAbsorb) == "function" and not ap:CanHeroAbsorb(it.id, it.link) then
                    if type(ap.InvalidateZoneCache) == "function" and self.zoneDest and self.zoneDest.attune then
                        ap:InvalidateZoneCache(self.zoneDest.attune)
                    end
                    if type(ap.After) == "function" then
                        ap.After(0.15, function()
                            if analysisFrame and analysisFrame:IsShown() then
                                RefreshExplorerAll(false)
                            end
                        end, "ttp_exp_prune")
                    end
                end
            end)
            r:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)
            r:SetScript("OnClick", function(self, mBtn)
                local it = self.itemData
                if not it then return end
                if mBtn == "RightButton" then
                    if it.srcText then
                        TTP.Chat(string.format("|cff38bdf8[Talorian]|r %s - %s", it.link or it.name or "?", it.srcText))
                    elseif rawget(_G, "AttuneAtlas_Toggle") then
                        AttuneAtlas_Toggle()
                        local af = rawget(_G, "AttuneAtlasFrame")
                        if af and af:IsShown() then RaiseFrameFront(af) end
                    end
                    return
                end
                local ap = rawget(_G, "AttuneParser")
                if IsControlKeyDown() and type(DressUpItemLink) == "function" and it.link then
                    pcall(DressUpItemLink, it.link)
                    local df = rawget(_G, "DressUpFrame")
                    if df and df:IsShown() then RaiseFrameFront(df) end
                    return
                end
                local activeChat = (type(ChatEdit_GetActiveWindow) == "function") and ChatEdit_GetActiveWindow()
                if IsShiftKeyDown() or (IsModifiedClick and IsModifiedClick("CHATLINK")) or activeChat then
                    if ap and type(ap.InsertItemLink) == "function" then
                        ap:InsertItemLink(it.id, it.link, it.name, it.quality)
                    elseif it.link and type(ChatEdit_InsertLink) == "function" then
                        ChatEdit_InsertLink(it.link)
                    end
                    return
                end
                if it.link and type(SetItemRef) == "function" then
                    pcall(SetItemRef, it.link, it.link, "LeftButton")
                    local ir = rawget(_G, "ItemRefTooltip")
                    if ir and ir:IsShown() then RaiseFrameFront(ir) end
                elseif it.link and _G.ItemRefTooltip and type(_G.ItemRefTooltip.SetHyperlink) == "function" then
                    _G.ItemRefTooltip:SetOwner(UIParent, "ANCHOR_PRESERVE")
                    pcall(_G.ItemRefTooltip.SetHyperlink, _G.ItemRefTooltip, it.link)
                    if ap and type(ap.AppendSourcesLines) == "function" then
                        ap:AppendSourcesLines(_G.ItemRefTooltip, it.id, 6)
                    end
                    _G.ItemRefTooltip:Show()
                elseif ap and type(ap.InsertItemLink) == "function" then
                    ap:InsertItemLink(it.id, it.link, it.name, it.quality)
                end
            end)
            itemRows[i] = r
        end
        f.itemRows = itemRows

        local footerTxt = PS.MakeText(f, "R", 11)
        footerTxt:SetPoint("BOTTOMLEFT", 16, 16)
        footerTxt:SetText("|cff94a3b8Подсказка: наведите или ЛКМ: осмотр | Shift+ЛКМ: в чат | Ctrl+ЛКМ: примерить | ПКМ: источник|r")

        f:Hide()
        analysisFrame = f
        return f
    end

    function TalorianTP_RefreshAnalysisLive()
        if analysisFrame and analysisFrame:IsShown() then
            RefreshExplorerAll(true)
        end
    end

    function TalorianTP_OpenAnalysisForZone(zoneId, zoneName, opts)
        opts = opts or {}
        if not AP.AddUniqueDrops then
            TTP.Chat("Для анализа обновите AttuneParser.")
            return false
        end
        local dest = FindExplorerDest(zoneId, zoneName)
        if zoneId and not dest then return false end
        local f = CreateAnalysisWindow()
        expState.scope = opts.scope == "account" and "account" or "hero"
        if not dest and not zoneId and TalorianTP_DB and TalorianTP_DB.targetRaid then
            dest = FindExplorerDest(nil, TalorianTP_DB.targetRaid)
        end

        expState.kind = "all"
        expState.era = "all"
        expState.diff = (opts.diffId and opts.diffId > 0) and opts.diffId or 0
        expState.query = opts.query or ""
        expState.runZone = opts.runLoot and dest and dest.attune or nil

        if opts.status then
            expState.status = opts.status
        elseif opts.itemId or (opts.query and opts.query ~= "") then
            expState.status = "all"
        elseif dest and dest.attune then
            local ap = rawget(_G, "AttuneParser")
            local za = TTP.GetZoneAnalysisCached(dest, (expState.diff > 0) and expState.diff or nil, ap, nil, false, expState.scope)
            if za and ((za.newCount or 0) + (za.forgeCount or 0)) == 0 then
                expState.status = "all"
            else
                expState.status = "need"
            end
        else
            expState.status = "need"
        end

        if dest then
            expState.selZoneName = dest.name
            expState.preserveSel = true
        elseif TalorianTP_DB and TalorianTP_DB.targetRaid then
            expState.selZoneName = TalorianTP_DB.targetRaid
        end
        expState.scrollToSel = true
        expState.targetItemId = opts.itemId or nil
        expState.hlItemId = opts.itemId or nil

        if f.searchEdit then
            f._suppressSearch = true
            if f.searchEdit:GetText() ~= expState.query then f.searchEdit:SetText(expState.query) end
            if f.searchPh then
                if expState.query ~= "" then f.searchPh:Hide() else f.searchPh:Show() end
            end
            if f.clearSearchBtn then
                if expState.query ~= "" then f.clearSearchBtn:Show() else f.clearSearchBtn:Hide() end
            end
            f._suppressSearch = false
        end

        if f.ResetScrolls then f.ResetScrolls() end
        f:Show()
        RaiseFrameFront(f)
        RefreshExplorerAll(true)
        return true
    end

    function TalorianTP_ToggleAnalysisWindow()
        if not AP.NewDropSummary then TTP.Chat("Для анализа обновите AttuneParser.") return end
        local f = CreateAnalysisWindow()
        if f:IsShown() then
            f:Hide()
        else
            -- При обычном открытии используем текущий выбор ATP, а не режим прошлой ссылки.
            local scope = AP.GetSetting and AP:GetSetting("scope") == "account" and "account" or "hero"
            if expState.scope ~= scope then
                expState.scope = scope
                expState.scrollToSel = true
                f.ResetScrolls()
            end
            local curTgt = TalorianTP_DB and TalorianTP_DB.targetRaid
            if curTgt then
                expState.selZoneName = curTgt
                expState.scrollToSel = true
            end
            f:Show()
            RaiseFrameFront(f)
            RefreshExplorerAll(true)
        end
    end
end

---------------------------------------------------------------------------
-- Окно рекомендаций "Атлас и Топ" на базе AttuneParser
---------------------------------------------------------------------------
do
    local topFrame = nil
    local topMode = "new" -- "new" | "forge" | "combined" | "noreq"
    local topRowsData = {}

    local function SelectDestInTalorianUI(dest)
        if not dest then return end
        TalorianTP_SetTarget(dest.name)
        TalorianTP_DB = TalorianTP_DB or {}
        local mainUI = NS.GetMainUI and NS.GetMainUI()
        if dest.isRaid then
            TalorianTP_DB.activeTab = 1
            if TalorianTP_DB.raidEra and TalorianTP_DB.raidEra ~= "All" and dest.exp then
                TalorianTP_DB.raidEra = dest.exp
            end
            if mainUI and mainUI.SwitchTab then mainUI:SwitchTab(1) end
        else
            TalorianTP_DB.activeTab = 2
            if dest.exp then TalorianTP_DB.dungeonEra = dest.exp end
            if mainUI and mainUI.SwitchTab then mainUI:SwitchTab(2) end
        end
    end

    function TalorianTP_SelectZone(zoneId, zoneName)
        local dest = TTP.TeleportDestination(zoneId, zoneName)
        if not dest then return false end
        SelectDestInTalorianUI(dest)
        local mainUI = NS.GetMainUI and NS.GetMainUI()
        if mainUI and mainUI:IsShown() and mainUI.UpdateHeaderTarget then
            mainUI:UpdateHeaderTarget()
        end
        return true
    end

    local topOpt = { wedMode = false, onlyUnlocked = false, wedAutoInit = false, builtKey = nil }

    local function BuildTopRows(forceRebuild, gift, run)
        local ap = AP
        if ap.IsAttuneReady then ap:IsAttuneReady() end
        local scope = run and ap:GetSetting("scope") or "hero"
        local diff = run and tonumber(ap:GetSetting("diffFilter")) or 0
        local buildKey = table.concat({
            tostring(topMode or "all"), run and run.key or "", scope, diff,
            tostring(run and ap:GetSetting("excludeGreen")), tostring(run and ap:GetSetting("excludeHeavyQuests")),
            tostring(topOpt.wedMode),
            tostring(topOpt.onlyUnlocked),
            tostring(gift and gift.isThursday == true),
            tostring(ap and ap._dataEpoch or 0),
            tostring(ap and ap._zoneEpoch or 0),
            tostring(TalorianTP and TalorianTP._lockEpoch or 0),
        }, "|")
        if not forceRebuild and topOpt.builtKey == buildKey then
            return
        end
        topOpt.builtKey = nil
        topRowsData = {}

        if topMode == "noreq" and ap.GetNoReqLevelItems then
            local nr = ap:GetNoReqLevelItems({ scope = "hero", unlockedOnly = topOpt.onlyUnlocked })
            local function pushGroup(items, isNewGrp)
                for _, it in ipairs(items or {}) do
                    local zName = ""
                    local zDest = (it.primaryZone and it.primaryZone > 0) and TTP.TeleportDestination(it.primaryZone, nil) or nil
                    if zDest then
                        zName = zDest.name
                    elseif it.primaryZone and it.primaryZone > 0 and ap.Data and ap.Data.Zones and ap.Data.Zones[it.primaryZone] then
                        zName = ap.Data.Zones[it.primaryZone].name or ""
                    end
                    local srcMeta = ap.GetItemSources and ap:GetItemSources(it.itemId) or nil
                    local firstSrc = srcMeta and srcMeta.list and srcMeta.list[1]
                    if zName == "" and firstSrc then
                        zName = (firstSrc.zoneName and firstSrc.zoneName ~= "" and firstSrc.zoneName)
                            or (firstSrc.name and firstSrc.name ~= "" and firstSrc.name) or ""
                    end
                    local stText = isNewGrp
                        and string.format("|cff40ff40Новый (%d%% -> 90%%)|r", it.newBasePct or 20)
                        or  string.format("|cffffd200Ковка (%s -> 90%%)|r", it.doneTierName or "")
                    if gift and gift.isThursday and srcMeta and srcMeta.hasVendor then
                        stText = stText .. " |cff40ff40[100%]|r"
                    end
                    if ap.IsItemBlacklisted and ap:IsItemBlacklisted(it.itemId) then
                        stText = stText .. " |cffff6060[ЧС]|r"
                    end
                    local gain = isNewGrp and (it.fullMaxStats or 0) or (it.remainStats or 0)
                    table.insert(topRowsData, {
                        kind = "item",
                        itemId = it.itemId,
                        name = it.name or ("Предмет #" .. it.itemId),
                        ilvl = it.ilvl or 0,
                        zoneName = zName,
                        dest = zDest,
                        sources = srcMeta and srcMeta.list or nil,
                        hasServerSources = srcMeta and srcMeta.hasServerSources or false,
                        hasVendor = srcMeta and srcMeta.hasVendor or false,
                        statusText = stText,
                        statsText = gain > 0 and ("+" .. FormatStatValue(gain) .. " статов") or "",
                        icon = select(10, GetItemInfo(it.itemId)) or "Interface\\Icons\\INV_Misc_QuestionMark",
                    })
                end
            end
            pushGroup(nr.newItems, true)
            pushGroup(nr.forgeItems, false)
        elseif ap.GetRecommendations then
            if not ap.GainText then return end
            local effMode = (not run and topOpt.wedMode and topMode ~= "noreq") and "wednesday" or topMode
            local recs = ap:GetRecommendations({
                mode = effMode, scope = scope, runContext = run,
                diffId = diff > 0 and diff or nil,
                onlyInstances = true,
                limit = run and 0 or 45,
                lockedZones = not run and ap.GetLockedZonesMap and ap:GetLockedZonesMap() or nil,
                unlockedOnly = topOpt.onlyUnlocked,
            })
            local expLabels = AP.Rules.Eras
            for idx, z in ipairs(recs) do
                local dest = TTP.TeleportDestination(z.zoneId, nil)
                local typeLbl = z.isRaid and "Рейд" or "Подземелье"
                local expLbl = expLabels[z.exp] or ""
                local cdTag = z.isLocked and "|cffff6060[КД]|r " or ""
                local rightMain = string.format("|cff40ff40Новых: %d|r  |  |cffffd200Ковка: %d|r", z.newCount or 0, z.forgeCount or 0)
                local stGain = (effMode == "new") and (z.newMaxStats or 0)
                    or (effMode == "forge") and (z.forgeRemainStats or 0)
                    or (z.totalRemainStats or 0)
                table.insert(topRowsData, {
                    kind = "zone",
                    rank = idx,
                    zoneId = z.zoneId,
                    zoneName = z.zoneName or ("Зона " .. z.zoneId),
                    subLabel = cdTag .. (run and ap.Run.Mode(z) or (expLbl ~= "" and (expLbl .. " - ") or "") .. typeLbl),
                    rightMain = run and ("Вещей: " .. ap.Run.Drops(z.run)) or rightMain,
                    status = (run or effMode == "wednesday") and "need" or effMode,
                    statsText = run and ap.Run.Gain(z.run) or z.progressReady == false and "Загрузка..." or ("+" .. AP.GainText(stGain,
                        effMode == "new" and z.newHigh or effMode == "forge" and z.forgeHigh or z.totalHigh)),
                    gate = ap.Data.Zones[z.zoneId] and ap.Data.Zones[z.zoneId].gate,
                    dest = dest,
                    za = z,
                    icon = dest and dest.icon and ResolveIcon(dest.icon) or ap:GetZoneIcon(z.zoneId, z.isRaid, true),
                })
            end
        end
        topOpt.builtKey = buildKey
    end

    local function ShowRunTooltip(row)
        local data = row.rowData
        PS.AnchorSideTooltip(GameTooltip, row, topFrame)
        GameTooltip:ClearLines()
        GameTooltip:SetText(data.zoneName)
        AP.Run.Tooltip(GameTooltip, data.za)
        GameTooltip:Show()
    end

    local function RefreshTopDisplay(forceRebuild)
        if not topFrame or not topFrame:IsShown() then return end
        local ap = rawget(_G, "AttuneParser")
        local gift = (ap and ap.GetActiveDailyGift) and ap:GetActiveDailyGift(true) or nil
        if (not topOpt.wedAutoInit) and gift and gift.isWednesday then
            topOpt.wedAutoInit = true
            topOpt.wedMode = true
        end
        local run = topMode == "run" and ap.Run.Context(gift)
        BuildTopRows(forceRebuild, gift, run)

        if ap and ap.TIER_PCT then
            local tp = ap.TIER_PCT
            local ms = ap.GetMilestonesSummary and ap:GetMilestonesSummary() or nil
            local cat = ap.GetAccountCatalogSummary and ap:GetAccountCatalogSummary() or nil
            local catText = ""
            if cat and (cat.totalBase or 0) > 0 then
                catText = string.format(" | Каталог: |cffffffff%d/%d|r (Акк:%d Г:%d)", cat.doneBase or 0, cat.totalBase or 0, cat.acc or 0, cat.hero or 0)
            end
            local msText = ""
            if ms and (ms.batchCount or 0) > 0 then
                msText = string.format(" | |cff40ff40Можно забрать %d нагр.|r", ms.batchCount)
            elseif ms and ms.loaded and ms.nextNeed then
                msText = string.format(" | Веха: %d/%d", ms.done or 0, ms.nextNeed)
            end
            topFrame.subNote:SetText(string.format(
                "|cff94a3b8Тиры: %d/%d/%d/%d%% (%s) | Строк: |cffffffff%d|r%s%s|r",
                tp[0] or 20, tp[1] or 30, tp[2] or 50, tp[3] or 90, ap.TIER_SOURCE or "default", #topRowsData, catText, msText
            ))
            if topFrame.claimBtn then
                if ms and (ms.claimable or 0) > 0 then
                    topFrame.claimBtn.txt:SetText(string.format("|cff40ff40Забрать вехи (%d)|r", ms.batchCount or ms.claimable))
                    topFrame.claimBtn:Show()
                else
                    topFrame.claimBtn:Hide()
                end
            end
        elseif not ap then
            topFrame.subNote:SetText("|cffff5555Модуль AttuneParser не загружен.|r")
        end

        if run then
            topFrame.subNote:SetText(ap:IsAttuneReady() and ("Соло  |  " .. ap.Run.Label(run)
                .. "  |  ПКМ по вкладке: сложность  |  Shift+ПКМ: авто") or "Загружается прогресс поглощения...")
        end
        if topFrame.UpdateGiftBar then
            topFrame.UpdateGiftBar(gift)
        end

        local rows = topFrame.rows
        local numRows = #rows
        local tsf = topFrame.scrollFrame
        if tsf and tsf.SyncCount then
            tsf:SyncCount(#topRowsData)
        else
            FauxScrollFrame_Update(tsf, #topRowsData, numRows, 24)
        end
        local offset = math.min((tsf and tsf.offset) or (tsf and tsf._offset) or 0, math.max(0, #topRowsData - numRows))

        for i = 1, numRows do
            local r = rows[i]
            local row = topRowsData[i + offset]
            local before = r.rowData
            if row then
                r.rowData = row
                r.icon:SetTexture(row.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                if row.kind == "zone" then
                    r.title:SetText(string.format("|cffffd200#%d|r |cffffffff%s|r  |cff7aa2f7(%s)|r", row.rank, row.zoneName, row.subLabel))
                    r.rightMain:SetText(row.rightMain)
                    r.rightStats:SetText("|cff38bdf8" .. row.statsText .. "|r")
                else
                    local zSuffix = (row.zoneName ~= "") and (" |cff7aa2f7[" .. row.zoneName .. "]|r") or ""
                    r.title:SetText(string.format("|cff66ffcc[1 ур.]|r |cffffffff%s|r%s", row.name, zSuffix))
                    r.rightMain:SetText(row.statusText)
                    r.rightStats:SetText("|cff38bdf8" .. row.statsText .. "|r")
                end
                r.bg:SetTexture(0.00, 0.00, 0.00, (i % 2 == 0) and 0.42 or 0.22)
                r:Show()
            else
                r.rowData = nil
                r:Hide()
            end
            if ap and ap.Run and ap.Run.RefreshTooltip then
                ap.Run.RefreshTooltip(r, before and before.za, row and row.za, ShowRunTooltip)
            end
        end
    end

    local function CreateTopWindow()
        if topFrame then return topFrame end

        local f = SetupFloatingFrame(CreateFrame("Frame", "TalorianTopFrame", UIParent), "TalorianTopFrame", 680, 528, true, true)

        local topEmb = PS.MakeMedallion(f, 22, "ii_attune", "Interface\\Icons\\INV_Enchant_EssenceCosmicGreater", false)
        topEmb:SetPoint("TOPLEFT", 14, -10)
        f._emblem = topEmb

        local title = PS.MakeText(f, "H", 15.5, "GameFontHighlight")
        title:SetPoint("TOPLEFT", 42, -13)
        title:SetText("|cfffce08cТоп рекомендаций по поглощению (AttuneParser)|r")

        local closeBtn = CreateFrame("Button", nil, f)
        closeBtn:SetSize(24, 24)
        closeBtn:SetPoint("TOPRIGHT", -10, -10)
        local cbTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cbTxt:SetPoint("CENTER", 0, 0)
        cbTxt:SetText("|cffffffffX|r")
        PS.StyleClose(closeBtn, 24)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local openAtlasBtn = CreateFrame("Button", nil, f)
        openAtlasBtn:SetSize(164, 22)
        openAtlasBtn:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        PS.StyleBtn(openAtlasBtn, "dark")
        local oaTxt = openAtlasBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        oaTxt:SetPoint("CENTER", 0, 0)
        oaTxt:SetText("|cffffd200Открыть Атлас Поглощения|r")
        openAtlasBtn:SetScript("OnClick", function()
            if AP.OpenAtlas and AP:OpenAtlas() then return end
            if rawget(_G, "AttuneAtlas_Toggle") then
                AttuneAtlas_Toggle()
                local af = rawget(_G, "AttuneAtlasFrame")
                if af and af:IsShown() then RaiseFrameFront(af) end
            else
                TTP.Print("Встроенный Атлас поглощения недоступен.")
            end
        end)

        local claimBtn = CreateFrame("Button", nil, f)
        claimBtn:SetSize(134, 22)
        claimBtn:SetPoint("RIGHT", openAtlasBtn, "LEFT", -6, 0)
        PS.StyleBtn(claimBtn, "green")
        local clTxt = claimBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        clTxt:SetPoint("CENTER", 0, 0)
        clTxt:SetText("|cff40ff40Забрать вехи|r")
        claimBtn.txt = clTxt
        claimBtn:SetScript("OnClick", function()
            local ap = rawget(_G, "AttuneParser")
            if ap and ap.ClaimAllMilestones then
                local n = ap:ClaimAllMilestones()
                TTP.Print("Отправлено запросов на награды вех: " .. n)
            end
        end)
        claimBtn:Hide()
        f.claimBtn = claimBtn

        local subNote = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subNote:SetPoint("TOPLEFT", 16, -38)
        f.subNote = subNote

        -- Строка статуса Дара дня, запасов пыли и фильтров Дара Среды / КД
        local giftBar = CreateFrame("Frame", nil, f)
        giftBar:SetPoint("TOPLEFT", 16, -56)
        giftBar:SetSize(648, 22)
        giftBar:EnableMouse(true)
        PS.StyleBox(giftBar, 0.48)

        local giftTxt = giftBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        giftTxt:SetPoint("LEFT", 8, 0)
        giftTxt:SetPoint("RIGHT", -232, 0)
        giftTxt:SetJustifyH("LEFT")
        if giftTxt.SetWordWrap then giftTxt:SetWordWrap(false) end

        local noCdBtn = CreateFrame("Button", nil, giftBar)
        noCdBtn:SetSize(104, 18)
        noCdBtn:SetPoint("RIGHT", -4, 0)
        PS.StyleBtn(noCdBtn, "dark")
        local ncdTxt = noCdBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ncdTxt:SetPoint("CENTER", 0, 0)
        noCdBtn.txt = ncdTxt

        local wedBtn = CreateFrame("Button", nil, giftBar)
        wedBtn:SetSize(118, 18)
        wedBtn:SetPoint("RIGHT", noCdBtn, "LEFT", -6, 0)
        PS.StyleBtn(wedBtn, "dark")
        local wdTxt = wedBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        wdTxt:SetPoint("CENTER", 0, 0)
        wdTxt:SetText("Дар Среды: Ковка")
        wedBtn.txt = wdTxt

        local function PaintFilterPills()
            if topOpt.wedMode then
                PS.PaintBtn(wedBtn, "gold", { 0.88, 0.70, 1.0 })
                wedBtn.txt:SetTextColor(1, 0.90, 1, 1)
            else
                PS.PaintBtn(wedBtn, "dark")
                wedBtn.txt:SetTextColor(0.82, 0.78, 0.68, 1)
            end
            if topOpt.onlyUnlocked then
                PS.PaintBtn(noCdBtn, "green")
                noCdBtn.txt:SetText("Без КД: ВКЛ")
                noCdBtn.txt:SetTextColor(0.75, 1, 0.80, 1)
            else
                PS.PaintBtn(noCdBtn, "dark")
                noCdBtn.txt:SetText("Без КД: ВСЕ")
                noCdBtn.txt:SetTextColor(0.82, 0.78, 0.68, 1)
            end
        end

        wedBtn:SetScript("OnClick", function()
            topOpt.wedMode = not topOpt.wedMode
            topOpt.wedAutoInit = true
            PaintFilterPills()
            if f.scrollFrame then f.scrollFrame.offset = 0; f.scrollFrame._offset = 0 end
            if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.scrollFrame, 0) end
            RefreshTopDisplay()
        end)
        wedBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Приоритет под «Дар Среды»", 0.73, 0.48, 0.91)
            GameTooltip:AddLine("Выше в списке места, где больше новых вещей и незавершённой ковки. Сохранение снижает приоритет. Это порядок поиска, а не процент выпадения.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        wedBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

        noCdBtn:SetScript("OnClick", function()
            topOpt.onlyUnlocked = not topOpt.onlyUnlocked
            PaintFilterPills()
            if f.scrollFrame then f.scrollFrame.offset = 0; f.scrollFrame._offset = 0 end
            if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.scrollFrame, 0) end
            RefreshTopDisplay()
        end)
        noCdBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Фильтр по КД", 0.3, 1, 0.4)
            GameTooltip:AddLine("Скрывает рейды и героики с уже сохранённым КД.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        noCdBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

        giftBar:SetScript("OnEnter", function(self)
            local ap = rawget(_G, "AttuneParser")
            if not ap then return end
            local g = ap.GetActiveDailyGift and ap:GetActiveDailyGift(true) or nil
            local stk = ap.GetForgeMaterialStock and ap:GetForgeMaterialStock() or nil
            local eq = ap.GetEquippedAttuneProgress and ap:GetEquippedAttuneProgress(g) or nil
            local par = ap.GetParagonInfo and ap:GetParagonInfo() or nil
            local sp = ap.GetPlayerSpecInfo and ap:GetPlayerSpecInfo() or nil
            local as = ap.GetAutoSwapSummary and ap:GetAutoSwapSummary() or nil
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(g and g.active and (g.name .. " (до смены дня " .. (g.remText or "?") .. ")") or "Дар недели не активен", 0.38, 0.75, 0.98)
            if g and g.desc and g.desc ~= "" then
                GameTooltip:AddLine(g.desc, 1, 0.85, 0.3, true)
            end
            if stk then
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine("Запасы ковки:", string.format("Мерцающая: %d  Пылающая: %d  Астральная: %d  Сундуки: %d", stk.dustEpic or 0, stk.dustLeg or 0, stk.dustTit or 0, stk.titanBoxes or 0), 0.85, 0.85, 0.85, 1, 1, 1)
                if (stk.epicToLeg or 0) > 0 or (stk.craftableTit or 0) > 0 then
                    GameTooltip:AddDoubleLine(string.format("Пыль %d:1 и %d:1", stk.rate1, stk.rate2), string.format("->Пылающая:+%d, ->Астральная:+%d (Всего Титаническая: %d)", stk.epicToLeg or 0, stk.craftableTit or 0, stk.totalTitPotential or 0), 0.8, 0.85, 0.95, 0.3, 1, 0.85)
                end
                if (stk.frostEmblem or 0) > 0 or (stk.frostFromLowerEmblems or 0) > 0 then
                    GameTooltip:AddDoubleLine("Эмблемы Льда:", string.format("%d (+%d из низших эмблем = %d)", stk.frostEmblem or 0, stk.frostFromLowerEmblems or 0, stk.totalFrostPotential or 0), 0.8, 0.85, 0.95, 0.65, 0.85, 1)
                end
            end
            if eq then
                GameTooltip:AddDoubleLine("Надето в прокачке:", tostring(eq.count or 0), 0.85, 0.85, 0.85, 0.4, 1, 0.5)
                if eq.guildKnown then
                    GameTooltip:AddLine(string.format("Каждая вещь получит до %d опыта за обычное задание, до %d в подземелье.",
                        eq.normalXP, eq.dungeonXP), 0.4, 1, 0.5, true)
                    GameTooltip:AddLine(string.format("Осталось %d обычных заданий или %d в подземельях.",
                        eq.questsToFinishAllNormal, eq.questsToFinishAllDungeon), 0.85, 0.85, 0.85, true)
                else
                    GameTooltip:AddLine("Ждём данные о бонусе гильдии.", 1, 0.8, 0.3)
                end
                if eq.worldLocked80 then
                    local wlN = tonumber(eq.worldLocked80Count) or 0
                    local wlTxt = (wlN > 0)
                        and string.format("Вещи 80 ур. (%d шт.): не растут от мобов в мире (нужны задания/данжи).", wlN)
                        or "Вещи 80 ур.: не растут от мобов в мире (нужны задания/данжи)."
                    GameTooltip:AddLine(wlTxt, 1, 0.55, 0.25, true)
                end
            end
            if par and par.loaded and (par.level or 0) > 0 then
                GameTooltip:AddDoubleLine("Доп. уровень:", string.format("Уровень %d (%d / %d XP, %d%%)", par.level, par.curXP or 0, par.maxXP or 0, par.pct or 0), 0.85, 0.85, 0.95, 1, 0.82, 0.3)
            end
            if sp and sp.specName and sp.specName ~= "" then
                GameTooltip:AddDoubleLine("Специализация:", sp.specName .. (sp.isCustomLegion and " (Prime Legion)" or ""), 0.85, 0.85, 0.95, 0.75, 0.9, 1)
            end
            if as and (as.on ~= nil or (as.blacklistCount or 0) > 0) then
                local stLbl = (as.on == true) and "|cff40ff40ВКЛ|r" or ((as.on == false) and "|cffff6060ВЫКЛ|r" or "?")
                GameTooltip:AddDoubleLine("Автопоглощение:", string.format("%s | В черном списке: %d", stLbl, as.blacklistCount or 0), 0.85, 0.85, 0.95, 1, 1, 1)
            end
            GameTooltip:Show()
        end)
        giftBar:SetScript("OnLeave", function() GameTooltip:Hide() end)

        f.UpdateGiftBar = function(gift)
            if topMode == "run" then wedBtn:Hide() else wedBtn:Show() end
            PaintFilterPills()
            local ap = rawget(_G, "AttuneParser")
            local stk = (ap and ap.GetForgeMaterialStock) and ap:GetForgeMaterialStock() or nil
            local craftTag = (stk and (stk.craftableTit or 0) > 0) and string.format("(+%d)", stk.craftableTit) or ""
            local stkStr = stk and string.format("  |cff94a3b8Пыль:|r |cffbb79e8Мерц:%d|r |cffff8000Пыл:%d|r |cff00ffccАстр:%d%s|r  |cff94a3b8Сундук:|r |cff00ffcc%d|r", stk.dustEpic or 0, stk.dustLeg or 0, stk.dustTit or 0, craftTag, stk.titanBoxes or 0) or ""
            if gift and gift.active then
                local gCol = gift.isWednesday and "|cffbb79e8" or (gift.isThursday and "|cff40ff40") or (gift.isSaturday and "|cff38bdf8") or "|cffffd200"
                local extra = ""
                if gift.isThursday then
                    extra = " (100% возвр.)"
                elseif gift.isSaturday then
                    extra = string.format(" (опыт x%d)", gift.xpMult or 2)
                elseif gift.remText then
                    extra = " (до смены дня " .. gift.remText .. ")"
                end
                giftTxt:SetText(gCol .. (gift.name or "Дар дня") .. "|r" .. extra .. stkStr)
            else
                giftTxt:SetText("|cff94a3b8Нет Дара дня|r" .. stkStr)
            end
        end
        PaintFilterPills()

        local tabBar = CreateFrame("Frame", nil, f)
        tabBar:SetPoint("TOPLEFT", 16, -84)
        tabBar:SetSize(648, 24)
        local modeDefs = {
            { id = "new",      label = "Новые вещи" },
            { id = "forge",    label = "Ковка до 90%" },
            { id = "combined", label = "Общий топ" },
            { id = "noreq",    label = "Вещи без ур. (1 ур.)" },
        }
        if AP and AP.Run then
            modeDefs[4].label = "С 1-го ур."
            modeDefs[5] = { id = "run", label = "За проход" }
        end
        local tabStep = math.floor((648 + 4) / #modeDefs)
        local mBtns = {}
        local function UpdateTopModeButtons()
            for _, b in ipairs(mBtns) do
                if b.modeId == topMode then
                    PS.PaintBtn(b, "gold")
                    b.txt:SetTextColor(1, 0.88, 0.45, 1)
                else
                    PS.PaintBtn(b, "dark")
                    b.txt:SetTextColor(0.82, 0.78, 0.68, 1)
                end
            end
        end
        local mx = 0
        for _, md in ipairs(modeDefs) do
            local mb = CreateFrame("Button", nil, tabBar)
            mb:SetSize(tabStep - 4, 22)
            mb:SetPoint("LEFT", mx, 0)
            PS.StyleBtn(mb, "dark")
            local mt = mb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            mt:SetPoint("CENTER", 0, 0)
            mt:SetText(md.label)
            mb.txt = mt
            mb.modeId = md.id
            if md.id == "run" then
                mb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                f.runButton = mb
            end
            mb:SetScript("OnClick", function(_, button)
                if md.id == "run" then AP.Run.Click(button) end
                topMode = md.id
                UpdateTopModeButtons()
                if f.scrollFrame then f.scrollFrame.offset = 0; f.scrollFrame._offset = 0 end
                if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.scrollFrame, 0) end
                RefreshTopDisplay()
            end)
            mb:SetScript("OnEnter", function(self)
                if self.modeId == "run" then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText("За проход")
                    AP.Run.Help(GameTooltip)
                    GameTooltip:Show()
                end
                if self.modeId ~= topMode then
                    self.txt:SetTextColor(1, 0.94, 0.75, 1)
                end
            end)
            mb:SetScript("OnLeave", function(self)
                if self.modeId == "run" then GameTooltip:Hide() end
                UpdateTopModeButtons()
            end)
            table.insert(mBtns, mb)
            mx = mx + tabStep
        end
        UpdateTopModeButtons()

        local scrollBox = CreateFrame("Frame", nil, f)
        scrollBox:SetPoint("TOPLEFT", 16, -114)
        scrollBox:SetPoint("BOTTOMRIGHT", -16, 44)
        PS.StyleBox(scrollBox, 0.42)

        local sf
        sf = PS.AttachScroll(scrollBox, 14 * 24, 24, 14, function(off)
            if sf and not sf._skipRender then
                sf._offset = off
                RefreshTopDisplay()
            end
        end, "TalorianTopScrollFrame")
        sf:SetPoint("TOPLEFT", scrollBox, "TOPLEFT", 2, -2)
        sf:SetPoint("BOTTOMRIGHT", scrollBox, "BOTTOMRIGHT", -4, 2)
        sf._offset = 0
        f.scrollFrame = sf

        scrollBox:EnableMouseWheel(true)
        scrollBox:SetScript("OnMouseWheel", function(_, delta)
            if sf._OnWheel then sf:_OnWheel(delta) end
        end)

        local rows = {}
        for i = 1, 14 do
            local r = CreateFrame("Button", nil, scrollBox)
            r:SetSize(620, 22)
            r:SetPoint("TOPLEFT", 4, -(i - 1) * 24 - 4)
            r.rowIdx = i

            local rbg = r:CreateTexture(nil, "BACKGROUND")
            rbg:SetAllPoints()
            r.bg = rbg

            local ric = r:CreateTexture(nil, "ARTWORK")
            ric:SetSize(18, 18)
            ric:SetPoint("LEFT", 4, 0)
            ric:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.icon = ric

            local rtitle = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rtitle:SetPoint("LEFT", ric, "RIGHT", 6, 0)
            rtitle:SetPoint("RIGHT", r, "RIGHT", -284, 0)
            rtitle:SetJustifyH("LEFT")
            if rtitle.SetWordWrap then rtitle:SetWordWrap(false) end
            r.title = rtitle

            local rmain = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rmain:SetPoint("RIGHT", r, "RIGHT", -118, 0)
            rmain:SetJustifyH("RIGHT")
            r.rightMain = rmain

            local rstats = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rstats:SetPoint("RIGHT", r, "RIGHT", -6, 0)
            rstats:SetJustifyH("RIGHT")
            r.rightStats = rstats

            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            r:SetScript("OnClick", function(self, button)
                local rd = self.rowData
                if rd and rd.kind == "zone" and (button == "RightButton" or not rd.dest or rd.gate) then
                    TalorianTP_OpenAnalysisForZone(rd.zoneId, rd.zoneName, {
                        status = rd.status, scope = rd.za and rd.za.scope,
                        diffId = rd.za and rd.za.run and rd.za.run.mode, runLoot = rd.za and rd.za.run ~= nil,
                    })
                elseif rd and rd.dest then
                    SelectDestInTalorianUI(rd.dest)
                elseif rd and rd.kind == "zone" then
                    TTP.Print("Зона \"" .. rd.zoneName .. "\" не входит в быстрый список телепорта Талориана.")
                end
            end)
            r:SetScript("OnEnter", function(self)
                local rd = self.rowData
                if not rd then return end
                self.bg:SetTexture(0.24, 0.20, 0.12, 0.78)
                if rd.za and rd.za.run then return ShowRunTooltip(self) end
                PS.AnchorSideTooltip(GameTooltip, self, f)
                GameTooltip:ClearLines()
                local ap = rawget(_G, "AttuneParser")
                if rd.kind == "item" and rd.itemId then
                    if ap and ap.ScheduleTooltipRead then
                        ap:ScheduleTooltipRead(GameTooltip, "item", rd.itemId)
                    elseif ap and ap.RequestItemSources then
                        ap:RequestItemSources(rd.itemId)
                    end
                    if not TTP.IsCombatLocked() then
                        pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. rd.itemId)
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(rd.statusText .. "  " .. rd.statsText, 1, 1, 1)
                    local srcMeta = (ap and ap.GetItemSources) and ap:GetItemSources(rd.itemId) or nil
                    local srcs = (srcMeta and srcMeta.list) or rd.sources
                    if srcs and #srcs > 0 then
                        GameTooltip:AddLine((srcMeta and srcMeta.hasServerSources) and "Источники (сервер):" or "Источники:", 0.22, 0.74, 0.97)
                        local stMap = (ap and ap.SOURCE_TYPES) or {}
                        for si = 1, math.min(4, #srcs) do
                            local sc = srcs[si]
                            local tLbl = stMap[sc.st] or "Источник"
                            local nLbl = (sc.name and sc.name ~= "" and sc.name) or ""
                            local zLbl = (sc.zoneName and sc.zoneName ~= "" and sc.zoneName) or ""
                            local chStr = (ap and ap.FormatChance) and ap.FormatChance(sc.chance) or nil
                            local rightParts = {}
                            if zLbl ~= "" then table.insert(rightParts, zLbl) end
                            if chStr then table.insert(rightParts, chStr) end
                            if sc.st == 4 and (sc.qChainLen or 0) > 1 then
                                table.insert(rightParts, string.format("цеп.%d/%d (вып.%d)", sc.qPos or 1, sc.qChainLen, sc.qChainDone or 0))
                            end
                            if sc.qDone then table.insert(rightParts, "|cff40ff40выполнен|r") end
                            GameTooltip:AddDoubleLine(
                                "  " .. tLbl .. (nLbl ~= "" and (": " .. nLbl) or ""),
                                #rightParts > 0 and table.concat(rightParts, ", ") or "",
                                0.9, 0.9, 0.9, 0.75, 0.82, 0.92
                            )
                            if sc.st == 4 and (sc.qGiver or sc.qStartGiver) then
                                local fTag = (sc.qFaction == "A" and " [Альянс]") or (sc.qFaction == "H" and " [Орда]") or ""
                                local gLine = "    Выдает: " .. (sc.qGiver or sc.qStartGiver) .. fTag
                                if sc.qStartGiver and sc.qGiver and sc.qStartGiver ~= sc.qGiver then
                                    gLine = gLine .. " | Начало: " .. sc.qStartGiver
                                end
                                if (sc.qChainLen or 0) > 1 and sc.qNextName then
                                    gLine = gLine .. " | След.: " .. sc.qNextName
                                end
                                GameTooltip:AddLine(gLine, 0.65, 0.82, 0.95, true)
                            end
                        end
                    end
                    local g = ap and ap.GetActiveDailyGift and ap:GetActiveDailyGift() or nil
                    if g and g.isThursday and rd.hasVendor then
                        GameTooltip:AddLine("Дар Четверга: 100% возврат золота торговцу сегодня!", 0.2, 1, 0.4)
                    end
                    if ap and ap.IsItemBlacklisted and ap:IsItemBlacklisted(rd.itemId) then
                        GameTooltip:AddLine("Предмет в черном списке авторазбора!", 1, 0.4, 0.4)
                    end
                    if rd.dest then
                        GameTooltip:AddLine("Клик: выбрать целью " .. rd.dest.name, 0.2, 1, 0.4)
                    end
                    GameTooltip:Show()
                elseif rd.kind == "zone" and rd.za then
                    if ap and ap.ScheduleTooltipRead and rd.zoneId then
                        ap:ScheduleTooltipRead(GameTooltip, "zone", rd.zoneId)
                    elseif ap and ap.RequestZoneSync and rd.zoneId then
                        ap:RequestZoneSync(rd.zoneId)
                    end
                    local za = rd.za
                    GameTooltip:AddLine(rd.zoneName, 1, 1, 1)
                    GameTooltip:AddLine(rd.subLabel, 0.4, 0.75, 1)
                    if za.progressReady == false then
                        GameTooltip:AddLine("Загружается прогресс...", 1, 0.8, 0.3)
                        GameTooltip:Show()
                        return
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddDoubleLine("Новые вещи:", string.format("|cff40ff40%d шт.|r (до +%s статов)", za.newCount or 0, AP.GainText(za.newMaxStats, za.newHigh, FormatStatValue)), 0.9, 0.9, 0.9, 1, 1, 1)
                    GameTooltip:AddDoubleLine("Ковка до 90%:", string.format("|cffffd200%d шт.|r (+%s статов осталось)", za.forgeCount or 0, AP.GainText(za.forgeRemainStats, za.forgeHigh, FormatStatValue)), 0.9, 0.9, 0.9, 1, 1, 1)
                    if za.bestProgressItem then
                        GameTooltip:AddDoubleLine("Почти готово:", string.format("|cffffd200%s (%d%%)|r", za.bestProgressItem.name or "", za.bestProgressItem.pct or 0), 0.85, 0.85, 0.85, 1, 1, 1)
                    end
                    if (za.noReqCount or 0) > 0 then
                        GameTooltip:AddDoubleLine("Вещи 1 ур.:", "|cff66ffcc" .. za.noReqCount .. " шт.|r", 0.8, 0.8, 0.8, 1, 1, 1)
                    end
                    if rd.gate then
                        GameTooltip:AddLine("Открыть анализ. Вход через NPC " .. rd.gate, 0.2, 1, 0.4)
                    elseif rd.dest then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("ЛКМ - выбрать целью, ПКМ - показать вещи", 0.2, 1, 0.4)
                    end
                    GameTooltip:Show()
                end
            end)
            r:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
                self.bg:SetTexture(0.00, 0.00, 0.00, (self.rowIdx % 2 == 0) and 0.42 or 0.22)
            end)

            table.insert(rows, r)
        end
        f.rows = rows

        local syncBtn = CreateFrame("Button", nil, f)
        syncBtn:SetSize(185, 24)
        syncBtn:SetPoint("BOTTOMLEFT", 16, 12)
        PS.StyleBtn(syncBtn, "dark")
        local syTxt = syncBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        syTxt:SetPoint("CENTER", 0, 0)
        syTxt:SetText("|cfff7dfb5Синхронизировать с сервером|r")
        syncBtn:SetScript("OnClick", function()
            local ap = rawget(_G, "AttuneParser")
            if ap and ap.RequestServerSync then
                ap:RequestServerSync(true, { tab = "top" })
            end
            RefreshTopDisplay(true)
        end)

        local refBtn = CreateFrame("Button", nil, f)
        refBtn:SetSize(120, 24)
        refBtn:SetPoint("BOTTOMRIGHT", -16, 12)
        PS.StyleBtn(refBtn, "dark")
        local rfTxt = refBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rfTxt:SetPoint("CENTER", 0, 0)
        rfTxt:SetText("|cfff7dfb5Обновить|r")
        refBtn:SetScript("OnClick", function()
            RefreshTopDisplay(true)
        end)

        f:Hide()
        topFrame = f
        return f
    end

    function TalorianTP_RefreshTopLive()
        if topFrame and topFrame:IsShown() then
            RefreshTopDisplay()
        end
    end

    function TalorianTP_ToggleTopWindow()
        local f = CreateTopWindow()
        if f:IsShown() then
            f:Hide()
        else
            f:Show()
            RaiseFrameFront(f)
            if topMode == "run" then AP.Run.Open() end
            RefreshTopDisplay()
            local ap = rawget(_G, "AttuneParser")
            if ap and ap.QueuePriorityZonesSync and topMode ~= "noreq" then
                local ids = {}
                for i = 1, math.min(2, #topRowsData) do
                    local rd = topRowsData[i]
                    if rd and rd.kind == "zone" and rd.zoneId and not (ap.serverZoneItems and ap.serverZoneItems[rd.zoneId]) then
                        table.insert(ids, rd.zoneId)
                    end
                end
                if #ids > 0 then ap:QueuePriorityZonesSync(ids) end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Помощник аукциона: делегирование в самодостаточный модуль AttuneParser
---------------------------------------------------------------------------
function TalorianTP_RefreshAuctionHelper()
    if AP.RefreshAuctionHelper then
        AP:RefreshAuctionHelper()
    end
end

function TalorianTP_ResetAuctionPos()
    if AP.ResetAuctionPos then
        AP:ResetAuctionPos()
    end
end
