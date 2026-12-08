-- TalorianTP_Analysis.lua - Модуль анализа поглощения/ковки, окно "Атлас и Топ" и панель ковки у аукциона
local TTP = rawget(_G, "TalorianTP")
local NS = TTP and TTP._ns
if not NS then return end

local ADDON_PREFIX = NS.ADDON_PREFIX
local RAID_DESTS = NS.RAID_DESTS
local DUNGEONS_WOTLK = NS.DUNGEONS_WOTLK
local DUNGEONS_TBC = NS.DUNGEONS_TBC
local DUNGEONS_VANILLA = NS.DUNGEONS_VANILLA
local PS = NS.PS
local FindDestByName = NS.FindDestByName
local FormatStatValue = NS.FormatStatValue
local IsInstanceLocked = NS.IsInstanceLocked
local RaiseFrameFront = NS.RaiseFrameFront
local RegisterSpecialFrame = NS.RegisterSpecialFrame
local ResolveIcon = NS.ResolveIcon
local ShowDestTooltip = NS.ShowDestTooltip
local TalorianTP_Norm = NS.TalorianTP_Norm
local Utf8CropChars = NS.Utf8CropChars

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

-- Таблица сопоставления MapID подземелий/рейдов -> ZoneID AttuneAtlas (для записей AAS, где z=0 и указан mp)
local MAP_TO_ATTUNE_ZONE = {
    [33]  = 209,  -- Крепость Темного Клыка
    [34]  = 717,  -- Тюрьма
    [36]  = 1581, -- Мертвые копи
    [43]  = 718,  -- Пещеры Стенаний
    [47]  = 491,  -- Лабиринты Иглошкурых
    [48]  = 719,  -- Непроглядная Пучина
    [70]  = 1337, -- Ульдаман
    [90]  = 721,  -- Гномреган
    [109] = 1417, -- Затонувший храм
    [129] = 722,  -- Курганы Иглошкурых
    [189] = 796,  -- Монастырь Алого ордена
    [209] = 1176, -- Зул'Фаррак
    [229] = 1583, -- Пик Черной горы
    [230] = 1584, -- Глубины Черной горы
    [249] = 2159, -- Логово Ониксии
    [269] = 2366, -- Черные топи
    [289] = 2057, -- Некроситет
    [309] = 1977, -- Зул'Гуруб
    [329] = 2017, -- Стратхольм
    [349] = 2100, -- Мародон
    [389] = 2437, -- Огненная пропасть
    [409] = 2717, -- Огненные Недра
    [429] = 2557, -- Забытый Город
    [469] = 2677, -- Логово Крыла Тьмы
    [509] = 3429, -- Руины Ан'Киража
    [531] = 3428, -- Храм Ан'Киража
    [532] = 3457, -- Каражан
    [533] = 3456, -- Наксрамас
    [534] = 3606, -- Вершина Хиджала
    [540] = 3714, -- Разрушенные залы
    [542] = 3713, -- Кузня Крови
    [543] = 3562, -- Бастионы Адского Пламени
    [544] = 3836, -- Логово Магтеридона
    [545] = 3715, -- Паровое подземелье
    [546] = 3716, -- Нижетопь
    [547] = 3717, -- Узилище
    [548] = 3607, -- Змеиное святилище
    [550] = 3845, -- Око (Крепость Бурь)
    [552] = 3848, -- Аркатрац
    [553] = 3847, -- Ботаника
    [554] = 3849, -- Механар
    [555] = 3789, -- Темный лабиринт
    [556] = 3791, -- Сетеккские залы
    [557] = 3792, -- Гробницы Маны
    [558] = 3790, -- Аукенайские гробницы
    [560] = 2367, -- Старые предгорья Хилсбрада
    [564] = 3959, -- Черный храм
    [565] = 3923, -- Логово Груула
    [568] = 3805, -- Зул'Аман
    [574] = 206,  -- Крепость Утгард
    [575] = 1196, -- Вершина Утгард
    [576] = 4265, -- Нексус
    [578] = 4228, -- Окулус
    [580] = 4075, -- Плато Солнечного Колодца
    [585] = 4131, -- Терраса Магистров
    [595] = 4100, -- Очищение Стратхольма
    [599] = 4264, -- Чертоги Камня
    [600] = 4196, -- Драк'Тарон
    [601] = 4277, -- Азжол-Неруб
    [602] = 4272, -- Залы Молний
    [603] = 4273, -- Ульдуар
    [604] = 4416, -- Гундрак
    [608] = 4415, -- Аметистовая крепость
    [615] = 4493, -- Обсидиановое святилище
    [616] = 4500, -- Око Вечности
    [619] = 4494, -- Ан'кахет: Старое Королевство
    [624] = 4603, -- Склеп Аркавона
    [631] = 4812, -- Цитадель Ледяной Короны
    [632] = 4809, -- Кузня Душ
    [649] = 4722, -- Испытание крестоносца
    [650] = 4723, -- Испытание Чемпиона
    [658] = 4813, -- Яма Сарона
    [668] = 4820, -- Залы Отражений
    [724] = 4987, -- Рубиновое святилище
}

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

-- Парсер строки Ковка: <значок1> <значок2> <значок3>
-- В WoW Prime строка "Ковка:" всегда содержит 3 слота иконок |T...|t:
--   0 ступеней (Базовый):      [серая точка] [серая точка] [серая точка] -> t1 == t2 == t3
--   1 ступень  (Эпический):    [фиолетовый]  [серая точка] [серая точка] -> t1 ~= t2 и t2 == t3
--   2 ступени  (Легендарный):  [фиолетовый]  [оранжевый]   [серая точка] -> t1 ~= t2 ~= t3 и t3 == серая точка
--   3 ступени  (Титанический): [фиолетовый]  [оранжевый]   [бирюзовый]   -> t1 ~= t2 ~= t3 и t3 ~= серая точка
local knownGreyDotTex = nil

-- Опрос глобального API Custom_Attune (если доступен в клиенте)
local function ExtractItemSuffix(itemLink)
    if type(itemLink) ~= "string" then return nil end
    local sfx = itemLink:match("item:%d+:%-?%d*:%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d+)")
    return sfx and tonumber(sfx) or nil
end

local function QueryCustomAttuneGlobalTier(itemId, itemLink)
    if not itemId then return 1, false, 0 end
    local tierNum = 1
    local isAbs = false
    local pct = 0
    local sfx = ExtractItemSuffix(itemLink)

    local fnAbsTier = rawget(_G, "CustomAttuneAbsorbedTier")
    if type(fnAbsTier) == "function" then
        local ok, at = pcall(fnAbsTier, itemId, sfx or 0)
        if ok and type(at) == "number" and at >= 0 then
            isAbs = true
            pct = 100
            if (at + 1) > tierNum then
                tierNum = math.min(4, at + 1)
            end
        end
    end

    local fnProg = rawget(_G, "CustomAttuneProgress")
    local hasProgResult = false
    if type(fnProg) == "function" then
        local ok, doneTier, ipTier, ipXp, ipNeed = pcall(fnProg, itemId, sfx)
        if ok and type(doneTier) == "number" then
            hasProgResult = true
            if doneTier >= 0 then
                isAbs = true
                pct = 100
                tierNum = math.min(4, doneTier + 1)
            elseif type(ipTier) == "number" and type(ipNeed) == "number" and ipNeed > 0 then
                local calcPct = math.floor(((tonumber(ipXp) or 0) / ipNeed) * 100 + 0.5)
                pct = math.max(0, math.min(99, calcPct))
            end
        end
    end

    if not isAbs then
        local fnTier = rawget(_G, "CustomAttuneTier")
        if type(fnTier) == "function" then
            local ok, tPct = pcall(fnTier, itemId, 0, sfx)
            if ok and type(tPct) == "number" and tPct > pct then
                pct = math.min(100, math.floor(tPct + 0.5))
                if pct >= 100 then isAbs = true end
            end
        end
    end

    if not isAbs and (not hasProgResult or sfx == nil) then
        local gSet = rawget(_G, "CustomAttuneAbsorbedSet")
        if type(gSet) == "table" and gSet[itemId] then
            isAbs = true
            pct = 100
        end
    end

    return tierNum, isAbs, pct
end

local analysisScannedOnce = false
local serverZoneItemMap = {}
local bgForgeScanQueue = {}
local bgForgeScanSeen = {}

local function ModeMaskToDiffId(md)
    md = tonumber(md) or 0
    if md <= 0 then return 1 end
    if math.floor(md / 8) % 2 == 1 then return 4 end
    if math.floor(md / 4) % 2 == 1 then return 3 end
    if math.floor(md / 2) % 2 == 1 then return 2 end
    return 1
end

local function UpdateItemForgeCache(itemId, tierNum, isAbs, pct, hasForgeLine, absorbedTier, ilvl, isHeroic, tex3, isAmb)
    if not itemId then return end
    local prev = itemForgeCache[itemId]
    local prevTier = prev and prev.tier or 1
    local prevAbsTier = prev and prev.absTier or 1
    if prev and prev.isAmb and not isAmb then
        prevTier = 1
        prevAbsTier = 1
    end
    local newTier = math.max(tierNum or 1, prevTier)
    local newAbsTier = math.max(absorbedTier or tierNum or 1, prevAbsTier)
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
        tex3 = tex3 or (prev and prev.tex3),
        isAmb = isAmb,
    }
    local pac = rawget(_G, "PrimeAttuneCore")
    if pac and (newAbs or newAbsTier > 1) then
        if pac.forgeTierCache then pac.forgeTierCache[itemId] = newAbsTier end
        if pac.absorbedCache and newAbs then pac.absorbedCache[itemId] = true end
    end
    return itemForgeCache[itemId]
end

-- Определение зоны, сложности и подписи предмета через отдельную базу TalorianLootDB (+ фоллбэк на AAS)
local function ResolveItemZoneAndDiff(itemId, ilvl, isHeroic)
    if not itemId then return nil, nil, nil end
    local db = rawget(_G, "TalorianLootDB")
    if db and type(db.ResolveItem) == "function" then
        local zId, dId, srcLabel = db:ResolveItem(itemId, ilvl, isHeroic, serverZoneItemMap)
        if zId then
            return zId, dId or 1, srcLabel
        end
    end

    -- Фоллбэк на серверный кэш и _G.AAS (если TalorianLootDB не загружена или предмет из открытого мира)
    if serverZoneItemMap[itemId] then
        for zid, dId in pairs(serverZoneItemMap[itemId]) do
            return zid, dId or 1, nil
        end
    end

    local aas = rawget(_G, "AAS")
    local topMap = rawget(_G, "AttuneAtlasTop")
    if aas and type(aas) == "table" then
        local raw = aas[itemId]
        if type(raw) == "string" and raw ~= "" then
            local rec = raw:match("^([^;]+)") or raw
            local st, smp, z, mp = rec:match("^(%d+):(%d+):(%d+):(%d+)")
            if z then
                local zn = tonumber(z) or 0
                local mpn = tonumber(mp) or 0
                local tz = (zn > 0 and ((topMap and topMap[zn]) or zn)) or (mpn > 0 and MAP_TO_ATTUNE_ZONE[mpn]) or nil
                if tz and tz > 0 then
                    local dId = (db and db.DetermineDifficulty and db:DetermineDifficulty(tz, itemId, ilvl, isHeroic)) or 1
                    local lbl = (db and db.FormatSourceLabel and db:FormatSourceLabel(tz, dId)) or nil
                    return tz, dId, lbl
                end
            end
        end
    end

    return nil, nil, nil
end

-- Пересчет статистики ковки по зонам и сложностям НАПРЯМУЮ из результатов Анализа ковки (0 мс при наведении!)
local function RebuildZoneForgeFromAnalysis()
    parsedData.byZone = {}
    local pac = rawget(_G, "PrimeAttuneCore")
    if pac and knownGreyDotTex and not pac.knownGreyDotTex then
        pac.knownGreyDotTex = knownGreyDotTex
    end

    for itemId, info in pairs(itemForgeCache) do
        -- Если во время скана стала известна текстура серой точки, уточняем неоднозначные 2/3-значковые предметы
        if info.isAmb and info.tex3 and knownGreyDotTex then
            info.isAmb = false
            if info.tex3 == knownGreyDotTex then
                info.absTier = 3
                if info.tier == 4 then info.tier = 3 end
            else
                info.absTier = 4
                info.tier = 4
            end
            if pac and pac.forgeTierCache and (info.isAbs or info.absTier > 1) then
                pac.forgeTierCache[itemId] = info.absTier
            end
        end

        local absTier = info.absTier or info.tier or 1
        if info.isAbs or absTier > 1 then
            local tz, dId = ResolveItemZoneAndDiff(itemId, info.ilvl, info.isHeroic)
            if tz then
                local zBucket = parsedData.byZone[tz]
                if not zBucket then
                    zBucket = { titanic = 0, legendary = 0, epic = 0, basic = 0, byDiff = {} }
                    parsedData.byZone[tz] = zBucket
                end
                if absTier == 4 then
                    zBucket.titanic = zBucket.titanic + 1
                elseif absTier == 3 then
                    zBucket.legendary = zBucket.legendary + 1
                elseif absTier == 2 then
                    zBucket.epic = zBucket.epic + 1
                else
                    zBucket.basic = zBucket.basic + 1
                end

                if dId and dId >= 1 and dId <= 4 then
                    local db = zBucket.byDiff[dId]
                    if not db then
                        db = { titanic = 0, legendary = 0, epic = 0, basic = 0 }
                        zBucket.byDiff[dId] = db
                    end
                    if absTier == 4 then
                        db.titanic = db.titanic + 1
                    elseif absTier == 3 then
                        db.legendary = db.legendary + 1
                    elseif absTier == 2 then
                        db.epic = db.epic + 1
                    else
                        db.basic = db.basic + 1
                    end
                end
            end
        end
    end
end

-- Обработка пакета ASMSG_ATC_ZONE от сервера
NS.ParseServerZoneItems = function(payloadMsg)
    if not payloadMsg or payloadMsg == "" then return end
    local zoneIdStr, clearStr, listStr = payloadMsg:match("^([^\t]*)\t([^\t]*)\t(.*)$")
    local zid = tonumber(zoneIdStr)
    if not zid or not listStr or listStr == "" then return end

    local topMap = rawget(_G, "AttuneAtlasTop")
    local tz = (topMap and topMap[zid]) or zid

    for rec in listStr:gmatch("([^;]+)") do
        local e, q, sl, st, ab, md, pc = rec:match("^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)")
        if not e then
            local e2, sfx, q2, sl2, st2, md2, pc2 = rec:match("^(%d+):([-%d]+):(%d+):(%d+):(%d+):(%d+):(%d+)")
            if e2 then
                e, md, pc = e2, md2, pc2
                ab = (tonumber(pc2) or 0) >= 100 and "1" or "0"
            end
        end
        local itemId = tonumber(e)
        if itemId and itemId > 0 then
            local dId = ModeMaskToDiffId(md)
            serverZoneItemMap[itemId] = serverZoneItemMap[itemId] or {}
            serverZoneItemMap[itemId][tz] = dId

            local isItemAbs = (tonumber(ab) == 1) or ((tonumber(pc) or 0) >= 100)
            if isItemAbs then
                local cached = itemForgeCache[itemId]
                if not cached then
                    local apiTier = QueryCustomAttuneGlobalTier(itemId, "item:" .. itemId)
                    UpdateItemForgeCache(itemId, apiTier, true, 100, apiTier > 1, apiTier)
                    if not bgForgeScanSeen[itemId] then
                        bgForgeScanSeen[itemId] = true
                        table.insert(bgForgeScanQueue, itemId)
                    end
                elseif not cached.isAbs then
                    cached.isAbs = true
                    cached.pct = 100
                end
            end
        end
    end

    RebuildZoneForgeFromAnalysis()
    local hovered = NS.GetHoveredCardBtn and NS.GetHoveredCardBtn()
    if hovered and hovered:IsVisible() then
        ShowDestTooltip(hovered)
    end
end

NS.ProcessBgForgeScanQueue = function()
    -- Disabled: background tooltip warming is handled safely outside instances by AttuneParser
end

-- Мгновенное чтение из кэша анализа ковки (0 мс)
NS.GetZoneForgeStats = function(zoneId, totalConsumed)
    if not zoneId then return nil end

    if not analysisScannedOnce then
        TalorianTP_ScanAbsorbedItems()
    elseif not parsedData.byZone or not next(parsedData.byZone) then
        RebuildZoneForgeFromAnalysis()
    end

    local zBucket = parsedData.byZone and parsedData.byZone[zoneId]
    local titanic = zBucket and zBucket.titanic or 0
    local legendary = zBucket and zBucket.legendary or 0
    local epic = zBucket and zBucket.epic or 0
    local basic = zBucket and zBucket.basic or 0

    local scannedTotal = titanic + legendary + epic + basic
    local targetConsumed = tonumber(totalConsumed) or 0
    if targetConsumed > scannedTotal then
        basic = basic + (targetConsumed - scannedTotal)
    elseif targetConsumed > 0 and scannedTotal > targetConsumed then
        local excess = scannedTotal - targetConsumed
        basic = basic - math.min(basic, excess)
    end

    return {
        titanic = titanic,
        legendary = legendary,
        epic = epic,
        basic = basic,
        total = titanic + legendary + epic + basic,
        baseConsumed = targetConsumed,
        byDiff = zBucket and zBucket.byDiff or nil,
    }
end

-- Быстрый неблокирующий сбор данных поглощенных и кованых предметов через AttuneParser + API сервера
function TalorianTP_ScanAbsorbedItems()
    analysisScannedOnce = true
    itemForgeCache = {}
    parsedData = {
        total = 0,
        absorbedCount = 0,
        basic = 0,
        epic = 0,
        legendary = 0,
        titanic = 0,
        byLevel = {},
        byZone = {},
        flatList = {},
    }

    local ap = rawget(_G, "AttuneParser")
    local recordsByItem = {}
    local tierPct = (ap and ap.TIER_PCT) or { [0] = 20, [1] = 30, [2] = 50, [3] = 90 }

    local function uiTierFromServer(doneTier)
        if doneTier == 3 then return 4, "Титанический", "00ffff", tierPct[3] or 90, true
        elseif doneTier == 2 then return 3, "Легендарный", "ff8000", tierPct[2] or 50, false
        elseif doneTier == 1 then return 2, "Эпический", "a335ee", tierPct[1] or 30, false
        else return 1, "Без ковки", "ffffff", tierPct[0] or 20, false end
    end

    local function upsertRecord(itemId, link, inBagOrGear, srvInstTier)
        if not itemId or itemId <= 0 then return end
        local sfx = (link and ExtractItemSuffix and ExtractItemSuffix(link)) or 0
        local apiTier, apiAbs, apiPct = QueryCustomAttuneGlobalTier(itemId, link or ("item:" .. itemId))

        local recMeta = (ap and ap.ParseItemRecord) and ap.ParseItemRecord(itemId) or nil
        local stSrv = (ap and ap.GetItemServerStatus) and ap:GetItemServerStatus(itemId, sfx) or nil
        local doneTier = (stSrv and stSrv.doneTier) or (apiAbs and math.max(0, (apiTier or 1) - 1)) or -1
        local heldTier = srvInstTier or (ap and ap.forgeByEntry and ap.forgeByEntry[itemId]) or nil

        if not inBagOrGear and doneTier < 0 and not apiAbs then
            return
        end

        local iName, _, iQual, iIlvl, iReqLvl, _, _, _, iEquip, iTex = GetItemInfo(itemId)
        local equipLoc = (recMeta and recMeta.inv and recMeta.inv ~= "") or (iEquip and iEquip ~= "")
        if not equipLoc and not apiAbs and doneTier < 0 then
            return
        end
        if recMeta and recMeta.noAttune then return end

        if inBagOrGear and doneTier < 0 and link then
            local hdrTier = select(1, GetItemForgeTier(iName, link))
            if (hdrTier or 1) <= 1 and (tonumber(apiPct) or 0) <= 0 and not apiAbs and (not heldTier or heldTier <= 0) then
                return
            end
        end

        local effDone = math.max(doneTier, heldTier or -1)
        local uiTier, tierName, tierCol, effPct, isDoneMax = uiTierFromServer(math.max(0, effDone))
        if doneTier < 0 then
            if heldTier and heldTier > 0 then
                uiTier, tierName, tierCol = uiTierFromServer(heldTier)
            else
                uiTier, tierName, tierCol = 1, "Без ковки", "ffffff"
            end
            effPct = apiPct or 0
            isDoneMax = false
        end

        local ilvl = (recMeta and recMeta.ilvl and recMeta.ilvl > 0 and recMeta.ilvl) or iIlvl or 0
        local reqLvl = (recMeta and recMeta.req and recMeta.req > 0 and recMeta.req) or iReqLvl or 80
        local srcLabel = nil
        if recMeta and recMeta.primaryZone and recMeta.primaryZone > 0 and ap and ap.Data and ap.Data.Zones and ap.Data.Zones[recMeta.primaryZone] then
            srcLabel = ap.Data.Zones[recMeta.primaryZone].name
        elseif ResolveItemZoneAndDiff then
            local _, _, lbl = ResolveItemZoneAndDiff(itemId, ilvl, false)
            srcLabel = lbl
        end

        local displayName = iName or (recMeta and recMeta.name ~= "" and recMeta.name) or ("Предмет #" .. itemId)
        UpdateItemForgeCache(itemId, uiTier, isDoneMax, effPct, uiTier > 1, uiTier, ilvl, false, nil, false)

        local prev = recordsByItem[itemId]
        if prev then
            if uiTier > prev.tier then
                prev.tier, prev.tierName, prev.tierCol = uiTier, tierName, tierCol
                prev.absTier = uiTier
            end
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
            absTier = uiTier,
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

    -- 1. Экипировка и открытые сумки (с тирами ковки из серверного ASMSG_FORGE_MAP)
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local t = ap and ap.forgeEquip and ap.forgeEquip[slot] or nil
            upsertRecord(tonumber(link:match("item:(%d+)")), link, true, t)
        end
    end
    for bag = 0, 4 do
        local num = GetContainerNumSlots(bag) or 0
        for slot = 1, num do
            local link = GetContainerItemLink(bag, slot)
            if link then
                local t = ap and ap.forgeBag and ap.forgeBag[bag] and ap.forgeBag[bag][slot] or nil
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

    if ap and ap.GetOwnedUpgradeCandidates then
        local ready = ap:GetOwnedUpgradeCandidates()
        parsedData.readyCount = #ready
        local rSum = 0
        for _, it in ipairs(ready) do rSum = rSum + (it.gainNowStats or 0) end
        parsedData.readyStats = rSum
    end

    return parsedData
end

function TalorianTP_PrintAnalysisToChat()
    local d = parsedData
    if d.total == 0 then
        d = TalorianTP_ScanAbsorbedItems()
    end
    TTP.Chat("|cff38bdf8[TalorianTP]|r Сводка поглощения и ковки:")
    TTP.Chat(string.format("  Всего найдено: |cff40ff40%d|r шт. (Завершено на Титаническом 90%%: |cffffd200%d|r)", d.total, d.absorbedCount))
    TTP.Chat(string.format("  |cff00ffffТитанических:|r %d | |cffff8000Легендарных:|r %d | |cffa335eeЭпических:|r %d | |cffffffffОбычных:|r %d",
        d.titanic, d.legendary, d.epic, d.basic))
end

do
    local EXP_KIND_BTNS = {
        { id = "all",     label = "Все инсты",  w = 72 },
        { id = "raid",    label = "Рейды (23)", w = 76 },
        { id = "dungeon", label = "Данжи (52)", w = 76 },
    }
    local EXP_ERA_BTNS = {
        { id = "all",     label = "Все эры", w = 62 },
        { id = "WotLK",   label = "WotLK",   w = 50 },
        { id = "TBC",     label = "TBC",     w = 42 },
        { id = "Classic", label = "Классика", w = 66 },
    }
    local EXP_DIFF_BTNS = {
        { id = 0, label = "Все реж.",              w = 62 },
        { id = 1, label = "|cff7dd3fc10 об|r",     w = 48 },
        { id = 2, label = "|cff7dd3fc25 об|r",     w = 48 },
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
    local DIFF_BITS = { [1] = 1, [2] = 2, [3] = 4, [4] = 8 }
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
    local EXP_LABELS = { WotLK = "WotLK", TBC = "Burning Crusade", Classic = "Классика" }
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

    local function GetAllExplorerZones()
        local out = {}
        local pools = { RAID_DESTS, DUNGEONS_WOTLK, DUNGEONS_TBC, DUNGEONS_VANILLA }
        for _, pool in ipairs(pools) do
            for _, d in ipairs(pool) do
                table.insert(out, d)
            end
        end
        return out
    end

    local function FindExplorerDest(zoneId, zoneName)
        local ap = rawget(_G, "AttuneParser")
        local topId = (zoneId and ap and ap.Data and ap.Data.TopMap and ap.Data.TopMap[zoneId]) or zoneId
        local pools = { RAID_DESTS, DUNGEONS_WOTLK, DUNGEONS_TBC, DUNGEONS_VANILLA }
        if topId and topId > 0 then
            for _, pool in ipairs(pools) do
                for _, d in ipairs(pool) do
                    if d.attune == topId or d.attune == zoneId then return d end
                end
            end
        end
        local qName = zoneName
        if (not qName or qName == "") and topId and ap and ap.Data and ap.Data.Zones and ap.Data.Zones[topId] then
            qName = ap.Data.Zones[topId].name
        end
        if qName and qName ~= "" then
            local qNorm = TalorianTP_Norm(qName)
            for _, pool in ipairs(pools) do
                for _, d in ipairs(pool) do
                    if TalorianTP_Norm(d.name or "") == qNorm or TalorianTP_Norm(d.short or "") == qNorm then
                        return d
                    end
                end
            end
            for _, pool in ipairs(pools) do
                for _, d in ipairs(pool) do
                    local dn = TalorianTP_Norm(d.name or "")
                    if dn ~= "" and (dn:find(qNorm, 1, true) or qNorm:find(dn, 1, true)) then
                        return d
                    end
                end
            end
        end
        return nil
    end

    local function BuildOwnedMap()
        local owned = {}
        local function mark(id, label)
            if id and id > 0 and not owned[id] then owned[id] = label end
        end
        if type(GetInventoryItemLink) == "function" then
            for slot = 1, 19 do
                local link = GetInventoryItemLink("player", slot)
                if link then mark(tonumber(link:match("item:(%d+)")), "Надето") end
            end
        end
        if type(GetContainerNumSlots) == "function" and type(GetContainerItemLink) == "function" then
            for bag = 0, 4 do
                local n = GetContainerNumSlots(bag) or 0
                for slot = 1, n do
                    local link = GetContainerItemLink(bag, slot)
                    if link then mark(tonumber(link:match("item:(%d+)")), "В сумке") end
                end
            end
        end
        local ap = rawget(_G, "AttuneParser")
        local ib = (ap and ap.serverSync and ap.serverSync.ib and ap.serverSync.ib.items)
            or (rawget(_G, "PRIME_ItemBank") and PRIME_ItemBank.items)
        if type(ib) == "table" then
            for _, row in pairs(ib) do
                if type(row) == "table" and tonumber(row.entry) then
                    mark(tonumber(row.entry), "Банк вещей")
                end
            end
        end
        local rb = (ap and ap.serverSync and ap.serverSync.rb and ap.serverSync.rb.contents)
            or (rawget(_G, "ResourceBank") and ResourceBank.contents)
        if type(rb) == "table" then
            for id, cnt in pairs(rb) do
                if (tonumber(cnt) or 0) > 0 then mark(tonumber(id), "Сборщик") end
            end
        end
        if ap and type(ap.GetOwnedUpgradeCandidates) == "function" then
            local ok, cands = pcall(ap.GetOwnedUpgradeCandidates, ap, nil, true)
            if ok and type(cands) == "table" then
                local wLbl = { equip = "Надето", bag = "В сумке", itembank = "Банк вещей", resourcebank = "Сборщик", bank = "Банк", guild = "Гильдбанк", petloot = "Спутник" }
                for _, it in ipairs(cands) do
                    if it.itemId then mark(it.itemId, wLbl[it.where or "bag"] or "В наличии") end
                end
            end
        end
        return owned
    end

    local function ExtractItemSourceText(ap, eid)
        if not (ap and type(ap.GetItemSources) == "function") then return nil end
        local ok, src = pcall(ap.GetItemSources, ap, eid)
        if not ok or type(src) ~= "table" or type(src.list) ~= "table" or #src.list == 0 then
            return nil
        end
        local first = src.list[1]
        local nm = first.name and first.name ~= "" and first.name or nil
        if first.st == 4 then
            return "Квест: " .. (nm or ("#" .. tostring(first.smp or "")))
        elseif nm then
            local ch = (first.chance and first.chance > 0 and ap.FormatChance) and (" (" .. ap.FormatChance(first.chance) .. ")") or ""
            return nm .. ch
        end
        return "Добыча / сундуки инста"
    end

    local function MatchesZoneDiff(dMask, effDiffId, maxDiffs, isSingleDiff)
        if isSingleDiff or not effDiffId then return true end
        if maxDiffs < effDiffId then return false end
        if not dMask or dMask <= 0 then return true end
        local needBit = DIFF_BITS[effDiffId]
        if not needBit then return true end
        return TTP.HasBitMask(dMask, needBit)
    end

    local function CollectZoneItems(zoneDesc)
        local ap = rawget(_G, "AttuneParser")
        local items = {}
        local owned = expState.ownedMap or {}
        local effDiff = (expState.diff > 0) and expState.diff or nil
        local stFilter = expState.status
        local rawQ = (expState.query ~= "") and TalorianTP_Norm(expState.query) or nil
        local zoneMatchedQuery = rawQ and zoneDesc and TalorianTP_Norm(zoneDesc.name .. " " .. (zoneDesc.short or "")):find(rawQ, 1, true)
        local qNorm = (rawQ and not zoneMatchedQuery) and rawQ or nil

        if not (ap and ap.Data and ap.Data.ZoneItems and zoneDesc and zoneDesc.attune) then
            local targetZid = zoneDesc and zoneDesc.attune
            local seen = {}
            local ldbItems = _G.TalorianLootDB and _G.TalorianLootDB.InstanceItems
            if ldbItems and targetZid then
                for eid, zid in pairs(ldbItems) do
                    if zid == targetZid then seen[eid] = true end
                end
            end
            for eid, info in pairs(itemForgeCache) do
                if info and targetZid and _G.TalorianLootDB and _G.TalorianLootDB.InstanceItems and _G.TalorianLootDB.InstanceItems[eid] == targetZid then
                    seen[eid] = true
                end
            end
            for eid in pairs(seen) do
                local info = itemForgeCache[eid]
                local gNm, gLk, gQ, gIl, _, _, _, _, _, gIc = GetItemInfo(eid)
                local nm = gNm or ("Предмет #" .. eid)
                local apiTier, apiAbs, apiPct = QueryCustomAttuneGlobalTier(eid, "item:" .. eid)
                local effTier = math.max(info and info.tier or 1, apiTier or 1)
                local isAbs = (info and info.isAbs) or (apiAbs and effTier >= 4)
                local stCat = isAbs and "done" or ((effTier > 1 or apiAbs) and "forge" or "new")
                local keep = (stFilter == "all")
                    or (stFilter == "need" and stCat ~= "done")
                    or (stFilter == "owned" and owned[eid] ~= nil)
                    or (stCat == stFilter)
                if keep and gNm and type(_G.CustomAttuneItemStatus) == "function" then
                    local oks, _, cant, _, attun = pcall(_G.CustomAttuneItemStatus, eid, 0, 0)
                    if oks and (cant == true or attun == false) then
                        keep = false
                    end
                end
                if keep and (not qNorm or TalorianTP_Norm(nm):find(qNorm, 1, true)) then
                    table.insert(items, {
                        id = eid, name = nm, ilvl = (info and info.ilvl) or gIl or 0, quality = gQ or 4,
                        icon = gIc or "Interface\\Icons\\INV_Misc_QuestionMark",
                        link = gLk or ("item:" .. eid .. ":0:0:0:0:0:0:0:80"), cat = stCat,
                        doneTier = isAbs and 3 or math.max(0, effTier - 1),
                        curPct = (info and info.pct) or apiPct or (isAbs and 90 or 0),
                        remainStats = 0, ownedLabel = owned[eid], diffMask = 0,
                    })
                end
            end
            table.sort(items, function(a, b)
                if a.cat ~= b.cat then return (a.cat == "new") or (a.cat == "forge" and b.cat == "done") end
                if (a.ilvl or 0) ~= (b.ilvl or 0) then return (a.ilvl or 0) > (b.ilvl or 0) end
                return (a.name or "") < (b.name or "")
            end)
            return items, nil
        end

        local topId = (ap.Data.TopMap and ap.Data.TopMap[zoneDesc.attune]) or zoneDesc.attune
        local maxDiffs = ap.GetZoneMaxDiffs and ap:GetZoneMaxDiffs(topId, zoneDesc.isRaid, zoneDesc.exp) or 1
        local isSingleDiff = (maxDiffs == 1)
        local modeAvailable = isSingleDiff or (not effDiff) or (effDiff <= maxDiffs)
        local za = ap:GetZoneAnalysis(zoneDesc.attune, {
            diffId = effDiff, isRaid = zoneDesc.isRaid, exp = zoneDesc.exp, scope = "hero",
        })
        if not modeAvailable then return items, za end

        local exclHeavy = (ap.GetSetting == nil) or (ap:GetSetting("excludeHeavyQuests") ~= false)
        local srvItems = (ap.serverZoneItems and ap.serverZoneItems[topId]) or nil
        local poolSet = {}
        local staticList = ap.Data.ZoneItems[topId]
        if staticList then
            for _, eid in ipairs(staticList) do poolSet[eid] = true end
        end
        if srvItems then
            for eid in pairs(srvItems) do poolSet[eid] = true end
        end

        for eid in pairs(poolSet) do
            local srv = srvItems and srvItems[eid]
            local sfx = (srv and srv.suffix) or 0
            local rec = ap.ParseItemRecord and ap.ParseItemRecord(eid) or {}
            local usable = (not ap.CanHeroAbsorb) or (ap:CanHeroAbsorb(eid) == true)
            local skipHeavy = exclHeavy and ap.IsOnlyHeavyQuest and ap.IsOnlyHeavyQuest(eid)
            local dMask = 1
            if not isSingleDiff then
                dMask = (srv and srv.modeMask and srv.modeMask > 0) and srv.modeMask or (rec.diffMask or 0)
                if dMask == 0 and ap.InferRuntimeDiffMask and rec.ilvl and rec.ilvl > 0 then
                    local zMeta = ap.Data.Zones and ap.Data.Zones[topId]
                    local zExp = (zMeta and zMeta.exp) or (zoneDesc.exp == "WotLK" and 3 or (zoneDesc.exp == "TBC" and 2 or 1))
                    dMask = ap.InferRuntimeDiffMask(topId, eid, rec.ilvl, zoneDesc.isRaid == true, zExp)
                end
                if maxDiffs == 2 and dMask >= 4 then
                    dMask = TTP.ClampTwoDiffMask(dMask)
                end
            end

            if usable and not skipHeavy and MatchesZoneDiff(dMask, effDiff, maxDiffs, isSingleDiff) then
                local st = ap.GetItemServerStatus and ap:GetItemServerStatus(eid, sfx) or {}
                local doneTier = st.doneTier or -1
                local curPct = st.curPct or 0
                local remainPct = st.remainPct or 0
                local maxPct = st.maxPct or 90
                local isDone = st.isCompleted == true
                local isNew = st.isNew == true
                local needsForge = st.needsForge == true
                if srv and srv.absorbed and doneTier < 0 then
                    doneTier = 0; curPct = 20; remainPct = maxPct - 20; isNew = false; needsForge = true; isDone = false
                end

                local cat = isDone and "done" or (needsForge and "forge" or "new")
                local ownLbl = owned[eid]
                local passSt = (stFilter == "all")
                    or (stFilter == "need" and (cat == "new" or cat == "forge"))
                    or (stFilter == "owned" and ownLbl ~= nil)
                    or (cat == stFilter)

                if passSt then
                    local _, coreSum = 0, 0
                    if ap.GetItemStats then _, coreSum = ap:GetItemStats(eid, sfx) end
                    coreSum = coreSum or 0
                    local remStats = isDone and 0 or math.floor(coreSum * ((isNew and maxPct or remainPct) / 100) + 0.5)
                    local iName, iLink, iQual, iIlvl, iIcon
                    if ap.GetItemInfo then
                        local info = ap:GetItemInfo(eid, sfx)
                        if type(info) == "table" then
                            iName, iLink, iQual, iIlvl, iIcon = info.name, info.link, info.quality, info.ilvl, info.icon
                        end
                    end
                    local gNm, gLk, gQ, gIl, _, _, _, _, _, gIc = GetItemInfo(eid)
                    local realG = (gNm and gNm ~= "" and not gNm:find("^Item_%d+$")) and gNm or nil
                    iName = realG or iName or (rec.name and rec.name ~= "" and rec.name) or gNm or ("Предмет #" .. eid)
                    iLink = gLk or iLink or ("item:" .. eid .. ":0:0:0:0:0:" .. tostring(sfx) .. ":0:80")
                    iQual = gQ or iQual or rec.quality or 4
                    iIlvl = (rec.ilvl and rec.ilvl > 0 and rec.ilvl) or gIl or iIlvl or 0
                    iIcon = gIc or iIcon or "Interface\\Icons\\INV_Misc_QuestionMark"
                    local dTag = (not isSingleDiff and not effDiff and ap.GetItemDiffTag)
                        and ap:GetItemDiffTag(eid, topId, dMask, false) or ""
                    local srcText = ExtractItemSourceText(ap, eid)

                    local matchQ = true
                    if qNorm then
                        local hay = TalorianTP_Norm(iName .. " " .. (rec.name or "") .. " " .. (srcText or "") .. " " .. (dTag or ""))
                        matchQ = hay:find(qNorm, 1, true) ~= nil
                    end

                    if matchQ then
                        table.insert(items, {
                            id = eid, sfx = sfx, name = iName, link = iLink, quality = iQual, ilvl = iIlvl,
                            icon = iIcon, diffMask = dMask, diffTag = dTag, cat = cat, doneTier = doneTier,
                            curPct = curPct, remainPct = remainPct, coreStats = coreSum, remainStats = remStats,
                            ownedLabel = ownLbl, srcText = srcText, isRand = rec.hasRandomSuffix == true,
                        })
                    end
                end
            end
        end

        local orderRank = { new = 1, forge = 2, done = 3 }
        table.sort(items, function(a, b)
            local ra, rb = orderRank[a.cat] or 9, orderRank[b.cat] or 9
            if ra ~= rb then return ra < rb end
            if (a.ownedLabel and 1 or 0) ~= (b.ownedLabel and 1 or 0) then
                return (a.ownedLabel ~= nil)
            end
            if a.remainStats ~= b.remainStats then return a.remainStats > b.remainStats end
            if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
            return (a.name or "") < (b.name or "")
        end)

        return items, za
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
        if sel then
            local d = sel.dest
            f.selIcon:SetTexture(ResolveIcon(d.icon))
            f.selTitle:SetText("|cfffce08c" .. d.name .. "|r |cff94a3b8(" .. (d.isRaid and "Рейд" or "Подземелье") .. " - " .. (EXP_LABELS[d.exp] or d.exp or "") .. ")|r")
            if za and za.modeAvailable == false then
                f.selSub:SetText("|cffff7070Выбранная сложность отсутствует для этого инста|r")
            elseif za and za.totalPool and za.totalPool > 0 then
                local doneCnt = za.completedCount or 0
                local pct = math.floor((doneCnt / za.totalPool) * 100 + 0.5)
                local remSt = za.totalRemainStats or 0
                f.selSub:SetText(string.format("Освоено: |cff40ff40%d/%d (%d%%)|r | Новых: |cff40ff40%d|r | Ковка: |cffffd200%d|r | Осталось: |cff38bdf8+%s стат.|r | Показано: |cffffffff%d|r",
                    doneCnt, za.totalPool, pct, za.newCount or 0, za.forgeCount or 0, FormatStatValue(remSt), #items))
            else
                f.selSub:SetText(string.format("Показано предметов: |cffffffff%d|r", #items))
            end

            local curTgt = TalorianTP_DB and TalorianTP_DB.targetRaid
            if curTgt == d.name then
                PS.PaintBtn(f.targetBtn, "green")
                f.targetBtn.txt:SetText("Выбрано целью")
            else
                PS.PaintBtn(f.targetBtn, "gold")
                f.targetBtn.txt:SetText("Цель Талориана")
            end
        else
            f.selIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            f.selTitle:SetText("|cff94a3b8Нет подходящих инстов|r")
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

                if it.cat == "done" then
                    r.status:SetText("|cff00ffffТитанич. 90%|r")
                    r.gain:SetText("|cff40ff40Готово|r")
                elseif it.cat == "forge" then
                    local ti = TIER_UI[it.doneTier or 0] or TIER_UI[0]
                    r.status:SetText(ti.hex .. ti.short .. "|r -> |cff00ffff90%|r")
                    r.gain:SetText((it.remainStats > 0) and ("|cffffd200+" .. FormatStatValue(it.remainStats) .. " стат.|r") or (it.isRand and "|cffaaaaaaсуффикс|r" or ""))
                else
                    r.status:SetText("|cff40ff40Новый (0%)|r")
                    r.gain:SetText((it.remainStats > 0) and ("|cff38bdf8+" .. FormatStatValue(it.remainStats) .. " стат.|r") or (it.isRand and "|cffaaaaaaсуффикс|r" or ""))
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

    RefreshExplorerAll = function(rescanOwned)
        if not analysisFrame or not analysisFrame:IsShown() then return end
        local f = analysisFrame
        if rescanOwned ~= false then
            expState.ownedMap = BuildOwnedMap()
        end

        local ap = rawget(_G, "AttuneParser")
        if expState.kind == "dungeon" and (expState.diff or 0) > 2 then
            expState.diff = 0
        end
        local effDiff = (expState.diff > 0) and expState.diff or nil
        local qNorm = (expState.query ~= "") and TalorianTP_Norm(expState.query) or nil
        local allDests = GetAllExplorerZones()
        local list = {}
        local totDone, totPool, totNew, totForge, totStats = 0, 0, 0, 0, 0

        for _, d in ipairs(allDests) do
            local kOk = (expState.kind == "all")
                or (expState.kind == "raid" and d.isRaid)
                or (expState.kind == "dungeon" and not d.isRaid)
            local eOk = (expState.era == "all") or (d.exp == expState.era)
            if kOk and eOk then
                local za = (ap and ap.GetZoneAnalysis and d.attune) and ap:GetZoneAnalysis(d.attune, {
                    diffId = effDiff, isRaid = d.isRaid, exp = d.exp, scope = "hero",
                }) or nil
                local modeAvail = (not za) or (za.modeAvailable ~= false)
                local done = (za and za.completedCount) or 0
                local total = (za and za.totalPool) or 0
                local newCnt = (za and za.newCount) or 0
                local forgeCnt = (za and za.forgeCount) or 0
                local pct = (total > 0) and math.floor((done / total) * 100 + 0.5) or 0
                local remStats = (za and za.totalRemainStats) or 0

                local includeZone = (not qNorm) or (TalorianTP_Norm(d.name .. " " .. (d.short or "")):find(qNorm, 1, true) ~= nil)
                if not includeZone and qNorm then
                    local matchedItems = CollectZoneItems(d)
                    if matchedItems and #matchedItems > 0 then includeZone = true end
                end
                if includeZone then
                    if modeAvail and total > 0 then
                        totDone = totDone + done
                        totPool = totPool + total
                        totNew = totNew + newCnt
                        totForge = totForge + forgeCnt
                        totStats = totStats + remStats
                    end
                    table.insert(list, {
                        dest = d, modeAvailable = modeAvail, done = done, total = total,
                        newCnt = newCnt, forgeCnt = forgeCnt, pct = pct, remainStats = remStats,
                        locked = IsInstanceLocked(d.name, effDiff, d.isRaid, d.exp, d.aliases),
                    })
                end
            end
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
        for _, b in ipairs(f.diffBtns) do
            PS.PaintBtn(b, (b.id == expState.diff) and "gold" or "dark")
            if b.id == 1 then b.txt:SetText((expState.kind == "dungeon") and "|cff7dd3fcОб|r" or "|cff7dd3fc10 об|r")
            elseif b.id == 2 then b.txt:SetText((expState.kind == "dungeon") and "|cfffbbf24Гер|r" or "|cff7dd3fc25 об|r")
            elseif b.id >= 3 then
                if expState.kind == "dungeon" then b:Hide() else b:Show() end
            end
        end
        for _, b in ipairs(f.statusBtns) do PS.PaintBtn(b, (b.id == expState.status) and "gold" or "dark") end

        if totPool > 0 then
            local allPct = math.floor((totDone / totPool) * 100 + 0.5)
            f.summaryTxt:SetText(string.format("Выборка |cff4ade80%d/%d (%d%%)|r  |cff475569-|r  Новых |cff4ade80%d|r  |cff475569-|r  Ковка |cfffbbf24%d|r  |cff475569-|r  Ост. |cff38bdf8+%s стат.|r",
                totDone, totPool, allPct, totNew, totForge, FormatStatValue(totStats)))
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
            x = x + fd.w + 4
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
            if ap and type(ap.InvalidateCaches) == "function" then ap:InvalidateCaches(true) end
            TalorianTP_ScanAbsorbedItems()
            RefreshExplorerAll(true)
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
                sel.dest.name, sel.done, sel.total, sel.pct, sel.newCnt, sel.forgeCnt, FormatStatValue(sel.remainStats)))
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
            expState.diff = id
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end)
        f.diffBtns = diffBtns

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
            RefreshExplorerItems()
        end)
        f.statusBtns = statusBtns

        -- Поле поиска
        local searchEdit = CreateFrame("EditBox", "TalorianExplorerSearchBox", f)
        searchEdit:SetSize(792 - (stEndX + 4), 21)
        searchEdit:SetPoint("TOPLEFT", stEndX + 4, -77)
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
        local searchTimer = CreateFrame("Frame", nil, f)
        searchTimer:Hide()
        searchTimer._rem = 0
        searchTimer:SetScript("OnUpdate", function(self, el)
            self._rem = (self._rem or 0) - (el or 0)
            if self._rem <= 0 then
                self:Hide()
                if f:IsShown() then
                    ResetExplorerScrolls()
                    RefreshExplorerAll(false)
                end
            end
        end)
        searchEdit:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
        searchEdit:SetScript("OnEnterPressed", function(self)
            searchTimer:Hide()
            if self.ClearFocus then self:ClearFocus() end
            ResetExplorerScrolls()
            RefreshExplorerAll(false)
        end)
        searchEdit:SetScript("OnTextChanged", function(self, isUserInput)
            local txt = self:GetText() or ""
            expState.query = txt
            if txt ~= "" then ph:Hide(); clearSearchBtn:Show() else ph:Show(); clearSearchBtn:Hide() end
            if f._suppressSearch then return end
            if isUserInput == true and txt ~= "" then
                searchTimer._rem = 0.16
                searchTimer:Show()
            else
                searchTimer:Hide()
                ResetExplorerScrolls()
                RefreshExplorerAll(false)
            end
        end)
        f.searchPh = ph
        f.clearSearchBtn = clearSearchBtn
        f:HookScript("OnHide", function()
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
        banner:SetSize(512, 46)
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
        selIcon:SetPoint("LEFT", 8, 0)
        selIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.selIcon = selIcon

        local targetBtn = CreateFrame("Button", nil, banner)
        targetBtn:SetSize(118, 24)
        targetBtn:SetPoint("RIGHT", -8, 0)
        PS.StyleBtn(targetBtn, "gold")
        local tbt = PS.MakeText(targetBtn, "B", 11.5)
        tbt:SetPoint("CENTER", 0, 0)
        tbt:SetText("Цель Талориана")
        targetBtn.txt = tbt
        targetBtn:SetScript("OnClick", function()
            if expState.selZoneName and TalorianTP_SetTarget then
                TalorianTP_SetTarget(expState.selZoneName)
                RefreshExplorerItems()
            end
        end)
        f.targetBtn = targetBtn

        local selTitle = PS.MakeText(banner, "H", 14, "GameFontHighlight")
        selTitle:SetPoint("TOPLEFT", selIcon, "TOPRIGHT", 8, -2)
        selTitle:SetPoint("RIGHT", targetBtn, "LEFT", -8, 0)
        selTitle:SetJustifyH("LEFT")
        if selTitle.SetWordWrap then selTitle:SetWordWrap(false) end
        f.selTitle = selTitle

        local selSub = PS.MakeText(banner, "R", 11.5)
        selSub:SetPoint("BOTTOMLEFT", selIcon, "BOTTOMRIGHT", 8, 2)
        selSub:SetPoint("RIGHT", targetBtn, "LEFT", -8, 0)
        selSub:SetJustifyH("LEFT")
        if selSub.SetWordWrap then selSub:SetWordWrap(false) end
        f.selSub = selSub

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
                expState.diff = 0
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
                        diffMask = it.diffMask,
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
        local f = CreateAnalysisWindow()
        local dest = FindExplorerDest(zoneId, zoneName)
        if not dest and not zoneId and TalorianTP_DB and TalorianTP_DB.targetRaid then
            dest = FindExplorerDest(nil, TalorianTP_DB.targetRaid)
        end

        expState.kind = "all"
        expState.era = "all"
        expState.diff = (opts.diffId and opts.diffId > 0) and opts.diffId or 0
        expState.query = opts.query or ""

        if opts.status then
            expState.status = opts.status
        elseif opts.itemId or (opts.query and opts.query ~= "") then
            expState.status = "all"
        elseif dest and dest.attune then
            local ap = rawget(_G, "AttuneParser")
            local za = (ap and ap.GetZoneAnalysis) and ap:GetZoneAnalysis(dest.attune, {
                diffId = (expState.diff > 0) and expState.diff or nil,
                isRaid = dest.isRaid, exp = dest.exp, scope = "hero",
            }) or nil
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
            f.searchEdit:SetText(expState.query)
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
        local f = CreateAnalysisWindow()
        if f:IsShown() then
            f:Hide()
        else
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

    local function FindDestByZoneOrName(zoneId, zoneName)
        if zoneName and zoneName ~= "" then
            local byName = FindDestByName(zoneName)
            if byName then return byName end
        end
        local pools = { RAID_DESTS, DUNGEONS_WOTLK, DUNGEONS_TBC, DUNGEONS_VANILLA }
        if zoneId and zoneId > 0 then
            for _, pool in ipairs(pools) do
                for _, d in ipairs(pool) do
                    if d.attune == zoneId then return d end
                end
            end
        end
        return nil
    end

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
        local dest = FindDestByZoneOrName(zoneId, zoneName)
        if not dest then return false end
        SelectDestInTalorianUI(dest)
        local mainUI = NS.GetMainUI and NS.GetMainUI()
        if mainUI and mainUI:IsShown() and mainUI.UpdateHeaderTarget then
            mainUI:UpdateHeaderTarget()
        end
        return true
    end

    local topOpt = { wedMode = false, onlyUnlocked = false, wedAutoInit = false }

    local function CollectLockedZonesMap()
        local locked = {}
        for _, pool in ipairs({ RAID_DESTS, DUNGEONS_WOTLK, DUNGEONS_TBC, DUNGEONS_VANILLA }) do
            for _, d in ipairs(pool) do
                if d.attune and IsInstanceLocked(d.name, nil, d.isRaid, d.exp, d.aliases) then
                    locked[d.attune] = true
                end
            end
        end
        return locked
    end

    local function BuildTopRows()
        topRowsData = {}
        local ap = rawget(_G, "AttuneParser")
        if not ap then return end
        local gift = ap.GetActiveDailyGift and ap:GetActiveDailyGift() or nil

        if topMode == "noreq" and ap.GetNoReqLevelItems then
            local nr = ap:GetNoReqLevelItems({ scope = "hero" })
            local function pushGroup(items, isNewGrp)
                for _, it in ipairs(items or {}) do
                    local zName = ""
                    local zDest = (it.primaryZone and it.primaryZone > 0) and FindDestByZoneOrName(it.primaryZone, nil) or nil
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
            local effMode = (topOpt.wedMode and topMode ~= "noreq") and "wednesday" or topMode
            local recs = ap:GetRecommendations({
                mode = effMode,
                onlyInstances = true,
                limit = 45,
                lockedZones = CollectLockedZonesMap(),
                unlockedOnly = topOpt.onlyUnlocked,
            })
            local expLabels = { [1] = "Classic", [2] = "TBC", [3] = "WotLK" }
            for idx, z in ipairs(recs) do
                local dest = FindDestByZoneOrName(z.zoneId, z.zoneName)
                local typeLbl = z.isRaid and "Рейд" or "Подземелье"
                local expLbl = expLabels[z.exp] or ""
                local cdTag = z.isLocked and "|cffff6060[КД]|r " or ""
                local rightMain = string.format("|cff40ff40Новых: %d|r  |  |cffffd200Ковка: %d|r", z.newCount or 0, z.forgeCount or 0)
                local stGain = (topMode == "new") and (z.newMaxStats or 0)
                    or (topMode == "forge") and (z.forgeRemainStats or 0)
                    or (z.totalRemainStats or 0)
                table.insert(topRowsData, {
                    kind = "zone",
                    rank = idx,
                    zoneId = z.zoneId,
                    zoneName = z.zoneName or ("Зона " .. z.zoneId),
                    subLabel = cdTag .. (expLbl ~= "" and (expLbl .. " - ") or "") .. typeLbl,
                    rightMain = rightMain,
                    statsText = "+" .. FormatStatValue(stGain) .. " статов",
                    dest = dest,
                    za = z,
                    icon = dest and ResolveIcon(dest.icon) or "Interface\\Icons\\INV_Misc_Map_01",
                })
            end
        end
    end

    local function RefreshTopDisplay()
        if not topFrame or not topFrame:IsShown() then return end
        local ap = rawget(_G, "AttuneParser")
        local gift = (ap and ap.GetActiveDailyGift) and ap:GetActiveDailyGift(true) or nil
        if (not topOpt.wedAutoInit) and gift and gift.isWednesday then
            topOpt.wedAutoInit = true
            topOpt.wedMode = true
        end
        BuildTopRows()

        if ap and ap.TIER_PCT then
            local tp = ap.TIER_PCT
            local ms = ap.GetMilestonesSummary and ap:GetMilestonesSummary() or nil
            local cat = ap.GetAccountCatalogSummary and ap:GetAccountCatalogSummary() or nil
            local catText = ""
            if cat and (cat.totalBase or 0) > 0 then
                catText = string.format(" | Каталог: |cffffffff%d/%d|r (Акк:%d Г:%d)", cat.doneBase or 0, cat.totalBase or 0, cat.acc or 0, cat.hero or 0)
            end
            local msText = ""
            if ms and (ms.claimable or 0) > 0 then
                msText = string.format(" | |cff40ff40Наград вех: %d!|r", ms.claimable)
            elseif ms and ms.loaded and ms.nextNeed then
                msText = string.format(" | Веха: %d/%d", ms.done or 0, ms.nextNeed)
            end
            topFrame.subNote:SetText(string.format(
                "|cff94a3b8Тиры: %d/%d/%d/%d%% (%s) | Строк: |cffffffff%d|r%s%s|r",
                tp[0] or 20, tp[1] or 30, tp[2] or 50, tp[3] or 90, ap.TIER_SOURCE or "default", #topRowsData, catText, msText
            ))
            if topFrame.claimBtn then
                if ms and (ms.claimable or 0) > 0 then
                    topFrame.claimBtn.txt:SetText(string.format("|cff40ff40Забрать вехи (%d)|r", ms.claimable))
                    topFrame.claimBtn:Show()
                else
                    topFrame.claimBtn:Hide()
                end
            end
        elseif not ap then
            topFrame.subNote:SetText("|cffff5555Модуль AttuneParser не загружен.|r")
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
            GameTooltip:AddLine("Поднимает инсты с максимальным числом недокованных вещей (не на Титанике) и без КД для ловли высокой ковки с дропа.", 0.9, 0.9, 0.9, true)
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
            local eq = ap.GetEquippedAttuneProgress and ap:GetEquippedAttuneProgress() or nil
            local par = ap.GetParagonInfo and ap:GetParagonInfo() or nil
            local sp = ap.GetPlayerSpecInfo and ap:GetPlayerSpecInfo() or nil
            local as = ap.GetAutoSwapSummary and ap:GetAutoSwapSummary() or nil
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(g and g.active and (g.name .. " (ост. " .. (g.remText or "?") .. ")") or "Дар недели не активен", 0.38, 0.75, 0.98)
            if g and g.desc and g.desc ~= "" then
                GameTooltip:AddLine(g.desc, 1, 0.85, 0.3, true)
            end
            if stk then
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine("Запасы ковки:", string.format("Мерцающая: %d  Пылающая: %d  Астральная: %d  Сундуки: %d", stk.dustEpic or 0, stk.dustLeg or 0, stk.dustTit or 0, stk.titanBoxes or 0), 0.85, 0.85, 0.85, 1, 1, 1)
                if (stk.epicToLeg or 0) > 0 or (stk.craftableTit or 0) > 0 then
                    GameTooltip:AddDoubleLine("Обмен пыли 3:1:", string.format("->Пылающая:+%d, ->Астральная:+%d (Всего Титаническая: %d)", stk.epicToLeg or 0, stk.craftableTit or 0, stk.totalTitPotential or 0), 0.8, 0.85, 0.95, 0.3, 1, 0.85)
                end
                if (stk.frostEmblem or 0) > 0 or (stk.frostFromLowerEmblems or 0) > 0 then
                    GameTooltip:AddDoubleLine("Эмблемы Льда:", string.format("%d (+%d из низших эмблем = %d)", stk.frostEmblem or 0, stk.frostFromLowerEmblems or 0, stk.totalFrostPotential or 0), 0.8, 0.85, 0.95, 0.65, 0.85, 1)
                end
            end
            if eq then
                local multStr = (math.floor((eq.xpMult or 1) * 100 + 0.5) % 100 == 0)
                    and string.format("x%d", math.floor((eq.xpMult or 1) + 0.5))
                    or string.format("x%.2f", eq.xpMult or 1)
                local gSuffix = ((eq.guildPct or 0) > 0) and string.format(", Ги+%d%%", eq.guildPct) or ""
                GameTooltip:AddDoubleLine("Надето в прокачке:", string.format("%d предм. (опыт %s%s, ~%d об. / %d данж-кв.)", eq.count or 0, multStr, gSuffix, eq.questsToFinishAllNormal or 0, eq.questsToFinishAllDungeon or 0), 0.85, 0.85, 0.85, 0.4, 1, 0.5)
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
                    extra = " (" .. gift.remText .. ")"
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
            mb:SetSize(159, 22)
            mb:SetPoint("LEFT", mx, 0)
            PS.StyleBtn(mb, "dark")
            local mt = mb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            mt:SetPoint("CENTER", 0, 0)
            mt:SetText(md.label)
            mb.txt = mt
            mb.modeId = md.id
            mb:SetScript("OnClick", function()
                topMode = md.id
                UpdateTopModeButtons()
                if f.scrollFrame then f.scrollFrame.offset = 0; f.scrollFrame._offset = 0 end
                if type(FauxScrollFrame_SetOffset) == "function" then FauxScrollFrame_SetOffset(f.scrollFrame, 0) end
                RefreshTopDisplay()
            end)
            mb:SetScript("OnEnter", function(self)
                if self.modeId ~= topMode then
                    self.txt:SetTextColor(1, 0.94, 0.75, 1)
                end
            end)
            mb:SetScript("OnLeave", function()
                UpdateTopModeButtons()
            end)
            table.insert(mBtns, mb)
            mx = mx + 163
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
            rtitle:SetPoint("RIGHT", r, "RIGHT", -235, 0)
            rtitle:SetJustifyH("LEFT")
            if rtitle.SetWordWrap then rtitle:SetWordWrap(false) end
            r.title = rtitle

            local rmain = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rmain:SetPoint("RIGHT", r, "RIGHT", -102, 0)
            rmain:SetJustifyH("RIGHT")
            r.rightMain = rmain

            local rstats = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rstats:SetPoint("RIGHT", r, "RIGHT", -6, 0)
            rstats:SetJustifyH("RIGHT")
            r.rightStats = rstats

            r:SetScript("OnClick", function(self)
                local rd = self.rowData
                if rd and rd.dest then
                    SelectDestInTalorianUI(rd.dest)
                elseif rd and rd.kind == "zone" then
                    TTP.Print("Зона \"" .. rd.zoneName .. "\" не входит в быстрый список телепорта Талориана.")
                end
            end)
            r:SetScript("OnEnter", function(self)
                local rd = self.rowData
                if not rd then return end
                self.bg:SetTexture(0.24, 0.20, 0.12, 0.78)
                PS.AnchorSideTooltip(GameTooltip, self, f)
                GameTooltip:ClearLines()
                local ap = rawget(_G, "AttuneParser")
                if rd.kind == "item" and rd.itemId then
                    if ap and ap.RequestItemSources then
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
                        GameTooltip:AddLine("Предмет в черном списке автопродажи!", 1, 0.4, 0.4)
                    end
                    if rd.dest then
                        GameTooltip:AddLine("Клик: выбрать целью " .. rd.dest.name, 0.2, 1, 0.4)
                    end
                    GameTooltip:Show()
                elseif rd.kind == "zone" and rd.za then
                    if ap and ap.RequestZoneSync and rd.zoneId then
                        ap:RequestZoneSync(rd.zoneId)
                    end
                    local za = rd.za
                    GameTooltip:AddLine(rd.zoneName, 1, 1, 1)
                    GameTooltip:AddLine(rd.subLabel, 0.4, 0.75, 1)
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddDoubleLine("Новые вещи:", string.format("|cff40ff40%d шт.|r (до +%s статов)", za.newCount or 0, FormatStatValue(za.newMaxStats or 0)), 0.9, 0.9, 0.9, 1, 1, 1)
                    GameTooltip:AddDoubleLine("Ковка до 90%:", string.format("|cffffd200%d шт.|r (+%s статов осталось)", za.forgeCount or 0, FormatStatValue(za.forgeRemainStats or 0)), 0.9, 0.9, 0.9, 1, 1, 1)
                    if za.bestProgressItem then
                        GameTooltip:AddDoubleLine("Почти готово:", string.format("|cffffd200%s (%d%%)|r", za.bestProgressItem.name or "", za.bestProgressItem.pct or 0), 0.85, 0.85, 0.85, 1, 1, 1)
                    end
                    if (za.noReqCount or 0) > 0 then
                        GameTooltip:AddDoubleLine("Вещи 1 ур.:", "|cff66ffcc" .. za.noReqCount .. " шт.|r", 0.8, 0.8, 0.8, 1, 1, 1)
                    end
                    if rd.dest then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("Клик: выбрать целью в TalorianTP", 0.2, 1, 0.4)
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
                ap:InvalidateCaches(false)
                ap:RequestServerSync(true)
            end
            RefreshTopDisplay()
        end)

        local refBtn = CreateFrame("Button", nil, f)
        refBtn:SetSize(120, 24)
        refBtn:SetPoint("BOTTOMRIGHT", -16, 12)
        PS.StyleBtn(refBtn, "dark")
        local rfTxt = refBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rfTxt:SetPoint("CENTER", 0, 0)
        rfTxt:SetText("|cfff7dfb5Обновить|r")
        refBtn:SetScript("OnClick", function()
            local ap = rawget(_G, "AttuneParser")
            if ap and ap.InvalidateCaches then ap:InvalidateCaches(false) end
            RefreshTopDisplay()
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
            RefreshTopDisplay()
            local ap = rawget(_G, "AttuneParser")
            if ap and ap.QueuePriorityZonesSync and topMode ~= "noreq" then
                local ids = {}
                for i = 1, math.min(5, #topRowsData) do
                    local rd = topRowsData[i]
                    if rd and rd.kind == "zone" and rd.zoneId then
                        table.insert(ids, rd.zoneId)
                    end
                end
                ap:QueuePriorityZonesSync(ids)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Компактная панель ковки у аукциона + сводка обмена/осмотра (без taint)
---------------------------------------------------------------------------
do
    local aucFrame = nil
    local aucRows = {}
    local aucHookedBlizz = false
    local aucHookedPrime = false
    local aucBtn = nil
    local aucForceOpen = false
    local aucOpenByEvent = false
    local lastTradeAlertKey = nil
    local TIER_COLORS = {
        [0] = "|cff40ff40[Баз]|r",
        [1] = "|cffbb79e8[Эпик]|r",
        [2] = "|cffff8000[Лег]|r",
        [3] = "|cff00ffff[Титан]|r",
    }

    local function FormatCopper(c)
        c = tonumber(c) or 0
        if c <= 0 then return "|cff888888нет выкупа|r" end
        local g = math.floor(c / 10000)
        local s = math.floor((c % 10000) / 100)
        if g > 0 then
            return string.format("|cffffd200%dз|r |cffcccccc%02dс|r", g, s)
        elseif s > 0 then
            return string.format("|cffcccccc%dс|r", s)
        end
        return string.format("|cffcc8855%dм|r", c % 100)
    end

    local function GetActiveAuctionAnchor()
        local pah = rawget(_G, "PrimeAH")
        if pah and pah.frame and pah.frame.IsShown and pah.frame:IsShown() then
            return pah.frame, true
        end
        if _G.AuctionFrame and _G.AuctionFrame.IsShown and _G.AuctionFrame:IsShown() then
            return _G.AuctionFrame, false
        end
        if _G.AuctionFrameBrowse and _G.AuctionFrameBrowse.IsShown and _G.AuctionFrameBrowse:IsShown() then
            return _G.AuctionFrameBrowse, false
        end
        return nil, false
    end

    local function PaintPanelBtnTextures(b)
        if not b or not b.Left then return end
        local tex = b.down and b._dnTex or b._upTex
        b.Left:SetTexture(tex)
        b.Middle:SetTexture(tex)
        b.Right:SetTexture(tex)
    end

    local function ApplyAuctionButtonSkin(b)
        b._upTex = "Interface\\PrimeAH\\Buttons\\UI-Panel-Button-Up"
        b._dnTex = "Interface\\PrimeAH\\Buttons\\UI-Panel-Button-Down"
        b._hlTex = "Interface\\PrimeAH\\Buttons\\UI-Panel-Button-Highlight"

        b.Left = b:CreateTexture(nil, "BACKGROUND")
        b.Left:SetWidth(12)
        b.Left:SetPoint("TOPLEFT")
        b.Left:SetPoint("BOTTOMLEFT")
        b.Left:SetTexCoord(0, 0.09375, 0, 0.6875)

        b.Right = b:CreateTexture(nil, "BACKGROUND")
        b.Right:SetWidth(12)
        b.Right:SetPoint("TOPRIGHT")
        b.Right:SetPoint("BOTTOMRIGHT")
        b.Right:SetTexCoord(0.53125, 0.625, 0, 0.6875)

        b.Middle = b:CreateTexture(nil, "BACKGROUND")
        b.Middle:SetPoint("TOPLEFT", b.Left, "TOPRIGHT")
        b.Middle:SetPoint("BOTTOMRIGHT", b.Right, "BOTTOMLEFT")
        b.Middle:SetTexCoord(0.09375, 0.53125, 0, 0.6875)

        local ok = b.Left:SetTexture(b._upTex)
        if not ok or not b.Left:GetTexture() then
            b._upTex = "Interface\\Buttons\\UI-Panel-Button-Up"
            b._dnTex = "Interface\\Buttons\\UI-Panel-Button-Down"
            b._hlTex = "Interface\\Buttons\\UI-Panel-Button-Highlight"
        end
        PaintPanelBtnTextures(b)

        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        local okHl = hl:SetTexture(b._hlTex)
        if not okHl or not hl:GetTexture() then
            hl:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
        end
        hl:SetTexCoord(0, 0.625, 0, 0.6875)
        hl:SetBlendMode("ADD")
        hl:SetAllPoints(b)
        b:SetHighlightTexture(hl)
    end

    local function CreateAuctionHelperFrame()
        if aucFrame then return aucFrame end
        local f = SetupFloatingFrame(CreateFrame("Frame", "TalorianAuctionFrame", UIParent), "TalorianAuctionFrame", 296, 356, false, true)

        local aucEmb = PS.MakeMedallion(f, 20, "ii_forge", "Interface\\Icons\\INV_Enchant_EssenceCosmicGreater", false)
        aucEmb:SetPoint("TOPLEFT", 10, -8)
        f._emblem = aucEmb

        local title = PS.MakeText(f, "H", 13.5, "GameFontNormal")
        title:SetPoint("TOPLEFT", 34, -10)
        title:SetText("|cfffce08cАукцион: поглощение|r")

        local closeBtn = CreateFrame("Button", nil, f)
        closeBtn:SetSize(22, 22)
        closeBtn:SetPoint("TOPRIGHT", -6, -6)
        local cx = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cx:SetPoint("CENTER", 0, 0)
        cx:SetText("X")
        PS.StyleClose(closeBtn, 22)
        closeBtn:SetScript("OnClick", function()
            TalorianTP_DB = TalorianTP_DB or {}
            TalorianTP_DB.hideAuctionPanel = true
            aucForceOpen = false
            f:Hide()
        end)

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", 10, -28)
        sub:SetWidth(276)
        sub:SetJustifyH("LEFT")
        f.sub = sub

        local maxRows = 10
        for i = 1, maxRows do
            local r = CreateFrame("Button", nil, f)
            r:SetSize(276, 26)
            r:SetPoint("TOPLEFT", 10, -48 - (i - 1) * 28)
            r.rowIdx = i

            local bg = r:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetTexture(0.14, 0.12, 0.10, (i % 2 == 0) and 0.65 or 0.35)
            r.bg = bg

            local ic = r:CreateTexture(nil, "ARTWORK")
            ic:SetSize(20, 20)
            ic:SetPoint("LEFT", 3, 0)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.icon = ic

            local nm = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nm:SetPoint("TOPLEFT", ic, "TOPRIGHT", 6, 0)
            nm:SetPoint("RIGHT", r, "RIGHT", -96, 0)
            nm:SetJustifyH("LEFT")
            if nm.SetWordWrap then nm:SetWordWrap(false) end
            r.nameTxt = nm

            local inf = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            inf:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 6, 0)
            inf:SetPoint("RIGHT", r, "RIGHT", -96, 0)
            inf:SetJustifyH("LEFT")
            if inf.SetWordWrap then inf:SetWordWrap(false) end
            r.infoTxt = inf

            local rTop = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rTop:SetPoint("TOPRIGHT", -4, -1)
            rTop:SetJustifyH("RIGHT")
            r.gainTxt = rTop

            local rBot = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rBot:SetPoint("BOTTOMRIGHT", -4, 1)
            rBot:SetJustifyH("RIGHT")
            r.priceTxt = rBot

            r:SetScript("OnEnter", function(self)
                local cd = self.candData
                if not cd then return end
                self.bg:SetTexture(0.26, 0.21, 0.12, 0.80)
                if TTP.IsCombatLocked() then return end
                PS.AnchorSideTooltip(GameTooltip, self, f)
                GameTooltip:ClearLines()
                if cd.auctionIndex and type(GetAuctionItemInfo) == "function" and GetAuctionItemInfo("list", cd.auctionIndex) then
                    pcall(GameTooltip.SetAuctionItem, GameTooltip, "list", cd.auctionIndex)
                elseif cd.link then
                    pcall(GameTooltip.SetHyperlink, GameTooltip, cd.link)
                end
                GameTooltip:AddLine(" ")
                if cd.needsForgeCheck then
                    GameTooltip:AddDoubleLine(
                        "Статус поглощения:",
                        string.format("Ковка (%s -> 90%%, до +%s статов)", cd.doneTierName or "", FormatStatValue(cd.remainStats or 0)),
                        0.95, 0.88, 0.72, 1, 0.82, 0.2
                    )
                    GameTooltip:AddLine("Откройте предмет, чтобы проверить тир ковки конкретных лотов.", 0.85, 0.82, 0.75, true)
                else
                    GameTooltip:AddDoubleLine(
                        "Апгрейд ковки:",
                        string.format("%s (+%d%% -> +%s статов)", cd.lotTierName or "?", cd.gainNowPct or 0, FormatStatValue(cd.gainNowStats or 0)),
                        0.95, 0.88, 0.72, 0.25, 1, 0.5
                    )
                    if (cd.remainStats or 0) > (cd.gainNowStats or 0) then
                        GameTooltip:AddDoubleLine("Потенциал до 90%:", "+" .. FormatStatValue(cd.fullMaxStats or cd.remainStats or 0) .. " статов", 0.85, 0.82, 0.75, 0.38, 0.75, 0.98)
                    end
                end
                local ap = rawget(_G, "AttuneParser")
                if ap and ap.IsItemBlacklisted and ap:IsItemBlacklisted(cd.itemId, cd.lotTier) then
                    GameTooltip:AddLine("Предмет в черном списке автопродажи!", 1, 0.4, 0.4)
                end
                if cd.primeRow then
                    GameTooltip:AddLine("Клик: открыть лоты | Shift+клик: ссылка", 0.4, 1, 0.5)
                else
                    GameTooltip:AddLine("Клик: подставить имя в поиск | Shift+клик: ссылка", 0.8, 0.75, 0.65)
                end
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function(self)
                GameTooltip:Hide()
                self.bg:SetTexture(0.14, 0.12, 0.10, (self.rowIdx % 2 == 0) and 0.65 or 0.35)
            end)
            r:SetScript("OnClick", function(self)
                local cd = self.candData
                if not cd then return end
                if IsModifiedClick and IsModifiedClick("CHATLINK") and cd.itemId then
                    local ap = rawget(_G, "AttuneParser")
                    if ap and ap.InsertItemLink then
                        ap:InsertItemLink(cd.itemId, cd.link, cd.name, cd.quality)
                    elseif cd.link and type(ChatEdit_InsertLink) == "function" then
                        ChatEdit_InsertLink(cd.link)
                    end
                    return
                end
                local pah = rawget(_G, "PrimeAH")
                if pah and pah.frame and pah.frame:IsShown() then
                    if cd.primeLot and pah.panels and pah.panels.itemBuy and pah.panels.itemBuy:IsShown() and pah.panels.itemBuy.Select then
                        pcall(pah.panels.itemBuy.Select, pah.panels.itemBuy, cd.primeLot)
                        return
                    elseif cd.primeRow then
                        if cd.commodity and pah.ShowCommodityBuy then
                            pcall(pah.ShowCommodityBuy, cd.primeRow)
                        elseif pah.ShowItemBuy then
                            pcall(pah.ShowItemBuy, cd.primeRow)
                        end
                        return
                    end
                end
                if _G.BrowseName and _G.BrowseName:IsVisible() and cd.name then
                    _G.BrowseName:SetText(cd.name)
                end
            end)
            r:Hide()
            aucRows[i] = r
        end

        local foot = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        foot:SetPoint("BOTTOMLEFT", 10, 8)
        foot:SetText("|cffb0a080/ttp auc | /ttp aucreset - сброс позиции|r")

        f:Hide()
        aucFrame = f
        return f
    end

    local function UpdatePrimeRowBadges()
        local pah = rawget(_G, "PrimeAH")
        if not (pah and pah.browse and pah.browse.list and type(pah.browse.list.rows) == "table") then return end
        local ap = rawget(_G, "AttuneParser")
        if not (ap and ap.GetItemInfo) then return end
        for _, row in ipairs(pah.browse.list.rows) do
            if row and row:IsShown() and row.data and row.data.entry and row.cells and row.cells[4] then
                local d = row.data
                local lk = "item:" .. d.entry .. ":0:0:0:0:0:" .. (d.randProp or 0)
                local usable, accOk = ap:CanHeroAbsorb(d.entry, lk)
                local badgeTxt = nil
                if usable then
                    local info = ap:GetItemInfo(d.entry, lk)
                    if info and not info.isCompleted then
                        if ap.IsItemBlacklisted and ap:IsItemBlacklisted(d.entry) then
                            badgeTxt = "|cffff6060ЧС|r"
                        elseif info.isNew then
                            badgeTxt = string.format("|cff40ff40+%d%%|r", info.newBasePct or 20)
                        else
                            badgeTxt = "|cffffd200<90%|r"
                        end
                    end
                elseif accOk then
                    local info = ap:GetItemInfo(d.entry, lk)
                    if info and not info.isCompleted then
                        badgeTxt = "|cff38bdf8Тв|r"
                    end
                end
                if badgeTxt then
                    if not row._ttpBadge then
                        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        fs:SetJustifyH("RIGHT")
                        row._ttpBadge = fs
                    end
                    local anchorCell = (pah.browse.list.detailKind and row.cells[3]) or row.cells[4]
                    row._ttpBadge:ClearAllPoints()
                    row._ttpBadge:SetPoint("RIGHT", anchorCell, "LEFT", -4, 0)
                    row._ttpBadge:SetText(badgeTxt)
                    row._ttpBadge:Show()
                elseif row._ttpBadge then
                    row._ttpBadge:Hide()
                end
            elseif row and row._ttpBadge then
                row._ttpBadge:Hide()
            end
        end
    end

    local function PositionAuctionButton(b, anchor)
        local pos = TalorianTP_DB and TalorianTP_DB.aucBtnPos
        if pos and pos.pt then
            b:ClearAllPoints()
            b:SetPoint(pos.pt, UIParent, pos.relPt or pos.pt, pos.x or 0, pos.y or 0)
            return
        end
        b:ClearAllPoints()
        if anchor then
            local bottomY = anchor.GetBottom and anchor:GetBottom() or 60
            if bottomY >= 34 then
                b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 315, -3)
            else
                b:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -32, -2)
            end
        else
            b:SetPoint("TOP", UIParent, "TOP", 180, -24)
        end
    end

    local function EnsureAuctionButton(candsCount, newCount, anchor)
        if not aucBtn then
            local b = CreateFrame("Button", "TalorianAuctionButton", UIParent)
            b:SetSize(146, 24)
            b:SetFrameStrata("DIALOG")
            b:SetFrameLevel(42)
            b:SetClampedToScreen(true)
            b:SetMovable(true)
            b:RegisterForClicks("LeftButtonUp")
            b:RegisterForDrag("RightButton")
            ApplyAuctionButtonSkin(b)

            local bt = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            bt:SetPoint("CENTER", 0, 0)
            b.txt = bt

            b:SetScript("OnMouseDown", function(self, btn)
                if btn == "LeftButton" then
                    self.down = true
                    PaintPanelBtnTextures(self)
                end
            end)
            b:SetScript("OnMouseUp", function(self)
                self.down = nil
                PaintPanelBtnTextures(self)
            end)
            b:SetScript("OnDragStart", function(self)
                self:StartMoving()
            end)
            b:SetScript("OnDragStop", function(self)
                self:StopMovingOrSizing()
                local pt, _, relPt, x, y = self:GetPoint()
                if pt then
                    TalorianTP_DB = TalorianTP_DB or {}
                    TalorianTP_DB.aucBtnPos = { pt = pt, relPt = relPt or pt, x = x or 0, y = y or 0 }
                end
            end)
            b:SetScript("OnClick", function()
                TalorianTP_DB = TalorianTP_DB or {}
                if aucFrame and aucFrame:IsShown() then
                    TalorianTP_DB.hideAuctionPanel = true
                    aucForceOpen = false
                else
                    TalorianTP_DB.hideAuctionPanel = false
                    aucForceOpen = true
                end
                if TalorianTP_RefreshAuctionHelper then TalorianTP_RefreshAuctionHelper() end
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine("TalorianTP: Поглощение аука", 1, 0.82, 0)
                GameTooltip:AddLine("Автономная кнопка для поиска и поглощения вещей на аукционе.", 0.9, 0.9, 0.9, true)
                GameTooltip:AddLine("ЛКМ: открыть/скрыть список", 0.3, 1, 0.4)
                GameTooltip:AddLine("ПКМ + перетащить: переместить (/ttp aucreset - сброс)", 0.75, 0.78, 0.85)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)

            local chkAcc = 0
            b:SetScript("OnUpdate", function(self, el)
                chkAcc = chkAcc + (el or 0)
                if chkAcc < 0.25 then return end
                chkAcc = 0
                if not aucOpenByEvent and not GetActiveAuctionAnchor() then
                    self:Hide()
                    if aucFrame then aucFrame:Hide() end
                end
            end)
            aucBtn = b
        end

        PositionAuctionButton(aucBtn, anchor)
        if (newCount or 0) > 0 then
            aucBtn.txt:SetText(string.format("|cff40ff40Нов: %d|r |cffffd200(%d)|r", newCount, candsCount or 0))
        elseif (candsCount or 0) > 0 then
            aucBtn.txt:SetText(string.format("|cffffd200Поглощение (%d)|r", candsCount))
        else
            aucBtn.txt:SetText("|cffffd200Поглощение аука|r")
        end
        aucBtn:Show()
    end

    local function RefreshAuctionPanel()
        if type(TalorianTP.IsBlockEnabled) == "function" and not TalorianTP:IsBlockEnabled("auctionTrade") then
            if aucFrame then aucFrame:Hide() end
            if aucBtn then aucBtn:Hide() end
            return
        end
        local anchor, isPrime = GetActiveAuctionAnchor()
        local isOpen = (anchor ~= nil) or aucOpenByEvent
        if not isOpen then
            if aucFrame then aucFrame:Hide() end
            if aucBtn then aucBtn:Hide() end
            return
        end

        if isPrime then
            pcall(UpdatePrimeRowBadges)
        end

        local ap = rawget(_G, "AttuneParser")
        local cands = {}
        if ap and ap.GetAuctionForgeCandidates then
            local ok, res = pcall(ap.GetAuctionForgeCandidates, ap)
            if ok and type(res) == "table" then cands = res end
        end
        local newCount = 0
        for _, cd in ipairs(cands) do
            if cd.isNew then newCount = newCount + 1 end
        end

        EnsureAuctionButton(#cands, newCount, anchor)

        local userHid = (TalorianTP_DB and TalorianTP_DB.hideAuctionPanel)
            or (type(TalorianTP.IsBlockEnabled) == "function" and not TalorianTP:IsBlockEnabled("auctionTrade"))
        if userHid or (#cands == 0 and not aucForceOpen) then
            if aucFrame then aucFrame:Hide() end
            return
        end

        local f = CreateAuctionHelperFrame()
        if not f._userMoved then
            f:ClearAllPoints()
            if anchor then
                local rightEdge = anchor.GetRight and anchor:GetRight() or 0
                local scrW = GetScreenWidth and GetScreenWidth() or 1280
                if (scrW - rightEdge) >= 302 then
                    f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, -12)
                elseif isPrime then
                    f:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -10, -76)
                else
                    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -8, -80)
                end
            else
                f:SetPoint("TOP", aucBtn, "BOTTOM", 0, -6)
            end
        end
        f:Show()

        if #cands == 0 then
            f.sub:SetText(isPrime
                and "|cffc8bea8Выполните поиск или выберите категорию для поиска поглощений.|r"
                or  "|cffc8bea8На текущей странице апгрейдов не найдено.|r")
        elseif #cands > #aucRows then
            f.sub:SetText(string.format("|cff40ff40Подходит: %d|r |cffc8bea8(новых: %d, топ-%d)|r", #cands, newCount, #aucRows))
        else
            f.sub:SetText(string.format("|cff40ff40Подходит: %d|r |cffc8bea8(новых: %d)|r", #cands, newCount))
        end

        for i = 1, #aucRows do
            local r = aucRows[i]
            local cd = cands[i]
            if cd then
                r.candData = cd
                r.icon:SetTexture(select(10, GetItemInfo(cd.link or cd.itemId)) or "Interface\\Icons\\INV_Misc_QuestionMark")
                local isBl = ap and ap.IsItemBlacklisted and ap:IsItemBlacklisted(cd.itemId, cd.lotTier)
                local blTag = isBl and " |cffff6060[ЧС]|r" or ""
                r.nameTxt:SetText((cd.name or ("#" .. cd.itemId)) .. blTag)
                local tierLbl = cd.needsForgeCheck
                    and ("|cffffd200[" .. (cd.doneTierName or "Ков") .. "->90%]|r")
                    or  (TIER_COLORS[cd.lotTier or 0] or "|cff40ff40[Нов]|r")
                r.infoTxt:SetText(tierLbl .. string.format(" |cffaaaaaa(ilvl %d)|r", cd.ilvl or 0))
                if cd.needsForgeCheck then
                    r.gainTxt:SetText(string.format("|cffffd200до +%s|r", FormatStatValue(cd.remainStats or 0)))
                else
                    r.gainTxt:SetText(string.format("|cff38bdf8+%d%% / +%s|r", cd.gainNowPct or 0, FormatStatValue(cd.gainNowStats or 0)))
                end
                r.priceTxt:SetText(FormatCopper(cd.buyout or cd.minBid))
                r:Show()
            else
                r.candData = nil
                r:Hide()
            end
        end
    end

    function TalorianTP_RefreshAuctionHelper()
        if not (TalorianTP_DB and TalorianTP_DB.hideAuctionPanel) then
            aucForceOpen = true
        else
            aucForceOpen = false
        end
        RefreshAuctionPanel()
    end

    function TalorianTP_ResetAuctionPos()
        if aucFrame then aucFrame._userMoved = false end
        RefreshAuctionPanel()
    end

    local function HideLegacyAuctionWidgets()
        local oldB = rawget(_G, "TalorianAuctionButton")
        if oldB then oldB:Hide() end
        local oldF = rawget(_G, "TalorianAuctionFrame")
        if oldF then oldF:Hide() end
    end

    local function OnBlizzAuctionHide()
        aucOpenByEvent = false
        if not GetActiveAuctionAnchor() then
            if aucFrame then aucFrame:Hide() end
            if aucBtn then aucBtn:Hide() end
        end
    end

    local function ScheduleAuctionRefresh()
        local ap = rawget(_G, "AttuneParser")
        if ap and ap._hasStandaloneAuctionUI then
            HideLegacyAuctionWidgets()
            return
        end
        if ap and ap.After then
            ap.After(0.06, RefreshAuctionPanel, "ttp_auc_panel")
        else
            RefreshAuctionPanel()
        end
    end

    local function RegisterParserAuctionCallbacks()
        local ap = rawget(_G, "AttuneParser")
        if ap and ap.RegisterCallback and not ap._ttpAucCbDone then
            ap._ttpAucCbDone = true
            ap:RegisterCallback("AUCTION_FORGE_UPDATED", ScheduleAuctionRefresh)
            ap:RegisterCallback("FORGE_UPDATED", ScheduleAuctionRefresh)
            ap:RegisterCallback("ATTUNE_UPDATED", ScheduleAuctionRefresh)
        end
    end

    local function TryHookAuctionUI()
        local apCheck = rawget(_G, "AttuneParser")
        if apCheck and apCheck._hasStandaloneAuctionUI then
            HideLegacyAuctionWidgets()
            return
        end
        RegisterParserAuctionCallbacks()
        if not aucHookedBlizz and _G.AuctionFrameBrowse then
            aucHookedBlizz = true
            local ab = _G.AuctionFrameBrowse
            ab:HookScript("OnShow", ScheduleAuctionRefresh)
            ab:HookScript("OnHide", OnBlizzAuctionHide)
            if _G.AuctionFrame and _G.AuctionFrame.HookScript then
                _G.AuctionFrame:HookScript("OnHide", OnBlizzAuctionHide)
            end
            if type(hooksecurefunc) == "function" and type(_G.AuctionFrameBrowse_Update) == "function" then
                hooksecurefunc("AuctionFrameBrowse_Update", ScheduleAuctionRefresh)
            end
            if ab:IsShown() then ScheduleAuctionRefresh() end
        end

        local pah = rawget(_G, "PrimeAH")
        if not aucHookedPrime and pah and pah.frame then
            aucHookedPrime = true
            pah.frame:HookScript("OnShow", ScheduleAuctionRefresh)
            pah.frame:HookScript("OnHide", function()
                aucOpenByEvent = false
                aucForceOpen = false
                if aucFrame then aucFrame:Hide() end
                if aucBtn then aucBtn:Hide() end
            end)
            if type(hooksecurefunc) == "function" then
                if type(pah.SetTab) == "function" then
                    hooksecurefunc(pah, "SetTab", ScheduleAuctionRefresh)
                end
                if pah.browse and pah.browse.list and type(pah.browse.list.Refresh) == "function" then
                    hooksecurefunc(pah.browse.list, "Refresh", ScheduleAuctionRefresh)
                end
                if pah.panels and pah.panels.itemBuy and pah.panels.itemBuy.ItemList and type(pah.panels.itemBuy.ItemList.Refresh) == "function" then
                    hooksecurefunc(pah.panels.itemBuy.ItemList, "Refresh", ScheduleAuctionRefresh)
                end
            end
            if pah.frame:IsShown() then ScheduleAuctionRefresh() end
        end
    end

    local forgeTradeCbRegistered = false
    local function OnForgeViewUpdated(ev, ctx)
        local view = (ev == "FORGE_VIEW_UPDATED") and ctx or ev
        if view ~= "TRADE" then return end
        local apCheck = rawget(_G, "AttuneParser")
        if apCheck and apCheck._hasStandaloneTradeAlert then return end
        if not (_G.TradeFrame and _G.TradeFrame:IsShown()) then return end
        local ap = rawget(_G, "AttuneParser")
        if not (ap and ap.GetInspectTradeCandidates) then return end
        local cands = ap:GetInspectTradeCandidates("TRADE")
        if #cands == 0 then
            lastTradeAlertKey = nil
            return
        end
        local top = cands[1]
        local key = #cands .. ":" .. (top.itemId or 0) .. ":" .. (top.gainNowStats or 0)
        if key == lastTradeAlertKey then return end
        lastTradeAlertKey = key
        TTP.Chat(string.format(
            "%sОбмен: доступно |cff40ff40%d|r предм. для поглощения (топ: %s %s, +%d%% / +%s статов).",
            ADDON_PREFIX, #cands, top.name or ("#" .. (top.itemId or 0)), top.instanceTierName or "", top.gainNowPct or 0, FormatStatValue(top.gainNowStats or 0)
        ))
    end

    local function EnsureForgeTradeCallback()
        if forgeTradeCbRegistered then return end
        local ap = rawget(_G, "AttuneParser")
        if ap and ap.RegisterCallback then
            forgeTradeCbRegistered = true
            ap:RegisterCallback("FORGE_VIEW_UPDATED", OnForgeViewUpdated)
        end
    end

    local helperEv = CreateFrame("Frame")
    helperEv:RegisterEvent("ADDON_LOADED")
    helperEv:RegisterEvent("PLAYER_LOGIN")
    helperEv:RegisterEvent("AUCTION_HOUSE_SHOW")
    helperEv:RegisterEvent("AUCTION_HOUSE_CLOSED")
    helperEv:RegisterEvent("TRADE_CLOSED")
    helperEv:SetScript("OnEvent", function(_, event, a1)
        if event == "ADDON_LOADED" and (a1 == "Blizzard_AuctionUI" or a1 == "PrimeAuctionHouse" or a1 == "TalorianTP" or a1 == "AttuneParser") then
            TryHookAuctionUI()
            EnsureForgeTradeCallback()
        elseif event == "PLAYER_LOGIN" then
            TryHookAuctionUI()
            EnsureForgeTradeCallback()
        elseif event == "AUCTION_HOUSE_SHOW" then
            aucOpenByEvent = true
            TryHookAuctionUI()
            ScheduleAuctionRefresh()
        elseif event == "AUCTION_HOUSE_CLOSED" then
            aucOpenByEvent = false
            aucForceOpen = false
            if aucFrame then aucFrame:Hide() end
            if aucBtn then aucBtn:Hide() end
        elseif event == "TRADE_CLOSED" then
            lastTradeAlertKey = nil
        end
    end)
    TryHookAuctionUI()
    EnsureForgeTradeCallback()
end
