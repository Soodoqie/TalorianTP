"""Cross-check every page of the TTP explorer against its sibling ATP on Lua 5.1."""
from pathlib import Path
import re
import runpy
import sys

from lupa.lua51 import LuaRuntime

TTP = Path(__file__).resolve().parents[1]
ATP = TTP.parent / "AttuneParser"


def main():
    sys.path.insert(0, str(ATP / "tests"))
    suite = runpy.run_path(str(ATP / "tests/test_hardmode_tracks.py"))
    lua = LuaRuntime(unpack_returned_tuples=True)
    # The ATP test shim uses bitwise syntax available in later Lua versions.
    operators = {
        "band": lambda a, b: int(a) & int(b),
        "bor": lambda a, b: int(a) | int(b),
        "bxor": lambda a, b: int(a) ^ int(b),
        "lshift": lambda a, b: int(a) << int(b),
        "rshift": lambda a, b: int(a) >> int(b),
    }
    for key, op in operators.items():
        lua.globals()["_" + key] = op
    shim = re.sub(r"bit = \{.*?\n\}", "bit={" + ",".join(k + "=_" + k for k in operators) + "}",
                  suite["WOW_SHIM"], count=1, flags=re.S)
    # Remember the width given to each FontString. The stock shim ignores it.
    shim = shim.replace("function r:SetWidth() end", "function r:SetWidth(w) self._w = w end")
    lua.execute("table.unpack=unpack; load=loadstring")
    lua.execute(shim)
    lua.execute("""
        function UnitClass() return "Паладин", "PALADIN" end
        function UnitFactionGroup() return "Horde" end
        function UnitRace() return "Эльф крови", "BloodElf" end
        function GetItemInfo() return nil end
        function geterrorhandler() return error end
    """)
    for root in (ATP, TTP):
        for file in suite["read_toc_lua_files"](str(root), root.name + ".toc"):
            lua.execute((root / file).read_text("utf-8-sig"), name="@" + file)
    checked = lua.execute("""
        local matches = TalorianTP.MatchDestination
        assert(matches("Пещеры Времени: Хилсбрад", "Старые предгорья Хилсбрада"))
        assert(matches("Пик Черной горы", "Нижняя часть пика Черной горы"))
        assert(matches("Пик Черной горы", "Верхняя часть пика Черной горы"))
        assert(not matches("Очищение Стратхольма", "Стратхольм"))
        assert(not matches("Око Вечности", "Око"))
        local ap = AttuneParser
        ap:EnsureSettings()
        ap:SetSetting("excludeGreen", false)
        ap:SetSetting("excludeHeavyQuests", true)
        ap.serverAttuneLoaded = true
        TalorianTP_DB = {zoneCache={}, enabled=true}
        local function open(id, diff, run)
            assert(TalorianTP_OpenAnalysisForZone(id, nil, {
                scope="account", diffId=diff, status="all", runLoot=run,
            }))
            local f = TalorianAnalysisFrame
            assert(f:GetWidth() == 808 and f:GetHeight() == 554 and #f.itemRows == 9)
            assert(f.selTitle:GetText():find(ap.Data.Zones[id].name, 1, true))
            assert(f.selSub._w == 496 and f.selSub:GetText():find("Аккаунт · все классы", 1, true))
            local w = 456 - (f.targetBtn:IsShown() and f.targetBtn:GetWidth() + 8 or 0)
            assert(f.selTitle._w == w and f.selInfo._w == w)
            return f, f.selInfo:GetText()
        end
        local function visibleSelection(frame)
            for _, row in ipairs(frame.zoneRows) do
                if row:IsShown() and row._isSel then return row.zoneRec.dest.attune end
            end
        end
        for _, id in ipairs({5035, 4950, 5088, 6182, 6932}) do
            for diff, label in ipairs({"Обычный", "Героический"}) do
                local f, info = open(id, diff, true)
                assert(not f.targetBtn:IsShown())
                assert(info:find("Подземелье", 1, true) and info:find(label, 1, true))
                assert(info:find("За проход", 1, true) and not info:find("25 об", 1, true))
                assert(f.selSub:GetText():find("По списку", 1, true))
                if id == 6932 and diff == 2 then
                    assert(info:find("WoD", 1, true))
                    assert(f.selSub:GetText():find("Показано 33 ", 1, true))
                    local offset = f.zoneScroll.offset
                    assert(offset > 0)
                    -- The client can notify the edit box after SetText has returned.
                    f.searchEdit:GetScript("OnTextChanged")(f.searchEdit, false)
                    assert(f.zoneScroll.offset == offset, "late search event reset the selected zone")
                    assert(visibleSelection(f) == id, "programmatic selection must be visible")
                end
                f.diffBtns[diff == 1 and 3 or 2]:GetScript("OnClick")()
                assert(visibleSelection(f) == id, "difficulty change hid the selected zone " .. id)
            end
        end
        for diff, label in ipairs({"10 об", "25 об", "10 гер", "25 гер"}) do
            local f, info = open(4812, diff, false)
            assert(f.targetBtn:IsShown() and f.targetBtn.txt:GetText() == "Цель Талориана")
            assert(info:find(label, 1, true) and not info:find("За проход", 1, true))
        end
        assert(open(6125, 2, false).targetBtn.txt:GetText() == "Вход в Даларане")
        local f, info = open(6932, 2, false)
        assert(not f.targetBtn:IsShown() and not info:find("За проход", 1, true))
        assert(f.diffBtns[3].txt:GetText():find("Гер", 1, true))
        f.diffBtns[3]:GetScript("OnEnter")(f.diffBtns[3])
        assert(GameTooltip:GetOwner() == f.diffBtns[3] and GameTooltip:GetText():find("Героический", 1, true))
        f.diffBtns[3]:GetScript("OnLeave")(f.diffBtns[3])
        assert(not GameTooltip:IsShown())
        f.kindBtns[2]:GetScript("OnClick")()
        assert(f.diffBtns[3].txt:GetText():find("25 об", 1, true))
        f.kindBtns[3]:GetScript("OnClick")()
        assert(f.diffBtns[3].txt:GetText():find("Гер", 1, true) and not f.diffBtns[4]:IsShown())
        assert(TalorianTP_OpenAnalysisForZone(4812, nil, {query="__no_matches_here__"}))
        assert(not f.targetBtn:IsShown() and f.selInfo:GetText() == "")
        f.searchEdit:SetText("Некрополь Призрачной Луны")
        f.searchEdit:GetScript("OnTextChanged")(f.searchEdit, false)
        assert(f.zoneRows[1].zoneRec.dest.attune == 6932 and f.zoneScroll.offset == 0)
        local function readPages(frame)
            local items = {}
            for offset = 0, frame.itemScroll.total - 1, #frame.itemRows do
                frame.itemScroll._ScrollTo(offset)
                for _, row in ipairs(frame.itemRows) do
                    local it = rawget(row, "itemData")
                    if it and row:IsShown() then items[it.id] = it end
                end
            end
            return items
        end
        -- The Palace shares seven drops with the raid. Only the run list has all twenty.
        open(6182, 1, true)
        for _, diff in ipairs({2, 2, 1, 0}) do
            f.diffBtns[diff + 1]:GetScript("OnClick")()
            assert(visibleSelection(f) == 6182 and f.itemScroll.offset == 0)
            local info = f.selInfo:GetText()
            assert(info:find("За проход", 1, true), "difficulty click left the run list")
            if diff > 0 then
                assert(info:find(diff == 1 and "Обычный" or "Героический", 1, true))
            end
            local items = readPages(f)
            assert(f.itemScroll.total == 20)
            for _, id in ipairs({2100205, 2100206, 2100207, 2100210, 2100220, 2100221, 2100222}) do
                assert(items[id] and items[id].zoneId == 6182, id)
            end
        end
        for _, button in ipairs(f.statusBtns) do
            if button.id == "done" then button:GetScript("OnClick")() end
        end
        assert(f._emptyBox:IsShown())
        for _, button in ipairs(_G._FRAMES) do
            if button._parent == f._emptyBox and button:GetScript("OnClick") then
                button:GetScript("OnClick")(button)
                break
            end
        end
        assert(not f._emptyBox:IsShown() and f.itemScroll.total == 13)
        assert(not f.selInfo:GetText():find("За проход", 1, true))
        open(6182, 1, false)
        f.diffBtns[3]:GetScript("OnClick")()
        assert(f.itemScroll.total == 13 and not readPages(f)[2100205])
        open(6182, 1, true)
        f.diffBtns[4]:GetScript("OnClick")() -- raid-only mode
        assert(f.itemScroll.total == 0)
        f.diffBtns[2]:GetScript("OnClick")()
        assert(f.itemScroll.total == 13 and not f.selInfo:GetText():find("За проход", 1, true))
        local checked = 0
        for diff = 0, 4 do
            local filter = diff > 0 and diff or nil
            local zones = ap:GetRecommendations({scope="hero", mode="new", limit=0,
                onlyInstances=true, diffId=filter})
            assert(diff ~= 0 or #zones == 87)
            for _, z in ipairs(zones) do
                assert(TalorianTP_OpenAnalysisForZone(z.zoneId, nil, {status="new", diffId=filter}))
                local missing = {}
                for _, m in ipairs(z.members) do
                    if m.tier < 0 then missing[m.id] = m end
                end
                local low, high, n = 0, 0, 0
                for id, it in pairs(readPages(f)) do
                    local ref = assert(missing[id], z.zoneName)
                    assert(it.sfx == ref.sfx and it.remainStats == ref.remStats and it.high == ref.high)
                    missing[id] = nil
                    n, low, high = n + 1, low + it.remainStats, high + it.high
                end
                assert(not next(missing) and n == z.newCount, z.zoneName)
                assert(low == z.newMaxStats and high == z.newHigh, z.zoneName)
                checked = checked + 1
            end
        end
        -- Count plate from the displayed items themselves, independently of CanHeroAbsorb.
        function UnitClass() return "Маг", "MAGE" end
        ap:InvalidateCaches(false)
        local function checkMageRows(id, scope, count, plates)
            local label = scope == "account" and "Аккаунт · все классы" or "Маг"
            assert(f:IsShown() and f.selTitle:GetText():find(ap.Data.Zones[id].name, 1, true))
            assert(f.selSub:GetText():find(label .. " |", 1, true) == 1)
            local seen, plate = 0, 0
            for eid in pairs(readPages(f)) do
                local rec = assert(ap.ParseItemRecord(eid))
                if rec.cls == 4 and rec.sub == 4 then plate = plate + 1 end
                seen = seen + 1
            end
            assert(seen == count and plate == plates, id)
        end
        local function checkMage(id, scope, count, plates)
            assert(TalorianTP_OpenAnalysisForZone(id, nil, {
                scope=scope, diffId=2, status="all", runLoot=true,
            }))
            checkMageRows(id, scope, count, plates)
        end
        for _, row in ipairs({{5035,26,4,14}, {4950,34,3,17}, {5088,32,3,19}, {6182,20,4,9}, {6932,33,6,13}}) do
            local id, account, plate, hero = unpack(row)
            checkMage(id, "account", account, plate)
            checkMage(id, "hero", hero, 0)
            checkMage(id, "account", account, plate)
            checkMage(id, nil, hero, 0)
        end
        -- A row link supplies its own scope. Reopening from TTP must not inherit that link.
        local function reopen(scope, count, plates)
            TalorianTP_ToggleAnalysisWindow()
            assert(not f:IsShown())
            ap:SetSetting("scope", scope)
            TalorianTP_ToggleAnalysisWindow()
            assert(f.itemScroll.offset == 0 and f.zoneScroll.offset > 0)
            checkMageRows(6932, scope, count, plates)
        end
        ap:SetSetting("scope", "account")
        local link = {scope="account", diffId=2, status="all", runLoot=true}
        assert(ap:OpenInstanceItems(6932, link))
        checkMageRows(6932, "account", 33, 6)
        reopen("hero", 13, 0)
        reopen("account", 33, 6)
        ap:SetSetting("scope", "hero")
        assert(ap:OpenInstanceItems(6932, link))
        TalorianTP_RefreshAnalysisLive()
        checkMageRows(6932, "account", 33, 6)
        assert(ap:GetSetting("scope") == "hero")
        reopen("hero", 13, 0)
        return checked
    """)
    print("Lua 5.1, matched zone/difficulty selections", checked)


if __name__ == "__main__":
    main()
