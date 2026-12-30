-- TalorianTP_ServerHub.lua - Hardmode Server Control Hub (Tab 5, Retinue, GoldVault, Pepe, Build Presets, 3D-HUD, P2P)
local AP = rawget(_G, "AttuneParser")
local TTP = rawget(_G, "TalorianTP")
local NS = TTP and TTP._ns
if not (AP and NS) then return end

local CheckAndMarkTalorian = NS.CheckAndMarkTalorian
local UpdateAllSecureButtonsMacro = NS.UpdateAllSecureButtonsMacro
local Utf8CropChars = AP.Utf8CropChars

---------------------------------------------------------------------------
-- Hardmode Server Control Hub (отдельный модуль TalorianTP_ServerHub.lua)
---------------------------------------------------------------------------
do
local math_floor, math_max, math_min, math_sqrt = math.floor, math.max, math.min, math.sqrt
local math_atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local tonumber, tostring, pairs, ipairs = tonumber, tostring, pairs, ipairs

local IsServerAddonMsg = AP.IsServerAddonMsg
local SendAddonWhisp = AP.SendServerWhisp
local SendSrv = AP.SendPrimeMessage
local function Recent(prefix, body, interval)
    return AP.RecentCommand and AP:RecentCommand(prefix, body, interval)
end
local HasBit = AP.HasBit
local FormatShortNum = AP.FormatShortNum
local FormatGold = AP.FormatGold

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
-- Slots 0..10 exist on both servers. Only five of them have a replacement.
-- Slots 11..13 are independent shop spells (set, never up).
local TAL_PAL_MASK, TAL_BUFF_BY_BIT = 0, {}
for _, entry in ipairs(TAL_BUFFS) do
    TAL_BUFF_BY_BIT[entry.bit] = entry
    if entry.pal then TAL_PAL_MASK = TAL_PAL_MASK + 2^entry.bit end
end
local TAL_REPLACEMENTS = { 0, 8, 4, 7, 1 }
local TAL_EXTRAS = { "Демоническая мощь", "Зимний горн", "Командирский крик" }
local TAL_REPLACE_MASK = 0
for _, slot in ipairs(TAL_REPLACEMENTS) do TAL_REPLACE_MASK = TAL_REPLACE_MASK + 2^slot end

local RET_SLOTS = { [0] = "Слева", "Справа", "Сзади слева", "Сзади справа", "За спиной" }
local RET_KINDS = {
    { kind = 0, label = "Питомец" },
    { kind = 1, label = "Череп" },
    { kind = 2, label = "Талориан" },
    { kind = 3, label = "Сборщик" },
}

-- PrimePepe.h / PrimePepe.cpp v5. Keep short descriptions for the tab,
-- including the effects replaced by the core after loading spell_dbc.
local PEPE_PERK_NAMES = {
    [1]  = "+5% Репутация",
    [2]  = "Скорость верхом +10%",
    [3]  = "Время до поклёвки -30%",
    [4]  = "Урон от падения -50%",
    [5]  = "Восстановление маны вне боя +50%",
    [6]  = "Сбор во владениях издалека без пошлины",
    [7]  = "Бонусы к расщеплению эссенций",
    [8]  = "Двойной прыжок и парение",
    [9]  = "Время восстановления трансмутации -50%",
    [10] = "Подводное дыхание и плавание вне боя +40%",
    [11] = "Стоимость ремонта -50%",
    [12] = "Хождение по воде",
    [13] = "Воскрешение у тела без ожидания",
    [14] = "Полное здоровье при воскрешении у тела",
    [15] = "Еда и питьё действуют вдвое быстрее",
    [16] = "Скидка до 5% у торговцев",
    [17] = "Готовка без костра",
    [18] = "Скорость полёта +10%",
    [19] = "Поиск руды, трав и сундуков",
    [20] = "Золото за задания +25%",
    [21] = "Скидка на мебель 15%",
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

local MAX_MONEY = 2147483646 -- MAX_MONEY_AMOUNT minus one copper, inclusive

local function DefaultPositions()
    return { [0] = 0, 4, 3, 2 }
end

local SC = {
    tal = { mask = 0, auto = true, fav = {}, loaded = false, extended = false, owned = 0, up = 0 },
    ret = { slots = DefaultPositions(), resummon = true, near = {}, knownTal = nil, knownKl = nil, loaded = false },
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
SC.presetAPI = 2

local function NotifyUI()
    if SC.panel and SC.panel.Refresh and SC.panel:IsShown() then
        SC.panel:Refresh()
    end
    local mf = rawget(_G, "TalorianMainFrame")
    if mf and type(mf.UpdateModeAutoBuffBtn) == "function" then
        mf:UpdateModeAutoBuffBtn()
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
local buildQueue, buildLastSend, buildRunning, awaitingBuild = {}, 0, false, nil
local pendingSpec, pendingLoot, pendingTier, buildGroup
local build, perkRequest, perkLoading, perkSnapshot, expectedGroup
local LOOT_TIMEOUT_TEXT = "Сервер не подтвердил изменение автосбора."
local LOOT_REJECTED_TEXT = "Сервер оставил прежнее состояние автосбора."
local SPEC_TIMEOUT, SPEC_POLL = 8, 0.32
local LOOT_TIMEOUT = 2

local function ReadTalentNumber(fn)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn)
    local n = ok and tonumber(value)
    if IsFiniteNum(n) and n > 0 and n == math_floor(n) then return n end
end

local function ActiveGroup()
    local ct = rawget(_G, "C_Talent")
    local native = ReadTalentNumber(GetActiveTalentGroup)
    local custom = ReadTalentNumber(type(ct) == "table" and ct.GetActiveTalentGroup)
    -- The two ordinary specs must agree. Either cache can lag a switch.
    -- Only C_Talent knows about the additional groups.
    if custom and native and custom <= 2 and native <= 2 and native ~= custom then return end
    local current = custom or native
    if expectedGroup and current ~= expectedGroup then return end
    expectedGroup = nil
    return current
end

local function SelectedCurrency()
    local ct = rawget(_G, "C_Talent")
    local selected = ReadTalentNumber(type(ct) == "table" and ct.GetSelectedCurrency)
    return selected and selected - 1
end

local function SubsetOf(mask, allowed)
    for i = 0, 20 do
        if HasBit(mask, i) and not HasBit(allowed, i) then return false end
    end
    return true
end

local function CanSetPepePerks(mask)
    -- custom_pepe.cpp: in combat removing perks is allowed, adding is not.
    return not TTP.IsInCombat() or SubsetOf(mask, SC.pepe.sel)
end

local function CancelPepeJobs(owner)
    for i = #pepeQueue, 1, -1 do
        if pepeQueue[i].owner == owner then table.remove(pepeQueue, i) end
    end
end

local function DispatchPepeBody(body, owner)
    local perks = tonumber(body:match("^perks:(%d+)$"))
    if perks and not CanSetPepePerks(perks) then return false end
    if owner == "merchant" and (not SC.pepe.merchantOpen or TTP.IsInCombat()) then return false end
    if owner == "restore" and (SC.pepe.merchantOpen or TTP.IsInCombat()) then return false end
    -- Send directly via addon whisper instead of calling FrameXML PrimePepe.Send,
    -- avoiding any insecure execution taint inside custom_pepe.lua (double-jump handlers).
    if not SendAddonWhisp("ACMSG_PEPE", body) then return false end
    pepeLastSend = GetTime()
    if perks then
        SC.pepe.sentMask, SC.pepe.sentAt = perks, pepeLastSend
    end
    if owner == "merchant" then SC.pepe.merchantSent = true end
    if owner == "restore" and SC.pepe.restoring then
        if perks then SC.pepe.restoring.perksSent = true end
        if body == "off" then SC.pepe.restoring.offSent = true end
    end
    return true
end

function SC:SendPepeQueued(body, onFailure, owner)
    local now = GetTime()
    local serial
    if body == "req" then
        local last = AP.GetLastReadAt and AP:GetLastReadAt("ACMSG_PEPE", body)
        if last and now - last < 2.5 then return true end
        for _, pending in ipairs(pepeQueue) do if pending.body == body then return true end end
        serial = AP.GetReadSerial and AP:GetReadSerial("ACMSG_PEPE", "req")
    elseif #pepeQueue > 0 and pepeQueue[#pepeQueue].body == body and pepeQueue[#pepeQueue].owner == owner then
        if onFailure then pepeQueue[#pepeQueue].onFailure = onFailure end
        return true
    elseif #pepeQueue == 0 and owner ~= "restore" and Recent("ACMSG_PEPE", body, 0.46) then
        return true
    end
    local ap = rawget(_G, "AttuneParser")
    local lastG = (type(ap) == "table" and tonumber(ap._lastAddonWhispAt)) or 0
    local holdG = (type(ap) == "table" and tonumber(ap._whisperHoldUntil)) or 0
    if #pepeQueue == 0 and (now - pepeLastSend) >= 0.36 and now >= holdG and (now - lastG) >= 0.36 then
        return DispatchPepeBody(body, owner)
    end
    if #pepeQueue >= 12 then return false end
    pepeQueue[#pepeQueue + 1] = { body = body, serial = serial, onFailure = onFailure, owner = owner }
    queueDriver:Show()
    return true
end

local function StopBuild(reason)
    if build then
        if #build.done > 0 then reason = reason .. " Выполнено " .. table.concat(build.done, ", ") .. "." end
        TTP.Print(reason)
    end
    buildQueue, buildRunning, awaitingBuild, build = {}, false, nil, nil
    SetStatus(reason)
    return false
end

local function ConfirmBuildStep(prefix, message)
    local step = awaitingBuild
    if not step or (prefix ~= step.reply and prefix ~= "ASMSG_PERK_ACTIVATE_FAILED") then return end
    local pattern = prefix == "ASMSG_PERK_TASK_STARTED" and "^(%d+):%d+:%d+:%d+:%d+$"
        or prefix == "ASMSG_PERK_TASK_STOPPED" and "^(%d+)$" or "^(%d+):"
    local id = tonumber(message:match(pattern))
    if id ~= step.perk then return end
    if prefix == "ASMSG_PERK_ACTIVATE_FAILED" then
        return StopBuild("Сервер отклонил изменение перка #" .. id .. ". Набор остановлен.")
    end
    build.done[#build.done + 1] = (step.enable and "+" or "-") .. id
    build.expected[id] = step.enable
    awaitingBuild = nil
    -- Recheck PearkFrame's live flags on the next tick, also after the final reply.
end

local function RunNextBuildStep()
    if TTP.IsInCombat() then return StopBuild("Смена набора прервана из-за боя.") end
    if ActiveGroup() ~= buildGroup then
        return StopBuild("Специализация изменилась. Набор остановлен.")
    end
    if awaitingBuild then
        if GetTime() - buildLastSend >= 8 then
            return StopBuild("Сервер не подтвердил шаг. Проверьте активные перки.")
        end
        return
    end
    local reason = build.validate()
    if reason then return StopBuild(reason) end
    local step = table.remove(buildQueue, 1)
    if not step then
        build, buildRunning = nil, false
        SetStatus("Сервер подтвердил смену набора.")
        return
    end
    buildLastSend = GetTime()
    local prefix = step.enable and "ACMSG_PERK_ACTIVATE" or "ACMSG_PERK_DEACTIVATE"
    if Recent(prefix, step.perk, 0.5) or not SendSrv(prefix, tostring(step.perk)) then
        return StopBuild("Смена набора остановлена. Не удалось отправить команду.")
    end
    awaitingBuild = step
    SetStatus((step.enable and "Активация перка #" or "Отключение перка #") .. step.perk .. "...")
end

local stateSyncQueue, stateSyncLast = {}, 0
local statePending, stateSent = {}, {}
local function GotState(key)
    -- A valid reply received after enqueue also satisfies a manual refresh.
    -- Never treat a cached 'loaded' flag as a reply to a new manual request.
    local pending = statePending[key]
    if pending then pending.answered = true end
    if key == "pepe" then
        for i = #pepeQueue, 1, -1 do
            if pepeQueue[i].body == "req" then table.remove(pepeQueue, i) end
        end
    end
end
local stateReads = {
    tal = { "ACMSG_TALORIAN", "get" },
    vault = { "ACMSG_GOLDVAULT", "get" },
    pepe = { "ACMSG_PEPE", "req" },
    tier = { "ACMSG_DUNGEON_LEVEL_INFO_REQUEST", "" },
    aoe = { "ACMSG_AOE_LOOT_TOGGLE", "" },
}

local function AlreadyRequested(key, now, force, queuedAt)
    if not AP.GetLastReadAt then return false end
    local read = stateReads[key]
    local last = AP:GetLastReadAt(read[1], read[2])
    -- UnitPopup already sends this optional read at login. A silent realm
    -- does not need another automatic probe every time the window opens.
    if key == "aoe" and last and not force then return true end
    return last and now >= last and ((queuedAt and last >= queuedAt) or now - last < (force and 2.5 or 5))
end

-- Share one job per state across /ttp, login and refresh. Recheck on dispatch:
-- the native UI can deliver the answer while a job is still waiting.
local function NeedState(key)
    if key == "tal" then return not SC.tal.loaded end
    if key == "vault" then return not SC.gv.loaded end
    if key == "pepe" then
        SC:SyncPepeFromGlobal()
        return not SC.pepe.loaded
    end
    if key == "tier" then return not SC.dung.tierLoaded end
    if key == "aoe" then return not SC.dung.aoeLoaded end
end

local function EnqueueState(key, force)
    local pending = statePending[key]
    if pending then
        if force then
            pending.force = true
            if pending.answered then
                pending.answered, pending.queuedAt = false, GetTime()
            end
        end
        return
    end
    if not force and not NeedState(key) then return end
    local last = stateSent[key]
    local now = GetTime()
    if AlreadyRequested(key, now, force) then return end
    if last and now >= last and now - last < (force and 2.5 or 5) then return end
    -- Some realms do not implement this optional query. Don't poll on each open.
    if key == "aoe" and last and not force then return end
    local job = { key = key, force = force, queuedAt = now }
    if #stateSyncQueue == 0 then stateSyncLast = now end
    statePending[key] = job
    stateSyncQueue[#stateSyncQueue + 1] = job
    queueDriver:Show()
end

local function RequestState(key)
    if key == "tier" and pendingTier then return false end
    if key == "vault" and SC.gv.waiting and GetTime() - SC.gv.waiting < 8 then return false end
    local read = stateReads[key]
    if key == "tal" then return SendSrv(read[1], read[2]) end
    if key == "pepe" then return SC:SendPepeQueued(read[2]) end
    return SendAddonWhisp(read[1], read[2])
end

queueDriver:Hide()
local nextStateCheck = 0
queueDriver:SetScript("OnUpdate", function(self)
    local now = GetTime()
    local lastG = tonumber(AP._lastAddonWhispAt) or 0
    local holdG = tonumber(AP._whisperHoldUntil) or 0
    if awaitingBuild and (now - buildLastSend >= 8 or TTP.IsInCombat()) then
        RunNextBuildStep()
    end
    if #pepeQueue > 0 and (now - pepeLastSend) >= 0.46 then
        if now >= holdG and (now - lastG) >= 0.44 then
            local pending = table.remove(pepeQueue, 1)
            local answered = pending.serial and AP:GetReadSerial("ACMSG_PEPE", "req") ~= pending.serial
            if not answered and pending.owner ~= "restore" and SC.pepe.confirmed and not SC.pepe.sentMask then
                answered = pending.body == string.format("perks:%d", SC.pepe.sel)
            end
            if not answered and not DispatchPepeBody(pending.body, pending.owner) then
                if pending.onFailure then pending.onFailure() end
                SetStatus("Не удалось отправить команду талисмана.")
            end
        end
    elseif buildRunning and not awaitingBuild and (now - buildLastSend) >= 0.32 then
        if now >= holdG and (now - lastG) >= 0.32 then
            RunNextBuildStep()
        end
    elseif #stateSyncQueue > 0 and (now - stateSyncLast) >= 0.50 then
        if now >= nextStateCheck and now >= holdG and (now - lastG) >= 0.44 then
            if NS.IsServerWorkBusy() then
                nextStateCheck = now + 0.1
                return
            end
            while #stateSyncQueue > 0 do
                local job = table.remove(stateSyncQueue, 1)
                statePending[job.key] = nil
                if not job.answered and (job.force or NeedState(job.key))
                    and not AlreadyRequested(job.key, now, job.force, job.queuedAt) then
                    stateSyncLast = now
                    if RequestState(job.key) then stateSent[job.key] = now end
                    break
                end
            end
        end
    end
    if #stateSyncQueue == 0 and #pepeQueue == 0 and not buildRunning then
        self:Hide()
    end
end)

---------------------------------------------------------------------------
-- 3. Track 2 Controls: Talorian, Retinue, GoldVault, Pepe, Dungeon/Loot
---------------------------------------------------------------------------
local function UpdatePepe(cur, owned, selected, slots)
    local function valid(n, cap)
        return IsFiniteNum(n) and n >= 0 and n <= cap and n == math_floor(n)
    end
    if not valid(cur,21) or not valid(owned,2097151) or not valid(selected,2097151) then return false end
    local cap = math_min(5, CountBits(owned))
    slots = slots or cap
    if not valid(slots,cap) or CountBits(selected) > slots or not SubsetOf(selected,owned) then return false end
    local p = SC.pepe
    p.cur, p.mask, p.sel, p.slots, p.loaded = cur, owned, selected, slots, true
    if cur > 0 then p.prevSkin = cur end
    return true
end

function SC:SyncPepeFromGlobal()
    -- Bootstrap only. The native frame can process the same event after TTP.
    if self.pepe.confirmed then return end
    local pp = rawget(_G, "PrimePepe")
    if type(pp) == "table" then
        UpdatePepe(tonumber(pp.cur), tonumber(pp.mask), tonumber(pp.sel) or 0, tonumber(pp.slots))
    end
end

function SC:RequestAllStates(force, opts)
    local now = (type(GetTime) == "function" and GetTime()) or 0
    local isLogin = (type(opts) == "table" and opts.login == true) and not force
    if isLogin and TalorianTP_DB and TalorianTP_DB.enabled == false then return false end
    if not force and not isLogin and SC._lastReqAllAt and (now - SC._lastReqAllAt) < 2.5 then
        SC:SyncPepeFromGlobal()
        return false
    end
    if not isLogin then SC._lastReqAllAt = now end
    SC:SyncPepeFromGlobal()
    EnqueueState("tal", force)
    -- Companion actions and window refresh share the existing PRIMERET timer.
    -- Never bring forward a pending post-summon read or enqueue a second one.
    local comp = TTP._comp
    local lastRet = AP.GetLastReadAt and AP:GetLastReadAt("ACMSG_PRIMERET", "get")
    if (force or not SC.ret.loaded) and comp and (comp.retReqPendingAt or 0) <= 0
        and (not lastRet or now - lastRet >= 2.5)
        and ((comp.retLastReqAt or 0) <= 0 or now - comp.retLastReqAt >= 2.5) then
        TTP.ScheduleRetinueSync(0.55, nil, nil, not isLogin)
    end
    if not isLogin then EnqueueState("vault", force) end
    EnqueueState("pepe", force)
    if not isLogin then
        EnqueueState("tier", force)
        -- UnitPopup already asks at login. Hardmode groups loot server-side.
        if not AP.isHardmode then EnqueueState("aoe", force) end
    end
    return true
end

local function ClearTalChanges()
    local t = SC.tal
    t.pendingMask, t.pendingUp, t.desiredMask, t.desiredUp = nil, nil, nil, nil
    t.choiceTimeout = nil
    AP.Cancel("ttp_tal_choice")
end

local function RequireTalState()
    if SC.tal.loaded then return true end
    EnqueueState("tal", false)
    SetStatus("Жду настройки Талориана. Повторите после загрузки.")
    return false
end

local function RecoverTalState()
    ClearTalChanges()
    SC.tal.loaded, SC.tal.recovering = false, true
    -- A manual or native get may still be inside the read cooldown.
    -- Schedule one reconciliation, never retry writes or poll a silent realm.
    local lastRead = AP.GetLastReadAt and AP:GetLastReadAt("ACMSG_TALORIAN", "get")
    local last = math_max(stateSent.tal or -math.huge, lastRead or -math.huge)
    local wait = last + 2.5 - GetTime()
    if wait > 0 then
        AP.After(wait + 0.05, function()
            if SC.tal.recovering then EnqueueState("tal", true) end
        end, "ttp_tal_recover")
    else
        EnqueueState("tal", true)
    end
    SetStatus("Изменения баффов не подтверждены. Обновляю данные.")
end

-- Both writes return a full snapshot without a request ID. Keep one write in
-- flight, coalesce clicks into the latest choice, never retransmit on timeout.
local function FlushTalChanges()
    local t = SC.tal
    if t.pendingMask or t.pendingUp then return true end
    if t.desiredMask == t.mask then t.desiredMask = nil end
    if t.desiredUp == t.up then t.desiredUp = nil end
    local body
    if t.desiredMask then
        t.pendingMask = t.desiredMask
        body = string.format("set:%d", t.pendingMask)
    elseif t.desiredUp then
        t.pendingUp = t.desiredUp
        body = string.format("up:%d", t.pendingUp)
    else
        return true
    end
    local function onTimeout()
        if t.choiceTimeout == onTimeout then RecoverTalState() end
    end
    t.choiceTimeout = onTimeout
    if not SendSrv("ACMSG_TALORIAN", body) then
        RecoverTalState()
        return false
    end
    if t.choiceTimeout == onTimeout then AP.After(4, onTimeout, "ttp_tal_choice") end
    return true
end

-- A reply to set also contains the native UI's current up mask, and vice versa.
-- Reapply just the queued edits to that fresh value, treating blessings as a group.
local function MergeTalEdits(previous, wanted, actual, group)
    if not wanted or previous == actual then return wanted end
    local changed = bit.bxor(previous, wanted)
    if group and bit.band(changed, group) ~= 0 then changed = bit.bor(changed, group) end
    return actual - bit.band(actual, changed) + bit.band(wanted, changed)
end

local function ReceiveTalState(msg)
    -- HARD TEST: mask, auto. Hardmode adds the replacement and ownership masks.
    -- Read the contract from the packet, not the realm name or addon version.
    if #msg > 32 then return end
    local mask, auto, up, owned = msg:match("^(%d+)[ \t]+([01])[ \t]+(%d+)[ \t]+(%d+)$")
    local extended = mask ~= nil
    if not extended then
        mask, auto = msg:match("^(%d+)[ \t]+([01])$")
        up, owned = 0, 0
    end
    mask, up, owned = tonumber(mask), tonumber(up), tonumber(owned)
    if not mask or mask > (extended and 0x3FFF or 0x7FF) or up > 0x3FFF or owned > 0x3FFF then return end

    local t = SC.tal
    if t.extended ~= extended then
        t.pendingAuto = nil
        AP.Cancel("ttp_tal_auto")
    end
    if t.extended ~= extended or t.owned ~= owned then
        -- A queued edit against a different set of slots must not overwrite
        -- the new authoritative selection (e.g. after a purchase).
        ClearTalChanges()
    end
    up = bit.band(bit.band(up, owned), TAL_REPLACE_MASK)
    if t.pendingUp then
        t.desiredMask = MergeTalEdits(t.mask, t.desiredMask, mask, TAL_PAL_MASK)
    elseif t.pendingMask then
        t.desiredUp = MergeTalEdits(t.up, t.desiredUp, up)
    end
    GotState("tal")
    if t.recovering then AP.Cancel("ttp_tal_recover") end
    t.loaded, t.extended, t.recovering = true, extended, false
    t.mask, t.auto, t.owned, t.up = mask, auto == "1", owned, up
    if t.pendingAuto == t.auto then
        t.pendingAuto = nil
        AP.Cancel("ttp_tal_auto")
    end
    if t.pendingMask == t.mask or t.pendingUp == t.up then
        AP.Cancel("ttp_tal_choice")
        t.choiceTimeout, t.pendingMask, t.pendingUp = nil, nil, nil
        FlushTalChanges()
    end
    NotifyUI()
end

local function ToggleBit(mask, slot)
    local flag = 2^slot
    return HasBit(mask, slot) and mask - flag or mask + flag
end

function SC:ToggleTalBuffBit(slot)
    if not IsFiniteNum(slot) or slot < 0 or slot > 13 or slot ~= math_floor(slot) then return end
    local t = self.tal
    if not RequireTalState() then return nil end
    local cur = t.desiredMask or t.mask
    if slot > 10 and (not t.extended or not HasBit(t.owned, slot)) then return end
    if slot <= 10 and TAL_BUFF_BY_BIT[slot].pal then
        local wasOn = HasBit(cur, slot)
        cur = cur - bit.band(cur, TAL_PAL_MASK)
        if not wasOn then cur = cur + 2^slot end
    else
        cur = ToggleBit(cur, slot)
    end
    t.desiredMask = cur
    if not FlushTalChanges() then return nil end
    NotifyUI()
    return cur
end

local function RequestTalUp(mask)
    local t = SC.tal
    if not RequireTalState() or not t.extended then return false end
    t.desiredUp = bit.band(bit.band(mask, t.owned), TAL_REPLACE_MASK)
    if not FlushTalChanges() then return false end
    NotifyUI()
    return true
end

function SC:ToggleTalUpgrade(slot)
    local t = self.tal
    if not TAL_BUFF_BY_BIT[slot] or not HasBit(TAL_REPLACE_MASK, slot) or not HasBit(t.owned, slot) then
        return false
    end
    return RequestTalUp(ToggleBit(t.desiredUp or t.up, slot))
end

function SC:SetAllTalUpgrades(on)
    return RequestTalUp(on and TAL_REPLACE_MASK or 0)
end

function SC:SetTalAuto(on)
    local tal = self.tal
    if not RequireTalState() then return false end
    if tal.pendingAuto ~= nil then return tal.pendingAuto == on end
    if tal.auto == on then return true end
    local body = on and "auto:1" or "auto:0"
    if not Recent("ACMSG_TALORIAN", body, 0.5) and not SendSrv("ACMSG_TALORIAN", body) then return false end
    tal.pendingAuto = on
    AP.After(4, function()
        if tal.pendingAuto == nil then return end
        tal.pendingAuto, tal.loaded = nil, false
        EnqueueState("tal", true)
        SetStatus("Сервер не подтвердил автобафф. Проверяю настройки.")
    end, "ttp_tal_auto")
    NotifyUI()
    return true
end

function SC:CastTalBuffNow()
    if self.tal.recovering and not RequireTalState() then return false end
    if TTP.IsCombatLocked() or (self.tal.loaded and self.tal.mask == 0) then
        SetStatus(TTP.IsCombatLocked() and "Дождитесь выхода из боя." or "Сначала выберите баффы.")
        return false
    end
    if SC.tal.pendingMask or SC.tal.pendingUp then
        SetStatus("Подождите подтверждения набора баффов.")
        return false
    end
    if Recent("ACMSG_TALORIAN", "buff", 1.2) then return true end
    if not SendSrv("ACMSG_TALORIAN", "buff") then
        SetStatus("Не удалось запросить бафф Талориана.")
        return false
    end
    SetStatus("Запрошен бафф Талориана.")
    return true
end

function SC:ToggleTalFav(destName)
    local tal = self.tal
    if type(destName) ~= "string" or destName == "" or destName:find("%c") or tal.pendingFav then return false end
    if not tal.favLoaded then
        EnqueueState("tal", true)
        SetStatus("Жду список избранного. Повторите после загрузки.")
        return false
    end
    local body = "fav:" .. destName
    if Recent("ACMSG_TALORIAN", body, 0.6) or not SendSrv("ACMSG_TALORIAN", body) then return false end
    local request = { name = destName, wanted = not tal.fav[destName] }
    tal.pendingFav = request
    AP.After(4, function()
        if tal.pendingFav ~= request then return end
        tal.pendingFav, tal.favLoaded = nil, false
        EnqueueState("tal", true)
        SetStatus("Избранное не подтверждено. Запрошен свежий список.")
    end, "ttp_tal_fav")
    SetStatus("Жду подтверждения избранного.")
    return true
end

local pendingRetinue
local RET_WAIT = "Проверяю расположение свиты."
local RET_TIMEOUT = "Сервер не подтвердил смену. Проверяю свиту."

local function ReadRetinue(msg)
    local f = { strsplit("\t", msg) }
    if #f ~= 11 and #f ~= 12 then return end
    local occupied, slots, near = {}, {}, {}
    for k = 0, 3 do
        if not f[k + 1]:match("^[0-4]$") then return end
        local slot = tonumber(f[k + 1])
        if occupied[slot] then return end
        occupied[slot], slots[k] = true, slot
        near[k] = f[6 + k] == "1"
    end
    for i = 5, 11 do
        if f[i] ~= "0" and f[i] ~= "1" then return end
    end
    -- T288_1210: ordinary minipet spell, independent of both special companions.
    if f[12] and (not f[12]:match("^%d+$") or tonumber(f[12]) > 4294967295) then return end
    return { slots=slots, near=near, hasNear=true, loaded=true, lastRecvAt=GetTime(),
        resummon=f[5]=="1", knownTal=f[10]=="1", knownKl=f[11]=="1", miniSpell=tonumber(f[12]) }
end

local function CheckRetinue()
    if TTP.ScheduleRetinueSync then TTP.ScheduleRetinueSync(0.55, nil, nil, true) end
end

local function ChangeRetinue(body, kind, target)
    if pendingRetinue then return false end
    if not SC.ret.loaded then
        SetStatus(RET_WAIT)
        CheckRetinue()
        return false
    end
    -- Hardmode rate limits changes at 250 ms, independently of reads.
    if Recent("ACMSG_PRIMERET", nil, 0.26) then
        SetStatus("Свита только что сменила позиции. Повторите через мгновение.")
        return false
    end
    if not SendAddonWhisp("ACMSG_PRIMERET", body) then return false end
    local request = { kind=kind, target=target }
    pendingRetinue = request
    SetStatus(RET_WAIT)
    AP.After(4, function()
        if pendingRetinue ~= request then return end
        pendingRetinue, SC.ret.loaded = nil, false
        SetStatus(RET_TIMEOUT)
        CheckRetinue()
    end, "ttp_ret_confirm")
    return true
end

local function ConfirmRetinue(ret)
    local request = pendingRetinue
    if not request then
        if SC.statusLine == RET_WAIT or SC.statusLine == RET_TIMEOUT then SetStatus("") end
        return
    end
    if request.kind == "reset" then
        for kind, slot in pairs(DefaultPositions()) do
            if ret.slots[kind] ~= slot then return end
        end
    elseif request.kind == "resummon" then
        if ret.resummon ~= request.target then return end
        if ret.resummon and TTP._comp then
            TTP._comp.errorBackoffUntil, TTP._comp.errorStreak = 0, 0
            TTP._comp.manualDismissed = {}
        end
    elseif ret.slots[request.kind] ~= request.target then
        return
    end
    pendingRetinue = nil
    SetStatus(request.kind == "reset" and "Позиции свиты сброшены." or "")
end

function SC:CycleRetinueSlot(kind)
    if not self.ret.slots[kind] then return end
    local nxt = (self.ret.slots[kind] + 1) % 5
    if ChangeRetinue(string.format("set:%d:%d", kind, nxt), kind, nxt) then return nxt end
end

function SC:ToggleRetResummon()
    return ChangeRetinue(self.ret.resummon and "resummon:0" or "resummon:1", "resummon", not self.ret.resummon)
end

function SC:ResetRetinue()
    return ChangeRetinue("reset", "reset")
end

function SC:GoldVaultTransfer(mode, copperArg)
    local now = GetTime()
    if mode ~= "dep" and mode ~= "wd" and mode ~= "dep_excess" then return false end
    if (SC.gv.lastOpAt or 0) > 0 and now - SC.gv.lastOpAt < 3.05 then
        local waitS = 3.05 - (now - SC.gv.lastOpAt)
        SetStatus(string.format("Сейф золота: подождите %.1fс (восстановление).", waitS))
        return false
    end
    if SC.gv.waiting and now - SC.gv.waiting < 8 then
        SetStatus("Ждём ответ сейфа. Повторный перевод не отправлен.")
        return false
    end
    if mode ~= "dep_excess" and not IsFiniteNum(tonumber(copperArg)) then return false end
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
        copper = math.min(MAX_MONEY, copper)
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
        if (myMoney + copper) > MAX_MONEY then
            copper = math_max(0, MAX_MONEY - myMoney)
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
    local body = (mode == "wd" and "wd:" or "dep:") .. tostring(copper)
    if not SendAddonWhisp("ACMSG_GOLDVAULT", body) then
        SetStatus("Не удалось отправить запрос в сейф золота.")
        return false
    end
    SC.gv.lastOpAt, SC.gv.waiting = now, now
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
    -- Fill remaining slots with unlocked perks.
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

function SC:PepeSelectionText()
    local lines = { "Нажмите, чтобы надеть или снять Пепе." }
    if self.pepe.cur == 0 then lines[#lines+1] = "Пепе снят. Выбранные бонусы персонажа не действуют." end
    for i=1,21 do
        if HasBit(self.pepe.sel,i-1) then
            lines[#lines+1] = "- " .. (AP.isHardmode and PEPE_PERK_NAMES[i] or ResolvePepePerkName(i))
        end
    end
    lines[#lines+1] = "В бою можно снять бонусы. Добавить новые получится после боя."
    lines[#lines+1] = "Бонусы скорости не действуют на полях боя, арене и Озере Ледяных Оков."
    return table.concat(lines,"\n")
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

function SC:ApplyPepePreset(slotKey, owner)
    local db = EnsureSCDB()
    local p = db.pepePresets[slotKey]
    local rawMask = p and p.mask or SC:GetDefaultPepePresetMask(slotKey)
    local safeMask, used, maxSlots = SC:SanitizePepeMask(rawMask)
    if (SC.pepe.mask or 0) == 0 then
        SetStatus("Нет открытых обликов талисмана.")
        return false
    end
    if not CanSetPepePerks(safeMask) then
        SetStatus("В бою можно только снять бонусы Пепе. Смените набор после боя.")
        return false
    end
    if SC.pepe.cur == 0 then
        local targetSkin = (p and p.skin) or SC.pepe.prevSkin or 1
        if not HasBit(SC.pepe.mask, targetSkin - 1) then
            for i = 1, 21 do
                if HasBit(SC.pepe.mask, i - 1) then targetSkin = i; break end
            end
        end
        -- PrimePepe may still show the old skin while a preset is queued.
        local body = "set:" .. tostring(targetSkin)
        local requested = Recent("ACMSG_PEPE", body, 0.6)
        for i = #pepeQueue, 1, -1 do
            local queued = pepeQueue[i].body
            if queued == "off" or queued:sub(1, 4) == "set:" then
                requested = queued == body
                break
            end
        end
        if not requested and not SC:SendPepeQueued(body, nil, owner) then return false end
    end
    local last = SC.pepe.sel
    if SC.pepe.sentMask and GetTime() - SC.pepe.sentAt < 5 then last = SC.pepe.sentMask end
    for i = #pepeQueue, 1, -1 do
        local queued = pepeQueue[i].body:match("^perks:(%d+)$")
        if queued then last = tonumber(queued); break end
    end
    if safeMask ~= last then
        if not SC:SendPepeQueued(string.format("perks:%d", safeMask), nil, owner) then return false end
        SetStatus(string.format("Запрошен набор Пепе, бонусов %d из %d.", used, maxSlots))
    end
    return true
end

function SC:TogglePepeSummon()
    SC:SyncPepeFromGlobal()
    if (SC.pepe.cur or 0) > 0 then
        SC.pepe.prevSkin = SC.pepe.cur
        if not SC:SendPepeQueued("off") then return false end
    else
        local sk = SC.pepe.prevSkin or 1
        if not HasBit(SC.pepe.mask or 0, sk - 1) then
            for i = 1, 21 do
                if HasBit(SC.pepe.mask or 0, i - 1) then sk = i; break end
            end
        end
        if sk > 0 and (SC.pepe.mask or 0) > 0 then
            if not SC:SendPepeQueued("set:" .. tostring(sk)) then return false end
        end
    end
    NotifyUI()
end

local TIER_TIMEOUT = "Сервер не подтвердил сложность. Проверяю текущий уровень."

local pendingMode, epicOffAck
local function TierReadSerial()
    return AP.GetReadSerial and AP:GetReadSerial(stateReads.tier[1], "") or 0
end
local confirmedTierRead = 0
local TIER_UNKNOWN = "Сначала проверю текущий уровень. После ответа выберите сложность."

local function WaitForTier(lvl)
    local request = { level = lvl }
    pendingTier = request
    AP.After(5, function()
        if pendingTier ~= request then return end
        pendingTier = nil
        SC.dung.tierLoaded = false
        SC.dung.tier = 0
        SetStatus(TIER_TIMEOUT)
        EnqueueState("tier", true)
    end, "ttp_tier_confirmation")
end

local function ReadMythic()
    if type(GetDungeonDifficulty) ~= "function" then return SC.dung.mythic end
    local active = GetDungeonDifficulty() == 3
    if not active then epicOffAck = nil end
    return active and not epicOffAck
end

local function ReceiveDungeonTier(level)
    local requested = pendingTier
    GotState("tier")
    local serial = TierReadSerial()
    if serial > confirmedTierRead then confirmedTierRead = confirmedTierRead + 1 end
    if requested and requested.level ~= level then
        -- A native read or another setter may still have a response in flight.
        -- Never unlock a second reset solely on a contradictory response.
        SetStatus("Сервер сообщил уровень «" .. AP.Rules.Difficulties[level].name .. "». Жду подтверждения смены.")
        return
    end
    pendingTier = nil
    SC.dung.tier, SC.dung.tierLoaded = level, true
    if requested or SC.statusLine == TIER_TIMEOUT or SC.statusLine == TIER_UNKNOWN then
        SetStatus("")
    else
        NotifyUI()
    end
end

function SC:SetDungeonTier(lvl)
    lvl = tonumber(lvl)
    if not lvl or lvl < 1 or lvl > 4 or lvl ~= math_floor(lvl) then return false end
    if pendingTier then return pendingTier.level == lvl end
    if pendingMode then return false end
    -- Reads and writes share the same response and carry no request ID.
    if not self.dung.tierLoaded or TierReadSerial() ~= confirmedTierRead then
        local last = AP.GetLastReadAt and AP:GetLastReadAt(stateReads.tier[1], "")
        if last and GetTime() - last >= 5 then
            -- Lose a missing read, never retry a write.
            confirmedTierRead = TierReadSerial()
            self.dung.tierLoaded, self.dung.tier = false, 0
        elseif last and TierReadSerial() ~= confirmedTierRead then
            SetStatus(TIER_UNKNOWN)
            return false
        end
        SetStatus(TIER_UNKNOWN)
        EnqueueState("tier", true)
        return false
    end
    local mythic = ReadMythic()
    -- Either setter resets non-raid instance saves, even if the tier did not change.
    if self.dung.tier == lvl and not (mythic and lvl > 1) then return true end
    if epicOffAck then return false end
    if type(IsInInstance) == "function" then
        local inside, kind = IsInInstance()
        if inside and (kind == "party" or kind == "raid") then
            SetStatus("Выйдите из подземелья или рейда для смены уровня.")
            return false
        end
    end
    local body = tostring(lvl)
    if Recent("ACMSG_DUNGEON_LEVEL_SET", body, 0.51) or Recent("ACMSG_MPLUS_DLEVEL", body, 0.51) then return true end
    if mythic and Recent("ACMSG_MPLUS_DLEVEL", nil, 0.51) then
        SetStatus("Подождите смены уровня подземелья.")
        return false
    end
    local op = mythic and "ACMSG_MPLUS_DLEVEL" or "ACMSG_DUNGEON_LEVEL_SET"
    local send = mythic and SendSrv or SendAddonWhisp
    if not send(op, body) then return false end
    WaitForTier(lvl)
    NotifyUI()
    return true
end

function SC:ToggleMythic()
    if pendingTier then return false end
    local active = ReadMythic()
    if epicOffAck then return false end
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
    local nextVal = not active
    if pendingMode then
        if not pendingMode.target then return false end
        nextVal = false
    end
    if nextVal and (nRaid > 0 or nParty > 0) then
        SetStatus("|cffff8040Эпохальный режим доступен только вне группы (соло).|r")
        return false
    end
    if not nextVal and ((nRaid > 0 and type(IsRaidLeader) == "function" and not IsRaidLeader())
       or (nRaid == 0 and nParty > 0 and type(IsPartyLeader) == "function" and not IsPartyLeader())) then
        SetStatus("|cffff8040Переключать эпохальный режим может только лидер группы.|r")
        return false
    end
    local ok, result = false, nil
    if type(SetDungeonDifficulty) == "function" then
        ok, result = pcall(SetDungeonDifficulty, nextVal and 3 or 1)
        ok = ok and result ~= false
    elseif nextVal then
        ok = SendSrv("ACMSG_MPLUS_EPIC", "1")
    end
    if ok then
        local change = { target = nextVal }
        pendingMode = change
        SC.dung.mythic = ReadMythic()
        -- Hardmode treats any MPLUS_EPIC body (even "0") as enable.
        -- Let the native difficulty change settle before the enable-only fallback.
        if nextVal and type(SetDungeonDifficulty) == "function" then
            AP.After(0.65, function()
                if pendingMode ~= change then return end
                if ReadMythic() then
                    pendingMode, SC.dung.mythic = nil, true
                    NotifyUI()
                    return
                end
                if TTP.IsInCombat() or (type(IsInInstance) == "function" and IsInInstance())
                    or (type(GetNumPartyMembers) == "function" and GetNumPartyMembers() > 0)
                    or (type(GetNumRaidMembers) == "function" and GetNumRaidMembers() > 0) then
                    SC.dung.mythic = false
                    NotifyUI()
                    return
                end
                if Recent("ACMSG_MPLUS_EPIC", nil, 1) then return end
                if not SendSrv("ACMSG_MPLUS_EPIC", "1") then
                    SC.dung.mythic = false
                    SetStatus("Не удалось отправить запрос эпохального режима.")
                end
            end, "ttp_epic_fallback")
        end
        AP.After(2.5, function()
            if pendingMode ~= change then return end
            pendingMode, SC.dung.mythic = nil, ReadMythic()
            NotifyUI()
        end, "ttp_epic_check")
    else
        SetStatus("|cffff8040Не удалось переключить сложность (нужен лидер группы/вне боя).|r")
    end
    NotifyUI()
    return ok
end

local function SharedLootOnly()
    return AP.isHardmode and not SC.dung.aoeLoaded
end

function SC:ToggleAoELoot()
    if pendingLoot then return false end
    if SharedLootOnly() then
        SetStatus("На Hardmode добычу объединяет сервер. Персональный переключатель не подтверждён.")
        return false
    end
    local previous = self.dung.aoeLoot
    local current = previous
    if current == nil then
        current = type(GetCVar) == "function" and GetCVar("aoeLootEnabled") == "1"
    end
    local body = current and "0" or "1"
    if Recent("ACMSG_AOE_LOOT_TOGGLE", body, 0.5) then return false end
    if not SendAddonWhisp("ACMSG_AOE_LOOT_TOGGLE", body) then return false end

    local request = { previous = previous, desired = not current }
    pendingLoot = request
    self.dung.aoeLoot = request.desired
    NotifyUI()
    AP.After(LOOT_TIMEOUT, function()
        if pendingLoot ~= request then return end
        pendingLoot = nil
        SC.dung.aoeLoot = request.previous
        SetStatus(LOOT_TIMEOUT_TEXT)
    end, "ttp_aoe_confirmation")
    return true
end

---------------------------------------------------------------------------
-- 4. Track 3: Unified Build Presets (Spec + Peark + SetForge)
---------------------------------------------------------------------------
local NEED_PERKS = "Откройте окно перков и дождитесь загрузки текущей специализации."
local function Integer(n, minimum)
    return IsFiniteNum(n) and n >= minimum and n == math_floor(n)
end

local function ReadyPerks(group)
    local s = perkSnapshot
    return s and s.group == group and s.progress == PearkProgress and s.sets == PearkSets
        and s.token == PearkDataRequestToken and PEARK_DATA_LOADING == false
end

local function ReadPerks(group)
    if not ReadyPerks(group) then return nil, NEED_PERKS end
    local snapshot, categories, active = perkSnapshot, {}, {}
    for _, row in pairs(snapshot.sets) do
        if type(row) ~= "table" or not Integer(row.id, 1) or not Integer(row.categoryID, 1)
            or categories[row.id] then return nil, NEED_PERKS end
        if not (snapshot.SET[row.id] or snapshot.CATEGORY[row.categoryID] or snapshot.SUBCATEGORY[row.subcategoryID]) then
            categories[row.id] = row.categoryID
        end
    end
    for key, info in pairs(snapshot.progress) do
        local id = tonumber(key)
        if not Integer(id, 1) or type(info) ~= "table" or type(info.active) ~= "boolean"
            or active[id] ~= nil then return nil, NEED_PERKS end
        if info.active and not categories[id] then return nil, "Недоступен активный перк #" .. id .. "." end
        active[id] = info.active
    end
    -- Hardmode AddonIO sends PROGRESS for every SET, including inactive
    -- and rank-zero perks. A missing row must not erase a saved choice.
    for id in pairs(categories) do
        if active[id] == nil then return nil, NEED_PERKS end
    end
    return { active = active, categories = categories }
end

-- PearkFrame increments the token before sending. RESET/DONE carry no
-- group or request ID, so a response cannot establish its own identity.
local function OnPerkRequest()
    local group = ActiveGroup()
    if perkRequest then
        -- Overlapping requests before RESET are ambiguous. Discard both
        -- responses and require a fresh read before authorizing a build.
        group = nil
        if pendingSpec then
            pendingSpec = nil
            SetStatus("Запросы перков пересеклись. Обновите перки и повторите выбор набора.")
        end
    end
    perkRequest = { group = group, token = PearkDataRequestToken }
    perkSnapshot, perkLoading = nil, nil
    if buildRunning then StopBuild("Перки загружаются заново. Набор остановлен.") end
end

local function ObservePerks(prefix, msg)
    if prefix == "ASMSG_PERK_DATA_RESET" then
        local request = perkRequest
        perkRequest, perkSnapshot, perkLoading = nil, nil, nil
        if buildRunning then StopBuild("Перки загружаются заново. Набор остановлен.") end
        if not request or not request.group or request.group ~= ActiveGroup()
            or request.token ~= PearkDataRequestToken then return end
        request.SET, request.CATEGORY, request.SUBCATEGORY = {}, {}, {}
        perkLoading = request
    elseif prefix == "ASMSG_PERK_DATA_DONE" then
        local snapshot = perkLoading
        perkLoading = nil
        if not snapshot or not snapshot.group or snapshot.group ~= ActiveGroup()
            or snapshot.token ~= PearkDataRequestToken or PEARK_DATA_LOADING ~= false
            or type(PearkProgress) ~= "table" or type(PearkSets) ~= "table" then return end
        snapshot.progress, snapshot.sets = PearkProgress, PearkSets
        perkSnapshot = snapshot
        if snapshot.incomplete or not ReadPerks(snapshot.group) then perkSnapshot = nil end
    elseif perkLoading and prefix == "ASMSG_PERK_PROGRESS" then
        if not msg:match("^%d+:%d+:%d+:%d+:%d+:[01]$") then perkLoading.incomplete = true end
    elseif perkLoading then
        local kind = prefix:match("^ASMSG_PERK_(%u+)_BLOCK$")
        local id = kind and tonumber(msg)
        if id and perkLoading[kind] then perkLoading[kind][id] = true end
    end
end

local function Permanent(id)
    return PerkInformAlwaysActive and PerkInformAlwaysActive[id]
end

local function ValidOption(id)
    local required = PerkInformRequiredTargetOption and PerkInformRequiredTargetOption[id]
    local value = tonumber(PearkTargetOptions and PearkTargetOptions[id]) or 0
    if value == 0 then return not required end
    local options = PerkInformTargetOptions and PerkInformTargetOptions[id]
    if not Integer(value, 1) or type(options) ~= "table" then return false end
    -- PearkFrame encodes a single ordinary value plus combinable bits.
    local ordinary, picked = value, 0
    for _, opt in ipairs(options) do
        if opt.combinable and Integer(opt.value, 1) and bit.band(ordinary, opt.value) == opt.value then
            ordinary, picked = ordinary - opt.value, picked + 1
        end
    end
    local limit = PerkInformTargetOptionLimit and PerkInformTargetOptionLimit[id]
    if limit and picked > limit then return false end
    if ordinary == 0 then return true end
    for _, opt in ipairs(options) do
        if not opt.combinable and opt.value == ordinary then return true end
    end
    return false
end

local function PlanPerks(group, preset)
    local plan, err = ReadPerks(group)
    if not plan then return nil, err end
    local wanted, counts = {}, {}
    for _, value in ipairs(preset.pearkSetIds) do wanted[tonumber(value)] = true end
    for id, on in pairs(plan.active) do
        if on and Permanent(id) then wanted[id] = true end
    end
    local enable, disable, selected = {}, {}, false
    for id in pairs(wanted) do
        local category = plan.categories[id]
        if not category or plan.active[id] == nil then return nil, "Перк #" .. id .. " недоступен." end
        if not plan.active[id] then
            if Permanent(id) or (PerkInformActivationLocked and PerkInformActivationLocked[id]) then
                return nil, "Активация перка #" .. id .. " недоступна."
            end
            enable[#enable + 1] = id
        end
        if not Permanent(id) then
            selected = true
            local saved = preset.pearkOptions and preset.pearkOptions[id]
            local actual = tonumber(PearkTargetOptions and PearkTargetOptions[id]) or 0
            if not ValidOption(id) or (saved and saved ~= actual) then
                return nil, "Проверьте вариант перка #" .. id .. " в окне перков."
            end
        end
        -- Hardmode PerkMgr: Miscellaneous (6) alone is uncapped.
        counts[category] = (counts[category] or 0) + 1
        if category ~= 6 and counts[category] > 5 then
            return nil, "В категории #" .. category .. " можно выбрать до 5 перков."
        end
    end
    -- Old captures could contain only always-on IDs. They never authorized
    -- removal of every switchable perk.
    if not selected and not preset.emptyConfirmed then
        return nil, "В наборе только постоянные перки. Сохраните его заново."
    end
    for id, on in pairs(plan.active) do
        if on and not wanted[id] then disable[#disable + 1] = id end
    end
    table.sort(disable)
    table.sort(enable)
    plan.enable, plan.disable = enable, disable
    return plan
end

-- The native frame initializes its price to "free", before receiving PRICE.
-- Only describe a price from the current visit. Never submit APPLY or edit
-- the draft. The player chooses the recipe and pays in Tordan's window.
local forgePrice, forgeRefresh
local function ObserveForge(prefix, msg)
    if prefix == "ASMSG_SFORGE_OPEN" then
        forgePrice = nil
    elseif prefix == "ASMSG_SFORGE_RESULT" then
        local op, code = strsplit("\t", msg)
        -- RESULT contains no branch identity. Wait for the new active recipe.
        if (op == "APPLY" or op == "RESET") and code == "OK" then forgeRefresh = {} end
    elseif prefix == "ASMSG_SFORGE_BRANCH" and forgeRefresh then
        local tree, v2, v4 = msg:match("^([012])\t(%d+)\t(%d+)\t")
        if tree then forgeRefresh[tonumber(tree)] = {tonumber(v2), tonumber(v4)} end
    elseif prefix == "ASMSG_SFORGE_BRANCH_END" and forgeRefresh then
        local tree = tonumber(msg:match("^([012])\t"))
        local updated = tree and forgeRefresh[tree]
        local sf = rawget(_G, "PRIME_SetForge")
        local branch = updated and sf and sf.branches and sf.branches[tree]
        if branch and sf.activeTree == tree and branch.v2 == updated[1] and branch.v4 == updated[2] then
            forgeRefresh = nil
        else
            forgeRefresh = {}
        end
    elseif prefix == "ASMSG_SFORGE_PRICE" then
        local first, change, currency, free = msg:match("^(%d+)\t(%d+)\t(%d+)\t([01])$")
        forgePrice = first and {forge = tonumber(first), reforge = tonumber(change),
            cur = tonumber(currency), free = free == "1", received = GetTime()} or nil
    end
end

local function ForgeCost(sf, first)
    local p, shown = forgePrice, sf.price
    if not (sf.F and sf.F.IsShown and sf.F:IsShown()) or sf.serverClosed then
        return "Откройте кузницу у Тордана."
    end
    if not (p and shown and GetTime() - p.received < 5 and p.cur == shown.cur and p.forge == shown.forge and p.reforge == shown.reforge
        and p.free == shown.free) then return "Цена у Тордана ещё неизвестна." end
    local cost = first and p.forge or p.reforge
    if p.free then return "У Тордана бесплатно." end
    if not Integer(cost, 1) then return "Цена у Тордана ещё неизвестна." end
    if p.cur == 0 then
        local text = type(sf.Money) == "function" and sf.Money(cost) or (cost .. " мед.")
        return "У Тордана " .. text .. "."
    end
    local have = type(GetItemCount) == "function" and GetItemCount(p.cur)
    local unit = p.cur == 70020 and "эссенций эпох" or ("шт. предмета #" .. p.cur)
    return string.format("У Тордана нужно %d %s%s.", cost, unit,
        have and (", есть " .. have .. (have < cost and " - не хватает" or "")) or "")
end

local function ForgeBranch(tree)
    local sf = rawget(_G, "PRIME_SetForge")
    if forgeRefresh or type(sf) ~= "table" or type(sf.branches) ~= "table" or not sf.branchKnown
        or sf.busy or sf.waiting or sf.refreshAt or (sf.pendBranch and next(sf.pendBranch)) then return end
    local b = sf.branches[tree]
    if sf.activeTree ~= tree or type(b) ~= "table" or b.tree ~= tree or not b.active
        or not Integer(b.v2, 0) or not Integer(b.v4, 0) or ((b.v2 == 0) ~= (b.v4 == 0)) then return end
    return b, sf
end

local function CheckForge(preset)
    local tree, v2, v4 = preset.sfTree, preset.sfV2, preset.sfV4
    if tree == nil then return end
    local b, sf = ForgeBranch(tree)
    if not b then return "Проверьте активный комплект #" .. tree .. " и откройте кузницу у Тордана." end
    local pair = string.format("Ковка #%d, сейчас %d+%d, нужно %d+%d. ", tree, b.v2, b.v4, v2, v4)
    if v2 > 0 then
        if not (sf.allowKnown and sf.allowSet and sf.allowSet[v2] and sf.allowSet[v4]) then
            return pair .. "Проверьте доступность бонусов у Тордана."
        end
    end
    if b.v2 == v2 and b.v4 == v4 then return end
    if v2 == 0 then return pair .. "Сначала сбросьте рецепт у Тордана вручную." end
    return pair .. ForgeCost(sf, b.v2 == 0) .. " Сначала смените рецепт вручную."
end

function SC:CaptureBuildPreset(idx, customName)
    idx = tonumber(idx) or 1
    if pendingSpec or buildRunning or TTP.IsInCombat() then
        SetStatus("Дождитесь выхода из боя и окончания смены набора.")
        return
    end
    local db = EnsureSCDB()
    local specGroup = ActiveGroup()
    local data, err = ReadPerks(specGroup)
    if not data then SetStatus(err); return end
    local currencyIdx = specGroup > 2 and SelectedCurrency() or -1
    local pearkIds, options = {}, {}
    for id, on in pairs(data.active) do
        if on and not Permanent(id) then
            if not ValidOption(id) then SetStatus("Проверьте вариант перка #" .. id .. "."); return end
            pearkIds[#pearkIds + 1] = id
            if PerkInformTargetOptions and PerkInformTargetOptions[id] then
                options[id] = tonumber(PearkTargetOptions and PearkTargetOptions[id]) or 0
            end
        end
    end
    table.sort(pearkIds)
    if #pearkIds == 0 and not (IsShiftKeyDown and IsShiftKeyDown()) then
        SetStatus("Нет выбранных перков. Для сохранения пустого набора нажмите Shift + «Сохранить».")
        return
    end

    local sfTree, sfV2, sfV4 = nil, 0, 0
    local sf = rawget(_G, "PRIME_SetForge")
    local previous = db.buildPresets[idx]
    if (type(previous) == "table" and previous.sfTree ~= nil)
        or (type(sf) == "table" and (sf.activeTree ~= nil or sf.busy or sf.waiting)) then
        local branch = type(sf) == "table" and ForgeBranch(sf.activeTree)
        if not branch then SetStatus("Дождитесь ответа кузницы перед сохранением."); return end
        sfTree, sfV2, sfV4 = branch.tree, branch.v2, branch.v4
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
        pearkOptions = next(options) and options or nil,
        emptyConfirmed = #pearkIds == 0 or nil,
        sfTree = sfTree,
        sfV2 = sfV2,
        sfV4 = sfV4,
    }
    db.buildPresets[idx] = preset
    SetStatus(string.format("Набор #%d сохранен: %s | Таланты: %d | Ковка: %s",
        idx, specTitle, #pearkIds, sfTree and (sfV2 .. "+" .. sfV4) or "-"))
    return preset
end

local function ValidPreset(preset)
    if type(preset) ~= "table" or type(preset.pearkSetIds) ~= "table" then return false end
    -- ipairs would silently stop at the first missing index and the diff
    -- would deactivate all subsequent perks in a damaged saved preset.
    local count, last = 0, 0
    for key, value in pairs(preset.pearkSetIds) do
        if not IsFiniteNum(key) or key < 1 or key ~= math_floor(key) then return false end
        local id = tonumber(value)
        if not IsFiniteNum(id) or id < 1 or id ~= math_floor(id) then return false end
        count, last = count + 1, math_max(last, key)
    end
    if count ~= last or (count == 0 and preset.emptyConfirmed ~= true)
        or (count > 0 and preset.emptyConfirmed) then return false end
    if preset.pearkOptions ~= nil then
        if type(preset.pearkOptions) ~= "table" then return false end
        for id, value in pairs(preset.pearkOptions) do
            if not Integer(id, 1) or not Integer(value, 0) then return false end
        end
    end
    for _, field in ipairs({"sfTree", "sfV2", "sfV4"}) do
        local n = preset[field]
        if n ~= nil and (not IsFiniteNum(n) or n < 0 or n ~= math_floor(n)) then return false end
    end
    local tree, v2, v4 = preset.sfTree, preset.sfV2, preset.sfV4
    if tree == nil then
        if (v2 or 0) > 0 or (v4 or 0) > 0 then return false end
    elseif tree > 2 or not v2 or not v4 or ((v2 == 0) ~= (v4 == 0)) then
        return false
    end
    local group = tonumber(preset.specGroup)
    return IsFiniteNum(group) and group > 0 and group == math_floor(group)
end

local ApplyPreset

local function CheckSpec(request)
    if pendingSpec ~= request then return end
    local current = ActiveGroup()
    if TTP.IsInCombat() or EnsureSCDB().buildPresets[request.index] ~= request.preset
        or (current and current ~= request.group and (request.arrived or current ~= request.from)) then
        pendingSpec = nil
        SetStatus("Смена набора прервана. Проверьте текущую специализацию.")
        return
    elseif GetTime() >= request.deadline then
        pendingSpec = nil
        SetStatus(current == request.group and ("Спек #" .. current .. " активен. Перки не загружены, набор остановлен.")
            or "Клиент не подтвердил специализацию. Набор остановлен.")
        return
    elseif current == request.group then
        request.arrived = true
        if ReadyPerks(current) then
            pendingSpec = nil
            ApplyPreset(request.index, true)
            return
        end
        -- PearkFrame refreshes on opening its window, not on all spec changes.
        if not request.asked and not perkRequest and not perkLoading and not PEARK_DATA_LOADING then
            request.asked = true
            SendSrv("ACMSG_PERK_DATA_REQUEST", type(GetLocale) == "function" and GetLocale() or "")
        end
    end
    AP.After(SPEC_POLL, function() CheckSpec(request) end, "ttp_check_spec")
end

local function StartSpecChange(idx, preset, group, current)
    -- Additional groups use currency selected inside C_Talent. No authoritative
    -- price is available here, so changes to them stay in the talent window.
    if group > 2 then
        SetStatus("Для спека #" .. group .. " проверьте цену и переключитесь в окне талантов. Затем примените набор.")
        return false
    end
    local ct = rawget(_G, "C_Talent")
    local setter = type(SetActiveTalentGroup) == "function" and SetActiveTalentGroup
        or (type(ct) == "table" and ct.SetActiveTalentGroup)
    local available = ReadTalentNumber(GetNumTalentGroups)
    if type(setter) ~= "function" or (available and group > available) then
        SetStatus("Смена специализации недоступна в этом клиенте.")
        return false
    end
    local body = string.format("%d:-1", group)
    if not Recent("ACMSG_ACTIVATE_SPEC", body, 0.6) then
        local ok, result = pcall(setter, group)
        if not ok or result == false then
            SetStatus("Не удалось переключить специализацию.")
            return false
        end
    end
    local request = {
        index = idx, group = group, from = current, preset = preset,
        deadline = GetTime() + SPEC_TIMEOUT,
    }
    pendingSpec = request
    SetStatus("Ожидание специализации #" .. group .. " и перков...")
    AP.After(SPEC_POLL, function() CheckSpec(request) end, "ttp_check_spec")
    return true
end

local function QueuePerks(ids, enable)
    for _, id in ipairs(ids) do
        buildQueue[#buildQueue + 1] = {
            perk = id, enable = enable,
            reply = enable and "ASMSG_PERK_TASK_STARTED" or "ASMSG_PERK_TASK_STOPPED",
        }
    end
end

ApplyPreset = function(idx, switched)
    if buildRunning or pendingSpec then return false end
    local preset = EnsureSCDB().buildPresets[idx]
    if not preset then
        SetStatus("Набор #" .. idx .. " пуст. Сначала сохраните его.")
        return false
    end
    if not ValidPreset(preset) then
        SetStatus("Проверьте и заново сохраните набор #" .. idx .. ".")
        return false
    end
    if TTP.IsInCombat() then
        SetStatus("Смена набора невозможна в бою.")
        return false
    end

    local target, current = tonumber(preset.specGroup), ActiveGroup()
    if not current or (switched and target ~= current) then
        SetStatus("Не удалось подтвердить специализацию.")
        return false
    end
    local plan, err = PlanPerks(current, preset)
    err = err or CheckForge(preset)
    if err then
        if switched then err = "Спек #" .. current .. " активен. " .. err end
        SetStatus(err)
        TTP.Print(err)
        return false
    end
    if not switched and #preset.pearkSetIds == 0 and not (IsShiftKeyDown and IsShiftKeyDown()) then
        SetStatus("Для отключения всех сменных перков нажмите Shift + «Применить».")
        return false
    end
    if target ~= current then return StartSpecChange(idx, preset, target, current) end
    if #plan.disable == 0 and #plan.enable == 0 then
        SetStatus("Набор #" .. idx .. " уже полностью активен.")
        return true
    end
    buildQueue, buildGroup = {}, target
    build = { expected = plan.active, done = switched and {"спек #" .. current} or {} }
    build.validate = function()
        if EnsureSCDB().buildPresets[idx] ~= preset or not ValidPreset(preset) then return "Набор изменился." end
        local live, reason = PlanPerks(target, preset)
        if not live then return reason end
        for id, on in pairs(build.expected) do
            if live.active[id] ~= on then return "Состояние перка #" .. id .. " изменилось. Набор остановлен." end
        end
        if #live.enable + #live.disable ~= #buildQueue then return "Состав набора изменился. Проверьте перки." end
        for i, step in ipairs(buildQueue) do
            local on = i > #live.disable
            local id = on and live.enable[i - #live.disable] or live.disable[i]
            if step.enable ~= on or step.perk ~= id then return "Изменился порядок смены перков. Набор остановлен." end
        end
        return CheckForge(preset)
    end
    QueuePerks(plan.disable, false)
    QueuePerks(plan.enable, true)
    buildRunning = true
    queueDriver:Show()
    return RunNextBuildStep() ~= false
end

function SC:ApplyBuildPreset(idx)
    return ApplyPreset(tonumber(idx) or 1)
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
    local nk = SC.neck
    if not AP.Rules.TrackXP(nk, lvl, xp, nxt, GetTime()) then return end
    if mx ~= nil then nk.maxLvl = mx end
    if bp ~= nil then nk.bonusPct = bp end
end

local function ForgetMerchantSwap(db)
    local p = SC.pepe
    p.lastMerchSwap, p.lastMerchWasOff, p.merchantSent, p.restoring = nil, nil, nil, nil
    db.pendingMerchRestoreByChar[db._charKey] = nil
end

function SC:_RestorePendingMerchantPepe(db, fromReply)
    local p = self.pepe
    local saved = db.pendingMerchRestoreByChar[db._charKey]
    local mask, wasOff = p.lastMerchSwap, p.lastMerchWasOff
    if mask == nil and type(saved) == "table" then mask, wasOff = saved.mask, saved.wasOff end
    if mask == nil or p.merchantOpen then return false end
    local mf = rawget(_G, "MerchantFrame")
    if type(mf) == "table" and type(mf.IsShown) == "function" and mf:IsShown() then return false end
    self:SyncPepeFromGlobal()
    if (p.mask or 0) == 0 then return false end
    local prev = self:SanitizePepeMask(mask)
    local sent = (not p.restoring and not p.merchantSent)
        or (p.restoring and p.restoring.perksSent and (not wasOff or p.restoring.offSent))
    if fromReply and sent and p.sel == prev and (not wasOff or p.cur == 0) then
        CancelPepeJobs("restore")
        ForgetMerchantSwap(db)
        return true
    end
    if p.restoring or TTP.IsInCombat() then return false end
    local restore = {}
    p.restoring = restore
    local function failed()
        if p.restoring == restore then
            CancelPepeJobs("restore")
            p.restoring = nil
        end
    end
    -- A queued message is not a receipt. Keep the per-character record through
    -- combat, /reload and transport failures until both values are confirmed.
    if not self:SendPepeQueued(string.format("perks:%d", prev), failed, "restore")
        or (wasOff and not self:SendPepeQueued("off", failed, "restore")) then
        failed()
        return false
    end
    AP.After(8, function()
        if p.restoring ~= restore then return end
        failed()
        SetStatus("Пепе не подтвердил возврат набора. Прежний выбор сохранён.")
    end, "ttp_pepe_restore")
    return true
end

---------------------------------------------------------------------------
-- 6. Event Listener (CHAT_MSG_ADDON + Combat Metrics + Auto-Pepe Merchant)
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_DIFFICULTY_CHANGED")
ev:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("PLAYER_FOCUS_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:RegisterEvent("CHAT_MSG_ADDON")

-- custom_hm64::ShowDamage sends a replacement immediately BEFORE the matching
-- combat log entry, and attributes pet/guardian hits to the owner. Normal hits
-- have no replacement. Keep at most one marker, never a per-GUID history.
local function NewMeter(now, inCombat)
    return { active = inCombat, startAt = now, totalDmg = 0, peakHit = 0, dps = 0,
        lastUiAt = 0, combatEndAt = 0 }
end

local function PendingOpening(m, now)
    return m.opening and now - m.startAt <= 3
end

local function RecordDamage(amt, dest, replacement)
    if not IsFiniteNum(amt) or amt < 0 or amt % 1 ~= 0 then return end
    local now, m = GetTime(), SC.mtr
    if amt == 0 then
        if not replacement then m.replaced = nil end
        return
    end
    local trailing = not m.active and (m.combatEndAt or 0) > 0 and now - m.combatEndAt <= 3
    if not m.active and not trailing and not PendingOpening(m, now) then
        m = NewMeter(now, false)
        m.opening = true
        SC.mtr = m
    end
    if not replacement and m.replaced then
        -- Both messages are generated by the same hit. If its combat log
        -- event was filtered, never consume a later swing on the same target.
        local paired = now - m.replacedAt <= 0.25 and m.replaced == NormGuidHex(dest)
        m.replaced = nil
        if paired then return end
    end
    if replacement then m.replaced, m.replacedAt = NormGuidHex(dest), now end
    m.totalDmg = m.totalDmg + amt
    m.peakHit = math.max(m.peakHit, amt)
    m.dps = m.totalDmg / math_max(1, (trailing and m.combatEndAt or now) - m.startAt)
    if now - m.lastUiAt >= 0.25 and SC.panel and SC.panel:IsShown() then
        m.lastUiAt = now
        SC.panel:Refresh()
    end
end

local damageEvents = { SWING_DAMAGE = true, SPELL_DAMAGE = true, RANGE_DAMAGE = true,
    SPELL_PERIODIC_DAMAGE = true, DAMAGE_SHIELD = true, DAMAGE_SPLIT = true }
if AP.isHardmode then ev:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED") end
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- Interface 30300: source flags #5, dest GUID #6, amount #9 or #12.
        if not damageEvents[a2] then return end
        local flags, dest, _, _, swing, _, _, spell = ...
        if (type(flags) == "number" and bit.band(flags, 1) == 1) or (a3 and a3 == UnitGUID("player")) then
            RecordDamage(tonumber(a2 == "SWING_DAMAGE" and swing or spell), dest, false)
        end
    elseif event == "PLAYER_LOGIN" then
        local db = EnsureSCDB()
        SC.pepe.merchantOpen = false
        if type(GetDungeonDifficulty) == "function" then
            SC.dung.mythic = ReadMythic()
        end
        if type(AP.After) == "function" then
            AP.After(5.2, function()
                SC:RequestAllStates(false, { login = true })
            end, "ttp_login_sync")
        else
            SC:RequestAllStates(false, { login = true })
        end
        SC:UpdateHUDVisibility()
        SC:RefreshQNCHighlight()
        SC:_RestorePendingMerchantPepe(db)
    elseif event == "PLAYER_ENTERING_WORLD" then
        SC.pepe.merchantOpen = false
        if type(GetDungeonDifficulty) == "function" then
            SC.dung.mythic = ReadMythic()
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
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if buildRunning then StopBuild("Специализация изменилась. Набор остановлен.") end
        -- Invalidate even when both getters still return the old group.
        expectedGroup = tonumber(a1)
        if not Integer(expectedGroup, 1) then expectedGroup = nil end
        perkSnapshot, perkLoading = nil, nil
        if perkRequest then perkRequest.group = nil end
        if pendingSpec and expectedGroup and pendingSpec.group ~= expectedGroup then
            pendingSpec = nil
            SetStatus("Выбрана другая специализация. Набор остановлен.")
        end
    elseif event == "PLAYER_DIFFICULTY_CHANGED" then
        if type(GetDungeonDifficulty) == "function" then
            SC.dung.mythic = ReadMythic()
            if pendingMode and pendingMode.target == SC.dung.mythic then pendingMode = nil end
            NotifyUI()
        end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
        SC:RefreshQNCHighlight()
        if hudFrame and hudFrame:IsShown() then SC:UpdateHUDTick() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if pendingSpec then
            pendingSpec = nil
            SetStatus("Смена набора прервана из-за боя. Проверьте текущую специализацию.")
        end
        if buildRunning then StopBuild("Смена набора прервана из-за боя.") end
        if PendingOpening(SC.mtr, GetTime()) then
            SC.mtr.active, SC.mtr.opening = true, nil
        else
            SC.mtr = NewMeter(GetTime(), true)
        end
        NotifyUI()
    elseif event == "PLAYER_REGEN_ENABLED" then
        SC.mtr.active, SC.mtr.opening = false, nil
        SC.mtr.combatEndAt = GetTime()
        SC.mtr.dps = SC.mtr.totalDmg / math_max(1, SC.mtr.combatEndAt - SC.mtr.startAt)
        local db = EnsureSCDB()
        SC:_RestorePendingMerchantPepe(db)
        NotifyUI()
    elseif event == "MERCHANT_SHOW" then
        local db = EnsureSCDB()
        SC.pepe.merchantOpen = true
        CancelPepeJobs("restore")
        SC.pepe.restoring = nil
        SC:SyncPepeFromGlobal()
        if db.autoPepeMerchant and not TTP.IsInCombat() and (SC.pepe.mask or 0) > 0 then
            local ck = db._charKey
            local existPend = (type(db.pendingMerchRestoreByChar) == "table" and ck) and db.pendingMerchRestoreByChar[ck] or nil
            if SC.pepe.lastMerchSwap == nil then
                if type(existPend) == "table" and existPend.mask ~= nil then
                    SC.pepe.lastMerchSwap = existPend.mask
                    SC.pepe.lastMerchWasOff = existPend.wasOff and true or false
                else
                    SC.pepe.merchantSent = false
                    SC.pepe.lastMerchSwap = SC.pepe.sel
                    SC.pepe.lastMerchWasOff = ((SC.pepe.cur or 0) == 0)
                    if type(db.pendingMerchRestoreByChar) == "table" and ck then
                        db.pendingMerchRestoreByChar[ck] = { mask = SC.pepe.sel, wasOff = SC.pepe.lastMerchWasOff }
                    end
                end
            end
            SC:ApplyPepePreset("merchant", "merchant")
        end
    elseif event == "MERCHANT_CLOSED" then
        SC.pepe.merchantOpen = false
        CancelPepeJobs("merchant")
        local db = EnsureSCDB()
        if SC.pepe.merchantSent == false and SC.pepe.sel == SC.pepe.lastMerchSwap
            and (SC.pepe.cur == 0) == SC.pepe.lastMerchWasOff then
            ForgetMerchantSwap(db)
        else
            SC:_RestorePendingMerchantPepe(db)
        end
    elseif event == "CHAT_MSG_ADDON" and type(a1) == "string" then
        if not IsServerAddonMsg(a3, a4) then return end
        if a1 == "ASMSG_PRIMEMTR" then
            local sg, dest, amt = strsplit("\t", tostring(a2 or ""))
            local me = type(UnitGUID) == "function" and UnitGUID("player")
            if sg and me and dest and amt and amt:match("^%d+$") and NormGuidHex(sg) == NormGuidHex(me) then
                RecordDamage(tonumber(amt), dest, true)
            end
            return
        end
        local msg = tostring(a2 or "")
        if a1:sub(1, 11) == "ASMSG_PERK_" then
            ObservePerks(a1, msg)
            if awaitingBuild then ConfirmBuildStep(a1, msg) end
        elseif a1:sub(1, 13) == "ASMSG_SFORGE_" then
            ObserveForge(a1, msg)
        end
        if a1 == "ASMSG_TALORIAN_STATE" then
            ReceiveTalState(msg)
        elseif a1 == "ASMSG_TALORIAN_FAV" then
            if type(a2) ~= "string" or msg:find("[\r\n]") then return end
            local tal, fav = SC.tal, {}
            for nm in msg:gmatch("[^\t]+") do fav[nm] = true end
            tal.fav, tal.favLoaded = fav, true
            local request = tal.pendingFav
            if request and (fav[request.name] == true) == request.wanted then
                tal.pendingFav = nil
                SetStatus("Избранное обновлено.")
            else
                NotifyUI()
            end
        elseif a1 == "ASMSG_PRIMERET" then
            local ret = ReadRetinue(msg)
            if not ret then return end
            local prevNearTal = SC.ret.near[2]
            SC.ret = ret
            ConfirmRetinue(ret)
            local comp = TTP._comp
            if comp then
                comp.retLastReqAt = ret.lastRecvAt
                -- A reply to a pre-action read may arrive after CallCompanion.
                -- Keep the one scheduled check unless the reply confirms it.
                local kind = comp.retExpectedKind
                if not kind or ret.near[kind] == comp.retExpectedNear then
                    NS.ClearRetinueRequest()
                end
            end
            if prevNearTal ~= SC.ret.near[2] then
                UpdateAllSecureButtonsMacro()
                if SC.ret.near[2] then CheckAndMarkTalorian(false) end
                local ap = rawget(_G, "AttuneParser")
                if ap and ap.Fire then ap:Fire("TALORIAN_BRIDGE_UPDATED") end
            end
            NotifyUI()
        elseif a1 == "ASMSG_GOLDVAULT" then
            local kind, val, extra = strsplit("\t", msg)
            if extra then return end
            if kind == "BAL" then
                if not val or not val:match("^%d+$") or not IsFiniteNum(tonumber(val)) then return end
                SC.gv.waiting = nil
                GotState("vault")
                SC.gv.balance = tonumber(val)
                SC.gv.lastErr = ""
                SC.gv.loaded = true
            elseif kind == "ERR" and val and val ~= "" then
                SC.gv.waiting = nil
                SC.gv.lastErr = tostring(val or "ошибка")
                SetStatus("Сейф золота (ошибка): " .. SC.gv.lastErr)
            end
            NotifyUI()
        elseif a1 == "ASMSG_PEPE_STATE" or a1 == "ASMSG_PEPE_OPEN" then
            local c, m, s, n = msg:match("^(%d+)%s+(%d+)%s+(%d+)%s+(%d+)$")
            if not c then c, m = msg:match("^(%d+)%s+(%d+)$") end
            if not c or (not s and (AP.isHardmode or SC.pepe.confirmed))
                or not UpdatePepe(tonumber(c), tonumber(m), tonumber(s) or 0, tonumber(n)) then return end
            GotState("pepe")
            SC.pepe.confirmed = s ~= nil
            if SC.pepe.sel == SC.pepe.sentMask then SC.pepe.sentMask, SC.pepe.sentAt = nil, nil end
            SC:_RestorePendingMerchantPepe(EnsureSCDB(), s ~= nil)
            NotifyUI()
        elseif a1 == "ASMSG_PEPE_ERR" and (msg == "combat" or msg == "cap") then
            SC.pepe.sentMask, SC.pepe.sentAt = nil, nil
            if msg == "combat" and SC.pepe.restoring then
                CancelPepeJobs("restore")
                SC.pepe.restoring = nil
            end
            SetStatus(msg == "combat" and "В бою нельзя добавить новые бонусы Пепе." or "Пепе не принял набор. Проверьте доступные бонусы.")
        elseif a1 == "ASMSG_DUNGEON_LEVEL_INFO_RESPONSE" then
            if msg:match("^[1-4]$") then ReceiveDungeonTier(tonumber(msg)) end
        elseif a1 == "ASMSG_AOE_LOOT_TOGGLE" then
            if msg == "1" or msg == "0" then
                GotState("aoe")
                local request = pendingLoot
                pendingLoot = nil
                SC.dung.aoeLoot = (msg == "1")
                SC.dung.aoeLoaded = true
                if request and request.desired ~= SC.dung.aoeLoot then
                    SetStatus(LOOT_REJECTED_TEXT)
                elseif SC.statusLine == LOOT_REJECTED_TEXT or SC.statusLine == LOOT_TIMEOUT_TEXT then
                    SetStatus("")
                else
                    NotifyUI()
                end
            end
        elseif a1 == "ASMSG_MPLUS_EPIC_OFF" and msg:match("^1\t[2-4]$") then
            -- This notification can precede the client's difficulty change.
            pendingMode, epicOffAck = nil, type(GetDungeonDifficulty) == "function"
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
        end
    end
end)

if AP.RegisterCallback then
    AP:RegisterCallback("PERK_DATA_REQUESTED", OnPerkRequest)
    AP:RegisterCallback("NATIVE_DUNGEON_TIER", function(_, level)
        if AP.Rules.Difficulties[level] then
            pendingMode = nil
            WaitForTier(level)
            NotifyUI()
        end
    end)
    AP:RegisterCallback("PARAGON_UPDATED", function(_, p)
        if type(p) ~= "table" then return end
        local lvl = tonumber(p.level) or 0
        local xp = tonumber(p.curXP) or 0
        local nxt = tonumber(p.maxXP) or 0
        if lvl <= 0 and xp <= 0 and nxt <= 0 then return end
        if p.isParagonHT and not SC.neck.isParagonHT then
            SC.neck.sessionStart = 0
            SC.neck.gainedXP = 0
            SC.neck.prevAbs = nil
            SC.neck.ratePerHr = 0
            SC.neck.etaSec = 0
            SC.neck.isParagonHT = true
        end
        SC:UpdateParagonProgress(lvl, xp, nxt, p.maxLvl or 1000, p.bonusPct or 0)
        NotifyUI()
    end)
end

---------------------------------------------------------------------------
-- 7. Tab 5 UI Builder ("Сервер и Билды") inside TalorianTP
---------------------------------------------------------------------------
-- Both pages share the original 266 x 132 area above the companion controls.
-- The second page only exists in the UI when the server advertises four fields.
local function BuildTalChoices(parent, MakeBtn)
    local PS = TTP.Skin
    local view = { base = {}, upgrades = {}, extras = {} }
    local title = PS.MakeText(parent, "H", 13.5, "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    view.switch = MakeBtn(parent, 143, -5, 131, 20, "Купленные", "dark", function()
        view.shop = not view.shop
        view:Refresh()
    end, "Купленные заклинания", "Выберите замены обычных баффов и дополнительные заклинания для героя.")

    for i, buff in ipairs(TAL_BUFFS) do
        local x = 8 + ((i-1) % 2) * 135
        local y = -28 - math_floor((i-1) / 2) * 22
        view.base[buff.bit] = MakeBtn(parent, x, y, 131, 20, buff.label, "dark", function()
            SC:ToggleTalBuffBit(buff.bit)
        end, buff.label, "Выберите баффы для наложения. Из благословений можно выбрать только одно. Купленная версия действует только на героя.")
    end

    for i, slot in ipairs(TAL_REPLACEMENTS) do
        local label = TAL_BUFF_BY_BIT[slot].label
        view.upgrades[slot] = MakeBtn(parent, 8, -28 - (i-1)*22, 131, 20, label, "dark", function()
            if not RequireTalState() then return end
            if HasBit(SC.tal.owned, slot) then SC:ToggleTalUpgrade(slot)
            else SetStatus("Заклинание не изучено. Доступна обычная версия.") end
        end, label, "Сменить обычную версию на купленную или обратно. Для группы и питомцев остаётся обычная версия. Сам бафф выбирается в основном списке.")
    end
    for i, label in ipairs(TAL_EXTRAS) do
        local slot = 10 + i
        view.extras[slot] = MakeBtn(parent, 143, -28 - (i-1)*22, 131, 20, label, "dark", function()
            if not RequireTalState() then return end
            if HasBit(SC.tal.owned, slot) then SC:ToggleTalBuffBit(slot)
            else SetStatus("Это заклинание ещё не изучено.") end
        end, label, "Дополнительное заклинание только для героя. Выбирается отдельно от замен.")
    end
    local help = PS.MakeText(parent, "R", 11)
    help:SetPoint("TOPLEFT", 143, -95)
    help:SetSize(131, 38)
    help:SetText("Слева - замены.\nСправа - только герою.")
    view.all = MakeBtn(parent, 8, -138, 266, 20, "", "dark", function()
        if not RequireTalState() then return end
        if bit.band(SC.tal.owned, TAL_REPLACE_MASK) == 0 then
            SetStatus("Нет изученных замен обычных баффов.")
            return
        end
        SC:SetAllTalUpgrades((SC.tal.desiredUp or SC.tal.up) == 0)
    end, "Сменить версии баффов", "Меняет только доступные замены. Выбранные баффы и дополнительные заклинания сохраняются.")

    local function PaintChoice(btn, label, available, active)
        PS.PaintBtn(btn, available and active and "green" or "dark")
        if not available then label = "|cff94a3b8" .. label .. "|r"
        elseif active then label = "+ " .. label end
        btn.txt:SetText(label)
    end

    function view:Refresh()
        local t = SC.tal
        local mask, up = t.desiredMask or t.mask, t.desiredUp or t.up
        if not t.extended then self.shop = false end
        -- The parent refreshes on unrelated events (gold, pets and the meter).
        if self.lastMask == mask and self.lastUp == up and self.lastOwned == t.owned
            and self.lastShop == self.shop and self.lastLoaded == t.loaded and self.lastExtended == t.extended then return end
        self.lastMask, self.lastUp, self.lastOwned = mask, up, t.owned
        self.lastShop, self.lastLoaded, self.lastExtended = self.shop, t.loaded, t.extended
        if t.extended then
            self.switch:Show()
            self.switch.txt:SetText(self.shop and "К списку баффов" or ("Купленные (" .. CountBits(t.owned) .. ")"))
        else
            self.switch:Hide()
        end
        title:SetText(self.shop and "|cffffd200Заклинания героя|r" or "|cffffd200Баффы помощника|r")
        for slot, btn in pairs(self.base) do
            if self.shop then
                btn:Hide()
            else
                btn:Show()
                local label = TAL_BUFF_BY_BIT[slot].label
                if HasBit(up, slot) then label = label .. " |cffcba2ff(купл.)|r" end
                PaintChoice(btn, label, t.loaded, HasBit(mask, slot))
            end
        end
        for slot, btn in pairs(self.upgrades) do
            if self.shop then
                btn:Show()
                local available, active = t.loaded and HasBit(t.owned, slot), HasBit(up, slot)
                local state = not t.loaded and "..." or not available and "нет" or (active and "купл." or "обыч.")
                PaintChoice(btn, TAL_BUFF_BY_BIT[slot].label .. " · " .. state, available, active)
            else
                btn:Hide()
            end
        end
        for slot, btn in pairs(self.extras) do
            if self.shop then
                btn:Show()
                PaintChoice(btn, TAL_EXTRAS[slot - 10], t.loaded and HasBit(t.owned, slot), HasBit(mask, slot))
            else
                btn:Hide()
            end
        end
        if self.shop then
            help:Show()
            self.all:Show()
            self.all.txt:SetText(up == 0 and "Заменить все на купленные" or "Вернуть все обычные")
        else
            help:Hide()
            self.all:Hide()
        end
    end
    view:Refresh()
    return view
end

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
                local body = type(tipBody) == "function" and tipBody() or tipBody
                if body then GameTooltip:AddLine(body, 0.9, 0.9, 0.9, true) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end

    -- ==== COLUMN 1: Talorian buffs + Retinue + Gold Vault ====
    panel.talChoices = BuildTalChoices(c1, MakeBtn)

    local talAutoBtn = MakeBtn(c1, 8, -162, 131, 20, "Автобафф: ?", "dark", function()
        SC:SetTalAuto(not SC.tal.auto)
    end, "Автоматический бафф", "Талориан сам накладывает отмеченные выше баффы после телепорта или призыва.")
    MakeBtn(c1, 143, -162, 131, 20, "Баффнуть сейчас", "green", function()
        SC:CastTalBuffNow()
    end, "Баффнуть немедленно", "Просит Талориана наложить выбранные баффы. Сервер проверяет, какие из них совместимы с текущими эффектами.")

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
            and "ЛКМ меняет место. Если оно занято, спутники поменяются местами.\nПКМ: призвать или убрать спутника.\nЗелёный цвет кнопки: спутник сейчас рядом."
            or "ЛКМ меняет место. Если оно занято, спутники поменяются местами.\nЗелёный цвет кнопки: спутник сейчас рядом."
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
        "Сбросить свиту", "Возвращает спутников на исходные места. Автопризыв останется как был.")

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

    MakeBtn(c1, 8, -362, 266, 18, "Обновить баланс и спутников", "dark", function() SC:RequestAllStates(true) end,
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
        "Талисман (Пепе)", function() return SC:PepeSelectionText() end)
    local pepeMerchBtn = MakeBtn(c2, 143, -60, 131, 20, "У торговца: ?", "dark", function()
        local db = EnsureSCDB()
        db.autoPepeMerchant = not db.autoPepeMerchant
        NotifyUI()
    end, "Режим у торговца", "Временно включает набор «Торг и Ремонт». После закрытия возвращает прежний выбор. В бою возврат откладывается.")

    MakeBtn(c2, 8, -84, 174, 20, "Набор: Путь и Фарм", "green", function() SC:ApplyPepePreset("travel") end,
        "Набор «Путь и Фарм»", "Применяет сохраненный профиль бонусов талисмана для передвижения, добычи и зачистки.")
    MakeBtn(c2, 186, -84, 88, 20, "Сохранить", "dark", function() SC:SavePepePreset("travel") end,
        "Сохранить «Путь и Фарм»", "Запоминает текущие выбранные бонусы Пепе в профиль «Путь и Фарм».")

    MakeBtn(c2, 8, -108, 174, 20, "Набор: Торг и Ремонт", "green", function() SC:ApplyPepePreset("merchant") end,
        "Набор «Торг и Ремонт»", "В стандартном наборе «Вентир» снижает цены до 5%, «Механик» даёт скидку 50% на починку. Бонусы нужны в коллекции. Сохранённый вами набор может отличаться.")
    MakeBtn(c2, 186, -108, 88, 20, "Сохранить", "dark", function() SC:SavePepePreset("merchant") end,
        "Сохранить «Торг и Ремонт»", "Запоминает текущие выбранные бонусы Пепе в профиль «Торг и Ремонт».")

    MakeBtn(c2, 8, -132, 174, 20, "Набор: Свой #3", "dark", function() SC:ApplyPepePreset("custom") end,
        "Собственный набор #3", "Применяет ваш пользовательский профиль бонусов талисмана #3.")
    MakeBtn(c2, 186, -132, 88, 20, "Сохранить", "dark", function() SC:SavePepePreset("custom") end,
        "Сохранить «Свой #3»", "Запоминает текущие выбранные бонусы Пепе в слот #3.")

    local dngHdr = PS.MakeText(c2, "H", 13.5, "GameFontNormal")
    dngHdr:SetPoint("TOPLEFT", 10, -162)
    dngHdr:SetText("|cffffd200Сложность подземелий и автолут|r")

    local tierRgb = {
        { 0.25, 1.00, 0.35 },
        { 0.73, 0.47, 0.91 },
        { 1.00, 0.55, 0.15 },
        { 0.18, 0.90, 0.84 },
    }
    local function tierDescription(lv)
        local rank = lv == 4 and AP.instanceRank or nil
        local d = AP.Rules.Difficulty(lv, rank, select(2, UnitClass("player")))
        local lines = {
            string.format("Ваш урон %g%%, получаемое лечение %g%%.", d.dmg, d.heal),
        }
        if d.avoid ~= 0 then
            lines[#lines+1] = string.format("Броня %g%%, уклонение, парирование и блок %g п. п.", d.armor, d.avoid)
        end
        if d.classDR > 0 then
            lines[#lines+1] = "Ваш класс получает на " .. d.classDR .. "% меньше урона от существ."
        end
        lines[#lines+1] = string.format("Здоровье от сложности x%g. Карта и сила группы могут изменить итог.", d.mobHp)
        lines[#lines+1] = string.format("Порог удара до снижения урона %g%% вашего здоровья, у босса %g%%. Бонус к криту +%g и +%g п. п.", d.melee, d.bossMelee, d.crit, d.bossCrit)
        if AP.isHardmode then
            local xp = AP:GetAttuneInstanceXP(lv, nil, nil, rank)
            lines[#lines+1] = string.format("Бонус из чата +%d%%. Парагон за убийства +%d%%.", d.character, d.paragon)
            lines[#lines+1] = string.format("Поглощение x%g, лимит %d в минуту до личных бонусов.", xp.difficulty * (rank and rank.absorb or 1), xp.cap)
            if rank then
                lines[#lines+1] = string.format("Учтена текущая ступень Титана %d. Урон существ x%g.", rank.step, rank.damage)
            end
            lines[#lines+1] = AP:GetLootForgeHint(lv)
        end
        lines[#lines+1] = "У ключей и волн свои правила. Смена уровня сбрасывает сохранения обычных подземелий."
        return table.concat(lines, "\n")
    end
    local tierBtns = {}
    for lv = 1, 4 do
        local col = (lv - 1) % 2
        local row = math_floor((lv - 1) / 2)
        local tc = tierRgb[lv]
        local b = MakeBtn(c2, 8 + col * 135, -180 - row * 22, 131, 20, lv .. ": " .. AP.Rules.Difficulties[lv].name, "dark", function()
            SC:SetDungeonTier(lv)
        end, AP.Rules.Difficulties[lv].color .. AP.Rules.Difficulties[lv].name .. "|r", function() return tierDescription(lv) end)
        if b.txt and tc then
            b.txt:SetTextColor(tc[1], tc[2], tc[3], 1)
        end
        local chk = b:CreateTexture(nil, "OVERLAY")
        chk:SetSize(13, 13)
        chk:SetPoint("LEFT", b, "LEFT", 5, 0)
        chk:SetTexture(PS.PrimeTex("ic_check_s", "Interface\\Buttons\\UI-CheckBox-Check"))
        chk:Hide()
        b.chk = chk
        AP:BindDifficultyTip(b, lv)
        tierBtns[lv] = b
    end
    local mythicBtn = MakeBtn(c2, 8, -226, 131, 20, "Эпохальный: ?", "dark", function() SC:ToggleMythic() end,
        "Эпохальный режим", "Включает сложность подземелья для запуска ключей Mythic+ (вне группы и вне боя).")
    local aoeBtn = MakeBtn(c2, 143, -226, 131, 20, "Автосбор: ?", "dark", function() SC:ToggleAoELoot() end,
        "Массовый сбор добычи", function()
            if SharedLootOnly() then
                return "Откройте добычу с обычного врага. Сервер проверит до 15 соседних тел в радиусе 58,5 м. В окне до 16 ячеек. Боссы исключены. Непоместившиеся вещи остаются на телах. Личный переключатель не подтверждён."
            end
            return "Включает или выключает сбор добычи с ближайших врагов."
        end)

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
            "Применить набор #" .. idx, "Сменит спек и перки. Другой рецепт сначала выберите и оплатите у Тордана. Для пустого набора удерживайте Shift.")
        local savBtn = MakeBtn(c3, 143, yBase - 28, 131, 22, "Сохранить #" .. idx, "dark", function() SC:CaptureBuildPreset(idx) end,
            "Сохранить в слот #" .. idx, "Сохранит спек, выбранные перки и известный рецепт. Для сохранения без сменных перков удерживайте Shift.")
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

        self.talChoices:Refresh()
        PS.PaintBtn(talAutoBtn, SC.tal.auto and "green" or "dark")
        local waitingAuto = not SC.tal.loaded or SC.tal.pendingAuto ~= nil
        talAutoBtn.txt:SetText("Автобафф: " .. (waitingAuto and "..." or (SC.tal.auto and "ВКЛ" or "ВЫКЛ")))

        local curDest = (TalorianTP_DB and TalorianTP_DB.targetRaid) or "Цитадель Ледяной Короны"
        local isFav = SC.tal.fav[curDest] == true
        PS.PaintBtn(favBtn, isFav and "gold" or "dark")
        local waitingFav = SC.tal.pendingFav or not SC.tal.favLoaded
        favBtn.txt:SetText(waitingFav and "Избранное..." or
            ((isFav and "Убрать из избр.: " or "В избр.: ") .. Utf8CropChars(curDest, 22)))

        for k, entry in pairs(retBtns) do
            local sIdx = SC.ret.slots[k] or 0
            local isNear = SC.ret.near and SC.ret.near[k] == true
            PS.PaintBtn(entry.btn, isNear and "green" or "dark")
            entry.btn.txt:SetText(entry.label .. ": " .. (SC.ret.loaded and RET_SLOTS[sIdx] or "?"))
        end
        PS.PaintBtn(retAutoBtn, SC.ret.resummon and "green" or "dark")
        retAutoBtn.txt:SetText("Автопризыв: " .. (not SC.ret.loaded and "?" or (SC.ret.resummon and "ВКЛ" or "ВЫКЛ")))

        local balStr = (SC.gv.balance ~= nil) and FormatGold(SC.gv.balance) or "|cff94a3b8? (подойдите к банку)|r"
        gvBalTxt:SetText("В сейфе: |cffffd200" .. balStr .. "|r")

        local pActCnt = CountBits(SC.pepe.sel)
        local pNames = {}
        for i = 1, 21 do
            if HasBit(SC.pepe.sel, i - 1) then pNames[#pNames + 1] = ResolvePepePerkName(i) end
        end
        pepeInfo:SetText(string.format("%s | Выбрано |cff40ff40%d/%d|r\n%s",
            ResolvePepeSkinName(SC.pepe.cur),
            pActCnt, SC.pepe.slots or 0,
            (#pNames > 0) and Utf8CropChars(table.concat(pNames, ", "), 46) or "|cff94a3b8Нет выбранных бонусов|r"))
        PS.PaintBtn(pepeToggleBtn, (SC.pepe.cur > 0) and "green" or "dark")
        pepeToggleBtn.txt:SetText("Талисман: " .. ((SC.pepe.cur > 0) and "ВКЛ" or "ВЫКЛ"))
        PS.PaintBtn(pepeMerchBtn, db.autoPepeMerchant and "green" or "dark")
        pepeMerchBtn.txt:SetText("У торговца: " .. (db.autoPepeMerchant and "ВКЛ" or "ВЫКЛ"))

        for lv = 1, 4 do
            local on = (SC.dung.tier == lv)
            local waiting = pendingTier and pendingTier.level == lv
            tierBtns[lv].txt:SetText((waiting and "... " or (lv .. ": ")) .. AP.Rules.Difficulties[lv].name)
            PS.PaintBtn(tierBtns[lv], on and "gold" or "dark")
            if tierBtns[lv].chk then
                if on then tierBtns[lv].chk:Show() else tierBtns[lv].chk:Hide() end
            end
        end
        PS.PaintBtn(mythicBtn, SC.dung.mythic and "green" or "dark")
        mythicBtn.txt:SetText("Эпохальный: " .. (pendingMode and "..." or (SC.dung.mythic and "ВКЛ" or "ВЫКЛ")))
        local aoeOn = SC.dung.aoeLoot
        local aoeText = aoeOn == nil and "?" or (aoeOn and "ВКЛ" or "ВЫКЛ")
        PS.PaintBtn(aoeBtn, (not pendingLoot and aoeOn) and "green" or "dark")
        aoeBtn.txt:SetText(SharedLootOnly() and "Сбор сервером" or ("Автосбор: " .. (pendingLoot and "..." or aoeText)))

        local mtr = SC.mtr
        if mtr.active then mtr.dps = mtr.totalDmg / math_max(1, GetTime() - mtr.startAt) end
        local nk = SC.neck
        local progress = AP:GetParagonInfo()
        if progress.loaded then
            SC:UpdateParagonProgress(progress.level, progress.curXP, progress.maxXP)
        end
        AP.Rules.RefreshPace(nk, GetTime())
        mtrTxt:SetText(string.format(
            "Общий урон: |cffffffff%s|r | Пик: |cffff8040%s|r\nУрон в сек (DPS): |cff40ff40%s/с|r\nДоп. уровень: |cffffd200%d|r (%s / %s)\nСкорость прокачки: |cff38bdf8%s XP/ч|r%s",
            FormatShortNum(mtr.totalDmg), FormatShortNum(mtr.peakHit), FormatShortNum(mtr.dps),
            nk.level, FormatShortNum(nk.xp), FormatShortNum(nk.nextXP),
            FormatShortNum(nk.ratePerHr), (nk.bonusPct > 0) and (" (+" .. nk.bonusPct .. "%)") or ""
        ))

        for idx = 1, 3 do
            local p = db.buildPresets[idx]
            local row = buildRows[idx]
            if p and not ValidPreset(p) then
                row.lbl:SetText("|cffff8040Сохраните набор #" .. idx .. " заново.|r")
                PS.PaintBtn(row.app, "gray")
            elseif p then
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
                local st = (type(TalorianTP.GetVersionSecurityStats) == "function") and TalorianTP:GetVersionSecurityStats() or nil
                local sigTag = ""
                if st then
                    sigTag = st.authentic and " |cff4ade80[RSA OK]|r" or (" |cffff6b6b[подпись не валидна: " .. tostring(st.authReason or "err") .. " - рассылка отключена]|r")
                    if (st.blockedCount or 0) > 0 then
                        sigTag = sigTag .. " |cff94a3b8(заблок. спам: " .. tostring(st.blockedCount) .. ")|r"
                    end
                end
                TTP.Chat(string.format(
                    "|cff38bdf8[Talorian]|r Версия: |cffffffffv%s|r%s%s | Последний релиз: |cff38bdf8%s|r | По багам (TG): |cff38bdf8%s|r",
                    tostring(TalorianTP.VERSION),
                    rem and (" (|cff40ff40доступна v" .. tostring(rem) .. "|r)") or " (актуально)",
                    sigTag,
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
-- 9. P2P проверка версий (TTP_VER) через общий модуль AttuneParser
---------------------------------------------------------------------------
if AP.CreateVersionChecker then
    AP:CreateVersionChecker({
        addon = TTP,
        addonName = "TalorianTP",
        prefix = "TTP_VER",
        title = "TalorianTP",
        framePrefix = "Talorian",
        urlFallback = "https://github.com/Soodoqie/TalorianTP/releases/latest",
        medallionTex = "hi_qnav",
        medallionFallback = "Interface\\Icons\\Spell_Arcane_TeleportMoonglade",
        linkY = -40,
        promptY = -110,
        enterDelay = 4.5,
        enterTag = "ttp_ver_pew",
        groupTag = "ttp_ver_group",
        getDB = function()
            TalorianTP_DB = TalorianTP_DB or {}
            return TalorianTP_DB
        end,
        onRemoteUpdate = function()
            local mf = rawget(_G, "TalorianMainFrame")
            if mf and mf:IsShown() and type(mf.UpdateSettingsUI) == "function" then
                pcall(mf.UpdateSettingsUI, mf)
            end
        end,
    })
end
