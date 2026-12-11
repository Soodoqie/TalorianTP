-- TalorianTP_ServerHub.lua - Hardmode Server Control Hub (Tab 5, Retinue, GoldVault, Pepe, Build Presets, 3D-HUD, P2P)
local TTP = rawget(_G, "TalorianTP")
local NS = TTP and TTP._ns
if not NS then return end

local CheckAndMarkTalorian = NS.CheckAndMarkTalorian
local UpdateAllSecureButtonsMacro = NS.UpdateAllSecureButtonsMacro
local Utf8CropChars = NS.Utf8CropChars

---------------------------------------------------------------------------
-- Hardmode Server Control Hub (отдельный модуль TalorianTP_ServerHub.lua)
---------------------------------------------------------------------------
do
local math_floor, math_max, math_min, math_sqrt = math.floor, math.max, math.min, math.sqrt
local math_atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local tonumber, tostring, pairs, ipairs = tonumber, tostring, pairs, ipairs

local IsServerAddonMsg = TTP.IsServerAddonMsg

local function TouchGlobalWhispAt()
    if type(GetTime) ~= "function" then return end
    local ap = rawget(_G, "AttuneParser")
    if type(ap) == "table" then ap._lastAddonWhispAt = GetTime() end
end

local function SendAddonWhisp(prefix, body)
    if type(SendAddonMessage) ~= "function" then return false end
    local me = type(UnitName) == "function" and UnitName("player")
    if not me or me == "" then return false end
    TouchGlobalWhispAt()
    return pcall(SendAddonMessage, prefix, body or "", "WHISPER", me)
end

local function SendSrv(prefix, body)
    TouchGlobalWhispAt()
    if type(SendServerMessage) == "function" then
        if body ~= nil then
            return pcall(SendServerMessage, prefix, tostring(body))
        end
        return pcall(SendServerMessage, prefix)
    end
    return SendAddonWhisp(prefix, body and tostring(body) or "")
end

local function HasBit(mask, bitIdx)
    mask = tonumber(mask) or 0
    return math_floor(mask / (2 ^ bitIdx)) % 2 == 1
end

local function IsFiniteNum(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function CountBits(mask)
    local nVal = tonumber(mask)
    if not IsFiniteNum(nVal) or nVal <= 0 then return 0 end
    mask = math_floor(nVal)
    local n = 0
    for _ = 1, 53 do
        if mask <= 0 then break end
        n = n + (mask % 2)
        mask = math_floor(mask / 2)
    end
    return n
end

local function FormatShortNum(v)
    v = tonumber(v) or 0
    if v >= 1e9 then return string.format("%.2f млрд", v / 1e9)
    elseif v >= 1e6 then return string.format("%.2f млн", v / 1e6)
    elseif v >= 1e3 then return string.format("%.1f тыс.", v / 1e3)
    end
    return string.format("%.0f", v)
end

local function FormatGold(copper)
    copper = math_floor(math_max(0, tonumber(copper) or 0))
    local g = math_floor(copper / 10000)
    local s = math_floor((copper % 10000) / 100)
    local gs = tostring(g):reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^%s+", "")
    if s > 0 then
        return string.format("%s зол. %02d сер.", gs, s)
    end
    return gs .. " зол."
end

local function NormGuidHex(g)
    if type(g) ~= "string" or g == "" then return "" end
    local clean = g:lower():gsub("^0x", ""):gsub("^0+", "")
    return clean
end

---------------------------------------------------------------------------
-- 1. Persistent DB & Live Server State
---------------------------------------------------------------------------
local function EnsureSCDB()
    TalorianTP_DB = TalorianTP_DB or {}
    if type(TalorianTP_DB.serverCtrl) ~= "table" then
        TalorianTP_DB.serverCtrl = {}
    end
    local db = TalorianTP_DB.serverCtrl
    if type(db.pepePresets) ~= "table" then db.pepePresets = {} end
    if type(db.buildPresetsByChar) ~= "table" then db.buildPresetsByChar = {} end
    local rNm = (type(GetRealmName) == "function" and GetRealmName()) or "Default"
    local pNm = (type(UnitName) == "function" and UnitName("player")) or "Player"
    local ck = tostring(rNm) .. "|" .. tostring(pNm)
    if type(db.buildPresetsByChar[ck]) ~= "table" then
        -- One-time migration of legacy account-wide buildPresets to current character
        if type(db.buildPresets) == "table" and next(db.buildPresets) ~= nil and not db._buildPresetsMigrated then
            db.buildPresetsByChar[ck] = db.buildPresets
            db._buildPresetsMigrated = true
        else
            db.buildPresetsByChar[ck] = {}
        end
    end
    db.buildPresets = db.buildPresetsByChar[ck]
    if type(db.pendingMerchRestoreByChar) ~= "table" then db.pendingMerchRestoreByChar = {} end
    if type(db.pendingMerchRestore) == "table" and not db._pendingMerchMigrated then
        if db.pendingMerchRestoreByChar[ck] == nil then
            db.pendingMerchRestoreByChar[ck] = db.pendingMerchRestore
        end
        db.pendingMerchRestore = nil
        db._pendingMerchMigrated = true
    end
    db._charKey = ck
    if db.autoPepeMerchant == nil then db.autoPepeMerchant = false end
    if db.gvKeepGold == nil then db.gvKeepGold = 5000 end
    if db.hudEnabled == nil then db.hudEnabled = false end
    if db.qncEnabled == nil then db.qncEnabled = false end
    return db
end

local TAL_BUFFS = {
    { bit = 0,  label = "Стойкость",      pal = false },
    { bit = 8,  label = "Интеллект",      pal = false },
    { bit = 4,  label = "Дух",            pal = false },
    { bit = 10, label = "Защита от Тьмы", pal = false },
    { bit = 2,  label = "Антистрах",      pal = false },
    { bit = 7,  label = "Знак дикой",     pal = false },
    { bit = 6,  label = "Шипы",           pal = false },
    { bit = 1,  label = "Короли",         pal = true },
    { bit = 3,  label = "Могущество",     pal = true },
    { bit = 9,  label = "Мудрость",       pal = true },
    { bit = 5,  label = "Неприкоснов.",   pal = true },
}
local TAL_PAL_BITS = { 1, 3, 9, 5 }

local RET_SLOTS = { [0] = "Слева", "Справа", "Сзади слева", "Сзади справа", "За спиной" }
local RET_KINDS = {
    { kind = 0, label = "Питомец" },
    { kind = 1, label = "Череп" },
    { kind = 2, label = "Талориан" },
    { kind = 3, label = "Сборщик" },
}

local PEPE_PERK_NAMES = {
    [1] = "+5% Репутация",
    [2] = "+10% Маунт",
    [3] = "+40% Плавание",
    [4] = "-15% Урон от падения",
    [5] = "+50% Восстановление HP",
    [6] = "-15% Угроза",
    [7] = "+50% Восстановление маны",
    [8] = "Двойной прыжок",
    [9] = "-25% Износ",
    [10] = "Подводное дыхание",
    [11] = "-50% Ремонт",
    [12] = "Хождение по воде",
    [13] = "Медленное падение",
    [14] = "+25% Скорость духа",
    [15] = "2x Еда и питье",
    [16] = "-5% Цены торговцев",
    [17] = "Воскрешение с полным HP/MP",
    [18] = "+10% Полет",
    [19] = "2x Сбор и сундуки",
    [20] = "+10 мин Эликсиры",
    [21] = "+50% Бодрость в таверне",
}
local function ResolvePepeSkinName(skinIdx)
    skinIdx = tonumber(skinIdx) or 0
    if skinIdx <= 0 then return "|cff94a3b8снят|r" end
    local pp = rawget(_G, "PrimePepe")
    if type(pp) == "table" then
        if type(pp.GetSkinName) == "function" then
            local ok, res = pcall(pp.GetSkinName, skinIdx)
            if ok and type(res) == "string" and res ~= "" then return res end
        end
        local tbl = pp.SKINS or pp.skins or pp.skinNames
        if type(tbl) == "table" then
            local entry = (tbl[0] ~= nil) and tbl[skinIdx - 1] or tbl[skinIdx]
            local nm = type(entry) == "table" and (entry.name or entry.title or entry[1]) or entry
            if type(nm) == "string" and nm ~= "" then return nm end
        end
    end
    return "Облик #" .. skinIdx
end

local function ResolvePepePerkName(idx)
    idx = tonumber(idx) or 0
    local pp = rawget(_G, "PrimePepe")
    if type(pp) == "table" then
        if type(pp.GetPerkName) == "function" then
            local ok, res = pcall(pp.GetPerkName, idx)
            if ok and type(res) == "string" and res ~= "" then return res end
        end
        local tbl = pp.PERK or pp.PERKS or pp.perks or pp.perkNames
        if type(tbl) == "table" then
            local entry = (tbl[0] ~= nil) and tbl[idx - 1] or tbl[idx]
            local nm = type(entry) == "table" and (entry.name or entry.title or entry[1]) or entry
            if type(nm) == "string" and nm ~= "" then return nm end
        end
    end
    return PEPE_PERK_NAMES[idx] or ("Бонус #" .. idx)
end
local TRAVEL_PREF_ORDER = { 8, 18, 2, 19, 12, 14, 13, 4 }
local MERCH_PREF_ORDER  = { 16, 11, 20, 9, 6, 5, 7, 15 }

local MAX_MONEY = 2147483646

local SC = {
    tal = { mask = 0, auto = true, fav = {}, loaded = false },
    ret = { slots = { [0] = 0, 4, 3, 2 }, resummon = true, near = {}, knownTal = nil, knownKl = nil, loaded = false },
    gv  = { balance = nil, lastOpAt = 0, lastErr = "" },
    pepe = { cur = 0, mask = 0, sel = 0, slots = 0, prevSkin = 1, lastMerchSwap = nil, loaded = false },
    dung = { tier = 0, mythic = false, aoeLoot = nil },
    mtr = { active = false, startAt = 0, totalDmg = 0, peakHit = 0, dps = 0, lastHitAt = 0 },
    neck = { level = 0, xp = 0, nextXP = 0, maxLvl = 1000, bonusPct = 0, sessionStart = 0, gainedXP = 0, prevAbs = nil, ratePerHr = 0, etaSec = 0 },
    hud = { pin = nil },
    statusLine = "",
    panel = nil,
}
TTP.serverCtrl = SC

local function NotifyUI()
    if SC.panel and SC.panel.Refresh and SC.panel:IsShown() then
        SC.panel:Refresh()
    end
end

local function SetStatus(txt)
    SC.statusLine = txt or ""
    SC.statusAt = (txt and txt ~= "") and GetTime() or 0
    NotifyUI()
end

---------------------------------------------------------------------------
-- 2. Rate-Limited Queues (Pepe >= 0.35s, Build Preset sequential)
---------------------------------------------------------------------------
local pepeQueue, pepeLastSend = {}, 0
local queueDriver = CreateFrame("Frame")
local buildQueue, buildLastSend, buildRunning = {}, 0, false

local function DispatchPepeBody(body)
    pepeLastSend = GetTime()
    -- Send directly via addon whisper instead of calling FrameXML PrimePepe.Send,
    -- avoiding any insecure execution taint inside custom_pepe.lua (double-jump handlers).
    return SendAddonWhisp("ACMSG_PEPE", body)
end

function SC:SendPepeQueued(body)
    local now = GetTime()
    if #pepeQueue == 0 and (now - pepeLastSend) >= 0.36 then
        return DispatchPepeBody(body)
    end
    if #pepeQueue < 12 then
        pepeQueue[#pepeQueue + 1] = body
        queueDriver:Show()
    end
    return true
end

local function RunNextBuildStep()
    if #buildQueue == 0 then
        buildRunning = false
        return
    end
    if TTP.IsInCombat() then
        buildQueue = {}
        buildRunning = false
        SetStatus("|cffff6060Смена набора прервана: бой!|r")
        return
    end
    local step = table.remove(buildQueue, 1)
    buildLastSend = GetTime()
    local ok, err = pcall(step.fn)
    if not ok and DEFAULT_CHAT_FRAME then
        TTP.Chat("|cffff5555[Talorian Набор]|r " .. tostring(err))
    end
    if step.msg then SetStatus(step.msg) end
    if #buildQueue == 0 then
        buildRunning = false
    end
end

local stateSyncQueue, stateSyncLast = {}, 0

queueDriver:Hide()
queueDriver:SetScript("OnUpdate", function(self)
    local now = GetTime()
    if #pepeQueue > 0 and (now - pepeLastSend) >= 0.36 then
        local b = table.remove(pepeQueue, 1)
        DispatchPepeBody(b)
    elseif buildRunning and #buildQueue > 0 and (now - buildLastSend) >= 0.28 then
        RunNextBuildStep()
    elseif #stateSyncQueue > 0 and (now - stateSyncLast) >= 0.36 then
        local ap = rawget(_G, "AttuneParser")
        local lastG = (type(ap) == "table" and tonumber(ap._lastAddonWhispAt)) or 0
        local holdG = (type(ap) == "table" and tonumber(ap._whisperHoldUntil)) or 0
        if now >= holdG and (now - lastG) >= 0.32 then
            local job = table.remove(stateSyncQueue, 1)
            stateSyncLast = now
            if type(job) == "function" then pcall(job) end
        end
    end
    if #stateSyncQueue == 0 and #pepeQueue == 0 and (not buildRunning or #buildQueue == 0) then
        self:Hide()
    end
end)

---------------------------------------------------------------------------
-- 3. Track 2 Controls: Talorian, Retinue, GoldVault, Pepe, Dungeon/Loot
---------------------------------------------------------------------------
function SC:SyncPepeFromGlobal()
    local pp = rawget(_G, "PrimePepe")
    if type(pp) == "table" then
        if tonumber(pp.cur) then SC.pepe.cur = tonumber(pp.cur) end
        if tonumber(pp.mask) then SC.pepe.mask = tonumber(pp.mask) end
        if tonumber(pp.sel) then SC.pepe.sel = tonumber(pp.sel) end
        if tonumber(pp.slots) then SC.pepe.slots = tonumber(pp.slots) end
        if SC.pepe.cur and SC.pepe.cur > 0 then SC.pepe.prevSkin = SC.pepe.cur end
        SC.pepe.loaded = true
    end
end

function SC:RequestAllStates(force)
    local now = (type(GetTime) == "function" and GetTime()) or 0
    if not force and SC._lastReqAllAt and (now - SC._lastReqAllAt) < 2.5 then
        SC:SyncPepeFromGlobal()
        return false
    end
    SC._lastReqAllAt = now
    if TTP._comp then TTP._comp.retLastReqAt = now end
    -- Pace all 6 login queries via queueDriver (0.36s gap) so we never burst whispers
    -- into the server's 250ms anti-flood and drop FrameXML syncs like Paragon/SlotSockets.
    stateSyncQueue = {
        function() SendSrv("ACMSG_TALORIAN", "get") end,
        function() SendAddonWhisp("ACMSG_PRIMERET", "get") end,
        function() SendAddonWhisp("ACMSG_GOLDVAULT", "get") end,
        function() SC:SendPepeQueued("req") end,
        function() SendAddonWhisp("ACMSG_DUNGEON_LEVEL_INFO_REQUEST", "") end,
        function() SendAddonWhisp("ACMSG_AOE_LOOT_TOGGLE", "") end,
    }
    stateSyncLast = now
    queueDriver:Show()
    SC:SyncPepeFromGlobal()
    return true
end

function SC:ToggleTalBuffBit(bitIdx, isPal)
    if not SC.tal.loaded then
        SendSrv("ACMSG_TALORIAN", "get")
        SetStatus("Синхронизация баффов Талориана, повторите клик...")
        return nil
    end
    local cur = SC.tal.mask or 0
    local wasOn = HasBit(cur, bitIdx)
    if isPal then
        for _, pb in ipairs(TAL_PAL_BITS) do
            if HasBit(cur, pb) then
                cur = cur - (2 ^ pb)
            end
        end
        if not wasOn then
            cur = cur + (2 ^ bitIdx)
        end
    else
        cur = wasOn and (cur - (2 ^ bitIdx)) or (cur + (2 ^ bitIdx))
    end
    SC.tal.mask = cur
    SendSrv("ACMSG_TALORIAN", "set:" .. tostring(cur))
    NotifyUI()
    return cur
end

function SC:SetTalAuto(on)
    SC.tal.auto = on and true or false
    SendSrv("ACMSG_TALORIAN", "auto:" .. (SC.tal.auto and "1" or "0"))
    NotifyUI()
end

function SC:CastTalBuffNow()
    SendSrv("ACMSG_TALORIAN", "buff")
    SetStatus("Запрошен бафф Талориана.")
end

function SC:ToggleTalFav(destName)
    if not destName or destName == "" then return false end
    SendSrv("ACMSG_TALORIAN", "fav:" .. destName)
    SC.tal.fav[destName] = not SC.tal.fav[destName]
    NotifyUI()
    return true
end

function SC:CycleRetinueSlot(kind)
    local cur = SC.ret.slots[kind] or 0
    local nxt = (cur + 1) % 5
    SC.ret.slots[kind] = nxt
    SendAddonWhisp("ACMSG_PRIMERET", string.format("set:%d:%d", kind, nxt))
    NotifyUI()
    return nxt
end

function SC:ToggleRetResummon()
    SC.ret.resummon = not SC.ret.resummon
    SendAddonWhisp("ACMSG_PRIMERET", "resummon:" .. (SC.ret.resummon and "1" or "0"))
    if SC.ret.resummon and TTP._comp then
        TTP._comp.errorBackoffUntil = 0
        TTP._comp.errorStreak = 0
        TTP._comp.manualDismissed = {}
        if TTP.ScheduleRetinueSync then TTP.ScheduleRetinueSync(0.35) end
    end
    NotifyUI()
end

function SC:ResetRetinue()
    SendAddonWhisp("ACMSG_PRIMERET", "reset")
    SetStatus("Позиции свиты сброшены.")
end

function SC:GoldVaultTransfer(mode, copperArg)
    local now = GetTime()
    if (now - (SC.gv.lastOpAt or 0)) < 3.05 then
        local waitS = 3.05 - (now - SC.gv.lastOpAt)
        SetStatus(string.format("Сейф золота: подождите %.1fс (восстановление).", waitS))
        return false
    end
    local copper = math_floor(tonumber(copperArg) or 0)
    if mode == "dep_excess" then
        local db = EnsureSCDB()
        local keep = math_max(0, (db.gvKeepGold or 5000)) * 10000
        local myMoney = (type(GetMoney) == "function" and GetMoney()) or 0
        copper = math_max(0, myMoney - keep)
        if copper < 10000 then
            SetStatus("Нет лишнего золота сверх " .. (db.gvKeepGold or 5000) .. " зол.")
            return false
        end
        if copper >= MAX_MONEY then copper = MAX_MONEY - 1 end
        mode = "dep"
    elseif mode == "wd" then
        local myMoney = (type(GetMoney) == "function" and GetMoney()) or 0
        if SC.gv.balance ~= nil and SC.gv.balance <= 0 then
            SetStatus("В сейфе нет золота для снятия.")
            return false
        end
        if SC.gv.balance ~= nil and copper > SC.gv.balance then
            copper = SC.gv.balance
        end
        if (myMoney + copper) >= MAX_MONEY then
            copper = math_max(0, MAX_MONEY - myMoney - 1)
            if copper <= 0 then
                SetStatus("Достигнут лимит золота в сумках.")
                return false
            end
        end
    elseif mode == "dep" then
        local myMoney = (type(GetMoney) == "function" and GetMoney()) or 0
        if type(GetMoney) == "function" and copper > myMoney then
            SetStatus("Недостаточно золота в сумках для внесения.")
            return false
        end
    end
    if copper <= 0 then
        SetStatus("Укажите корректную сумму > 0.")
        return false
    end
    SC.gv.lastOpAt = now
    local body = (mode == "wd" and "wd:" or "dep:") .. tostring(copper)
    SendAddonWhisp("ACMSG_GOLDVAULT", body)
    SetStatus((mode == "wd" and "Снятие: " or "Внесение: ") .. FormatGold(copper))
    return true
end

local function ResolvePepeUnlockedAndCap()
    SC:SyncPepeFromGlobal()
    local unlocked = SC.pepe.mask or 0
    local maxSlots = SC.pepe.slots or 0
    if maxSlots <= 0 then
        maxSlots = math_min(5, CountBits(unlocked))
    end
    return unlocked, maxSlots
end

function SC:SanitizePepeMask(wantMask)
    local unlocked, maxSlots = ResolvePepeUnlockedAndCap()
    local out, used = 0, 0
    for i = 1, 21 do
        local p = 2 ^ (i - 1)
        if HasBit(wantMask or 0, i - 1) and HasBit(unlocked, i - 1) then
            if used < maxSlots then
                out = out + p
                used = used + 1
            end
        end
    end
    return out, used, maxSlots
end

function SC:GetDefaultPepePresetMask(kind)
    local unlocked, maxSlots = ResolvePepeUnlockedAndCap()
    if maxSlots <= 0 then return 0 end
    local order = (kind == "merchant") and MERCH_PREF_ORDER or TRAVEL_PREF_ORDER
    local m, cnt = 0, 0
    for _, idx in ipairs(order) do
        if HasBit(unlocked, idx - 1) and cnt < maxSlots then
            m = m + (2 ^ (idx - 1))
            cnt = cnt + 1
        end
    end
    -- Fill remaining slots with unlocked perks (indices 1..21; index 1 is +5% Reputation perk)
    if cnt < maxSlots then
        for i = 1, 21 do
            if HasBit(unlocked, i - 1) and not HasBit(m, i - 1) and cnt < maxSlots then
                m = m + (2 ^ (i - 1))
                cnt = cnt + 1
            end
        end
    end
    return m
end

function SC:SavePepePreset(slotKey)
    SC:SyncPepeFromGlobal()
    local db = EnsureSCDB()
    db.pepePresets[slotKey] = {
        mask = SC.pepe.sel or 0,
        skin = (SC.pepe.cur and SC.pepe.cur > 0) and SC.pepe.cur or SC.pepe.prevSkin or 1,
    }
    SetStatus(string.format("Набор талисмана '%s' сохранен (%d баффов).", tostring(slotKey), CountBits(SC.pepe.sel)))
    return db.pepePresets[slotKey]
end

function SC:ApplyPepePreset(slotKey)
    local db = EnsureSCDB()
    local p = db.pepePresets[slotKey]
    local rawMask = p and p.mask or SC:GetDefaultPepePresetMask(slotKey)
    local safeMask, used, maxSlots = SC:SanitizePepeMask(rawMask)
    if (SC.pepe.mask or 0) == 0 then
        SetStatus("Нет открытых обликов талисмана.")
        return false
    end
    if SC.pepe.cur == 0 then
        local targetSkin = (p and p.skin) or SC.pepe.prevSkin or 1
        if not HasBit(SC.pepe.mask, targetSkin - 1) then
            for i = 1, 21 do
                if HasBit(SC.pepe.mask, i - 1) then targetSkin = i; break end
            end
        end
        SC:SendPepeQueued("set:" .. tostring(targetSkin))
        SC.pepe.cur = targetSkin
    end
    SC:SendPepeQueued("perks:" .. tostring(safeMask))
    SC.pepe.sel = safeMask
    SetStatus(string.format("Талисман '%s': применено %d/%d бонусов.", tostring(slotKey), used, maxSlots))
    return true
end

function SC:TogglePepeSummon()
    SC:SyncPepeFromGlobal()
    if (SC.pepe.cur or 0) > 0 then
        SC.pepe.prevSkin = SC.pepe.cur
        SC:SendPepeQueued("off")
        SC.pepe.cur = 0
    else
        local sk = SC.pepe.prevSkin or 1
        if not HasBit(SC.pepe.mask or 0, sk - 1) then
            for i = 1, 21 do
                if HasBit(SC.pepe.mask or 0, i - 1) then sk = i; break end
            end
        end
        if sk > 0 and (SC.pepe.mask or 0) > 0 then
            SC:SendPepeQueued("set:" .. tostring(sk))
            SC.pepe.cur = sk
        end
    end
    NotifyUI()
end

function SC:SetDungeonTier(lvl)
    lvl = tonumber(lvl) or 1
    if lvl < 1 or lvl > 4 then return false end
    SC.dung.tier = lvl
    local mp3 = rawget(_G, "MPlusV3")
    if mp3 and mp3.on and type(GetDungeonDifficulty) == "function" and GetDungeonDifficulty() == 3 then
        SendSrv("ACMSG_MPLUS_DLEVEL", tostring(lvl))
    else
        SendAddonWhisp("ACMSG_DUNGEON_LEVEL_SET", tostring(lvl))
    end
    NotifyUI()
    return true
end

function SC:ToggleMythic()
    if TTP.IsInCombat() then
        SetStatus("|cffff8040Нельзя переключать эпохальный режим в бою.|r")
        return false
    end
    if type(IsInInstance) == "function" and select(1, IsInInstance()) then
        SetStatus("|cffff8040Выйдите из подземелья для смены эпохального режима.|r")
        return false
    end
    local nRaid = (type(GetNumRaidMembers) == "function" and GetNumRaidMembers()) or 0
    local nParty = (type(GetNumPartyMembers) == "function" and GetNumPartyMembers()) or 0
    local nextVal = not SC.dung.mythic
    if nextVal and (nRaid > 0 or nParty > 0) then
        SetStatus("|cffff8040Эпохальный режим доступен только вне группы (соло).|r")
        return false
    end
    if not nextVal and ((nRaid > 0 and type(IsRaidLeader) == "function" and not IsRaidLeader())
       or (nRaid == 0 and nParty > 0 and type(IsPartyLeader) == "function" and not IsPartyLeader())) then
        SetStatus("|cffff8040Переключать эпохальный режим может только лидер группы.|r")
        return false
    end
    local ok = true
    if type(SetDungeonDifficulty) == "function" then
        ok = pcall(SetDungeonDifficulty, nextVal and 3 or 1)
    end
    if ok then
        SC.dung.mythic = nextVal
        SendSrv("ACMSG_MPLUS_EPIC", SC.dung.mythic and "1" or "0")
    else
        SetStatus("|cffff8040Не удалось переключить сложность (нужен лидер группы/вне боя).|r")
    end
    NotifyUI()
    return ok
end

function SC:ToggleAoELoot()
    local cur
    if SC.dung.aoeLoot ~= nil then
        cur = SC.dung.aoeLoot
    else
        cur = (type(GetCVar) == "function" and GetCVar("aoeLootEnabled") == "1") or false
    end
    local nxt = not cur
    SC.dung.aoeLoot = nxt
    SendAddonWhisp("ACMSG_AOE_LOOT_TOGGLE", nxt and "1" or "0")
    NotifyUI()
end

---------------------------------------------------------------------------
-- 4. Track 3: Unified Build Presets (Spec + Peark + SetForge)
---------------------------------------------------------------------------
function SC:CaptureBuildPreset(idx, customName)
    idx = tonumber(idx) or 1
    local db = EnsureSCDB()
    local specGroup = 1
    local ct = rawget(_G, "C_Talent")
    if type(ct) == "table" and type(ct.GetActiveTalentGroup) == "function" then
        specGroup = tonumber((ct.GetActiveTalentGroup())) or 1
    elseif type(GetActiveTalentGroup) == "function" then
        specGroup = tonumber((GetActiveTalentGroup())) or 1
    end
    local currencyIdx = -1
    if specGroup > 2 and type(ct) == "table" and type(ct.GetSelectedCurrency) == "function" then
        local c = tonumber((ct.GetSelectedCurrency()))
        if c and c > 0 then currencyIdx = c - 1 else currencyIdx = 0 end
    end

    local pearkIds = {}
    local pp = rawget(_G, "PearkProgress")
    if type(pp) == "table" then
        for setID, info in pairs(pp) do
            if type(info) == "table" and info.active then
                local sid = tonumber(setID)
                if sid then pearkIds[#pearkIds + 1] = sid end
            end
        end
        table.sort(pearkIds)
    end

    local sfTree, sfV2, sfV4 = nil, 0, 0
    local sf = rawget(_G, "PRIME_SetForge")
    if type(sf) == "table" and type(sf.branches) == "table" and sf.activeTree ~= nil then
        local b = sf.branches[sf.activeTree]
        if type(b) == "table" then
            sfTree = sf.activeTree
            sfV2 = tonumber(b.v2) or 0
            sfV4 = tonumber(b.v4) or 0
        end
    end

    local specTitle = ""
    local ap = rawget(_G, "AttuneParser")
    if ap and type(ap.GetPlayerSpecInfo) == "function" then
        local okSp, spInfo = pcall(ap.GetPlayerSpecInfo, ap)
        if okSp and type(spInfo) == "table" and spInfo.specName and spInfo.specName ~= "" and spInfo.specName ~= "?" then
            specTitle = spInfo.specName
        end
    end
    if specTitle == "" and type(GetTalentTabInfo) == "function" then
        local bestPts, bestNm = -1, ""
        for tIdx = 1, 3 do
            local okT, tName, _, tPts = pcall(GetTalentTabInfo, tIdx, false, false, specGroup)
            tPts = tonumber(tPts) or 0
            if okT and type(tName) == "string" and tName ~= "" and tPts > bestPts then
                bestPts = tPts
                bestNm = tName
            end
        end
        if bestPts > 0 and bestNm ~= "" then specTitle = bestNm end
    end
    if specTitle == "" then specTitle = "Спек " .. specGroup end
    local preset = {
        name = (customName and customName ~= "") and customName or string.format("#%d %s (%d перк.)", idx, specTitle, #pearkIds),
        specGroup = specGroup,
        currencyIdx = currencyIdx,
        pearkSetIds = pearkIds,
        sfTree = sfTree,
        sfV2 = sfV2,
        sfV4 = sfV4,
    }
    db.buildPresets[idx] = preset
    SetStatus(string.format("Набор #%d сохранен: %s | Таланты: %d | Ковка: %s",
        idx, specTitle, #pearkIds, sfTree and (sfV2 .. "+" .. sfV4) or "-"))
    return preset
end

function SC:ApplyBuildPreset(idx)
    idx = tonumber(idx) or 1
    local db = EnsureSCDB()
    local preset = db.buildPresets[idx]
    if not preset then
        SetStatus("Набор #" .. idx .. " пуст - сначала сохраните его.")
        return false
    end
    if TTP.IsInCombat() then
        SetStatus("|cffff6060Смена набора невозможна в бою!|r")
        return false
    end

    buildQueue = {}
    -- Step 1: Spec
    local ct = rawget(_G, "C_Talent")
    local curSpec = (type(ct) == "table" and type(ct.GetActiveTalentGroup) == "function" and ct.GetActiveTalentGroup())
        or (type(GetActiveTalentGroup) == "function" and GetActiveTalentGroup()) or 1
    if preset.specGroup and preset.specGroup ~= curSpec then
        buildQueue[#buildQueue + 1] = {
            msg = "Переключение специализации #" .. tostring(preset.specGroup) .. "...",
            fn = function()
                local cTal = rawget(_G, "C_Talent")
                local hasCur = type(cTal) == "table" and type(cTal.GetSelectedCurrency) == "function" and cTal.GetSelectedCurrency()
                if type(cTal) == "table" and type(cTal.SetActiveTalentGroup) == "function" and (preset.specGroup <= 2 or hasCur) then
                    pcall(cTal.SetActiveTalentGroup, preset.specGroup)
                elseif preset.specGroup > 2 then
                    SendSrv("ACMSG_ACTIVATE_SPEC", tostring(preset.specGroup) .. ":" .. tostring(preset.currencyIdx or 0))
                else
                    SendSrv("ACMSG_ACTIVATE_SPEC", tostring(preset.specGroup) .. ":-1")
                end
            end,
        }
    end

    -- Step 2: Peark diff (Deactivate removed FIRST so category caps are freed before Activate!)
    local pp = rawget(_G, "PearkProgress")
    local wantMap = {}
    for _, sid in ipairs(preset.pearkSetIds or {}) do wantMap[sid] = true end
    local reqOpts = rawget(_G, "PerkInformRequiredTargetOption")
    local targOpts = rawget(_G, "PearkTargetOptions")

    if type(pp) == "table" then
        local toOff = {}
        for setID, info in pairs(pp) do
            local sid = tonumber(setID)
            if sid and type(info) == "table" and info.active and not wantMap[sid] then
                toOff[#toOff + 1] = sid
            end
        end
        table.sort(toOff)
        for _, sid in ipairs(toOff) do
            buildQueue[#buildQueue + 1] = {
                msg = "Отключение таланта #" .. sid .. "...",
                fn = function() SendSrv("ACMSG_PERK_DEACTIVATE", tostring(sid)) end,
            }
        end

        for _, sid in ipairs(preset.pearkSetIds or {}) do
            local curInfo = pp[sid]
            local isAct = type(curInfo) == "table" and curInfo.active
            if not isAct then
                local needsOpt = reqOpts and reqOpts[sid]
                local hasOpt = targOpts and (tonumber(targOpts[sid]) or 0) > 0
                if needsOpt and not hasOpt then
                    SetStatus("|cffffd200Пропуск таланта #" .. sid .. ": выберите вариант в окне талантов.|r")
                else
                    buildQueue[#buildQueue + 1] = {
                        msg = "Активация таланта #" .. sid .. "...",
                        fn = function() SendSrv("ACMSG_PERK_ACTIVATE", tostring(sid)) end,
                    }
                end
            end
        end
    end

    -- Step 3: SetForge T11 recipe if changed
    if preset.sfTree ~= nil and ((preset.sfV2 or 0) > 0 or (preset.sfV4 or 0) > 0) then
        local sf = rawget(_G, "PRIME_SetForge")
        local b = (type(sf) == "table" and type(sf.branches) == "table") and sf.branches[preset.sfTree]
        local same = b and (sf.activeTree == preset.sfTree) and ((tonumber(b.v2) or 0) == (preset.sfV2 or 0)) and ((tonumber(b.v4) or 0) == (preset.sfV4 or 0))
        if not same then
            buildQueue[#buildQueue + 1] = {
                msg = string.format("Ковка: набор %d (%d+%d)...", preset.sfTree, preset.sfV2 or 0, preset.sfV4 or 0),
                fn = function()
                    SendAddonWhisp("ACMSG_SFORGE_APPLY", string.format("%d %d %d", preset.sfTree, preset.sfV2 or 0, preset.sfV4 or 0))
                end,
            }
        end
    end

    if #buildQueue == 0 then
        SetStatus("Набор #" .. idx .. " уже полностью активен.")
        return true
    end
    buildRunning = true
    queueDriver:Show()
    RunNextBuildStep()
    return true
end

---------------------------------------------------------------------------
-- 5. Track 4: Cooperative QNC Highlighter & 3D-HUD (QNP / QNW)
---------------------------------------------------------------------------
local qncOrigMac = nil
local qncFallbackOrig = nil
local qncExternalRef = nil
local qncMine, qncOther = "", ""
local qncInCall = false
local MAX_QNC_ENTRIES = 12
local TWO_PI = 2 * math.pi

local function NormalizeAngle(ang)
    if not IsFiniteNum(ang) then return 0 end
    ang = math.fmod(ang, TWO_PI)
    if ang > math.pi then
        ang = ang - TWO_PI
    elseif ang < -math.pi then
        ang = ang + TWO_PI
    end
    return ang
end

local function FormatQncGuid(unit)
    if type(UnitExists) == "function" and not UnitExists(unit) then return nil end
    local g = type(UnitGUID) == "function" and UnitGUID(unit)
    if type(g) ~= "string" or g == "" then return nil end
    if not g:find("^0[xX]") then g = "0x" .. g end
    if g:find("^0[xX]0+$") or not g:find("^0[xX]%x+$") then return nil end
    return g
end

local function AppendQncParts(out, seen, rawStr)
    if type(rawStr) ~= "string" or rawStr == "" then return end
    for token in rawStr:gmatch("[^;]+") do
        if #out >= MAX_QNC_ENTRIES then break end
        local guid = token:match("^([^:]+)")
        if guid and guid ~= "" and not guid:find("^0[xX]0+$") then
            local key = guid:lower()
            if not seen[key] then
                seen[key] = true
                out[#out + 1] = token
            end
        end
    end
end

local function MergeQNC(other, mine)
    if (mine or "") == "" then return other or "" end
    if (other or "") == "" then return mine or "" end
    local out, seen = {}, {}
    -- Prioritize player target/focus before external Cadastre entries (WoWPrime QNC limit is 12)
    AppendQncParts(out, seen, mine)
    AppendQncParts(out, seen, other)
    return table.concat(out, ";")
end

local function FinishQncForward(ok, ...)
    qncInCall = false
    if ok then return ... end
    return nil
end

local function QNCWrapper(...)
    if type(qncOrigMac) ~= "function" or qncOrigMac == QNCWrapper then
        return nil
    end
    local nArgs = select("#", ...)
    if qncInCall then
        local baseFn = (type(qncFallbackOrig) == "function" and qncFallbackOrig ~= QNCWrapper and qncFallbackOrig ~= qncOrigMac) and qncFallbackOrig or nil
        if baseFn then
            if qncOrigMac ~= baseFn then
                qncExternalRef = qncOrigMac
                _G.IsMacClient = qncExternalRef
                qncOrigMac = baseFn
            end
            if nArgs == 0 then return baseFn() end
            return baseFn(...)
        end
        return nil
    end
    if nArgs == 0 then
        qncInCall = true
        return FinishQncForward(pcall(qncOrigMac))
    end
    local key = select(1, ...)
    if key == "QNC" then
        local val = select(2, ...)
        qncOther = (type(val) == "string") and val or ""
        local db = EnsureSCDB()
        local merged = db.qncEnabled and MergeQNC(qncOther, qncMine) or qncOther
        qncInCall = true
        local ok, r1, r2, r3, r4 = pcall(qncOrigMac, "QNC", merged)
        qncInCall = false
        if ok then
            return r1, r2, r3, r4
        end
        return 0
    end
    qncInCall = true
    return FinishQncForward(pcall(qncOrigMac, ...))
end

function SC:EnsureQNCWrapper()
    local cur = rawget(_G, "IsMacClient")
    if cur == QNCWrapper or (qncExternalRef and cur == qncExternalRef) then
        return type(qncOrigMac) == "function" and qncOrigMac ~= QNCWrapper
    end
    if type(cur) ~= "function" then
        return type(qncOrigMac) == "function" and qncOrigMac ~= QNCWrapper
    end
    if type(qncOrigMac) == "function" and qncOrigMac ~= QNCWrapper and cur ~= qncOrigMac then
        qncFallbackOrig = qncOrigMac
    end
    qncExternalRef = nil
    qncOrigMac = cur
    _G.IsMacClient = QNCWrapper
    return true
end

function SC:RefreshQNCHighlight()
    local db = EnsureSCDB()
    if not db.qncEnabled then
        if qncMine ~= "" then
            qncMine = ""
            if type(qncOrigMac) == "function" and qncOrigMac ~= QNCWrapper and not qncInCall then
                qncInCall = true
                pcall(qncOrigMac, "QNC", qncOther)
                qncInCall = false
            end
        end
        return
    end
    if not SC:EnsureQNCWrapper() then return end
    local parts, seen = {}, {}
    local tg = FormatQncGuid("target")
    if tg then
        seen[tg:lower()] = true
        parts[#parts + 1] = tg .. ":1.0,0.82,0.15"
    end
    local fg = FormatQncGuid("focus")
    if fg and not seen[fg:lower()] then
        parts[#parts + 1] = fg .. ":0.22,0.74,0.97"
    end
    local nextMine = table.concat(parts, ";")
    if nextMine ~= qncMine then
        qncMine = nextMine
        if type(qncOrigMac) == "function" and qncOrigMac ~= QNCWrapper and not qncInCall then
            qncInCall = true
            pcall(qncOrigMac, "QNC", MergeQNC(qncOther, qncMine))
            qncInCall = false
        end
    end
end

local hudFrame = nil
local function EnsureHUDFrame()
    if hudFrame then return hudFrame end
    local PS = TTP.Skin
    local hf = CreateFrame("Frame", "TalorianHUD3DFrame", UIParent)
    hf:SetSize(210, 54)
    hf:SetPoint("TOP", UIParent, "TOP", 0, -110)
    hf:SetFrameStrata("MEDIUM")
    hf:EnableMouse(true)
    hf:SetMovable(true)
    hf:RegisterForDrag("LeftButton")
    hf:SetScript("OnDragStart", hf.StartMoving)
    hf:SetScript("OnDragStop", hf.StopMovingOrSizing)
    hf:SetClampedToScreen(true)
    if PS and PS.StyleBox then PS.StyleBox(hf, 0.72, true) end

    hf.title = PS.MakeText(hf, "H", 12, "GameFontNormalSmall")
    hf.title:SetPoint("TOPLEFT", 8, -6)
    hf.title:SetSize(194, 14)
    hf.title:SetJustifyH("LEFT")
    if hf.title.SetWordWrap then hf.title:SetWordWrap(false) end
    hf.title:SetText("|cff38bdf8HUD 3D|r")

    hf.dir = PS.MakeText(hf, "R", 11.5)
    hf.dir:SetPoint("TOPLEFT", 8, -22)
    hf.dir:SetSize(194, 24)
    hf.dir:SetJustifyH("LEFT")

    -- Screen pin dot when QNW projects onto screen
    local pin = CreateFrame("Frame", "TalorianHUD3DPin", UIParent)
    pin:SetSize(14, 14)
    pin:EnableMouse(false)
    if PS and PS.StyleBox then PS.StyleBox(pin, 0.85, true) end
    pin.lbl = PS.MakeText(pin, "B", 11)
    pin.lbl:SetPoint("BOTTOM", pin, "TOP", 0, 2)
    pin:Hide()
    hf.pin = pin

    local acc = 0
    hf:SetScript("OnUpdate", function(self, el)
        acc = acc + ((IsFiniteNum(el) and el > 0 and el < 10) and el or 0.05)
        if acc < 0.05 then return end
        acc = 0
        SC:UpdateHUDTick()
    end)
    hf:SetScript("OnHide", function(self)
        if self.pin then self.pin:Hide() end
    end)
    hf:Hide()
    hudFrame = hf
    return hf
end

function SC:SetCustomPinHere()
    local fn = rawget(_G, "IsMacClient")
    if type(fn) ~= "function" then
        SetStatus("Функция позиционирования 3D-указателя недоступна в клиенте.")
        return false
    end
    local ok, px, py, pz = pcall(fn, "QNP")
    if not ok or not IsFiniteNum(px) or not IsFiniteNum(py) then
        SetStatus("Координаты 3D-указателя недоступны в этой локации.")
        return false
    end
    local pzSafe = IsFiniteNum(pz) and pz or 0
    local mapId = (type(GetCurrentMapAreaID) == "function") and GetCurrentMapAreaID() or nil
    local instType = (type(IsInInstance) == "function") and select(2, IsInInstance()) or nil
    local instName = (type(GetInstanceInfo) == "function") and select(1, GetInstanceInfo()) or nil
    local zoneText = (type(GetRealZoneText) == "function") and GetRealZoneText() or nil
    SC.hud.pin = {
        x = px, y = py, z = pzSafe,
        mapId = mapId, instType = instType, instName = instName, zoneText = zoneText,
        label = (type(GetSubZoneText) == "function" and GetSubZoneText()) or "Метка",
    }
    EnsureSCDB().hudEnabled = true
    SC:UpdateHUDVisibility()
    SetStatus(string.format("3D метка поставлена (%.1f, %.1f).", px, py))
    return true
end

function SC:ClearCustomPin()
    SC.hud.pin = nil
    if hudFrame and hudFrame.pin then hudFrame.pin:Hide() end
    NotifyUI()
end

function SC:UpdateHUDTick()
    if not hudFrame or not hudFrame:IsShown() then return end
    local mac = rawget(_G, "IsMacClient")
    if type(mac) ~= "function" then
        hudFrame.dir:SetText("|cffff7070Указатель цели недоступен|r")
        hudFrame.pin:Hide()
        return
    end
    local okP, px, py, pz, pf = pcall(mac, "QNP")
    if not okP or not IsFiniteNum(px) or not IsFiniteNum(py) then
        hudFrame.dir:SetText("|cff94a3b8Нет 3D позиции|r")
        hudFrame.pin:Hide()
        return
    end
    local pzSafe = IsFiniteNum(pz) and pz or 0
    local pfSafe = IsFiniteNum(pf) and pf or 0

    local tx, ty, tz, label, col = nil, nil, nil, "", "|cffffd200"
    if SC.hud.pin and IsFiniteNum(SC.hud.pin.x) and IsFiniteNum(SC.hud.pin.y) then
        tx, ty, tz, label, col = SC.hud.pin.x, SC.hud.pin.y, SC.hud.pin.z, SC.hud.pin.label or "Метка", "|cff40ff40"
    else
        local gTarget = FormatQncGuid("target")
        if gTarget then
            local okT, ux, uy, uz = pcall(mac, "QNP", gTarget)
            if okT and IsFiniteNum(ux) and IsFiniteNum(uy) then
                tx, ty, tz, label = ux, uy, (IsFiniteNum(uz) and uz or pzSafe), (UnitName("target") or "Цель")
            end
        end
        if not IsFiniteNum(tx) then
            local gFocus = FormatQncGuid("focus")
            if gFocus then
                local okT, ux, uy, uz = pcall(mac, "QNP", gFocus)
                if okT and IsFiniteNum(ux) and IsFiniteNum(uy) then
                    tx, ty, tz, label, col = ux, uy, (IsFiniteNum(uz) and uz or pzSafe), (UnitName("focus") or "Фокус"), "|cff38bdf8"
                end
            end
        end
    end

    if not IsFiniteNum(tx) or not IsFiniteNum(ty) then
        hudFrame.title:SetText("|cff38bdf8Указатель цели|r")
        hudFrame.dir:SetText("|cff94a3b8Выберите цель/фокус или поставьте метку|r")
        hudFrame.pin:Hide()
        return
    end

    local dx, dy = tx - px, ty - py
    local dz = (IsFiniteNum(tz) and tz or pzSafe) - pzSafe
    local dist = math_sqrt(dx * dx + dy * dy + dz * dz)
    if not IsFiniteNum(dist) then dist = 0 end
    local ang = NormalizeAngle(math_atan2(dy, dx) - pfSafe)
    local deg = math_floor(math.deg(ang) + 0.5)
    local arrow = (deg >= -25 and deg <= 25 and "^ ВПЕРЕД")
        or (deg > 25 and deg < 155 and "<- ВЛЕВО")
        or (deg < -25 and deg > -155 and "-> ВПРАВО")
        or "v НАЗАД"

    hudFrame.title:SetText(col .. Utf8CropChars(label, 24) .. "|r")
    hudFrame.dir:SetText(string.format("%s  |cffffffff%.1f м|r (%d град.)", arrow, dist, deg))

    local okW, sx, sy, _, front = pcall(mac, "QNW", tx, ty, IsFiniteNum(tz) and tz or pzSafe)
    if okW and front == 1 and IsFiniteNum(sx) and IsFiniteNum(sy) and sx >= -0.25 and sx <= 1.25 and sy >= -0.25 and sy <= 1.25 and UIParent then
        local sw, sh = UIParent:GetWidth() or 1024, UIParent:GetHeight() or 768
        hudFrame.pin:ClearAllPoints()
        hudFrame.pin:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx * sw, sy * sh)
        hudFrame.pin.lbl:SetText(string.format("%s%.0f м|r", col, dist))
        hudFrame.pin:Show()
    else
        hudFrame.pin:Hide()
    end
end

function SC:UpdateHUDVisibility()
    local db = EnsureSCDB()
    local hf = EnsureHUDFrame()
    if db.hudEnabled then hf:Show(); SC:UpdateHUDTick()
    else hf:Hide(); if hf.pin then hf.pin:Hide() end end
end

function SC:UpdateParagonProgress(lvl, xp, nxt, mx, bp)
    lvl = tonumber(lvl) or 0
    xp = tonumber(xp) or 0
    nxt = tonumber(nxt) or 0
    if lvl <= 0 and xp <= 0 and nxt <= 0 then return end
    local now = (type(GetTime) == "function" and GetTime()) or 0
    local nk = SC.neck
    if (nk.sessionStart or 0) == 0 then
        nk.sessionStart = now > 0 and now or 1
        nk.prevAbs = xp
    else
        local prevLvl = nk.level or 0
        local prevAbs = nk.prevAbs or xp
        if lvl > prevLvl then
            local prevRem = math_max(0, (nk.nextXP or 0) - prevAbs)
            local extraFull = (lvl - prevLvl > 1 and nxt > 0) and ((lvl - prevLvl - 1) * nxt) or 0
            nk.gainedXP = (nk.gainedXP or 0) + prevRem + extraFull + xp
        else
            local delta = xp - prevAbs
            if delta > 0 then
                nk.gainedXP = (nk.gainedXP or 0) + delta
            end
        end
        nk.prevAbs = xp
    end
    nk.level = lvl
    nk.xp = xp
    nk.nextXP = nxt
    if mx ~= nil then nk.maxLvl = mx end
    if bp ~= nil then nk.bonusPct = bp end
    local hrs = math_max(1 / 3600, (now - (nk.sessionStart or now)) / 3600)
    nk.ratePerHr = (nk.gainedXP or 0) / hrs
    nk.etaSec = (nk.ratePerHr > 0 and nxt > xp) and ((nxt - xp) / (nk.ratePerHr / 3600)) or 0
end

function SC:_RestorePendingMerchantPepe(db)
    local ck = db and db._charKey
    local pend = (db and type(db.pendingMerchRestoreByChar) == "table" and ck) and db.pendingMerchRestoreByChar[ck] or nil
    local swapMask = (SC.pepe.lastMerchSwap ~= nil) and SC.pepe.lastMerchSwap or (type(pend) == "table" and pend.mask or nil)
    if swapMask == nil then return false end
    local wasOff
    if SC.pepe.lastMerchSwap ~= nil then
        wasOff = SC.pepe.lastMerchWasOff and true or false
    elseif type(pend) == "table" then
        wasOff = pend.wasOff and true or false
    else
        wasOff = false
    end
    if TTP.IsInCombat() then
        return false
    end
    if SC.pepe.merchantOpen then
        return false
    end
    local mf = rawget(_G, "MerchantFrame")
    if type(mf) == "table" and type(mf.IsShown) == "function" and mf:IsShown() then
        return false
    end
    SC:SyncPepeFromGlobal()
    if (SC.pepe.mask or 0) == 0 then
        return false
    end
    local prev = SC:SanitizePepeMask(swapMask)
    SC.pepe.lastMerchSwap = nil
    SC.pepe.lastMerchWasOff = nil
    if db and type(db.pendingMerchRestoreByChar) == "table" and ck then
        db.pendingMerchRestoreByChar[ck] = nil
    end
    if db then db.pendingMerchRestore = nil end
    SC:SendPepeQueued("perks:" .. tostring(prev))
    SC.pepe.sel = prev
    if wasOff then
        SC:SendPepeQueued("off")
        SC.pepe.cur = 0
    end
    return true
end

---------------------------------------------------------------------------
-- 6. Event Listener (CHAT_MSG_ADDON + Combat Metrics + Auto-Pepe Merchant)
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_DIFFICULTY_CHANGED")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("PLAYER_FOCUS_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "PLAYER_LOGIN" then
        local db = EnsureSCDB()
        SC.pepe.merchantOpen = false
        if type(GetDungeonDifficulty) == "function" then
            SC.dung.mythic = (GetDungeonDifficulty() == 3)
        end
        SC:RequestAllStates()
        SC:UpdateHUDVisibility()
        SC:RefreshQNCHighlight()
        SC:_RestorePendingMerchantPepe(db)
    elseif event == "PLAYER_ENTERING_WORLD" then
        SC.pepe.merchantOpen = false
        if type(GetDungeonDifficulty) == "function" then
            SC.dung.mythic = (GetDungeonDifficulty() == 3)
        end
        if SC.hud and SC.hud.pin then
            local curMap = (type(GetCurrentMapAreaID) == "function") and GetCurrentMapAreaID() or nil
            local curInst = (type(IsInInstance) == "function") and select(2, IsInInstance()) or nil
            local curInstName = (type(GetInstanceInfo) == "function") and select(1, GetInstanceInfo()) or nil
            local curZone = (type(GetRealZoneText) == "function") and GetRealZoneText() or nil
            if SC.hud.pin.instType ~= curInst
               or (curInstName and SC.hud.pin.instName and curInstName ~= SC.hud.pin.instName)
               or (curZone and SC.hud.pin.zoneText and curZone ~= SC.hud.pin.zoneText)
               or (curMap ~= nil and SC.hud.pin.mapId ~= nil and curMap ~= SC.hud.pin.mapId) then
                SC:ClearCustomPin()
            end
        end
    elseif event == "PLAYER_DIFFICULTY_CHANGED" then
        if type(GetDungeonDifficulty) == "function" then
            SC.dung.mythic = (GetDungeonDifficulty() == 3)
            NotifyUI()
        end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
        SC:RefreshQNCHighlight()
        if hudFrame and hudFrame:IsShown() then SC:UpdateHUDTick() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        SC.mtr = { active = true, startAt = GetTime(), totalDmg = 0, peakHit = 0, dps = 0, lastHitAt = GetTime(), lastUiAt = 0, combatEndAt = 0 }
        NotifyUI()
    elseif event == "PLAYER_REGEN_ENABLED" then
        SC.mtr.active = false
        SC.mtr.combatEndAt = GetTime()
        local db = EnsureSCDB()
        SC:_RestorePendingMerchantPepe(db)
        NotifyUI()
    elseif event == "MERCHANT_SHOW" then
        local db = EnsureSCDB()
        SC.pepe.merchantOpen = true
        SC:SyncPepeFromGlobal()
        if db.autoPepeMerchant and not TTP.IsInCombat() and (SC.pepe.mask or 0) > 0 then
            local ck = db._charKey
            local existPend = (type(db.pendingMerchRestoreByChar) == "table" and ck) and db.pendingMerchRestoreByChar[ck] or nil
            if SC.pepe.lastMerchSwap == nil then
                if type(existPend) == "table" and existPend.mask ~= nil then
                    SC.pepe.lastMerchSwap = existPend.mask
                    SC.pepe.lastMerchWasOff = existPend.wasOff and true or false
                else
                    SC.pepe.lastMerchSwap = SC.pepe.sel
                    SC.pepe.lastMerchWasOff = ((SC.pepe.cur or 0) == 0)
                    if type(db.pendingMerchRestoreByChar) == "table" and ck then
                        db.pendingMerchRestoreByChar[ck] = { mask = SC.pepe.sel, wasOff = SC.pepe.lastMerchWasOff }
                    end
                end
            end
            SC:ApplyPepePreset("merchant")
        end
    elseif event == "MERCHANT_CLOSED" then
        SC.pepe.merchantOpen = false
        local db = EnsureSCDB()
        SC:_RestorePendingMerchantPepe(db)
    elseif event == "CHAT_MSG_ADDON" and type(a1) == "string" then
        if a1 == "ASMSG_PRIMEMTR" then
            local sg, _, amtStr = strsplit("\t", tostring(a2 or ""))
            local amt = tonumber(amtStr)
            local myGuid = type(UnitGUID) == "function" and UnitGUID("player")
            if sg and amt and amt > 0 and myGuid and NormGuidHex(sg) == NormGuidHex(myGuid) then
                local now = GetTime()
                local withinGrace = (not SC.mtr.active) and (SC.mtr.combatEndAt or 0) > 0 and (now - SC.mtr.combatEndAt) <= 3.0 and (SC.mtr.totalDmg or 0) > 0
                if (not SC.mtr.active and not withinGrace) or (now - (SC.mtr.lastHitAt or 0)) > 15 then
                    SC.mtr.active = true
                    SC.mtr.startAt = now
                    SC.mtr.totalDmg = 0
                    SC.mtr.peakHit = 0
                    SC.mtr.combatEndAt = 0
                end
                SC.mtr.totalDmg = SC.mtr.totalDmg + amt
                if amt > SC.mtr.peakHit then SC.mtr.peakHit = amt end
                SC.mtr.lastHitAt = now
                local dur = math_max(1, now - SC.mtr.startAt)
                SC.mtr.dps = SC.mtr.totalDmg / dur
                if (now - (SC.mtr.lastUiAt or 0)) >= 0.25 then
                    SC.mtr.lastUiAt = now
                    NotifyUI()
                end
            end
            return
        end

        if not IsServerAddonMsg(a3, a4) then return end
        local msg = tostring(a2 or "")
        if a1 == "ASMSG_TALORIAN_STATE" then
            local m, au = msg:match("^(%-?%d+)%s+(%d+)")
            SC.tal.mask = tonumber(m) or tonumber(msg) or 0
            if au then SC.tal.auto = (au == "1") end
            SC.tal.loaded = true
            NotifyUI()
        elseif a1 == "ASMSG_TALORIAN_FAV" then
            SC.tal.fav = {}
            for nm in msg:gmatch("[^\t]+") do SC.tal.fav[nm] = true end
            NotifyUI()
        elseif a1 == "ASMSG_PRIMERET" then
            local f = { strsplit("\t", msg) }
            for k = 0, 3 do
                if tonumber(f[k + 1]) then SC.ret.slots[k] = tonumber(f[k + 1]) end
            end
            if f[5] ~= nil then SC.ret.resummon = (f[5] == "1") end
            SC.ret.near = SC.ret.near or {}
            local prevNearTal = SC.ret.near[2]
            for k = 0, 3 do
                if f[6 + k] ~= nil then SC.ret.near[k] = (f[6 + k] == "1") end
            end
            SC.ret.hasNear = (f[8] ~= nil)
            if f[10] ~= nil then SC.ret.knownTal = (f[10] == "1") end
            if f[11] ~= nil then SC.ret.knownKl = (f[11] == "1") end
            SC.ret.loaded = true
            if prevNearTal ~= SC.ret.near[2] then
                UpdateAllSecureButtonsMacro()
                if SC.ret.near[2] then CheckAndMarkTalorian(false) end
                local ap = rawget(_G, "AttuneParser")
                if ap and ap.Fire then ap:Fire("TALORIAN_BRIDGE_UPDATED") end
            end
            NotifyUI()
        elseif a1 == "ASMSG_GOLDVAULT" then
            local kind, val = strsplit("\t", msg)
            if kind == "BAL" then
                SC.gv.balance = tonumber(val) or 0
                SC.gv.lastErr = ""
            elseif kind == "ERR" then
                SC.gv.lastErr = tostring(val or "ошибка")
                SetStatus("Сейф золота (ошибка): " .. SC.gv.lastErr)
            end
            NotifyUI()
        elseif a1 == "ASMSG_PEPE_STATE" or a1 == "ASMSG_PEPE_OPEN" then
            local c, m, s, n = msg:match("^(%d+)%s+(%d+)%s*(%d*)%s*(%d*)")
            if c then
                SC.pepe.cur = tonumber(c) or 0
                SC.pepe.mask = tonumber(m) or 0
                SC.pepe.sel = tonumber(s) or 0
                SC.pepe.slots = tonumber(n) or math_min(5, CountBits(SC.pepe.mask))
                if SC.pepe.cur > 0 then SC.pepe.prevSkin = SC.pepe.cur end
                SC.pepe.loaded = true
                SC:_RestorePendingMerchantPepe(EnsureSCDB())
                NotifyUI()
            end
        elseif a1 == "ASMSG_DUNGEON_LEVEL_INFO_RESPONSE" then
            local lv = tonumber(msg)
            if lv then SC.dung.tier = lv; NotifyUI() end
        elseif a1 == "ASMSG_AOE_LOOT_TOGGLE" then
            if msg == "1" or msg == "0" then SC.dung.aoeLoot = (msg == "1"); NotifyUI() end
        elseif a1 == "ASMSG_MPLUS_EPIC_OFF" then
            SC.dung.mythic = false
            NotifyUI()
        elseif a1 == "ASMSG_COMPNAME" then
            local st, entryStr, newNm = strsplit("\t", msg)
            if st == "OK" and tonumber(entryStr) == 500031 then
                TalorianTP_DB = TalorianTP_DB or {}
                local cleaned = (type(newNm) == "string") and newNm:gsub("^%s+", ""):gsub("%s+$", "") or ""
                TalorianTP_DB.customTalorianName = (cleaned ~= "" and cleaned ~= "Талориан") and cleaned or nil
                if type(UpdateAllSecureButtonsMacro) == "function" then
                    UpdateAllSecureButtonsMacro()
                end
            end
        elseif a1 == "ASMSG_PARAGON_DATA_RESPONSE" or a1 == "ASMSG_PARAGON_XP" or a1 == "ASMSG_NECK_INFO" then
            local lvl, xp, nxt, mx, bp
            local function markParagonHT()
                mx = 1000
                bp = 0
                if not SC.neck.isParagonHT then
                    SC.neck.sessionStart = 0
                    SC.neck.gainedXP = 0
                    SC.neck.prevAbs = nil
                    SC.neck.ratePerHr = 0
                    SC.neck.etaSec = 0
                end
                SC.neck.isParagonHT = true
            end
            if a1 == "ASMSG_PARAGON_DATA_RESPONSE" then
                local kv = {}
                for k, v in msg:gmatch("([^:;]+):([^;]*)") do kv[k] = v end
                if kv.level == nil then return end
                lvl = tonumber(kv.level) or 0
                xp = tonumber(kv.experience) or 0
                nxt = tonumber(kv.expMax) or 0
                markParagonHT()
            elseif a1 == "ASMSG_PARAGON_XP" then
                local e, r, lv = strsplit("\t", msg)
                lvl = tonumber(lv) or 0
                xp = tonumber(e) or 0
                nxt = tonumber(r) or 0
                markParagonHT()
            else
                local sd = rawget(_G, "serverData")
                if SC.neck.isParagonHT or (type(sd) == "table" and (tonumber(sd.level) or 0) > 0) then
                    return
                end
                local l, x, nx, mxx, bpp = strsplit(":", msg)
                lvl = tonumber(l) or 0; xp = tonumber(x) or 0; nxt = tonumber(nx) or 0
                mx = tonumber(mxx) or 1000; bp = tonumber(bpp) or 0
                if lvl <= 0 and xp <= 0 and nxt <= 0 then return end
            end
            SC:UpdateParagonProgress(lvl, xp, nxt, mx, bp)
            NotifyUI()
        end
    end
end)

---------------------------------------------------------------------------
-- 7. Tab 5 UI Builder ("Сервер и Билды") inside TalorianTP
---------------------------------------------------------------------------
function TTP.BuildServerCtrlPanel(parent, mainF)
    local PS = TTP.Skin
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints()
    panel:Hide()
    SC.panel = panel

    local colW, colH, gap = 282, 386, 9
    local cols = {}
    for i = 1, 3 do
        local c = CreateFrame("Frame", nil, panel)
        c:SetSize(colW, colH)
        c:SetPoint("TOPLEFT", panel, "TOPLEFT", (i - 1) * (colW + gap), -2)
        c:SetBackdrop(PS.BD_SOLID_1)
        c:SetBackdropColor(0.025, 0.030, 0.042, 0.36)
        c:SetBackdropBorderColor(0.45, 0.42, 0.34, 0.09)
        cols[i] = c
    end
    local c1, c2, c3 = cols[1], cols[2], cols[3]

    local function AddColDiv(c, y)
        local d = c:CreateTexture(nil, "ARTWORK")
        d:SetTexture("Interface\\Buttons\\WHITE8X8")
        d:SetVertexColor(0.68, 0.56, 0.28, 0.14)
        d:SetHeight(1)
        d:SetPoint("TOPLEFT", c, "TOPLEFT", 10, y)
        d:SetPoint("TOPRIGHT", c, "TOPRIGHT", -10, y)
        return d
    end
    AddColDiv(c1, -208)
    AddColDiv(c1, -298)
    AddColDiv(c2, -156)
    AddColDiv(c2, -252)
    AddColDiv(c3, -208)

    local srvEmptyTxt = PS.MakeText(panel, "R", 12)
    if srvEmptyTxt.SetSpacing then srvEmptyTxt:SetSpacing(3) end
    srvEmptyTxt:SetPoint("CENTER", panel, "CENTER", 0, 10)
    srvEmptyTxt:SetText("|cff94a3b8Все блоки вкладки «Спутники и Наборы» скрыты.\nВключить их можно в Настройках или командой /ttp blocks.|r")
    srvEmptyTxt:Hide()

    function panel:RefreshLayout()
        local vis = {}
        local keys = { "srvCol1", "srvCol2", "srvCol3" }
        for i = 1, 3 do
            local on = (type(TalorianTP.IsBlockEnabled) ~= "function") or TalorianTP:IsBlockEnabled(keys[i])
            if on then
                vis[#vis + 1] = cols[i]
                cols[i]:Show()
            else
                cols[i]:Hide()
            end
        end
        if #vis == 0 then
            srvEmptyTxt:Show()
            return
        end
        srvEmptyTxt:Hide()
        local totalW = #vis * colW + (#vis - 1) * gap
        local startX = math.max(0, math.floor((864 - totalW) / 2))
        for idx, c in ipairs(vis) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", panel, "TOPLEFT", startX + (idx - 1) * (colW + gap), -2)
        end
    end

    local function MakeBtn(p, x, y, w, h, label, kind, onClick, tipTitle, tipBody)
        local b = CreateFrame("Button", nil, p)
        b:SetSize(w, h)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
        PS.StyleBtn(b, kind or "dark")
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER", 0, 0)
        fs:SetText(label)
        PS.ApplyFont(fs, "B", math.min(12.5, math.max(10.5, math.floor((h or 20) * 0.54))))
        b.txt = fs
        if onClick then b:SetScript("OnClick", onClick) end
        if tipTitle then
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(tipTitle, 1, 0.82, 0)
                if tipBody then GameTooltip:AddLine(tipBody, 0.9, 0.9, 0.9, true) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end

    -- ==== COLUMN 1: Talorian buffs + Retinue + Gold Vault ====
    local h1 = PS.MakeText(c1, "H", 13.5, "GameFontNormal")
    h1:SetPoint("TOPLEFT", 10, -8)
    h1:SetText("|cffffd200Баффы помощника|r")

    local buffBtns = {}
    for i, bf in ipairs(TAL_BUFFS) do
        local col = (i - 1) % 2
        local row = math_floor((i - 1) / 2)
        local b = MakeBtn(c1, 8 + col * 135, -28 - row * 22, 131, 20, bf.label, "dark", function()
            SC:ToggleTalBuffBit(bf.bit, bf.pal)
        end, "Бафф Талориана: " .. bf.label, "Клик: включить или выключить этот бафф в наборе автобаффа помощника.")
        buffBtns[i] = { btn = b, info = bf }
    end

    local talAutoBtn = MakeBtn(c1, 8, -162, 131, 20, "Автобафф: ?", "dark", function()
        SC:SetTalAuto(not SC.tal.auto)
    end, "Автоматический бафф", "Талориан сам накладывает отмеченные выше баффы после телепорта или призыва.")
    MakeBtn(c1, 143, -162, 131, 20, "Баффнуть сейчас", "green", function()
        SC:CastTalBuffNow()
    end, "Баффнуть немедленно", "Сразу применяет выбранные баффы помощника к вашему персонажу.")

    local favBtn = MakeBtn(c1, 8, -185, 266, 20, "В избр.: ?", "dark", function()
        local cur = TalorianTP_DB and TalorianTP_DB.targetRaid
        if cur then SC:ToggleTalFav(cur) end
    end, "Избранный телепорт", "Добавить или убрать текущую выбранную цель из быстрого списка Талориана.")

    local retHdr = PS.MakeText(c1, "H", 13.5, "GameFontNormal")
    retHdr:SetPoint("TOPLEFT", 10, -214)
    retHdr:SetText("|cffffd200Дополнительные спутники|r")

    local retBtns = {}
    for i, rk in ipairs(RET_KINDS) do
        local col = (i - 1) % 2
        local row = math_floor((i - 1) / 2)
        local isSummonable = (rk.kind == 2 or rk.kind == 3)
        local tipTxt = isSummonable
            and "ЛКМ: выбрать сторону, с которой следует спутник.\nПКМ: призвать или убрать спутника.\nЗелёный цвет кнопки: спутник сейчас рядом."
            or "ЛКМ: выбрать сторону, с которой следует спутник.\nЗелёный цвет кнопки: спутник сейчас рядом."
        local b = MakeBtn(c1, 8 + col * 135, -232 - row * 22, 131, 20, rk.label .. ": ?", "dark", function(_, mouseBtn)
            if mouseBtn == "RightButton" and isSummonable and TTP.ToggleRetinueCompanion then
                local ok, errMsg = TTP.ToggleRetinueCompanion(rk.kind)
                if not ok and errMsg then SetStatus("|cffff8040" .. errMsg .. "|r")
                elseif ok then SetStatus(rk.label .. ": отправлен запрос призыва/отзыва.") end
                return
            end
            SC:CycleRetinueSlot(rk.kind)
        end, "Спутник: " .. rk.label, tipTxt)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        retBtns[rk.kind] = { btn = b, label = rk.label }
    end
    local retAutoBtn = MakeBtn(c1, 8, -276, 184, 20, "Автопризыв: ?", "dark", function()
        SC:ToggleRetResummon()
    end, "Автоматический призыв", "Включает серверный автовозврат Талориана и Кладбоши при смене локации, а также безопасный автопризыв в TalorianTP (с проверкой КД и без спама).")
    MakeBtn(c1, 196, -276, 78, 20, "Сброс", "dark", function() SC:ResetRetinue() end,
        "Сбросить свиту", "Убирает всех дополнительных спутников в стандартное состояние.")

    local gvHdr = PS.MakeText(c1, "H", 13.5, "GameFontNormal")
    gvHdr:SetPoint("TOPLEFT", 10, -304)
    gvHdr:SetText("|cffffd200Личный сейф золота|r")

    local gvBalTxt = PS.MakeText(c1, "R", 11.5)
    gvBalTxt:SetPoint("TOPLEFT", 10, -322)
    gvBalTxt:SetSize(262, 16)
    gvBalTxt:SetJustifyH("LEFT")

    MakeBtn(c1, 8, -340, 84, 20, "+1000 зол.", "dark", function() SC:GoldVaultTransfer("dep", 1000 * 10000) end,
        "Пополнить сейф", "Перевести 1 000 золотых из сумок в личный сейф.")
    MakeBtn(c1, 96, -340, 96, 20, "Сверх 5000", "green", function() SC:GoldVaultTransfer("dep_excess", 0) end,
        "Сдать излишек", "Оставить в сумках ровно 5 000 золотых, остальное перевести в сейф.")
    MakeBtn(c1, 196, -340, 78, 20, "-1000 зол.", "dark", function() SC:GoldVaultTransfer("wd", 1000 * 10000) end,
        "Снять из сейфа", "Забрать 1 000 золотых из сейфа в сумки.")

    MakeBtn(c1, 8, -362, 266, 18, "Обновить баланс и спутников", "dark", function() SC:RequestAllStates() end,
        "Синхронизация с сервером", "Запрашивает у сервера актуальные баффы, баланс сейфа, бонусы Пепе и выбранную сложность.")

    -- ==== COLUMN 2: Talisman Presets + Dungeon/Loot + Metrics ====
    local h2 = PS.MakeText(c2, "H", 13.5, "GameFontNormal")
    h2:SetPoint("TOPLEFT", 10, -8)
    h2:SetText("|cffffd200Талисман на голову и бонусы|r")

    local pepeInfo = PS.MakeText(c2, "R", 11.5)
    if pepeInfo.SetSpacing then pepeInfo:SetSpacing(2) end
    pepeInfo:SetPoint("TOPLEFT", 10, -26)
    pepeInfo:SetSize(262, 32)
    pepeInfo:SetJustifyH("LEFT")
    pepeInfo:SetJustifyV("TOP")

    local pepeToggleBtn = MakeBtn(c2, 8, -60, 131, 20, "Талисман: ?", "dark", function() SC:TogglePepeSummon() end,
        "Талисман (Пепе)", "Надеть или снять спутника с головы.")
    local pepeMerchBtn = MakeBtn(c2, 143, -60, 131, 20, "У торговца: ?", "dark", function()
        local db = EnsureSCDB()
        db.autoPepeMerchant = not db.autoPepeMerchant
        NotifyUI()
    end, "Режим у торговца", "При открытии торговца временно переключает бонусы на «Торг и Ремонт» (-5% цен и -50% ремонта), а после закрытия возвращает прежние.")

    MakeBtn(c2, 8, -84, 174, 20, "Набор: Путь и Фарм", "green", function() SC:ApplyPepePreset("travel") end,
        "Набор «Путь и Фарм»", "Применяет сохраненный профиль бонусов талисмана для передвижения, добычи и зачистки.")
    MakeBtn(c2, 186, -84, 88, 20, "Сохранить", "dark", function() SC:SavePepePreset("travel") end,
        "Сохранить «Путь и Фарм»", "Запоминает текущие выбранные бонусы Пепе в профиль «Путь и Фарм».")

    MakeBtn(c2, 8, -108, 174, 20, "Набор: Торг и Ремонт", "green", function() SC:ApplyPepePreset("merchant") end,
        "Набор «Торг и Ремонт»", "Применяет профиль бонусов талисмана со скидками у торговца и на починку.")
    MakeBtn(c2, 186, -108, 88, 20, "Сохранить", "dark", function() SC:SavePepePreset("merchant") end,
        "Сохранить «Торг и Ремонт»", "Запоминает текущие выбранные бонусы Пепе в профиль «Торг и Ремонт».")

    MakeBtn(c2, 8, -132, 174, 20, "Набор: Свой #3", "dark", function() SC:ApplyPepePreset("custom") end,
        "Собственный набор #3", "Применяет ваш пользовательский профиль бонусов талисмана #3.")
    MakeBtn(c2, 186, -132, 88, 20, "Сохранить", "dark", function() SC:SavePepePreset("custom") end,
        "Сохранить «Свой #3»", "Запоминает текущие выбранные бонусы Пепе в слот #3.")

    local dngHdr = PS.MakeText(c2, "H", 13.5, "GameFontNormal")
    dngHdr:SetPoint("TOPLEFT", 10, -162)
    dngHdr:SetText("|cffffd200Сложность подземелий и автолут|r")

    local tierNames = { "Необычная", "Эпическая", "Легендарная", "Титаническая" }
    local tierRgb = {
        { 0.25, 1.00, 0.35 },
        { 0.73, 0.47, 0.91 },
        { 1.00, 0.55, 0.15 },
        { 0.18, 0.90, 0.84 },
    }
    local tierTips = {
        {
            "|cff1eff001: Необычная сложность|r",
            "Вы: урон -20%, получаемое исцеление -15%, |cff40ff40опыт +30%|r\nПротивники: здоровье x1.48, удар >= 18% (боссы 36%), крит +20% (боссы +24%).",
        },
        {
            "|cffbb79e82: Эпическая сложность|r",
            "Вы: урон -40%, укл/пар/блок -15, броня -15%, хил -30%, |cff40ff40опыт +60%|r\nПротивники: здоровье x2.18, удар >= 60% (боссы 120%), крит +33% (боссы +40%).",
        },
        {
            "|cffff80003: Легендарная сложность|r",
            "Вы: урон -60%, укл/пар/блок -40, броня -45%, хил -50%, |cff40ff40опыт +120%|r\nПротивники: здоровье x2.96, удар >= 90% (боссы 180%), крит +42% (боссы +50%).",
        },
        {
            "|cff00ffcc4: Титаническая сложность|r",
            "Вы: урон -75%, укл/пар/блок -75, броня -65%, хил -80%, |cff40ff40опыт +200%|r\nПротивники: здоровье x3.80, удар >= 118% (боссы 236%), крит +48% (боссы +57.6%).",
        },
    }
    local tierBtns = {}
    for lv = 1, 4 do
        local col = (lv - 1) % 2
        local row = math_floor((lv - 1) / 2)
        local tc = tierRgb[lv]
        local b = MakeBtn(c2, 8 + col * 135, -180 - row * 22, 131, 20, lv .. ": " .. tierNames[lv], "dark", function()
            SC:SetDungeonTier(lv)
        end, tierTips[lv][1], tierTips[lv][2])
        if b.txt and tc then
            b.txt:SetTextColor(tc[1], tc[2], tc[3], 1)
        end
        local chk = b:CreateTexture(nil, "OVERLAY")
        chk:SetSize(13, 13)
        chk:SetPoint("LEFT", b, "LEFT", 5, 0)
        chk:SetTexture(PS.PrimeTex("ic_check_s", "Interface\\Buttons\\UI-CheckBox-Check"))
        chk:Hide()
        b.chk = chk
        tierBtns[lv] = b
    end
    local mythicBtn = MakeBtn(c2, 8, -226, 131, 20, "Эпохальный: ?", "dark", function() SC:ToggleMythic() end,
        "Эпохальный режим", "Включает сложность подземелья для запуска ключей Mythic+ (вне группы и вне боя).")
    local aoeBtn = MakeBtn(c2, 143, -226, 131, 20, "Автосбор: ?", "dark", function() SC:ToggleAoELoot() end,
        "Автосбор добычи (AoE Loot)", "Включает или выключает автоматический сбор добычи со всех ближайших врагов.")

    local mtrHdr = PS.MakeText(c2, "H", 13.5, "GameFontNormal")
    mtrHdr:SetPoint("TOPLEFT", 10, -258)
    mtrHdr:SetText("|cffffd200Счетчик урона и прогресс уровня|r")

    local mtrTxt = PS.MakeText(c2, "R", 11.5)
    if mtrTxt.SetSpacing then mtrTxt:SetSpacing(3) end
    mtrTxt:SetPoint("TOPLEFT", 10, -278)
    mtrTxt:SetSize(262, 96)
    mtrTxt:SetJustifyH("LEFT")
    mtrTxt:SetJustifyV("TOP")

    -- ==== COLUMN 3: Build Presets + 3D HUD ====
    local h3 = PS.MakeText(c3, "H", 13.5, "GameFontNormal")
    h3:SetPoint("TOPLEFT", 10, -8)
    h3:SetText("|cffffd200Пресеты талантов и ковки|r")

    local buildRows = {}
    for idx = 1, 3 do
        local yBase = -30 - (idx - 1) * 58
        local lbl = PS.MakeText(c3, "R", 11.5)
        if lbl.SetSpacing then lbl:SetSpacing(2) end
        lbl.idx = idx
        lbl:SetPoint("TOPLEFT", 10, yBase)
        lbl:SetSize(262, 26)
        lbl:SetJustifyH("LEFT")
        lbl:SetJustifyV("TOP")

        local appBtn = MakeBtn(c3, 8, yBase - 28, 131, 22, "Применить #" .. idx, "green", function() SC:ApplyBuildPreset(idx) end,
            "Применить набор #" .. idx, "Переключает сохраненную ветку талантов, активирует соответствующие таланты и распределяет очки ковки.")
        local savBtn = MakeBtn(c3, 143, yBase - 28, 131, 22, "Сохранить #" .. idx, "dark", function() SC:CaptureBuildPreset(idx) end,
            "Сохранить в слот #" .. idx, "Запоминает вашу текущую специализацию, выбранные таланты и распределение ковки.")
        buildRows[idx] = { lbl = lbl, app = appBtn, sav = savBtn }
    end

    local hudHdr = PS.MakeText(c3, "H", 13.5, "GameFontNormal")
    hudHdr:SetPoint("TOPLEFT", 10, -214)
    hudHdr:SetText("|cffffd200Указатель цели и подсветка|r")

    local hudToggleBtn = MakeBtn(c3, 8, -234, 266, 22, "Стрелка к цели: ?", "dark", function()
        local db = EnsureSCDB()
        db.hudEnabled = not db.hudEnabled
        SC:UpdateHUDVisibility()
        NotifyUI()
    end, "3D-стрелка к цели", "Показывает на экране стрелку в сторону вашей текущей цели, фокуса или поставленной метки.")
    local qncToggleBtn = MakeBtn(c3, 8, -260, 266, 22, "Подсветка цели и фокуса: ?", "dark", function()
        local db = EnsureSCDB()
        db.qncEnabled = not db.qncEnabled
        SC:RefreshQNCHighlight()
        NotifyUI()
    end, "Подсветка цели и фокуса", "Выделяет выбранную цель и фокус на земле и мини-радаре, чтобы не терять их в бою и в инстах.")
    MakeBtn(c3, 8, -286, 131, 20, "Поставить метку", "dark", function() SC:SetCustomPinHere() end,
        "Метка на текущей точке", "Запоминает ваши текущие координаты и направляет к ним 3D-стрелку.")
    MakeBtn(c3, 143, -286, 131, 20, "Снять метку", "dark", function() SC:ClearCustomPin() end,
        "Убрать метку", "Очищает установленную метку на карте.")

    local scStatusTxt = PS.MakeText(c3, "R", 11.5)
    if scStatusTxt.SetSpacing then scStatusTxt:SetSpacing(2) end
    scStatusTxt:SetPoint("TOPLEFT", 10, -314)
    scStatusTxt:SetSize(262, 62)
    scStatusTxt:SetJustifyH("LEFT")
    scStatusTxt:SetJustifyV("TOP")

    function panel:Refresh()
        if self.RefreshLayout then self:RefreshLayout() end
        local db = EnsureSCDB()
        SC:SyncPepeFromGlobal()

        for _, row in ipairs(buffBtns) do
            local on = HasBit(SC.tal.mask, row.info.bit)
            PS.PaintBtn(row.btn, on and "green" or "dark")
        end
        PS.PaintBtn(talAutoBtn, SC.tal.auto and "green" or "dark")
        talAutoBtn.txt:SetText("Автобафф: " .. (SC.tal.auto and "ВКЛ" or "ВЫКЛ"))

        local curDest = (TalorianTP_DB and TalorianTP_DB.targetRaid) or "Цитадель Ледяной Короны"
        local isFav = SC.tal.fav[curDest] == true
        PS.PaintBtn(favBtn, isFav and "gold" or "dark")
        favBtn.txt:SetText((isFav and "Убрать из избр.: " or "В избр.: ") .. Utf8CropChars(curDest, 22))

        for k, entry in pairs(retBtns) do
            local sIdx = SC.ret.slots[k] or 0
            local isNear = SC.ret.near and SC.ret.near[k] == true
            PS.PaintBtn(entry.btn, isNear and "green" or "dark")
            entry.btn.txt:SetText(entry.label .. ": " .. (RET_SLOTS[sIdx] or "?"))
        end
        PS.PaintBtn(retAutoBtn, SC.ret.resummon and "green" or "dark")
        retAutoBtn.txt:SetText("Автопризыв: " .. (SC.ret.resummon and "ВКЛ" or "ВЫКЛ"))

        local balStr = (SC.gv.balance ~= nil) and FormatGold(SC.gv.balance) or "|cff94a3b8? (подойдите к банку)|r"
        gvBalTxt:SetText("В сейфе: |cffffd200" .. balStr .. "|r")

        local pActCnt = CountBits(SC.pepe.sel)
        local pNames = {}
        for i = 1, 21 do
            if HasBit(SC.pepe.sel, i - 1) then pNames[#pNames + 1] = ResolvePepePerkName(i) end
        end
        pepeInfo:SetText(string.format("%s | Бонусов: |cff40ff40%d/%d|r\n%s",
            ResolvePepeSkinName(SC.pepe.cur),
            pActCnt, SC.pepe.slots or 0,
            (#pNames > 0) and Utf8CropChars(table.concat(pNames, ", "), 46) or "|cff94a3b8Нет активных бонусов|r"))
        PS.PaintBtn(pepeToggleBtn, (SC.pepe.cur > 0) and "green" or "dark")
        pepeToggleBtn.txt:SetText("Талисман: " .. ((SC.pepe.cur > 0) and "ВКЛ" or "ВЫКЛ"))
        PS.PaintBtn(pepeMerchBtn, db.autoPepeMerchant and "green" or "dark")
        pepeMerchBtn.txt:SetText("У торговца: " .. (db.autoPepeMerchant and "ВКЛ" or "ВЫКЛ"))

        for lv = 1, 4 do
            local on = (SC.dung.tier == lv)
            PS.PaintBtn(tierBtns[lv], on and "gold" or "dark")
            if tierBtns[lv].chk then
                if on then tierBtns[lv].chk:Show() else tierBtns[lv].chk:Hide() end
            end
        end
        PS.PaintBtn(mythicBtn, SC.dung.mythic and "green" or "dark")
        mythicBtn.txt:SetText("Эпохальный: " .. (SC.dung.mythic and "ВКЛ" or "ВЫКЛ"))
        local aoeOn
        if SC.dung.aoeLoot ~= nil then
            aoeOn = SC.dung.aoeLoot
        else
            aoeOn = (type(GetCVar) == "function" and GetCVar("aoeLootEnabled") == "1") or false
        end
        PS.PaintBtn(aoeBtn, aoeOn and "green" or "dark")
        aoeBtn.txt:SetText("Автосбор: " .. (aoeOn and "ВКЛ" or "ВЫКЛ"))

        local mtr = SC.mtr
        local nk = SC.neck
        local sd = rawget(_G, "serverData")
        if type(sd) == "table" and ((tonumber(sd.level) or 0) > 0 or (tonumber(sd.expMax) or 0) > 0) then
            local sl, sx, sn = tonumber(sd.level) or 0, tonumber(sd.experience) or 0, tonumber(sd.expMax) or 0
            if (nk.sessionStart or 0) == 0 or sl > (nk.level or 0) or (sl == (nk.level or 0) and sx > (nk.xp or 0)) then
                SC:UpdateParagonProgress(sl, sx, sn)
            end
        end
        mtrTxt:SetText(string.format(
            "Общий урон: |cffffffff%s|r | Пик: |cffff8040%s|r\nУрон в сек (DPS): |cff40ff40%s/с|r\nДоп. уровень: |cffffd200%d|r (%s / %s)\nСкорость прокачки: |cff38bdf8%s XP/ч|r%s",
            FormatShortNum(mtr.totalDmg), FormatShortNum(mtr.peakHit), FormatShortNum(mtr.dps),
            nk.level, FormatShortNum(nk.xp), FormatShortNum(nk.nextXP),
            FormatShortNum(nk.ratePerHr), (nk.bonusPct > 0) and (" (+" .. nk.bonusPct .. "%)") or ""
        ))

        for idx = 1, 3 do
            local p = db.buildPresets[idx]
            local row = buildRows[idx]
            if p then
                row.lbl:SetText(string.format("|cff40ff40%s|r\nСпек #%d | Таланты: %d шт. | Ковка: %d + %d",
                    tostring(p.name or ("Набор #" .. idx)), p.specGroup or 1, #(p.pearkSetIds or {}), p.sfV2 or 0, p.sfV4 or 0))
                PS.PaintBtn(row.app, "green")
            else
                row.lbl:SetText("|cff94a3b8Слот #" .. idx .. " пуст (нажмите «Сохранить #" .. idx .. "»)|r")
                PS.PaintBtn(row.app, "gray")
            end
        end

        PS.PaintBtn(hudToggleBtn, db.hudEnabled and "green" or "dark")
        hudToggleBtn.txt:SetText("Стрелка к цели: " .. (db.hudEnabled and "ВКЛ" or "ВЫКЛ"))
        PS.PaintBtn(qncToggleBtn, db.qncEnabled and "green" or "dark")
        qncToggleBtn.txt:SetText("Подсветка цели: " .. (db.qncEnabled and "ВКЛ" or "ВЫКЛ"))

        if SC.statusAt and SC.statusAt > 0 and (GetTime() - SC.statusAt) > 10 then
            SC.statusLine = ""
            SC.statusAt = 0
        end
        scStatusTxt:SetText((SC.statusLine ~= "" and SC.statusLine or "|cff94a3b8Готово. Метка на карте: " .. (SC.hud.pin and "установлена" or "нет") .. "|r"))
    end

    return panel
end

function TTP.OpenServerTab()
    TalorianTP_DB = TalorianTP_DB or {}
    TalorianTP_DB.activeTab = 5
    local ui = nil
    if type(TTP.OpenUI) == "function" then
        ui = TTP:OpenUI(5)
    elseif SlashCmdList and SlashCmdList["TALORIANTP"] then
        SlashCmdList["TALORIANTP"]("show")
    end
    return ui
end

---------------------------------------------------------------------------
-- 8. Slash command extensions (/ttp server|build|hud|pepe|gv)
---------------------------------------------------------------------------
do
    local origSlash = SlashCmdList and SlashCmdList["TALORIANTP"]
    if type(origSlash) == "function" then
        SlashCmdList["TALORIANTP"] = function(msg)
            local norm = msg and msg:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
            if norm == "server" or norm == "hub" or norm == "ctrl" or norm == "pepe" or norm == "build" or norm == "gv" then
                TTP.OpenServerTab()
                return
            elseif norm == "hud" then
                local db = EnsureSCDB()
                db.hudEnabled = not db.hudEnabled
                SC:UpdateHUDVisibility()
                NotifyUI()
                TTP.Chat("|cff38bdf8[Talorian]|r Указатель цели: " .. (db.hudEnabled and "ВКЛ" or "ВЫКЛ"))
                return
            elseif norm == "ver" or norm == "version" or norm == "github" or norm == "update" then
                if type(TalorianTP.CheckForUpdates) == "function" then
                    TalorianTP:CheckForUpdates(true)
                end
                local rem = (type(TalorianTP.GetAvailableUpdateVersion) == "function") and TalorianTP:GetAvailableUpdateVersion() or nil
                TTP.Chat(string.format(
                    "|cff38bdf8[Talorian]|r Версия: |cffffffffv%s|r%s | Последний релиз: |cff38bdf8%s|r | По багам (TG): |cff38bdf8%s|r",
                    tostring(TalorianTP.VERSION),
                    rem and (" (|cff40ff40доступна v" .. tostring(rem) .. "|r)") or " (актуально)",
                    tostring(TalorianTP.RELEASES_URL or TalorianTP.GITHUB_URL or "https://github.com/Soodoqie/TalorianTP/releases/latest"),
                    tostring(TalorianTP.TELEGRAM_URL or "https://t.me/sodooqie")
                ))
                if rem and type(TalorianTP.ShowUpdatePrompt) == "function" then
                    TalorianTP:ShowUpdatePrompt(rem, true)
                elseif type(TalorianTP.ShowGithubLinkDialog) == "function" then
                    TalorianTP:ShowGithubLinkDialog(rem)
                end
                return
            end
            return origSlash(msg)
        end
    end
end

end

---------------------------------------------------------------------------
-- 9. P2P проверка версий (TTP_VER), окно предложения обновить и копируемая ссылка
---------------------------------------------------------------------------
do
    local TTP = TalorianTP
    local PS = TTP.Skin
    local VER_PREFIX = "TTP_VER"
    local ADDON_TITLE = "TalorianTP"
    local CHANNEL_COOLDOWN = 45
    local REPLY_COOLDOWN = 10

    local remoteBestVer = nil
    local remoteBestSender = nil
    local promptedDay = nil
    local pendingPrompt = false
    local lastSentAt = {}
    local lastReplyAt = {}
    local promptFrame, linkFrame

    local function RegisterDlgSpecial(name)
        if not name or type(UISpecialFrames) ~= "table" then return end
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == name then return end
        end
        table.insert(UISpecialFrames, name)
    end

    local function MakeDlgBtn(parent, w, h, text, kind)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(w, h)
        b:RegisterForClicks("LeftButtonUp")
        PS.StyleBtn(b, kind or "dark")
        local fs = PS.MakeText(b, "B", 11.5)
        fs:SetPoint("CENTER", 0, 0)
        fs:SetText(text or "")
        b.label = fs
        return b
    end

    TTP._verTimerQueue = TTP._verTimerQueue or {}
    TTP._verTimerFrame = TTP._verTimerFrame or CreateFrame("Frame")
    TTP._verTimerFrame:Hide()
    TTP._verTimerFrame:SetScript("OnUpdate", function(self, el)
        local dt = (type(el) == "number" and el > 0) and el or 0.05
        local q = TTP._verTimerQueue
        local i = 1
        while i <= #q do
            local item = q[i]
            item.rem = item.rem - dt
            if item.rem <= 0 then
                table.remove(q, i)
                pcall(item.fn)
            else
                i = i + 1
            end
        end
        if #q == 0 then self:Hide() end
    end)

    local function DeferCall(delay, fn, key)
        local q = TTP._verTimerQueue
        if key then
            for i = #q, 1, -1 do
                if q[i].key == key then
                    table.remove(q, i)
                end
            end
        end
        q[#q + 1] = { rem = tonumber(delay) or 0, fn = fn, key = key }
        TTP._verTimerFrame:Show()
    end

    local function ParseVersion(v)
        if type(v) ~= "string" then return nil end
        local maj, min, pat = v:match("^%s*[vV]?(%d+)%.(%d+)%.?(%d*)%s*$")
        maj = tonumber(maj)
        min = tonumber(min)
        pat = tonumber(pat) or 0
        if not maj or not min or maj > 99 or min > 999 or pat > 9999 then return nil end
        return maj, min, pat
    end

    function TTP:CompareVersions(a, b)
        local a1, a2, a3 = ParseVersion(a)
        local b1, b2, b3 = ParseVersion(b)
        if not a1 or not b1 then return 0 end
        if a1 ~= b1 then return (a1 > b1) and 1 or -1 end
        if a2 ~= b2 then return (a2 > b2) and 1 or -1 end
        if a3 ~= b3 then return (a3 > b3) and 1 or -1 end
        return 0
    end

    function TTP:GetUpdateTodayKey()
        if type(TTP._GetTodayKey) == "function" then
            return tostring(TTP._GetTodayKey())
        end
        if type(date) == "function" then
            local ok, s = pcall(date, "%Y-%m-%d")
            if ok and type(s) == "string" and s ~= "" then return s end
        end
        if type(time) == "function" then
            return tostring(math.floor((tonumber(time()) or 0) / 86400))
        end
        return "day-0"
    end

    local function EnsureUpdateDB()
        TalorianTP_DB = TalorianTP_DB or {}
        return TalorianTP_DB
    end

    function TTP:GetAvailableUpdateVersion()
        if remoteBestVer and TTP:CompareVersions(remoteBestVer, TTP.VERSION) > 0 then
            return remoteBestVer, remoteBestSender
        end
        return nil, nil
    end

    function TTP:IsUpdateDismissedToday()
        local db = EnsureUpdateDB()
        return db.updateDismissDay == TTP:GetUpdateTodayKey()
    end

    local function CreateHubDialog(name, w, h, yOff, titleText)
        local f = CreateFrame("Frame", name, UIParent)
        f:SetSize(w, h)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, yOff)
        f:SetFrameStrata("DIALOG")
        f:SetToplevel(true)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        PS.ApplyWindow(f, 38)
        RegisterDlgSpecial(name)

        local cl = CreateFrame("Button", nil, f)
        cl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -9)
        PS.StyleClose(cl, 22)
        cl:SetScript("OnClick", function() f:Hide() end)

        if PS.MakeMedallion then
            local emb = PS.MakeMedallion(f, 24, "hi_qnav", "Interface\\Icons\\Spell_Arcane_TeleportMoonglade", false)
            emb:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -9)
        end

        local title = PS.MakeText(f, "H", 14, "GameFontNormal")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", PS.MakeMedallion and 42 or 14, -13)
        title:SetText(titleText)
        return f
    end

    function TTP:ShowGithubLinkDialog(remoteVer)
        local url = tostring(TTP.RELEASES_URL or TTP.GITHUB_URL or "https://github.com/Soodoqie/TalorianTP/releases/latest")
        if not linkFrame then
            local f = CreateHubDialog("TalorianLinkDialogFrame", 496, 166, -40, "|cffffd200Последний релиз " .. ADDON_TITLE .. " (GitHub)|r")

            f.sub = PS.MakeText(f, "R", 11.5)
            f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -52)
            f.sub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -52)
            f.sub:SetJustifyH("LEFT")

            local eb = CreateFrame("EditBox", "TalorianLinkDialogEditBox", f)
            eb:SetSize(464, 26)
            eb:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -84)
            if PS.StyleInput then PS.StyleInput(eb) else PS.StyleBox(eb, 0.65) end
            PS.WireEditBox(eb)
            PS.ApplyFont(eb, "B", 11.5)
            if eb.SetTextInsets then eb:SetTextInsets(8, 8, 0, 0) end
            eb:SetText(url)
            eb:SetScript("OnEscapePressed", function(self)
                if self.ClearFocus then self:ClearFocus() end
                f:Hide()
            end)
            eb:SetScript("OnEnterPressed", function(self)
                if self.HighlightText then self:HighlightText() end
            end)
            if eb.HookScript then
                eb:HookScript("OnEditFocusGained", function(self)
                    if self.HighlightText then self:HighlightText() end
                end)
            else
                eb:SetScript("OnEditFocusGained", function(self)
                    if self.HighlightText then self:HighlightText() end
                end)
            end
            eb:SetScript("OnTextChanged", function(self)
                if self.GetText and self:GetText() ~= url then
                    self:SetText(url)
                    if self.HighlightText then self:HighlightText() end
                end
            end)
            eb:SetScript("OnChar", function(self)
                self:SetText(url)
                if self.HighlightText then self:HighlightText() end
            end)
            f.editBox = eb

            local selBtn = MakeDlgBtn(f, 152, 24, "Выделить ссылку", "gold")
            selBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
            selBtn:SetScript("OnClick", function()
                eb:SetText(url)
                if eb.SetFocus then eb:SetFocus() end
                if eb.HighlightText then eb:HighlightText() end
            end)

            local closeBtn = MakeDlgBtn(f, 110, 24, "Закрыть", "dark")
            closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
            closeBtn:SetScript("OnClick", function() f:Hide() end)

            f:SetScript("OnHide", function()
                if eb.ClearFocus then eb:ClearFocus() end
            end)
            linkFrame = f
        end

        local rVer = remoteVer or TTP:GetAvailableUpdateVersion()
        if rVer then
            linkFrame.sub:SetText(string.format(
                "Доступна версия |cff4ade80v%s|r (у вас v%s). Нажмите |cffffd200Ctrl+C|r, чтобы скопировать ссылку на последний релиз:",
                tostring(rVer), tostring(TTP.VERSION)
            ))
        else
            linkFrame.sub:SetText("Нажмите |cffffd200Ctrl+C|r, чтобы скопировать ссылку на последний релиз на GitHub:")
        end
        linkFrame.editBox:SetText(url)
        linkFrame:Show()
        if linkFrame.Raise then pcall(linkFrame.Raise, linkFrame) end
        if linkFrame.editBox.SetFocus then linkFrame.editBox:SetFocus() end
        if linkFrame.editBox.HighlightText then linkFrame.editBox:HighlightText() end
        return linkFrame
    end

    function TTP:ShowUpdatePrompt(remoteVer, force)
        local rVer = remoteVer or TTP:GetAvailableUpdateVersion()
        if not rVer or TTP:CompareVersions(rVer, TTP.VERSION) <= 0 then return nil end
        local today = TTP:GetUpdateTodayKey()
        if not force then
            if promptedDay == today or TTP:IsUpdateDismissedToday() then return nil end
            if TTP.IsCombatLocked() then
                pendingPrompt = true
                return nil
            end
        end
        promptedDay = today
        pendingPrompt = false

        if not promptFrame then
            local f = CreateHubDialog("TalorianUpdatePromptFrame", 408, 184, -110, "|cffffd200Доступно обновление " .. ADDON_TITLE .. "|r")

            f.body = PS.MakeText(f, "R", 12)
            if f.body.SetSpacing then f.body:SetSpacing(3) end
            f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -54)
            f.body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -54)
            f.body:SetJustifyH("LEFT")

            local yesBtn = MakeDlgBtn(f, 168, 26, "Да - открыть ссылку", "green")
            yesBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 16)
            yesBtn:SetScript("OnClick", function()
                local v = f._remoteVer
                f:Hide()
                TTP:ShowGithubLinkDialog(v)
            end)
            f.yesBtn = yesBtn

            local noBtn = MakeDlgBtn(f, 168, 26, "Нет - не сегодня", "dark")
            noBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
            noBtn:SetScript("OnClick", function()
                local db = EnsureUpdateDB()
                db.updateDismissDay = TTP:GetUpdateTodayKey()
                f:Hide()
            end)
            f.noBtn = noBtn

            promptFrame = f
        end

        promptFrame._remoteVer = rVer
        promptFrame.body:SetText(string.format(
            "Обнаружена более новая версия аддона %s!\nТекущая: |cff94a3b8v%s|r   ->   Новая: |cff4ade80v%s|r\n\nОткрыть окно с копируемой ссылкой на последний релиз?",
            ADDON_TITLE, tostring(TTP.VERSION), tostring(rVer)
        ))
        promptFrame:Show()
        if promptFrame.Raise then pcall(promptFrame.Raise, promptFrame) end
        return promptFrame
    end

    local function SendVerOnChannel(ch, kind, force)
        if type(SendAddonMessage) ~= "function" then return false end
        local now = GetTime()
        if not force and lastSentAt[ch] and (now - lastSentAt[ch]) < CHANNEL_COOLDOWN then
            return false
        end
        lastSentAt[ch] = now
        return pcall(SendAddonMessage, VER_PREFIX, kind .. ":" .. tostring(TTP.VERSION), ch)
    end

    function TTP:CheckForUpdates(forceBroadcast)
        local kind = "Q"
        if type(IsInGuild) == "function" and IsInGuild() then
            SendVerOnChannel("GUILD", kind, forceBroadcast)
        end
        local inBG = (type(UnitInBattleground) == "function" and UnitInBattleground("player") ~= nil)
        local nRaid = (type(GetNumRaidMembers) == "function" and GetNumRaidMembers()) or 0
        local nParty = (type(GetNumPartyMembers) == "function" and GetNumPartyMembers()) or 0
        if inBG then
            SendVerOnChannel("BATTLEGROUND", kind, forceBroadcast)
        elseif nRaid > 0 then
            SendVerOnChannel("RAID", kind, forceBroadcast)
        elseif nParty > 0 then
            SendVerOnChannel("PARTY", kind, forceBroadcast)
        end
    end

    local function OnVersionAddonMessage(prefix, msg, dist, sender)
        if prefix ~= VER_PREFIX or type(msg) ~= "string" then return end
        local me = type(UnitName) == "function" and UnitName("player") or nil
        if me and sender then
            local baseSender = tostring(sender):match("^([^%-]+)") or tostring(sender)
            if baseSender == me then return end
        end
        local kind, ver = msg:match("^([VQ]):([%d%.]+)$")
        if not kind or not ver then return end
        local cmp = TTP:CompareVersions(ver, TTP.VERSION)
        if cmp > 0 then
            if not remoteBestVer or TTP:CompareVersions(ver, remoteBestVer) > 0 then
                remoteBestVer = ver
                remoteBestSender = sender
                local db = EnsureUpdateDB()
                db.lastSeenRemoteVer = ver
            end
            local mf = rawget(_G, "TalorianMainFrame")
            if mf and mf:IsShown() and type(mf.UpdateSettingsUI) == "function" then
                pcall(mf.UpdateSettingsUI, mf)
            end
            if promptedDay ~= TTP:GetUpdateTodayKey() and not TTP:IsUpdateDismissedToday() then
                if TTP.IsCombatLocked() then
                    pendingPrompt = true
                else
                    TTP:ShowUpdatePrompt(remoteBestVer, false)
                end
            end
        elseif kind == "V" and cmp >= 0 and dist and dist ~= "" and dist ~= "WHISPER" then
            -- Another peer already broadcasted >= our version on this channel: suppress duplicate replies
            lastReplyAt[dist] = GetTime()
        elseif kind == "Q" and cmp < 0 and dist and dist ~= "" and dist ~= "WHISPER" then
            local now = GetTime()
            if not lastReplyAt[dist] or (now - lastReplyAt[dist]) >= REPLY_COOLDOWN then
                lastReplyAt[dist] = now
                if type(SendAddonMessage) == "function" then
                    pcall(SendAddonMessage, VER_PREFIX, "V:" .. tostring(TTP.VERSION), dist)
                end
            end
        end
    end

    local verEv = CreateFrame("Frame")
    verEv:RegisterEvent("PLAYER_LOGIN")
    verEv:RegisterEvent("CHAT_MSG_ADDON")
    verEv:RegisterEvent("PLAYER_ENTERING_WORLD")
    verEv:RegisterEvent("PARTY_MEMBERS_CHANGED")
    verEv:RegisterEvent("RAID_ROSTER_UPDATE")
    verEv:RegisterEvent("PLAYER_REGEN_ENABLED")
    verEv:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
        if event == "PLAYER_LOGIN" then
            local db = EnsureUpdateDB()
            if type(db.lastSeenRemoteVer) == "string" and TTP:CompareVersions(db.lastSeenRemoteVer, TTP.VERSION) > 0 then
                remoteBestVer = db.lastSeenRemoteVer
            end
        elseif event == "CHAT_MSG_ADDON" then
            OnVersionAddonMessage(a1, a2, a3, a4)
        elseif event == "PLAYER_ENTERING_WORLD" then
            DeferCall(4.5, function() TTP:CheckForUpdates(false) end, "pew")
        elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
            DeferCall(2.0, function() TTP:CheckForUpdates(false) end, "group")
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pendingPrompt and remoteBestVer and promptedDay ~= TTP:GetUpdateTodayKey() and not TTP:IsUpdateDismissedToday() then
                TTP:ShowUpdatePrompt(remoteBestVer, false)
            end
        end
    end)
end
