-- Fresh Lua VM for each case. The in-memory transports belong to the ATP test shim.
local AP, TP, SC = AttuneParser, TalorianTP, TalorianTP.serverCtrl
local cases = {}

local function login(saved)
    TalorianTP_DB = saved
    _FireEvent("ADDON_LOADED", "AttuneParser")
    _FireEvent("ADDON_LOADED", "TalorianTP")
    _FireEvent("PLAYER_LOGIN")
end

local function recv(body, sender)
    _FireEvent("CHAT_MSG_ADDON", "ASMSG_TALORIAN_STATE", body, "WHISPER", sender or "TestHero")
end

local function sent(body)
    local n = 0
    for _, packets in ipairs({_SENT_SRV, _SENT_ADDON}) do
        for _, p in ipairs(packets) do
            if p.prefix == "ACMSG_TALORIAN" and (not body or body == p.body) then n = n + 1 end
        end
    end
    return n
end

local function gossip()
    login()
    UnitExists = function(u) return u == "target" or u == "npc" end
    UnitName = function(u)
        if u == "player" then return "TestHero" elseif UnitExists(u) then return "Талориан" end
    end
    UnitIsPlayer = function() return false end
    UnitGUID = function(u) return UnitExists(u) and "0xF1300007A1200001" or "0x0000000000000001" end
    SC.ret.loaded, SC.ret.near[2] = true, true
    local clicks = {}
    SelectGossipOption = function(index) clicks[#clicks+1] = index end
    local function menu(text)
        GetGossipOptions = function() return text or "Нексус", "gossip" end
        _FireEvent("GOSSIP_SHOW")
        _FireEvent("GOSSIP_CLOSED")
    end
    return menu, clicks
end

function cases.menu_default_even_with_saved_target()
    local menu, clicks = gossip()
    TalorianTP_DB.targetRaid = "Нексус"
    menu("Телепорт")
    menu()
    assert(#clicks == 0 and TalorianTP_DB.autoTeleport == false)
    assert(type(TP.TeleportArmed) == "function" and not TP.TeleportArmed())
end

function cases.one_shot_including_nested_gossip()
    local menu, clicks = gossip()
    TalorianTP_SetTarget("Нексус")
    menu("Телепорт")
    assert(#clicks == 1 and TP.TeleportArmed(), "navigation consumed the route")
    menu()
    menu()
    assert(#clicks == 2 and not TP.TeleportArmed(), "one selection must allow only one transfer")
    TalorianTP_SetAndGo("Нексус")
    menu()
    assert(#clicks == 3)
end

function cases.expiry_and_mode_changes()
    local menu, clicks = gossip()
    TalorianTP_SetTarget("Нексус")
    _TIME = _TIME + 59
    assert(TP.TeleportArmed())
    _TIME = _TIME + 2
    menu()
    assert(#clicks == 0 and not TP.TeleportArmed())
    TalorianTP_SetTarget("Нексус")
    TalorianTP_SetMode("bank")
    menu("Банк")
    assert(#clicks == 1 and not TP.TeleportArmed())
    TalorianTP_SetMode("teleport")
    menu()
    assert(#clicks == 1)
    TalorianTP_SetTarget("Нексус")
    TP:ToggleEnabled()
    TP:ToggleEnabled()
    menu()
    assert(#clicks == 1 and not TP.TeleportArmed())
end

function cases.explicit_auto_and_saved_choice()
    login({enabled=true, autoTeleport=true})
    assert(TP.TeleportArmed() and TalorianTP_DB.autoTeleport)
    SlashCmdList.TALORIANTP("autotp")
    assert(not TP.TeleportArmed() and not TalorianTP_DB.autoTeleport)
    TP:SetAutoTeleport(true, true)
    assert(TalorianTP_DB.autoTeleport)
end

function cases.repeated_auto_without_confirming_any_popup()
    local menu, clicks = gossip()
    local accepted = 0
    StaticPopup1 = {which="GOSSIP_CONFIRM", IsVisible=function() return true end}
    StaticPopup1Button1 = {IsVisible=function() return true end, Click=function() accepted=accepted+1 end}
    SlashCmdList.TALORIANTP("autotp")
    TalorianTP_SetTarget("Нексус")
    for i=1,2 do menu(); _FireEvent("GOSSIP_CONFIRM"); _TickAll(0.1) end
    assert(#clicks == 2 and accepted == 0)
    SlashCmdList.TALORIANTP("autotp")
    menu()
    assert(#clicks == 2 and not TP.TeleportArmed())
end

function cases.legacy_reply_has_no_shop()
    recv("257\t1")
    assert(SC.tal.loaded and SC.tal.auto and SC.tal.mask == 257 and not SC.tal.extended)
    assert(not SC:ToggleTalBuffBit(11))
    assert(not SC:ToggleTalUpgrade(0) and not SC:SetAllTalUpgrades(true))
    assert(sent() == 0)
    assert(SC:ToggleTalBuffBit(2) == 261 and sent("set:261") == 1)
end

function cases.modern_reply_and_selection()
    recv("14337\t0\t257\t14739")
    local t = SC.tal
    assert(t.loaded and t.extended and not t.auto and t.mask == 14337)
    assert(t.up == 257 and t.owned == 14739)
    assert(SC:ToggleTalBuffBit(1) == 14339 and sent("set:14339") == 1)
    assert(SC:ToggleTalBuffBit(3) == 14345 and sent("set:14345") == 0)
    recv("14339 0 257 14739")
    assert(sent("set:14345") == 1)
    recv("14345 0 257 14739")
    assert(not t.pendingMask and t.mask == 14345)
    assert(SC:ToggleTalBuffBit(13) == 6153 and sent("set:6153") == 1)
end

function cases.shop_limits_and_serialisation()
    recv("1 1 0 2305") -- Fortitude, Intellect and the extra slot 11.
    assert(not SC:ToggleTalUpgrade(4) and not SC:ToggleTalUpgrade(11))
    assert(not SC:ToggleTalBuffBit(12) and not SC:ToggleTalBuffBit(14))
    assert(not SC:ToggleTalBuffBit(1.5) and sent() == 0)
    assert(SC:ToggleTalUpgrade(0) and sent("up:1") == 1)
    assert(SC:ToggleTalUpgrade(8) and sent() == 1)
    assert(not SC:CastTalBuffNow() and sent("buff") == 0)
    recv("1 1 0 2305")
    assert(sent() == 1)
    recv("1 1 1 2305")
    assert(sent("up:257") == 1)
    recv("1 1 257 2305")
    assert(not SC.tal.pendingUp and SC.tal.up == 257)
    SC:SetAllTalUpgrades(true)
    assert(sent() == 2)
    SC:SetAllTalUpgrades(false)
    assert(sent("up:0") == 1)
    recv("1 1 0 2305")
    SC:SetAllTalUpgrades(true)
    assert(sent("up:257") == 2 and sent("buff") == 0)
end

function cases.protocol_change_drops_stale_writes()
    recv("7 1 0 14739")
    SC:ToggleTalUpgrade(0)
    SC:ToggleTalUpgrade(1)
    SC:ToggleTalBuffBit(13)
    recv("7 0")
    assert(not SC.tal.extended and SC.tal.up == 0 and SC.tal.owned == 0)
    assert(not SC.tal.pendingUp and not SC.tal.pendingMask)
    for i=1,60 do _TickAll(0.1) end
    assert(sent("up:3") == 0 and sent("get") == 0)
    assert(SC:ToggleTalBuffBit(2) == 3)
end

function cases.invalid_replies_are_atomic()
    recv("2048\t1\t1\t2049")
    for _, s in ipairs({"1 0 1", "2 0 1 1 x", "2 1 1 1\n", "16384 0 0 0", "7 1 -1 1",
        "2048 0", "2 1 16384 1", "0 1 0 16384", "1 2 0 1", "1 1 0\000 0", "12 1 0 1 0"}) do
        recv(s)
    end
    recv("1 0 0 0", "OtherHero")
    local t = SC.tal
    assert(t.loaded and t.extended and t.mask == 2048 and t.auto and t.up == 1 and t.owned == 2049)
    assert(sent() == 0)
end

function cases.updater_authenticates_real_tocs()
    login()
    for _, app in ipairs({AP, TP}) do
        local state=app:GetVersionSecurityStats()
        assert(state.authentic and state.authReason=="ok", state.authReason)
    end
    local version=TP.VERSION
    TP.VERSION = version == "4.6.1" and "4.6.0" or "4.6.1"
    assert(TP:GetVersionSecurityStats().authReason == "toc_mismatch")
    tocVersions.TalorianTP = TP.VERSION
    assert(TP:GetVersionSecurityStats().authReason == "rsa_mismatch")
    TP.VERSION, tocVersions.TalorianTP = version, version
    assert(TP:IsLocalBuildAuthentic())
end

function cases.rebase_queued_choice_on_native_ui()
    recv("1 0 0 8193")
    SC:ToggleTalUpgrade(0)
    SC:ToggleTalBuffBit(2)
    assert(sent() == 1)
    recv("8193 0 1 8193") -- Native UI enabled the commander's shout.
    assert(sent("set:8197") == 1 and sent("set:5") == 0)
    recv("8197 0 1 8193")
    assert(SC.tal.mask == 8197 and not SC.tal.pendingMask)
end

function cases.rebase_queued_replacement_on_native_ui()
    recv("1 0 0 257")
    SC:ToggleTalBuffBit(2)
    SC:ToggleTalUpgrade(0)
    recv("5 0 256 257") -- Native UI upgraded Intellect.
    assert(sent("up:257") == 1 and sent("up:1") == 0)
    recv("5 0 257 257")
    assert(not SC.tal.pendingUp)
end

function cases.blessings_remain_exclusive_after_external_changes()
    recv("2 0 0 1")
    SC:ToggleTalUpgrade(0)
    SC:ToggleTalBuffBit(3)
    recv("513 0 1 1") -- Wisdom instead of Kings, Fortitude enabled.
    assert(sent("set:9") == 1)
    recv("9 0 1 1")
    assert(SC.tal.mask == 9)
end

function cases.timeout_reconciles_once_without_cast()
    recv("1 0 0 1")
    SC:ToggleTalUpgrade(0)
    for i=1,31 do _TickAll(0.1) end
    assert(AP.SendPrimeMessage("ACMSG_TALORIAN", "get"))
    for i=1,13 do _TickAll(0.1) end
    assert(not SC.tal.loaded and not SC.tal.pendingUp)
    assert(not SC:CastTalBuffNow() and sent("buff")==0)
    for i=1,10 do assert(not SC:ToggleTalUpgrade(0)) end
    assert(sent("get")==1)
    for i=1,80 do _TickAll(0.1) end
    assert(sent("get")==2 and sent("up:1")==1)
    recv("1 0 1 1")
    assert(SC.tal.loaded and SC:CastTalBuffNow())
    assert(sent("buff")==1)
end

function cases.recovery_cancelled_by_late_snapshot()
    recv("1 0 0 1")
    SC:ToggleTalUpgrade(0)
    for i=1,31 do _TickAll(0.1) end
    AP.SendPrimeMessage("ACMSG_TALORIAN", "get")
    for i=1,13 do _TickAll(0.1) end
    recv("1 0 1 1")
    for i=1,60 do _TickAll(0.1) end
    assert(SC.tal.loaded and sent("get")==1)
end

function cases.both_panel_layouts()
    login()
    TP:OpenUI(5)
    local view = SC.panel.talChoices
    local function click(btn)
        assert(btn:IsShown())
        btn:GetScript("OnClick")(btn, "LeftButton")
    end
    recv("1 1")
    assert(not view.switch:IsShown() and view.base[10]:IsShown())
    recv("1 1 0 2049")
    click(view.switch)
    assert(not view.base[0]:IsShown())
    click(view.upgrades[4])
    click(view.extras[12])
    assert(sent("up:16")==0 and sent("set:4097")==0)
    click(view.upgrades[0])
    recv("1 1 1 2049")
    assert(sent("up:1")==1)
    click(view.extras[11])
    assert(sent("set:2049")==1)
    recv("2049 1 1 2049")
    click(view.all)
    assert(sent("up:0")==1)
    recv("1 0")
    assert(view.base[0]:IsShown() and not view.switch:IsShown() and not view.extras[11]:IsShown())
end

function cases.alias_is_not_a_service_or_a_price()
    local menu, clicks = gossip()
    TalorianTP_SetTarget("Зул'Аман")
    menu("Сбросить сохранения за 100 золотых?")
    assert(#clicks == 0 and TP.TeleportArmed())
    menu("ЗА")
    assert(#clicks == 1 and not TP.TeleportArmed())
    assert(not TP.MatchDestination("Сброс всех КД", "Кузня Душ"))
    assert(not TP.MatchDestination("Сброс всех КД", "КД"))
    assert(not TP.MatchDestination("Сбросить сохранения за 100 золотых?", "ЗА"))
    assert(TP.MatchDestination("КД", "КД"))
end

function cases.synchronous_gossip_and_bridge()
    gossip()
    assert(AP:SelectZoneInTalorian(4265, "Нексус"))
    local page, calls = "Телепорт", 0
    GetGossipOptions = function() return page, "gossip" end
    SelectGossipOption = function(index)
        assert(index==1)
        calls=calls+1
        if calls==1 then
            assert(TP.TeleportArmed())
            page="Нексус"
            _FireEvent("GOSSIP_SHOW")
        else
            assert(not TP.TeleportArmed(), "selection must disarm before callback")
        end
    end
    _FireEvent("GOSSIP_SHOW")
    assert(calls==2)
    _FireEvent("GOSSIP_CLOSED")
    _FireEvent("GOSSIP_SHOW")
    assert(calls==2)
end

function cases.maximum_mask_clears_all_conflicting_blessings()
    local pal = 2^1 + 2^3 + 2^5 + 2^9
    for _, cap in ipairs({2047,16383}) do
        recv(cap == 2047 and "2047 0" or "16383 0 0 14739")
        assert(SC:ToggleTalBuffBit(1) == cap-pal)
        assert(sent("set:" .. string.format("%d", cap-pal)) == 1)
    end
end

function cases.upgrade_group_and_upper_limits()
    recv("0 1 0 14739")
    assert(SC:SetAllTalUpgrades(true) and sent("up:403")==1)
    recv("0 1 403 14739")
    assert(SC.tal.up == 403)
    assert(not SC:ToggleTalUpgrade(5) and not SC:ToggleTalUpgrade(13))
    assert(SC:ToggleTalBuffBit(13)==8192 and sent("set:8192")==1)
    recv("8192 1 403 14739")
    assert(SC:ToggleTalBuffBit(13)==0 and sent("set:0")==1)
    recv("0 1 403 14739")
    assert(SC.tal.mask==0 and not SC.tal.pendingMask)
end

function cases.old_ack_timer_cannot_drop_later_choice()
    recv("1 0 0 257")
    local timers,after={},AP.After
    AP.After = function(delay,fn,tag) if tag=="ttp_tal_choice" then timers[#timers+1]=fn end end
    SC:ToggleTalUpgrade(0)
    recv("1 0 1 257")
    SC:ToggleTalUpgrade(8)
    AP.After=after
    timers[1]()
    assert(SC.tal.pendingUp==257 and SC.tal.loaded)
    recv("1 0 257 257")
    timers[2]()
    assert(SC.tal.loaded and not SC.tal.pendingUp)
end

function cases.ownership_change_drops_stale_selection()
    recv("1 1 0 257")
    SC:ToggleTalUpgrade(0)
    SC:ToggleTalUpgrade(8)
    recv("1 1 1 1")
    assert(not SC.tal.pendingUp and not SC.tal.desiredUp)
    assert(not SC:ToggleTalUpgrade(8) and sent("up:257")==0)
end

function cases.disabled_route_and_exact_expiry()
    local menu, clicks = gossip()
    TP:ToggleEnabled()
    TalorianTP_SetTarget("Нексус")
    TP:ToggleEnabled()
    menu()
    TalorianTP_SetTarget("Нексус")
    _TIME = _TIME + 60
    menu()
    assert(#clicks == 0 and not TP.TeleportArmed())
end

function cases.settings_toggle_and_external_target()
    gossip()
    TP:OpenUI(4)
    local checkbox
    for _, label in ipairs(_REGIONS) do
        if label:GetText() == "Автотелепорт при клике по Талориану" then checkbox = label._parent end
    end
    assert(checkbox and checkbox:IsShown())
    local click = checkbox:GetScript("OnClick")
    click(checkbox)
    assert(TalorianTP_DB.autoTeleport and TP.TeleportArmed())
    click(checkbox)
    assert(not TalorianTP_DB.autoTeleport and not TP.TeleportArmed())
    TP:OpenUI(1)
    local quick = TalorianMainFrame.quickRaidBtns[1]
    quick:GetScript("PostClick")(quick, "LeftButton", false)
    assert(TP.TeleportArmed() and TalorianTP_DB.targetRaid == quick.destName)
    TalorianTP_DB.targetRaid = "Нексус"
    assert(not TP.TeleportArmed(), "intent followed a different target")
end

function cases.panel_buttons_do_not_overlap()
    login()
    TP:OpenUI(5)
    local view = SC.panel.talChoices
    local function layout(count)
        local visible = {}
        local function check(btn)
            if not btn:IsShown() then return end
            local _,parent,_,x,y = btn:GetPoint()
            local w,h = btn:GetWidth(),btn:GetHeight()
            assert(x>=0 and x+w<=parent:GetWidth() and y<=0 and h-y<=162)
            for _,r in ipairs(visible) do
                assert(x+w<=r.left or x>=r.right or y<=r.bottom or y-h>=r.top, "buff buttons overlap")
            end
            visible[#visible+1]={left=x,right=x+w,bottom=y-h,top=y}
        end
        check(view.switch)
        check(view.all)
        for _,list in ipairs({view.base,view.upgrades,view.extras}) do
            for _,btn in pairs(list) do check(btn) end
        end
        assert(#visible == count)
    end
    recv("0 0")
    layout(11)
    recv("0 0 0 14739")
    layout(12)
    view.switch:GetScript("OnClick")(view.switch)
    layout(10)
    recv("1 0")
    layout(11)
end

function cases.modern_interleaved_channels()
    recv("0 1 0 14739")
    assert(SC:ToggleTalBuffBit(11)==2048)
    SC:ToggleTalUpgrade(8)
    SC:ToggleTalBuffBit(0)
    SC:ToggleTalUpgrade(7)
    assert(sent()==1)
    recv("2048 1 0 14739")
    assert(sent("set:2049")==1)
    recv("2049 1 0 14739")
    assert(sent("up:384")==1)
    recv("2049 1 384 14739")
    for n=1,5 do recv("2049 1 384 14739") end
    assert(sent()==3 and not SC.tal.pendingMask and not SC.tal.pendingUp)
    assert(SC:CastTalBuffNow())
    assert(sent("buff")==1)
end

function cases.rejected_sender_cannot_acknowledge()
    recv("1 0 0 257")
    SC:ToggleTalUpgrade(0)
    recv("1 0 1 257", "OtherHero")
    recv("1 0 1 257 trailing")
    assert(SC.tal.pendingUp==1 and SC.tal.up==0)
    recv("1 0 1 257")
    assert(not SC.tal.pendingUp and SC.tal.up==1)
end

return cases
