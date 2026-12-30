--[[
    TalorianTP v4.7.0 (WoW Prime)
    Автоматический телепорт и помощник спутника Талориана.
    Полная поддержка кириллицы UTF-8, навигации по госсип-меню WoW Prime,
    модульной настройки блоков UI и глубокой интеграции с AttuneParser.
]]--

local AP = rawget(_G, "AttuneParser")
if not AP then return end
-- Reject incompatible or incomplete ATP before registering events or keys.
if (tonumber(AP.TTP_API) or 0) < 2 or not (AP.Rules and AP.FillZoneItemRow and AP.BindDifficultyTip) then
    print("|cffff8040[TalorianTP]|r Сначала обновите AttuneParser, затем TalorianTP. Полностью закройте игру и запустите её снова.")
    return
end

TalorianTP = TalorianTP or {}
TalorianTP._ns = TalorianTP._ns or {}
local NS = TalorianTP._ns
local PS = TalorianTP.Skin or AP.Skin
TalorianTP.Skin = PS

TalorianTP.IsCombatLocked = AP.IsCombatLocked
TalorianTP.IsInCombat = AP.IsInCombat

local function Now()
    return (type(GetTime) == "function" and GetTime()) or 0
end

TalorianTP.HasBitMask = AP.HasBitMask
TalorianTP.ClampTwoDiffMask = AP.ClampTwoDiffMask
TalorianTP.IsServerAddonMsg = AP.IsServerAddonMsg
TalorianTP_DB = TalorianTP_DB or {}

local TALORIAN_VERSION = "4.7.0"
TalorianTP.VERSION = TALORIAN_VERSION
TalorianTP.VERSION_SIG = "ggl3-TfalORJHwynfuPI5WMvUE9ksjHX_jnsGVjpEgyQ5Qp9UjzrzlTM0aBCjXW1n805CeHCNyYE3XppWmHWCFpBSRa0m0gXaKsMPCO_ixMx9GRUi5CW9p4LVNQuddldEvmtGlsMdtB623FJb3wfGuumAIZpAm0XEjHo7kXn87g"
TalorianTP.GITHUB_URL = "https://github.com/Soodoqie/TalorianTP/releases/latest"
TalorianTP.RELEASES_URL = TalorianTP.GITHUB_URL
TalorianTP.TELEGRAM_URL = "https://t.me/sodooqie"
local MAIN_W = 896
local ADDON_PREFIX = "|cff38bdf8[Talorian]|r "

TalorianTP.Chat = AP.Chat
function TalorianTP.Print(msg)
    AP.Print(msg, ADDON_PREFIX)
end
local mainUI = nil
local noticeFrame = nil
local eventFrame = CreateFrame("Frame", "TalorianEventFrame", UIParent)
local AfterOnce = AP.AfterOnce or AP.After
local ICON_DIAMOND = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t"
local targetPollTimer = 0
local targetPollElapsed = 0

local RaiseFrameFront = AP.RaiseFrameFront
TalorianTP.RaiseFrameFront = RaiseFrameFront

BINDING_HEADER_TALORIAN_HEADER = "TalorianTP"
BINDING_NAME_TALORIAN_TP_CURRENT = "Призвать и пометить Талориана"
BINDING_NAME_TALORIAN_TP_ICC = "Цель: Цитадель Ледяной Короны"
BINDING_NAME_TALORIAN_TP_TOC = "Цель: Испытание крестоносца"
BINDING_NAME_TALORIAN_TP_RS = "Цель: Рубиновое святилище"
BINDING_NAME_TALORIAN_TP_NAXX = "Цель: Наксрамас"
BINDING_NAME_TALORIAN_RESET_CD = "Сбросить все КД за золото (с подтверждением)"
BINDING_NAME_TALORIAN_MODE_BUFF = "Режим: Баффер"
BINDING_NAME_TALORIAN_MODE_BANK = "Режим: Банк"

---------------------------------------------------------------------------
-- UTF-8 Кириллица и нормализация строк (через AttuneParser)
---------------------------------------------------------------------------
local TalorianTP_Norm = AP.NormWords

---------------------------------------------------------------------------
-- База рейдов (23): 100% проверенные иконки MPQ
---------------------------------------------------------------------------
local RAID_DESTS = {
    -- WotLK (9)
    { name = "Цитадель Ледяной Короны", short = "ЦЛК", exp = "WotLK", isRaid = true, achieve = 4531, attune = 4812, icon = "Achievement_Boss_LichKing", aliases = {"цитадель ледяной короны", "цлк"} },
    { name = "Испытание крестоносца",   short = "ИК",  exp = "WotLK", isRaid = true, achieve = 3917, attune = 4722, icon = "Achievement_Reputation_ArgentCrusader", aliases = {"испытание крестоносца", "ик"} },
    { name = "Рубиновое святилище",     short = "РС",  exp = "WotLK", isRaid = true, achieve = 4817, attune = 4987, icon = "Spell_Shadow_Twilight", aliases = {"рубиновое святилище", "рс"} },
    { name = "Наксрамас",               short = "Накс",exp = "WotLK", isRaid = true, achieve = 576,  attune = 3456, icon = "Achievement_Dungeon_Naxxramas_Normal", aliases = {"наксрамас", "накс"} },
    { name = "Ульдуар",                 short = "Ульд",exp = "WotLK", isRaid = true, achieve = 2894, attune = 4273, icon = "Achievement_Dungeon_UlduarRaid_Misc_01", aliases = {"ульдуар", "ульд"} },
    { name = "Склеп Аркавона",          short = "СА",  exp = "WotLK", isRaid = true, achieve = 1722, attune = 4603, icon = "INV_Misc_Statue_07", aliases = {"склеп аркавона", "са"} },
    { name = "Око Вечности",            short = "Око", exp = "WotLK", isRaid = true, achieve = 1877, attune = 4500, icon = "Achievement_Boss_Malygos_01", aliases = {"око вечности", "малигос"} },
    { name = "Обсидиановое святилище",  short = "ОС",  exp = "WotLK", isRaid = true, achieve = 1876, attune = 4493, icon = "Achievement_Boss_Sartharion_01", aliases = {"обсидиановое святилище", "сартарион", "ос"} },
    { name = "Логово Ониксии",          short = "Оня", exp = "WotLK", isRaid = true, achieve = 4396, attune = 2159, icon = "Achievement_Boss_Onyxia", aliases = {"логово ониксии", "ониксия", "оня"} },

    -- The Burning Crusade (9)
    { name = "Плато Солнечного Колодца", short = "СП", exp = "TBC", isRaid = true, achieve = 698, attune = 4075, icon = "Achievement_Boss_Kiljaedan", aliases = {"плато солнечного колодца", "санвелл", "сп"} },
    { name = "Черный храм",              short = "БТ", exp = "TBC", isRaid = true, achieve = 697, attune = 3959, icon = "Achievement_Boss_Illidan", aliases = {"черный храм", "бт", "иллидан"} },
    { name = "Вершина Хиджала",          short = "Хиджал", exp = "TBC", isRaid = true, achieve = 695, attune = 3606, icon = "INV_Offhand_Hyjal_D_01", aliases = {"вершина хиджала", "хиджал"} },
    { name = "Зул'Аман",                 short = "ЗА", exp = "TBC", isRaid = true, achieve = 691, attune = 3805, icon = "Achievement_Boss_Zuljin", aliases = {"зул аман", "за", "зуламан"} },
    { name = "Око (Крепость Бурь)",     short = "ТК", exp = "TBC", isRaid = true, achieve = 696, attune = 3845, icon = "Achievement_Boss_Kael'thasSunstrider_01", aliases = {"око", "крепость бурь", "кельтас", "тк"} },
    { name = "Змеиное святилище",       short = "ССК", exp = "TBC", isRaid = true, achieve = 694, attune = 3607, icon = "Achievement_Boss_LadyVashj", aliases = {"змеиное святилище", "вайши", "сск"} },
    { name = "Логово Груула",            short = "Груул", exp = "TBC", isRaid = true, achieve = 692, attune = 3923, icon = "Achievement_Boss_GruulTheDragonkiller", aliases = {"логово груула", "груул"} },
    { name = "Логово Магтеридона",       short = "Магтер", exp = "TBC", isRaid = true, achieve = 693, attune = 3836, icon = "Achievement_Boss_Magtheridon", aliases = {"логово магтеридона", "магтеридон", "магтер"} },
    { name = "Каражан",                  short = "Кара", exp = "TBC", isRaid = true, achieve = 690, attune = 3457, icon = "Achievement_Boss_PrinceMalchezaar_02", aliases = {"каражан", "кара"} },

    -- Classic (5)
    { name = "Храм Ан'Киража",           short = "АК40", exp = "Classic", isRaid = true, achieve = 687, attune = 3428, icon = "Achievement_Boss_CThun", aliases = {"храм ан киража", "ан кираж 40", "ак40", "ктун"} },
    { name = "Руины Ан'Киража",          short = "АК20", exp = "Classic", isRaid = true, achieve = 689, attune = 3429, icon = "Achievement_Boss_OssirianTheUnscarred", aliases = {"руины ан киража", "ан кираж 20", "ак20", "оссириан"} },
    { name = "Логово Крыла Тьмы",        short = "БВЛ", exp = "Classic", isRaid = true, achieve = 685, attune = 2677, icon = "Achievement_Boss_Nefarion", aliases = {"логово крыла тьмы", "бвл", "нефариан"} },
    { name = "Огненные Недра",           short = "МС", exp = "Classic", isRaid = true, achieve = 686, attune = 2717, icon = "Achievement_Boss_Ragnaros", aliases = {"огненные недра", "мс", "рагнарос"} },
    { name = "Зул'Гуруб",                short = "ЗГ", exp = "Classic", isRaid = true, achieve = 688, attune = 1977, icon = "Achievement_Boss_Hakkar", aliases = {"зул гуруб", "зг", "зулгуруб", "хаккар"} },
}

---------------------------------------------------------------------------
-- Подземелья (52): WotLK (16), TBC (16), Vanilla (20)
---------------------------------------------------------------------------
local DUNGEONS_WOTLK = {
    { name = "Азжол-Неруб",                 short = "АН",   exp = "WotLK", isRaid = false, achieve = 480,  attune = 4277, icon = "Achievement_Dungeon_AzjolLowercity_Normal", aliases = {"азжол неруб"} },
    { name = "Ан'кахет: Старое Королевство", short = "АК",  exp = "WotLK", isRaid = false, achieve = 481,  attune = 4494, icon = "Achievement_Dungeon_AzjolUppercity_Normal", aliases = {"ан кахет", "старое королевство", "анкахет", "ак"} },
    { name = "Крепость Утгард",             short = "КУ",   exp = "WotLK", isRaid = false, achieve = 477,  attune = 206,  icon = "Achievement_Dungeon_UtgardeKeep_Normal", aliases = {"крепость утгард", "утгард крепость", "ку"} },
    { name = "Вершина Утгард",              short = "ВУ",   exp = "WotLK", isRaid = false, achieve = 488,  attune = 1196, icon = "Achievement_Dungeon_UtgardePinnacle_Normal", aliases = {"вершина утгард", "утгард вершина", "ву"} },
    { name = "Гундрак",                     short = "Гун",  exp = "WotLK", isRaid = false, achieve = 484,  attune = 4416, icon = "Achievement_Dungeon_Gundrak_Normal", aliases = {"гундрак", "гун"} },
    { name = "Драк'Тарон",                  short = "ДТ",   exp = "WotLK", isRaid = false, achieve = 482,  attune = 4196, icon = "Achievement_Dungeon_Drak'Tharon_Normal", aliases = {"драк тарон", "крепость драк тарон", "дт"} },
    { name = "Залы Молний",                 short = "ЗМ",   exp = "WotLK", isRaid = false, achieve = 486,  attune = 4272, icon = "Achievement_Dungeon_Ulduar80_Normal", aliases = {"залы молний", "чертоги молний", "зм", "чм"} },
    { name = "Чертоги Камня",               short = "ЧК",   exp = "WotLK", isRaid = false, achieve = 485,  attune = 4264, icon = "Achievement_Dungeon_Ulduar77_Normal", aliases = {"чертоги камня", "залы камня", "чк"} },
    { name = "Залы Отражений",              short = "ЗО",   exp = "WotLK", isRaid = false, achieve = 4520, attune = 4820, icon = "Achievement_Dungeon_Icecrown_HallsofReflection", aliases = {"залы отражений", "зо", "кузня яма залы отражений"} },
    { name = "Кузня Душ",                   short = "КД",   exp = "WotLK", isRaid = false, achieve = 4516, attune = 4809, icon = "Achievement_Dungeon_Icecrown_ForgeofSouls", aliases = {"кузня душ", "кд", "кузня яма залы отражений"} },
    { name = "Яма Сарона",                  short = "ЯС",   exp = "WotLK", isRaid = false, achieve = 4518, attune = 4813, icon = "Achievement_Dungeon_Icecrown_PitofSaron", aliases = {"яма сарона", "яс", "кузня яма залы отражений"} },
    { name = "Испытание Чемпиона",          short = "ИЧ",   exp = "WotLK", isRaid = false, achieve = 4296, attune = 4723, icon = "Achievement_Reputation_ArgentCrusader", aliases = {"испытание чемпиона", "ич"} },
    { name = "Нексус",                      short = "Некс", exp = "WotLK", isRaid = false, achieve = 478,  attune = 4265, icon = "Achievement_Dungeon_Nexus70_Normal", aliases = {"нексус", "нексус и окулус"} },
    { name = "Окулус",                      short = "Окул", exp = "WotLK", isRaid = false, achieve = 487,  attune = 4228, icon = "Achievement_Dungeon_Nexus80_Normal", aliases = {"окулус", "нексус и окулус"} },
    { name = "Очищение Стратхольма",        short = "Страт",exp = "WotLK", isRaid = false, achieve = 479,  attune = 4100, icon = "Achievement_Dungeon_CoTStratholme_Normal", aliases = {"очищение стратхольма", "пещеры времени стратхольм"} },
    { name = "Аметистовая крепость",        short = "АКр",  exp = "WotLK", isRaid = false, achieve = 483,  attune = 4415, icon = "Achievement_Dungeon_TheVioletHold_Normal", aliases = {"аметистовая крепость", "акр"} },
}

local DUNGEONS_TBC = {
    { name = "Бастионы Адского Пламени",     short = "БАП", exp = "TBC", isRaid = false, achieve = 647, attune = 3562, icon = "Achievement_Boss_OmarTheUnscarred_01", aliases = {"бастионы адского пламени", "бастионы", "бап"} },
    { name = "Кузня Крови",                 short = "КК",  exp = "TBC", isRaid = false, achieve = 648, attune = 3713, icon = "Achievement_Boss_KelidanTheBreaker", aliases = {"кузня крови", "кк"} },
    { name = "Разрушенные залы",            short = "РЗ",  exp = "TBC", isRaid = false, achieve = 649, attune = 3714, icon = "Achievement_Boss_KargathBladefist_01", aliases = {"разрушенные залы", "рз"} },
    { name = "Узилище",                     short = "Уз",  exp = "TBC", isRaid = false, achieve = 650, attune = 3717, icon = "Achievement_Boss_Quagmirran", aliases = {"узилище", "уз"} },
    { name = "Нижетопь",                    short = "НТ",  exp = "TBC", isRaid = false, achieve = 651, attune = 3716, icon = "Achievement_Boss_TheBlackStalker", aliases = {"нижетопь", "нт"} },
    { name = "Паровое подземелье",          short = "ПП",  exp = "TBC", isRaid = false, achieve = 652, attune = 3715, icon = "Achievement_Boss_Warlord_Kalithresh", aliases = {"паровое подземелье", "парник", "пп"} },
    { name = "Гробницы Маны",               short = "ГМ",  exp = "TBC", isRaid = false, achieve = 653, attune = 3792, icon = "Achievement_Boss_Nexus_Prince_Shaffar", aliases = {"гробницы маны", "гм"} },
    { name = "Аукенайские гробницы",        short = "Аук", exp = "TBC", isRaid = false, achieve = 654, attune = 3790, icon = "Achievement_Boss_Exarch_Maladaar", aliases = {"аукенайские гробницы", "аукенай", "аук"} },
    { name = "Сетеккские залы",             short = "Сетек",exp = "TBC", isRaid = false, achieve = 655, attune = 3791, icon = "Achievement_Boss_TalonKingIkiss", aliases = {"сетеккские залы", "сетекк", "сетекки"} },
    { name = "Темный лабиринт",             short = "ТЛ",  exp = "TBC", isRaid = false, achieve = 656, attune = 3789, icon = "Achievement_Boss_Murmur", aliases = {"темный лабиринт", "лабиринт", "тл"} },
    { name = "Старые предгорья Хилсбрада",  short = "ПВ1", exp = "TBC", isRaid = false, achieve = 657, attune = 2367, icon = "Achievement_Boss_EpochHunter", aliases = {"старые предгорья хилсбрада", "предгорья хилсбрада", "дарнхольд", "побег из дарнхольда", "пещеры времени хилсбрад", "пв1"} },
    { name = "Черные топи",                 short = "ЧТ",  exp = "TBC", isRaid = false, achieve = 658, attune = 2366, icon = "Achievement_Boss_Aeonus_01", aliases = {"черные топи", "открытие темного портала", "чт"} },
    { name = "Ботаника",                    short = "Бот", exp = "TBC", isRaid = false, achieve = 659, attune = 3847, icon = "Achievement_Boss_WarpSplinter", aliases = {"ботаника", "бот"} },
    { name = "Механар",                     short = "Мех", exp = "TBC", isRaid = false, achieve = 660, attune = 3849, icon = "Achievement_Boss_PathaleonTheCalculator", aliases = {"механар", "мех"} },
    { name = "Аркатрац",                    short = "Арк", exp = "TBC", isRaid = false, achieve = 661, attune = 3848, icon = "Achievement_Boss_Harbinger_Skyriss", aliases = {"аркатрац", "арк"} },
    { name = "Терраса Магистров",           short = "ТМ",  exp = "TBC", isRaid = false, achieve = 662, attune = 4131, icon = "Achievement_Boss_Kael'thasSunstrider_01", aliases = {"терраса магистров", "тм"} },
}

local DUNGEONS_VANILLA = {
    { name = "Огненная пропасть",           short = "ОП",   exp = "Classic", isRaid = false, achieve = 627, attune = 2437, icon = "Achievement_Zone_Durotar", aliases = {"огненная пропасть", "оп"} },
    { name = "Мертвые копи",                short = "МК",   exp = "Classic", isRaid = false, achieve = 628, attune = 1581, icon = "Achievement_Boss_EdwinVancleef", aliases = {"мертвые копи", "дедмайнс", "мк"} },
    { name = "Пещеры Стенаний",             short = "ПС",   exp = "Classic", isRaid = false, achieve = 629, attune = 718,  icon = "Achievement_Boss_Mutanus_the_Devourer", aliases = {"пещеры стенаний", "пс"} },
    { name = "Крепость Темного Клыка",      short = "КТК",  exp = "Classic", isRaid = false, achieve = 630, attune = 209,  icon = "Achievement_Boss_ArchmageArugal", aliases = {"крепость темного клыка", "ктк", "аругал"} },
    { name = "Непроглядная Пучина",         short = "НП",   exp = "Classic", isRaid = false, achieve = 631, attune = 719,  icon = "Achievement_Boss_Bazil_Akumai", aliases = {"непроглядная пучина", "нп"} },
    { name = "Тюрьма",                      short = "Тюрьма",exp = "Classic", isRaid = false, achieve = 632, attune = 717,  icon = "Achievement_Boss_Bazil_Thredd", aliases = {"тюрьма", "тюрьма штормграда"} },
    { name = "Гномреган",                   short = "Гном", exp = "Classic", isRaid = false, achieve = 633, attune = 721,  icon = "INV_Misc_Head_Gnome_01", aliases = {"гномреган", "гномореган", "гном"} },
    { name = "Лабиринты Иглошкурых",        short = "ЛабИгл",exp = "Classic", isRaid = false, achieve = 635, attune = 491,  icon = "Achievement_Boss_CharlgaRazorflank", aliases = {"лабиринты иглошкурых", "лабиринты", "ли"} },
    { name = "Курганы Иглошкурых",          short = "Курганы",exp = "Classic", isRaid = false, achieve = 634, attune = 722,  icon = "Achievement_Boss_Amnennar_the_Coldbringer", aliases = {"курганы иглошкурых", "курганы", "ки"} },
    { name = "Монастырь Алого ордена",      short = "Скарлет",exp = "Classic", isRaid = false, achieve = 636, attune = 796,  icon = "Spell_Holy_SealOfFury", aliases = {"монастырь алого ордена", "монастырь", "смао"} },
    { name = "Ульдаман",                    short = "Ульд1",exp = "Classic", isRaid = false, achieve = 637, attune = 1337, icon = "Achievement_Boss_Archaedas", aliases = {"ульдаман", "ульда"} },
    { name = "Зул'Фаррак",                  short = "ЗФ",   exp = "Classic", isRaid = false, achieve = 638, attune = 1176, icon = "Achievement_Boss_ChiefUkorzSandscalp", aliases = {"зул фаррак", "зф", "зулфаррак"} },
    { name = "Мародон",                     short = "Мар",  exp = "Classic", isRaid = false, achieve = 639, attune = 2100, icon = "Achievement_Boss_PrincessTheradras", aliases = {"мародон", "мар"} },
    { name = "Затонувший храм",             short = "ЗХ",   exp = "Classic", isRaid = false, achieve = 640, attune = 1417, icon = "Achievement_Boss_ShadeOfEranikus", aliases = {"затонувший храм", "храм аталай", "зх"} },
    { name = "Глубины Черной горы",         short = "БРД",  exp = "Classic", isRaid = false, achieve = 641, attune = 1584, icon = "Achievement_Boss_EmperorDagranThaurissan", aliases = {"глубины черной горы", "брд"} },
    { name = "Нижняя часть пика Черной горы", short = "ЛБРС", exp = "Classic", isRaid = false, achieve = 642, attune = 1583, icon = "Achievement_Boss_Overlord_Wyrmthalak", aliases = {"нижняя часть пика черной горы", "нижняя часть черной горы", "пик черной горы", "лбрс"} },
    { name = "Верхняя часть пика Черной горы", short = "УБРС", exp = "Classic", isRaid = false, achieve = 1307, attune = 1583, icon = "Achievement_Boss_GeneralDrakkisath", aliases = {"верхняя часть пика черной горы", "вершина черной горы", "пик черной горы", "убрс"} },
    { name = "Некроситет",                  short = "Некро",exp = "Classic", isRaid = false, achieve = 643, attune = 2057, icon = "INV_Misc_Book_11", aliases = {"некроситет", "некро"} },
    { name = "Стратхольм",                  short = "Страт1",exp = "Classic", isRaid = false, achieve = 644, attune = 2017, icon = "Achievement_Zone_EasternPlaguelands", aliases = {"стратхольм", "страт"} },
    { name = "Забытый Город",               short = "ДМ",   exp = "Classic", isRaid = false, achieve = 645, attune = 2557, icon = "Achievement_Zone_Feralas", aliases = {"забытый город", "дирмаул", "дм"} },
}

---------------------------------------------------------------------------
-- Столицы и VIP (с фильтрацией по фракции и расе игрока)
---------------------------------------------------------------------------
local CAPITAL_DESTS = {
    -- Нейтральные столицы (доступны всем)
    { name = "Даларан",        short = "Дал",   exp = "WotLK",   faction = "Neutral",  icon = "Spell_Arcane_PortalDalaran",     aliases = {"даларан"} },
    { name = "Шаттрат",        short = "Шатт",  exp = "TBC",     faction = "Neutral",  icon = "Spell_Arcane_PortalShattrath",   aliases = {"шаттрат"} },
    -- Столицы Альянса (Люди, Дворфы, Гномы, Ночные эльфы, Дренеи)
    { name = "Штормград",      short = "Шторм", exp = "Classic", faction = "Alliance", icon = "Spell_Arcane_PortalStormWind",  aliases = {"штормград"} },
    { name = "Стальгорн",      short = "ИФ",    exp = "Classic", faction = "Alliance", icon = "Spell_Arcane_PortalIronForge",  aliases = {"стальгорн"} },
    { name = "Дарнас",         short = "Дарн",  exp = "Classic", faction = "Alliance", icon = "Spell_Arcane_PortalDarnassus",  aliases = {"дарнас"} },
    { name = "Экзодар",        short = "Экз",   exp = "TBC",     faction = "Alliance", icon = "Spell_Arcane_PortalExodar",     aliases = {"экзодар"} },
    -- Столицы Орды (Орки, Таурены, Тролли, Нежить, Эльфы крови)
    { name = "Оргриммар",      short = "Орг",   exp = "Classic", faction = "Horde",    icon = "Spell_Arcane_PortalOrgrimmar",  aliases = {"оргриммар"} },
    { name = "Подгород",       short = "Андер", exp = "Classic", faction = "Horde",    icon = "Spell_Arcane_PortalUnderCity",  aliases = {"подгород"} },
    { name = "Громовой Утес",  short = "ТБ",    exp = "Classic", faction = "Horde",    icon = "Spell_Arcane_PortalThunderBluff", aliases = {"громовой утес", "громовой утёс"} },
    { name = "Луносвет",       short = "Лун",   exp = "TBC",     faction = "Horde",    icon = "Spell_Arcane_PortalSilvermoon", aliases = {"луносвет"} },
    -- VIP Зона
    { name = "VIP ZONA",       short = "VIP",   exp = "VIP",     faction = "Neutral",  icon = "Spell_Arcane_TeleportMoonglade", aliases = {"vip zona", "vip", "вип", "prime", "wow prime"}, subText = "WoW Prime" },
}

local HORDE_RACES = {
    ["orc"] = true, ["tauren"] = true, ["troll"] = true, ["scourge"] = true, ["undead"] = true, ["bloodelf"] = true,
    ["орк"] = true, ["таурен"] = true, ["тролль"] = true, ["нежить"] = true, ["эльф крови"] = true, ["эльфийка крови"] = true,
}
local ALLIANCE_RACES = {
    ["human"] = true, ["dwarf"] = true, ["gnome"] = true, ["nightelf"] = true, ["draenei"] = true,
    ["человек"] = true, ["дворф"] = true, ["гном"] = true, ["ночной эльф"] = true, ["ночная эльфийка"] = true, ["дреней"] = true, ["дренейка"] = true,
}

local function GetPlayerFactionGroup()
    if type(UnitFactionGroup) == "function" then
        local engFac, locFac = UnitFactionGroup("player")
        if engFac == "Horde" or engFac == "Alliance" then
            return engFac
        end
        if locFac and locFac ~= "" then
            local lf = TalorianTP_Norm(locFac)
            if lf:find("орд") then return "Horde" end
            if lf:find("альянс") then return "Alliance" end
        end
    end
    if type(UnitRace) == "function" then
        local locRace, engRace = UnitRace("player")
        if engRace and engRace ~= "" then
            local er = engRace:lower():gsub("%s+", "")
            if HORDE_RACES[er] then return "Horde" end
            if ALLIANCE_RACES[er] then return "Alliance" end
        end
        if locRace and locRace ~= "" then
            local lr = TalorianTP_Norm(locRace)
            if HORDE_RACES[lr] or lr:find("орк") or lr:find("таурен") or lr:find("тролл") or lr:find("нежит") or lr:find("кров") then
                return "Horde"
            end
            if ALLIANCE_RACES[lr] or lr:find("человек") or lr:find("дворф") or lr:find("гном") or lr:find("ночн") or lr:find("дрене") then
                return "Alliance"
            end
        end
    end
    return "Both"
end

local function GetCurrentCapitalList()
    local pFac = GetPlayerFactionGroup()
    if pFac == "Both" then return CAPITAL_DESTS end
    local list = {}
    for _, c in ipairs(CAPITAL_DESTS) do
        if c.faction == "Neutral" or c.faction == pFac then
            table.insert(list, c)
        end
    end
    return list
end

do
    local ttpZaMem = {}
    local ttpZaEpoch = -1
    local ttpZaFn, ttpZaLoaded = nil, nil

    local function GetTtpCharKey()
        local nm = (type(UnitName) == "function") and UnitName("player") or nil
        local rm = (type(GetRealmName) == "function") and GetRealmName() or nil
        return (nm or "player") .. "@" .. (rm or "Realm")
    end

    local function SnapshotZoneResult(za, atlasRevision)
        if not za or not za.totalPool or za.totalPool <= 0 then return nil end
        local snap = {
            v = 3, atlas = atlasRevision,
            ni = za.newImmediateStats, nm = za.newMaxStats, fr = za.forgeRemainStats,
            ih = za.immediateHigh, nh = za.newHigh, fh = za.forgeHigh, th = za.totalHigh,
            ft = za.forgeByTier,
            t = za.totalPool,
            c = za.completedCount or 0,
            n = za.newCount or 0,
            f = za.forgeCount or 0,
            rn = za.randomSuffixNew or 0,
            rf = za.randomSuffixForge or 0,
            rs = za.totalRemainStats or 0,
            md = za.maxDiffs or 1,
            sd = za.isSingleDiff and true or false,
            ma = (za.modeAvailable ~= false),
            zi = za.zoneId,
        }
        if type(za.byDiff) == "table" then
            snap.bd = {}
            for d, b in pairs(za.byDiff) do
                snap.bd[d] = {
                    total = b.total or 0,
                    completed = b.completed or 0,
                    inProgressCount = b.inProgressCount or 0,
                    bestProgressPct = b.bestProgressPct or 0,
                    newCount = b.newCount or 0,
                    forgeCount = b.forgeCount or 0,
                    remainStats = b.remainStats, remainHigh = b.remainHigh,
                    newImmediateStats = b.newImmediateStats, immediateHigh = b.immediateHigh,
                    newMaxStats = b.newMaxStats, newHigh = b.newHigh,
                    forgeRemainStats = b.forgeRemainStats, forgeHigh = b.forgeHigh, forgeByTier = b.forgeByTier,
                }
            end
        end
        return snap
    end

    local function HydrateZoneSnapshot(s)
        if type(s) ~= "table" then return nil end
        return {
            zoneId = s.zi,
            totalPool = s.t or 0,
            completedCount = s.c or 0,
            -- Before version 2 the totals excluded random suffixes.
            newCount = (s.n or 0) + (s.v and 0 or (s.rn or 0)),
            forgeCount = (s.f or 0) + (s.v and 0 or (s.rf or 0)),
            randomSuffixNew = s.rn or 0,
            randomSuffixForge = s.rf or 0,
            totalRemainStats = s.v == 3 and s.rs or nil, totalHigh = s.th,
            newImmediateStats = s.ni, newMaxStats = s.nm, forgeRemainStats = s.fr,
            immediateHigh = s.ih, newHigh = s.nh, forgeHigh = s.fh, forgeByTier = s.ft,
            progressReady = false,
            maxDiffs = s.md or 1,
            isSingleDiff = s.sd and true or false,
            modeAvailable = (s.ma ~= false),
            byDiff = s.bd,
            _fromSnapshot = true,
        }
    end

    function TalorianTP.GetZoneAnalysisCached(dest, diffId, ap, reqMap, allowSnapshot, scope, runZone)
        scope = scope == "account" and "account" or "hero"
        if not (dest and dest.attune) then return nil end
        ap = ap or rawget(_G, "AttuneParser")
        if not (ap and ap.GetZoneAnalysis) then return nil end

        local apReady = ap.IsAttuneReady and ap:IsAttuneReady() or ap.serverAttuneLoaded == true
        local epoch = ap._zoneEpoch or 0
        if ttpZaEpoch ~= epoch or ttpZaFn ~= ap.GetZoneAnalysis or ttpZaLoaded ~= apReady then
            ttpZaLoaded = apReady
            ttpZaMem = {}
            ttpZaEpoch = epoch
            ttpZaFn = ap.GetZoneAnalysis
        end

        local exclGreen = (ap.GetSetting ~= nil) and (ap:GetSetting("excludeGreen") == true)
        local exclHeavy = (not ap.GetSetting) or ap:GetSetting("excludeHeavyQuests") ~= false
        -- Forecast details use the server loot table, never an Atlas snapshot.
        if runZone == dest.attune and ap.Run then
            return ap:GetZoneAnalysis(dest.attune, {scope=scope, diffId=diffId, runLoot=true,
                excludeGreen=exclGreen, excludeHeavyQuests=exclHeavy})
        end
        -- Previous snapshots were always computed with heavy quests excluded.
        diffId = tonumber(diffId)
        if not (diffId and diffId >= 1 and diffId <= 4 and diffId == math.floor(diffId)) then diffId = nil end
        local known = ap.Data and ap.Data.Zones and ap.Data.Zones[dest.attune]
        -- reqMap is the caller's output indexed by zone. Only ck identifies a calculation.
        local ck = tostring(dest.attune) .. ":" .. tostring(diffId or 0)
            .. (exclGreen and ":ng" or "") .. (exclHeavy and "" or ":quests") .. (scope == "account" and ":account" or "")
        local roster = ap.serverZoneItems and ap.serverZoneItems[dest.attune]
        if allowSnapshot and not apReady and not roster and TalorianTP_DB and type(TalorianTP_DB.zoneCache) == "table" then
            local charBucket = TalorianTP_DB.zoneCache[GetTtpCharKey()]
            local snap = type(charBucket) == "table" and charBucket[ck] or nil
            if type(snap) == "table" and snap.atlas == (ap.Data and ap.Data.atlasRevision) then
                local hyd = HydrateZoneSnapshot(snap)
                if reqMap then reqMap[dest.attune] = hyd end
                return hyd
            end
        end

        local cached = ttpZaMem[ck]
        if cached then
            if reqMap then reqMap[dest.attune] = cached end
            return cached
        end
        if reqMap then reqMap[dest.attune] = nil end
        local za = ap:GetZoneAnalysis(dest.attune, { diffId = diffId, isRaid = dest.isRaid, exp = dest.exp,
            scope = scope, excludeHeavyQuests = exclHeavy, excludeGreen = exclGreen })
        if za then
            if known then ttpZaMem[ck] = za end
            if reqMap then reqMap[dest.attune] = za end
            if known and apReady and za.totalPool and za.totalPool > 0 and TalorianTP_DB then
                TalorianTP_DB.zoneCache = TalorianTP_DB.zoneCache or {}
                local cKey = GetTtpCharKey()
                TalorianTP_DB.zoneCache[cKey] = TalorianTP_DB.zoneCache[cKey] or {}
                TalorianTP_DB.zoneCache[cKey][ck] = SnapshotZoneResult(za, ap.Data and ap.Data.atlasRevision)
            end
        end
        return za
    end
end

function TalorianTP._IsDestNeeded(dest)
    if not dest or not dest.attune then return true end
    local ap = rawget(_G, "AttuneParser")
    if not ap or not ap.GetZoneAnalysis then return true end
    local curD = dest.isRaid and (TalorianTP_DB and TalorianTP_DB.raidDiff or 1) or (TalorianTP_DB and TalorianTP_DB.dungeonDiff or 1)
    local za = TalorianTP.GetZoneAnalysisCached(dest, curD, ap, nil, false)
    if not za then return true end
    if za.modeAvailable == false then return false end
    if not za.totalPool or za.totalPool == 0 then return true end
    return ((za.newCount or 0) + (za.forgeCount or 0)) > 0
end

local function GetCurrentRaidList()
    local era = TalorianTP_DB and TalorianTP_DB.raidEra or "All"
    local onlyNeed = TalorianTP_DB and TalorianTP_DB.onlyNeeded == true
    if era == "All" and not onlyNeed then
        return RAID_DESTS
    end
    local filtered = {}
    for _, r in ipairs(RAID_DESTS) do
        if (era == "All" or r.exp == era) and (not onlyNeed or TalorianTP._IsDestNeeded(r)) then
            table.insert(filtered, r)
        end
    end
    return filtered
end

local function FindDestByName(destName)
    if not destName or destName == "" then return nil end
    for _, r in ipairs(RAID_DESTS) do if r.name == destName then return r end end
    for _, d in ipairs(DUNGEONS_WOTLK) do if d.name == destName then return d end end
    for _, d in ipairs(DUNGEONS_TBC) do if d.name == destName then return d end end
    for _, d in ipairs(DUNGEONS_VANILLA) do if d.name == destName then return d end end
    for _, c in ipairs(CAPITAL_DESTS) do if c.name == destName then return c end end
    return nil
end

local function GetCurrentDungeonList()
    local era = TalorianTP_DB and TalorianTP_DB.dungeonEra or "WotLK"
    local base = (era == "TBC" and DUNGEONS_TBC) or (era == "Classic" and DUNGEONS_VANILLA) or DUNGEONS_WOTLK
    if not (TalorianTP_DB and TalorianTP_DB.onlyNeeded == true) then
        return base
    end
    local filtered = {}
    for _, d in ipairs(base) do
        if TalorianTP._IsDestNeeded(d) then
            table.insert(filtered, d)
        end
    end
    return filtered
end


---------------------------------------------------------------------------
-- Иконки и состояние наведения (данные зон запрашиваются у AttuneParser)
---------------------------------------------------------------------------
local ResolveIcon = AP.ResolveIcon
local hoveredCardBtn = nil

---------------------------------------------------------------------------
-- Отслеживание КД (Raid Locks)
---------------------------------------------------------------------------
local lockedInstances = {}
TalorianTP._lockedByDiff = {}

local function SameRaidLocks(previous, current)
    for name, diffs in pairs(current) do
        local old = previous[name]
        if not old then return false end
        for d in pairs(diffs) do if not old[d] then return false end end
        for d in pairs(old) do if not diffs[d] then return false end end
    end
    for name in pairs(previous) do if not current[name] then return false end end
    return true
end
local function RefreshRaidLocks()
    local byDiff = AP.Rules.ReadLocks()
    if SameRaidLocks(TalorianTP._lockedByDiff, byDiff) then return end
    lockedInstances, TalorianTP._lockedByDiff = byDiff, byDiff
    TalorianTP._lockEpoch = (TalorianTP._lockEpoch or 0) + 1
end
TalorianTP.RefreshRaidLocks = RefreshRaidLocks

local function IsInstanceLocked(destName, diffId, isRaid, exp, aliases)
    diffId = AP.Rules.LockMode(diffId, isRaid, exp)
    return AP.Rules.Locked(lockedInstances, destName, diffId, aliases)
end
TalorianTP.IsInstanceLocked = IsInstanceLocked

---------------------------------------------------------------------------
-- Проверка присутствия, авто-призыв и метка Талориана
---------------------------------------------------------------------------
local lastSummonTime = 0
local CreateNoticeFrame
local noticeShownCount = 0
local MAX_NOTICES_PER_SELECTION = 2
local targetConfirmedNotified = false

local function ShowTalorianNotice(msg)
    if not msg or msg == "" then return end
    if not noticeFrame and CreateNoticeFrame then
        noticeFrame = CreateNoticeFrame()
    end
    if noticeFrame and noticeFrame.ShowNotice then
        noticeFrame:ShowNotice(msg)
    end
end

-- PrimeHelper checks this API before installing its compatibility hook.
-- Only the user's preference persists. The one-shot route is local to this session.
local TP_INTENT_SEC = 60
local intentTarget, intentUntil

local function ClearTeleportIntent()
    intentTarget, intentUntil = nil, nil
end

function TalorianTP.TeleportArmed()
    local db = TalorianTP_DB
    if not db or not db.enabled or (db.mode or "teleport") ~= "teleport" then return false end
    return db.autoTeleport == true
        or (intentUntil ~= nil and intentTarget == db.targetRaid and Now() < intentUntil)
end

function TalorianTP:SetAutoTeleport(on, silent)
    TalorianTP_DB = TalorianTP_DB or {}
    on = on == true
    TalorianTP_DB.autoTeleport = on
    ClearTeleportIntent()
    if mainUI and mainUI.UpdateSettingsUI then mainUI:UpdateSettingsUI() end
    if mainUI and mainUI.UpdateHeaderTarget then mainUI:UpdateHeaderTarget() end
    if self._RefreshPrimeHub then self._RefreshPrimeHub() end
    if not silent then
        self.Print(on and "Автотелепорт включён. В режиме телепорта клик по Талориану повторяет маршрут."
            or "Автотелепорт выключен. Для разового переноса выберите место в /ttp.")
    end
    return TalorianTP_DB.autoTeleport
end

local function BuildActionNoticeText()
    local k = TalorianTP_DB and TalorianTP_DB.interactKey or "ъ"
    local targetName = TalorianTP_DB and TalorianTP_DB.targetRaid or "Цитадель Ледяной Короны"
    local mode = TalorianTP_DB and TalorianTP_DB.mode or "teleport"
    local markIcon = (TalorianTP_DB and TalorianTP_DB.autoMarkDiamond == false) and "" or (" " .. ICON_DIAMOND)
    if mode == "teleport" and not TalorianTP.TeleportArmed() then
        return "ПКМ по Талориану" .. markIcon .. " откроет меню. Для телепорта выберите место в |cffffd200/ttp|r."
    end
    if mode == "teleport" and targetName ~= "" then
        return "Выбрано: |cffffd200" .. targetName .. "|r! Нажмите ПКМ на Талориана" .. markIcon .. " или клавишу бинда [|cffffffff" .. k .. "|r]"
    else
        local names = { buffer = "Баффер", bank = "Банк", shop = "Магазин", auction = "Аукцион" }
        local mName = names[mode] or "Талориан"
        return "Режим: |cffffd200" .. mName .. "|r! Нажмите ПКМ на Талориана" .. markIcon .. " или клавишу бинда [|cffffffff" .. k .. "|r]"
    end
end

local unitScanTip = nil

local function GetUnitScanTip()
    if unitScanTip then return unitScanTip end
    unitScanTip = CreateFrame("GameTooltip", "TalorianUnitScanTooltip", UIParent, "GameTooltipTemplate")
    return unitScanTip
end

local COMP_CONST = {
    PET_LOOT_MIN_PROTO = 4,
    PET_LOOT_FLAG_KLADBOSHA_OUT = 8, -- 0x8: Kladbosha active in PRIME_PetLoot.S.flags
    SUMMON_ERR_WINDOW_SEC = 1.5,
    SUMMON_BACKOFF_SEC = { 15.0, 60.0, 600.0 },
}

TalorianTP._comp = TalorianTP._comp or {
    zoneGraceUntil = 0,
    combatDeferUntil = 0,
    errorBackoffUntil = 0,
    lastAnyCallAt = 0,
    lastKlSummonAt = 0,
    retReqPendingAt = 0,
    retLastReqAt = 0,
    lastCalledSpell = nil,
    lastCalledAt = 0,
}

function TalorianTP.GetRetinueLiveState()
    local sc = TalorianTP.serverCtrl
    local ret = sc and sc.ret
    if type(ret) == "table" and ret.loaded and ret.hasNear ~= false then
        local near = ret.near or {}
        return true, near[2] == true, near[3] == true, ret.knownTal, ret.knownKl, ret.resummon ~= false
    end
    local pui = rawget(_G, "PrimeRetinueUI")
    if type(pui) == "table" and type(pui.State) == "function" then
        local ok, ps = pcall(pui.State)
        if ok and type(ps) == "table" and ps.got then
            local near = ps.near or {}
            local known = ps.known or {}
            return true, near[2] == true, near[3] == true, known[2], known[3], ps.resummon ~= false
        end
    end
    return false, nil, nil, nil, nil, nil
end

-- Older AttuneParser versions predate the shared busy check.
NS.IsServerWorkBusy = AP.IsServerWorkBusy or function()
    return (AP.IsValdrisBusy and AP.IsValdrisBusy(false, 0))
        or (AP.aucEngine and AP.aucEngine.state ~= "IDLE")
        or (AP.serverSync and AP.serverSync.ibSplit and AP.serverSync.ibSplit.running)
end

function NS.ClearRetinueRequest()
    local comp = TalorianTP._comp
    comp.retReqPendingAt = 0
    comp.retScheduledSerial, comp.retManual = nil, nil
    comp.retExpectedKind, comp.retExpectedNear = nil, nil
end

function TalorianTP.ScheduleRetinueSync(delaySec, kind, expectedNear, manual)
    if not manual and not kind and TalorianTP_DB.enabled == false then return end
    local targetAt = Now() + (tonumber(delaySec) or 0.55)
    local comp = TalorianTP._comp
    if manual then comp.retManual = true end
    if (comp.retReqPendingAt or 0) <= 0 or kind then
        comp.retScheduledSerial = AP.GetReadSerial and AP:GetReadSerial("ACMSG_PRIMERET", "get")
    end
    eventFrame:Show()
    if kind then
        comp.retExpectedKind, comp.retExpectedNear = kind, expectedNear
    end
    if (comp.retReqPendingAt or 0) <= 0 or targetAt < comp.retReqPendingAt then
        comp.retReqPendingAt = targetAt
    end
end

function TalorianTP.FindCritterCompanion(targetSpellId, nameNeedle, normNeedle)
    local num = (type(GetNumCompanions) == "function" and GetNumCompanions("CRITTER")) or 0
    if num <= 0 or type(GetCompanionInfo) ~= "function" then
        return nil, nil, false, nil
    end
    local now = Now()
    local comp = TalorianTP._comp
    local cache = comp and comp.critterCache
    local cKey = targetSpellId or nameNeedle or ""
    if cache and cache.num == num and cache[cKey] ~= nil then
        local cVal = cache[cKey]
        if type(cVal) == "table" and cVal.neg then
            if now < (cVal.exp or 0) then
                return nil, nil, false, nil
            end
            cache[cKey] = nil
        elseif type(cVal) == "number" then
            local _, name, spellId, _, isCurrent = GetCompanionInfo("CRITTER", cVal)
            if spellId == targetSpellId or (name and (
                (nameNeedle and name:find(nameNeedle, 1, true))
                or (normNeedle and TalorianTP_Norm and TalorianTP_Norm(name):find(normNeedle, 1, true))
            )) then
                return cVal, name, (isCurrent == 1 or isCurrent == true), spellId
            end
        end
    end
    local hadUnloaded = false
    for i = 1, num do
        local _, name, spellId, _, isCurrent = GetCompanionInfo("CRITTER", i)
        if not name and not spellId then
            hadUnloaded = true
        elseif spellId == targetSpellId or (name and (
            (nameNeedle and name:find(nameNeedle, 1, true))
            or (normNeedle and TalorianTP_Norm and TalorianTP_Norm(name):find(normNeedle, 1, true))
        )) then
            if comp then
                if not comp.critterCache or comp.critterCache.num ~= num then
                    comp.critterCache = { num = num }
                end
                comp.critterCache[cKey] = i
            end
            return i, name, (isCurrent == 1 or isCurrent == true), spellId
        end
    end
    if comp and not hadUnloaded then
        if not comp.critterCache or comp.critterCache.num ~= num then
            comp.critterCache = { num = num }
        end
        comp.critterCache[cKey] = { neg = true, exp = now + 5.0 }
    end
    return nil, nil, false, nil
end

function TalorianTP.IsCompanionReadyToCall(idx, spellId)
    if TalorianTP.IsInCombat() then return false end
    if type(IsMounted) == "function" and IsMounted() then return false end
    if type(IsFlying) == "function" and IsFlying() then return false end
    if type(IsFalling) == "function" and IsFalling() then return false end
    if type(IsSwimming) == "function" and IsSwimming() then return false end
    if type(IsStealthed) == "function" and IsStealthed() then return false end
    if type(UnitIsFeignDeath) == "function" and UnitIsFeignDeath("player") then return false end
    if type(UnitIsCharmed) == "function" and UnitIsCharmed("player") then return false end
    if type(HasFullControl) == "function" and not HasFullControl() then return false end
    if type(UnitInVehicle) == "function" and UnitInVehicle("player") then return false end
    if type(UnitUsingVehicle) == "function" and UnitUsingVehicle("player") then return false end
    if type(UnitOnTaxi) == "function" and UnitOnTaxi("player") then return false end
    if type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("player") then return false end
    if type(UnitCastingInfo) == "function" and UnitCastingInfo("player") then return false end
    if type(UnitChannelInfo) == "function" and UnitChannelInfo("player") then return false end
    if type(SpellIsTargeting) == "function" and SpellIsTargeting() then return false end
    if type(IsInInstance) == "function" then
        local inInst, instType = IsInInstance()
        if inInst and (instType == "arena" or instType == "pvp") then return false end
    end
    if type(UnitBuff) == "function" then
        for bi = 1, 40 do
            local bName, _, _, _, _, _, _, _, _, _, bSpellId = UnitBuff("player", bi)
            if not bName then break end
            if bSpellId == 58984 or bSpellId == 32612 or bSpellId == 66 then
                return false
            end
            if bName == "Еда" or bName == "Питье" or bName == "Питьё" or bName == "Food" or bName == "Drink" or bName == "Refreshment"
               or bName == "Слиться с тенью" or bName == "Невидимость" or bName == "Shadowmeld" or bName == "Invisibility" then
                return false
            end
        end
    end
    if spellId and type(GetSpellInfo) == "function" and type(GetUnitSpeed) == "function" then
        local castMs = select(7, GetSpellInfo(spellId))
        if tonumber(castMs) and tonumber(castMs) > 0 and (tonumber(GetUnitSpeed("player")) or 0) > 0 then
            return false
        end
    end
    local now = Now()
    if idx and type(GetCompanionCooldown) == "function" then
        local ok, s, d, en = pcall(GetCompanionCooldown, "CRITTER", idx)
        if ok and (en == 0 or (s and d and s > 0 and d > 0 and (s + d - now) > 0.05)) then
            return false
        end
    end
    if type(GetSpellCooldown) == "function" then
        if spellId then
            local ok, s, d, en = pcall(GetSpellCooldown, spellId)
            if ok and (en == 0 or (s and d and s > 0 and d > 0 and (s + d - now) > 0.05)) then
                return false
            end
        end
        local gok, gs, gd = pcall(GetSpellCooldown, 61304)
        if gok and gs and gd and gs > 0 and gd > 0 and (gs + gd - now) > 0.05 then
            return false
        end
    end
    return true
end

local function IsTalorianSummoned()
    local idx, customName, isCur = TalorianTP.FindCritterCompanion(91200, "Талориан", "талориан")
    local foundInList = (idx ~= nil)
    local retLoaded, nearTal, _, knownTal = TalorianTP.GetRetinueLiveState()
    if retLoaded then
        if nearTal then
            return true, foundInList or (knownTal == true), idx, customName
        end
        if knownTal == false and not foundInList then
            return false, false, nil, nil
        end
        return false, foundInList, idx, customName
    end
    if foundInList and isCur then
        return true, true, idx, customName
    end
    return false, foundInList, idx, customName
end
TalorianTP.IsTalorianSummoned = IsTalorianSummoned

function TalorianTP.IsKladboshaSummoned()
    local idx, customName, isCur = TalorianTP.FindCritterCompanion(92026, "Кладбош", "кладбош")
    local foundInList = (idx ~= nil)
    local pl = rawget(_G, "PRIME_PetLoot")
    local plOut = false
    if type(pl) == "table" and type(pl.S) == "table" and pl.S.got and (pl.S.proto or 0) >= COMP_CONST.PET_LOOT_MIN_PROTO then
        local fl = tonumber(pl.S.flags) or 0
        if (math.floor(fl / COMP_CONST.PET_LOOT_FLAG_KLADBOSHA_OUT) % 2) == 1 then
            plOut = true
        end
    end
    local retLoaded, _, nearKl, _, knownKl = TalorianTP.GetRetinueLiveState()
    if retLoaded then
        if nearKl or plOut then
            return true, foundInList or (knownKl == true), idx, customName
        end
        if knownKl == false and not foundInList then
            return false, false, nil, nil
        end
        return false, foundInList, idx, customName
    end
    if plOut then
        return true, true, idx, customName
    end
    if foundInList and isCur then
        return true, true, idx, customName
    end
    return false, foundInList, idx, customName
end

local function Utf8LenAndGenitiveStem(s)
    if type(s) ~= "string" or s == "" then return 0, nil end
    local count, prevEnd, i, n = 0, 0, 1, #s
    while i <= n do
        local b = s:byte(i)
        local cl = (b >= 240 and 4) or (b >= 224 and 3) or (b >= 192 and 2) or 1
        if i + cl - 1 > n then break end
        count = count + 1
        if i + cl - 1 < n then prevEnd = i + cl - 1 end
        i = i + cl
    end
    return count, (count >= 3 and prevEnd > 0) and s:sub(1, prevEnd) or nil
end

-- Проверка, что юнит "Талориан" принадлежит именно игроку, который его призвал
local function IsUnitPlayersTalorian(unit)
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then return false end
    if type(UnitExists) ~= "function" or not UnitExists(unit) then return false end
    if type(UnitIsPlayer) == "function" and UnitIsPlayer(unit) then return false end
    local name = (type(UnitName) == "function") and UnitName(unit) or nil
    local g = (type(UnitGUID) == "function") and UnitGUID(unit) or nil
    local isTalEntry = (type(g) == "string" and #g >= 12 and tonumber(g:sub(7, 12), 16) == 500031) or false
    if (not name or name == "") and not isTalEntry then return false end
    local _, _, _, talCustomName = IsTalorianSummoned()
    local savedCustomName = TalorianTP_DB and TalorianTP_DB.customTalorianName or nil
    local isTalName = (name and name ~= "") and (name:find("Талориан", 1, true)
        or (TalorianTP_Norm and TalorianTP_Norm(name):find("талориан"))
        or (talCustomName and (name == talCustomName or (TalorianTP_Norm and TalorianTP_Norm(name) == TalorianTP_Norm(talCustomName))))
        or (savedCustomName and savedCustomName ~= "" and (name == savedCustomName or (TalorianTP_Norm and TalorianTP_Norm(name) == TalorianTP_Norm(savedCustomName)))))
    if not (isTalName or isTalEntry) then
        return false
    end

    local function CacheCustomNameIfOwned()
        if isTalEntry and name and name ~= "" and TalorianTP_DB then
            local want = (name ~= "Талориан") and name or nil
            if TalorianTP_DB.customTalorianName ~= want then
                TalorianTP_DB.customTalorianName = want
            end
        end
    end

    -- 1. Проверка владельца спутника по строке тултипа юнита ("Спутник <ИмяИгрока>" / "<ИмяИгрока>")
    local playerName = type(UnitName) == "function" and UnitName("player") or nil
    if playerName and playerName ~= "" then
        local tip = GetUnitScanTip()
        if tip and tip.SetUnit then
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            tip:ClearLines()
            local ok = pcall(tip.SetUnit, tip, unit)
            if ok then
                local nLines = (tip.NumLines and tip:NumLines()) or 0
                local pNorm = TalorianTP_Norm and TalorianTP_Norm(playerName) or playerName:lower()
                local pChars, pStem = Utf8LenAndGenitiveStem(pNorm)
                local pStem2 = (pStem and pChars >= 4) and select(2, Utf8LenAndGenitiveStem(pStem)) or nil
                local declSet = nil
                if type(GetNumDeclensionSets) == "function" and type(DeclineName) == "function" then
                    local sex = (type(UnitSex) == "function" and UnitSex("player")) or 2
                    local okN, nSets = pcall(GetNumDeclensionSets, playerName, sex)
                    if okN and tonumber(nSets) and tonumber(nSets) > 0 then
                        declSet = {}
                        for di = 1, tonumber(nSets) do
                            local okD, genForm = pcall(DeclineName, playerName, sex, di)
                            if okD and type(genForm) == "string" and genForm ~= "" then
                                local gNorm = TalorianTP_Norm and TalorianTP_Norm(genForm) or genForm:lower()
                                if gNorm ~= "" then declSet[gNorm] = true end
                            end
                        end
                    end
                end
                local hasOtherOwnerTag = false
                local matchesPlayer = false
                for i = 2, math.min(nLines, 5) do
                    local fs = _G["TalorianUnitScanTooltipTextLeft" .. i]
                    local lText = fs and fs:GetText() or (tip.lines and tip.lines[i]) or ""
                    if lText and lText ~= "" then
                        local lNorm = TalorianTP_Norm and TalorianTP_Norm(lText) or lText:lower()
                        local lLow = lText:lower()
                        local lPad = " " .. lNorm .. " "
                        local exactMatch = (pNorm ~= "" and lPad:find(" " .. pNorm .. " ", 1, true) ~= nil)
                            or lText:find("^" .. playerName:gsub("([^%w])", "%%%1") .. "$")
                        local stemMatch = false
                        if not exactMatch and pNorm ~= "" and pChars >= 2 then
                            for tok in lNorm:gmatch("%S+") do
                                if tok == pNorm or (declSet and declSet[tok]) then
                                    stemMatch = true
                                    break
                                end
                                -- Masculine consonant-ending genitive / possessive ("Артас" -> "Артаса", "Bob" -> "Bobs")
                                if #tok > #pNorm and tok:sub(1, #pNorm) == pNorm then
                                    local tail = tok:sub(#pNorm + 1)
                                    if tail == "а" or tail == "я" or tail == "и" or tail == "ы" or tail == "у" or tail == "ю" or tail == "е" or tail == "s" then
                                        stemMatch = true
                                        break
                                    end
                                end
                                -- Vowel/soft-sign ending replacement ("Аня" -> "Ани", "Джайна" -> "Джайны", "Игорь" -> "Игоря")
                                if pStem and pChars >= 3 and #tok >= #pStem and tok:sub(1, #pStem) == pStem then
                                    local tail = tok:sub(#pStem + 1)
                                    if tail == "а" or tail == "я" or tail == "и" or tail == "ы" or tail == "у" or tail == "ю" or tail == "е" or tail == "s" then
                                        stemMatch = true
                                        break
                                    end
                                end
                                -- Adjectival Russian genitive ("Святой" -> "Святого", "Тёмная" -> "Тёмной", "Рыжая" -> "Рыжей")
                                if pStem2 and pChars >= 4 and #tok > #pStem2 and tok:sub(1, #pStem2) == pStem2 then
                                    local tail2 = tok:sub(#pStem2 + 1)
                                    if tail2 == "ого" or tail2 == "его" or tail2 == "ой" or tail2 == "ей" or tail2 == "ых" or tail2 == "их" then
                                        stemMatch = true
                                        break
                                    end
                                end
                            end
                        end
                        if exactMatch or stemMatch then
                            matchesPlayer = true
                            break
                        end
                        if lNorm:find("спутник%s+%S") or lNorm:find("прислужник%s+%S") or lNorm:find("питомец%s+%S") or lNorm:find("страж%s+%S")
                            or lLow:find("'s%s+companion") or lLow:find("'s%s+minion") or lLow:find("'s%s+pet")
                            or lNorm:find("%ss%s+companion") or lNorm:find("%ss%s+minion") or lNorm:find("%ss%s+pet") then
                            hasOtherOwnerTag = true
                        end
                    end
                end
                tip:Hide()
                if matchesPlayer then
                    CacheCustomNameIfOwned()
                    return true
                end
                if hasOtherOwnerTag and not matchesPlayer then return false end
            else
                tip:Hide()
            end
        end
    end

    -- 2. Резервная проверка: если в тултипе нет строки владельца, проверяем активен ли спутник (с окном 3с после призыва)
    local isSummoned, foundInList = IsTalorianSummoned()
    local now = Now()
    if (not foundInList) or ((not isSummoned) and not (lastSummonTime > 0 and now > 0 and (now - lastSummonTime) < 3.0)) then
        return false
    end

    CacheCustomNameIfOwned()
    return true
end

local function IsTalorianTargetValid()
    return IsUnitPlayersTalorian("target")
end

local function IsGossipForPlayersTalorian()
    if (type(UnitExists) == "function" and UnitExists("npc")) or (type(UnitName) == "function" and UnitName("npc")) then
        return IsUnitPlayersTalorian("npc")
    end
    if (type(UnitExists) == "function" and UnitExists("target")) or (type(UnitName) == "function" and UnitName("target")) then
        return IsUnitPlayersTalorian("target")
    end
    return false
end

local function CanSetRaidMarks()
    if type(GetNumRaidMembers) == "function" and GetNumRaidMembers() > 0 then
        local isLead = type(IsRaidLeader) == "function" and IsRaidLeader()
        local isOff = type(IsRaidOfficer) == "function" and IsRaidOfficer()
        return isLead or isOff
    end
    return true
end

TalorianTP._markUnits = { "target", "mouseover", "focus", "npc", "pet", "targettarget", "focustarget" }

local function CheckAndMarkTalorian(allowNotice, onlyUnit)
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then return false end

    local markedAny = false
    if TalorianTP_DB.autoMarkDiamond ~= false and CanSetRaidMarks() then
        local units = onlyUnit and { onlyUnit } or TalorianTP._markUnits
        for _, u in ipairs(units) do
            if IsUnitPlayersTalorian(u) then
                if type(GetRaidTargetIndex) == "function" and type(SetRaidTarget) == "function" then
                    if GetRaidTargetIndex(u) ~= 3 then
                        SetRaidTarget(u, 3)
                    end
                    markedAny = true
                end
            end
        end
    end

    if (not onlyUnit or onlyUnit == "target") and IsTalorianTargetValid() then
        if allowNotice and not targetConfirmedNotified then
            targetConfirmedNotified = true
            ShowTalorianNotice(BuildActionNoticeText())
        end
        return true
    end
    return markedAny
end

local function ClearTalorianRaidMark()
    if not CanSetRaidMarks() then return false end
    if type(GetRaidTargetIndex) ~= "function" or type(SetRaidTarget) ~= "function" then return false end
    local cleared = false
    for _, u in ipairs(TalorianTP._markUnits or {}) do
        if IsUnitPlayersTalorian(u) and GetRaidTargetIndex(u) == 3 then
            SetRaidTarget(u, 0)
            cleared = true
        end
    end
    return cleared
end

function TalorianTP:SetAutoMarkDiamond(on, silent)
    TalorianTP_DB = TalorianTP_DB or {}
    local v = (on ~= false)
    TalorianTP_DB.autoMarkDiamond = v
    if v then
        CheckAndMarkTalorian(false)
    else
        ClearTalorianRaidMark()
    end
    if mainUI and mainUI.UpdateSettingsUI then
        mainUI:UpdateSettingsUI()
    end
    if not silent then
        TalorianTP.Print("Метка ромба над Талорианом: " .. (v and "|cff40ff40включена|r" or "|cffff8080выключена|r"))
    end
    return v
end

local SummonTalorianIfNeeded
local manualBufferUntil, manualBufferActive, pendingBuffUntil, pendingBuffReason, pendingNativeFx

local function CancelPendingBuff()
    pendingBuffUntil, pendingBuffReason, pendingNativeFx = nil, nil, nil
    if AP.Cancel then AP.Cancel("ttp_buf_autocast") end
end

function TalorianTP:SetBufferAutoCast(on, silent)
    TalorianTP_DB = TalorianTP_DB or {}
    local v = (on ~= false)
    TalorianTP_DB.bufferAutoCast = v
    if not v and pendingBuffReason == "mode" then CancelPendingBuff() end
    if mainUI and mainUI.UpdateSettingsUI then
        mainUI:UpdateSettingsUI()
    end
    if mainUI and mainUI.UpdateModeAutoBuffBtn then
        mainUI:UpdateModeAutoBuffBtn()
    end
    if not silent then
        TalorianTP.Print("Автобафф в режиме «Баффер»: " .. (v and "|cff40ff40включен|r" or "|cffff8080выключен (открывать меню выбора)|r"))
    end
    return v
end

local function SendTalBuffPacket()
    local sc = TalorianTP.serverCtrl
    if sc and type(sc.CastTalBuffNow) == "function" then
        return sc:CastTalBuffNow() ~= false
    end
    if AP and type(AP.SendPrimeMessage) == "function" then
        return AP.SendPrimeMessage("ACMSG_TALORIAN", "buff")
    end
    if type(SendServerMessage) == "function" then
        return pcall(SendServerMessage, "ACMSG_TALORIAN", "buff")
    end
    if type(SendAddonMessage) == "function" and type(UnitName) == "function" then
        local me = UnitName("player")
        if me and me ~= "" then
            return pcall(SendAddonMessage, "ACMSG_TALORIAN", "buff", "WHISPER", me)
        end
    end
    return false
end

local function FinishSummonBuff()
    if not pendingBuffUntil then return end
    local sc = TalorianTP.serverCtrl
    if not (TalorianTP_DB and TalorianTP_DB.enabled) or TalorianTP.IsCombatLocked()
        or (sc and sc.tal and sc.tal.loaded and (sc.tal.mask or 0) == 0) then
        CancelPendingBuff()
        return
    end
    if Now() > pendingBuffUntil then
        if not pendingNativeFx then TalorianTP.Print("Призыв Талориана не подтверждён. Бафф не запрошен.") end
        CancelPendingBuff()
    elseif IsTalorianSummoned() then
        -- Custom_Talorian sends "summoned" 2.3 s after the successful cast.
        -- Wait for that actual packet, not just the optional client event.
        local tal = sc and sc.tal
        if tal and tal.loaded and tal.auto and tal.pendingAuto == nil and AP.RecentCommand then
            local elapsed = Now() - lastSummonTime
            if AP:RecentCommand("ACMSG_TALORIAN", "summoned", elapsed) then
                CancelPendingBuff()
                TalorianTP._lastBufferAutoCastAt = Now()
                return
            end
            -- The same handler schedules fx first, then summoned 2 s later.
            -- A late cast must not race the fallback intended for older clients.
            pendingNativeFx = pendingNativeFx or AP:RecentCommand("ACMSG_TALORIAN", "fx", elapsed)
            if pendingNativeFx or elapsed < 3.4 then
                AP.After(0.2, FinishSummonBuff, "ttp_buf_autocast")
                return
            end
        end
        CancelPendingBuff()
        if SendTalBuffPacket() then TalorianTP._lastBufferAutoCastAt = Now() end
    else
        -- Only recheck local state. Never retry CallCompanion (it toggles).
        AP.After(0.35, FinishSummonBuff, "ttp_buf_autocast")
    end
end

function TalorianTP:TriggerBufferAutoCast(reason, skipSummon)
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then return false, "disabled" end
    if TalorianTP.IsCombatLocked() then
        if reason ~= "gossip" then
            TalorianTP.Print("|cffff8040Нельзя запросить бафф Талориана в бою.|r")
        end
        return false, "combat"
    end
    local sc = TalorianTP.serverCtrl
    if sc and sc.tal and sc.tal.loaded and (sc.tal.mask or 0) == 0 then
        if reason ~= "gossip" then
            TalorianTP.Print("|cffffd200У Талориана еще не выбраны баффы|r - отметьте их во вкладке «Спутники» или через Shift+клик по «Баффер».")
        end
        return false, "empty_mask"
    end
    local now = Now()
    if TalorianTP._lastBufferAutoCastAt and (now - TalorianTP._lastBufferAutoCastAt) < 1.2 then
        return true, "throttled"
    end
    if pendingBuffUntil then return true, "pending" end
    local isSumm, found = IsTalorianSummoned()
    if isSumm or reason == "gossip" then
        CancelPendingBuff()
        if not SendTalBuffPacket() then return false, "send_failed" end
        TalorianTP._lastBufferAutoCastAt = now
        if reason ~= "gossip" then
            ShowTalorianNotice("Талориан: |cff40ff40накладываю выбранные баффы!|r")
        end
        return true, "cast"
    end

    -- PreClick may already have started the secure summon for this click.
    local summoning = lastSummonTime > 0 and now - lastSummonTime < 1.2
    if not found or skipSummon or type(AP.After) ~= "function"
        or (not summoning and not SummonTalorianIfNeeded(false)) then
        TalorianTP.Print("Талориан недоступен. Бафф не запрошен.")
        return false, "summon_failed"
    end
    pendingBuffUntil = now + 4
    pendingBuffReason = reason
    ShowTalorianNotice("Ожидаю призыва Талориана для баффа...")
    AP.After(1.8, FinishSummonBuff, "ttp_buf_autocast")
    return true, "summon_cast"
end

SummonTalorianIfNeeded = function(isAuto)
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then return false end
    local isSummoned, foundInList, talIdx = IsTalorianSummoned()
    if isSummoned then
        CheckAndMarkTalorian(false)
        return true
    end
    if not foundInList or not talIdx then
        targetPollTimer = 0
        return false
    end

    local now = Now()
    local comp = TalorianTP._comp
    if isAuto then
        if comp.manualDismissed and comp.manualDismissed[2] then return false end
        if now > 0 and now < (comp.zoneGraceUntil or 0) then return false end
        if now > 0 and now < (comp.combatDeferUntil or 0) then return false end
        if now > 0 and now < (comp.errorBackoffUntil or 0) then return false end
        local retLoaded, _, _, _, _, resummon = TalorianTP.GetRetinueLiveState()
        if retLoaded and resummon == false then return false end
        if not retLoaded and TalorianTP.IsKladboshaSummoned and TalorianTP.IsKladboshaSummoned() then
            -- Multiple custom critters share 3.3.5a isCurrent: wait for ASMSG_PRIMERET before risking toggle-dismiss
            TalorianTP.ScheduleRetinueSync(0.45)
            return false
        end
        if now > 0 and (now - (lastSummonTime or 0)) < 6.0 then return false end
        if now > 0 and (now - (comp.lastAnyCallAt or 0)) < 2.0 then return false end
    else
        if comp.manualDismissed then comp.manualDismissed[2] = nil end
        comp.errorBackoffUntil = 0
        comp.errorStreak = 0
        if now > 0 and (now - (lastSummonTime or 0)) < 1.2 then return false end
    end

    if not TalorianTP.IsCompanionReadyToCall(talIdx, 91200) then
        return false
    end

    local ok, called = pcall(CallCompanion, "CRITTER", talIdx)
    if not ok or called == false then return false end
    lastSummonTime = now
    comp.lastAnyCallAt = now
    comp.lastCalledAt = now
    comp.lastCalledSpell = 91200
    TalorianTP.ScheduleRetinueSync(0.75, 2, true)
    -- Запускаем поллинг разметки после призыва (только разметка, без повторных CallCompanion)
    targetPollTimer = 4.0
    targetPollElapsed = 0
    return true
end

function TalorianTP.SummonKladboshaIfNeeded(isAuto)
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then return false end
    local isSummoned, foundInList, klIdx = TalorianTP.IsKladboshaSummoned()
    if isSummoned then
        return true
    end
    if not foundInList or not klIdx then
        return false
    end

    local now = Now()
    local comp = TalorianTP._comp
    if isAuto then
        if comp.manualDismissed and comp.manualDismissed[3] then return false end
        if TalorianTP_DB.autoSummonKladbosha == false then return false end
        local retLoaded, _, nearKl, _, knownKl, resummon = TalorianTP.GetRetinueLiveState()
        -- Кладбоша (92026) работает как переключатель: в авторежиме призываем только при подтверждённом ASMSG_PRIMERET (nearKl == false)
        if not retLoaded or not resummon or knownKl == false or nearKl then
            return false
        end
        if now > 0 and now < (comp.zoneGraceUntil or 0) then return false end
        if now > 0 and now < (comp.combatDeferUntil or 0) then return false end
        if now > 0 and now < (comp.errorBackoffUntil or 0) then return false end
        if now > 0 and (now - (comp.lastKlSummonAt or 0)) < 6.0 then return false end
        if now > 0 and (now - (comp.lastAnyCallAt or 0)) < 2.0 then return false end
    else
        if comp.manualDismissed then comp.manualDismissed[3] = nil end
        comp.errorBackoffUntil = 0
        comp.errorStreak = 0
        if now > 0 and (now - (comp.lastKlSummonAt or 0)) < 1.2 then return false end
    end

    if not TalorianTP.IsCompanionReadyToCall(klIdx, 92026) then
        return false
    end

    comp.lastKlSummonAt = now
    comp.lastAnyCallAt = now
    comp.lastCalledAt = now
    comp.lastCalledSpell = 92026
    pcall(CallCompanion, "CRITTER", klIdx)
    TalorianTP.ScheduleRetinueSync(0.75, 3, true)
    return true
end

function TalorianTP.ToggleRetinueCompanion(kind)
    local spellId, needle, normNeedle, label
    if kind == 2 then
        spellId, needle, normNeedle, label = 91200, "Талориан", "талориан", "Талориан"
    elseif kind == 3 then
        spellId, needle, normNeedle, label = 92026, "Кладбош", "кладбош", "Сборщик (Кладбоша)"
    else
        return false
    end
    local idx = TalorianTP.FindCritterCompanion(spellId, needle, normNeedle)
    if not idx then
        return false, label .. " не найден в списке спутников."
    end
    if not TalorianTP.IsCompanionReadyToCall(idx, spellId) then
        return false, label .. ": способность на КД или персонаж занят."
    end
    if type(CallCompanion) ~= "function" then
        return false, "API спутников недоступен."
    end
    local wasOut
    if kind == 2 then
        wasOut = IsTalorianSummoned()
    else
        wasOut = TalorianTP.IsKladboshaSummoned()
    end
    local ok = pcall(CallCompanion, "CRITTER", idx)
    if not ok then
        return false, label .. ": не удалось выполнить действие."
    end
    local now = Now()
    local comp = TalorianTP._comp
    comp.manualDismissed = comp.manualDismissed or {}
    comp.manualDismissed[kind] = wasOut and true or nil
    comp.errorBackoffUntil = 0
    comp.errorStreak = 0
    if kind == 2 then lastSummonTime = now else comp.lastKlSummonAt = now end
    comp.lastAnyCallAt = now
    comp.lastCalledAt = now
    comp.lastCalledSpell = spellId
    TalorianTP.ScheduleRetinueSync(0.65, kind, not wasOut)
    return true
end

local function BuildTalorianTargetLines()
    local _, _, _, customName = IsTalorianSummoned()
    local savedCustom = TalorianTP_DB and TalorianTP_DB.customTalorianName or nil
    local tgtLines = "/targetexact [nocombat] Талориан"
    if customName and customName ~= "" and customName ~= "Талориан" then
        tgtLines = "/targetexact [nocombat] " .. customName .. "\n" .. tgtLines
    end
    if savedCustom and savedCustom ~= "" and savedCustom ~= "Талориан" and savedCustom ~= customName then
        tgtLines = "/targetexact [nocombat] " .. savedCustom .. "\n" .. tgtLines
    end
    return tgtLines
end

local function BuildTalorianSecureMacro(summonOnlyIfNeeded)
    local isSum = IsTalorianSummoned()
    local castName = (type(GetSpellInfo) == "function" and GetSpellInfo(91200)) or "Призыв Талориана"
    local tgtLines = BuildTalorianTargetLines()
    if summonOnlyIfNeeded and isSum then
        return tgtLines .. "\n/run if CheckAndMarkTalorian then CheckAndMarkTalorian() end"
    end
    return "/cleartarget [nocombat]\n" .. tgtLines .. "\n/cast [nocombat,nomounted,noflying,nostealth,noexists] " .. castName .. "\n" .. tgtLines .. "\n/run if CheckAndMarkTalorian then CheckAndMarkTalorian() end"
end

local function EnsureSecureExecButton()
    if TalorianTP.IsCombatLocked() then return _G["TalorianSecureExecBtn"] end
    local btn = _G["TalorianSecureExecBtn"]
    if not btn then
        btn = CreateFrame("Button", "TalorianSecureExecBtn", UIParent, "SecureActionButtonTemplate")
        btn:SetScript("PreClick", function(self)
            if type(_G.TalorianTP_UpdateSecureMacro) == "function" then
                _G.TalorianTP_UpdateSecureMacro(self)
            end
        end)
    end
    btn:SetAttribute("type", "macro")
    local en = TalorianTP_DB and TalorianTP_DB.enabled
    btn:SetAttribute("macrotext", en and BuildTalorianSecureMacro(true) or "")
    return btn
end

local function RefreshTalorianOverrideBinding()
    if TalorianTP.IsCombatLocked() then return end
    if type(GetBindingKey) ~= "function" or type(SetOverrideBindingClick) ~= "function" or type(ClearOverrideBindings) ~= "function" then
        return
    end
    local btn = EnsureSecureExecButton()
    if not btn then return end
    ClearOverrideBindings(btn)
    if TalorianTP_DB and TalorianTP_DB.enabled then
        local k1, k2 = GetBindingKey("TALORIAN_TP_CURRENT")
        if k1 then SetOverrideBindingClick(btn, true, k1, "TalorianSecureExecBtn", "LeftButton") end
        if k2 then SetOverrideBindingClick(btn, true, k2, "TalorianSecureExecBtn", "LeftButton") end
    end
end

local function UpdateSecureBtnMacro(btn)
    if not btn or TalorianTP.IsCombatLocked() then return end
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then
        btn:SetAttribute("macrotext", "")
        return
    end
    local isSum, foundInList, talIdx = IsTalorianSummoned()
    local now = Now()
    local recentlyCalled = (now > 0 and (now - (lastSummonTime or 0)) < 1.2)
    if isSum or not foundInList or not talIdx or recentlyCalled or not TalorianTP.IsCompanionReadyToCall(talIdx, 91200) then
        btn:SetAttribute("macrotext", BuildTalorianTargetLines() .. "\n/run if CheckAndMarkTalorian then CheckAndMarkTalorian() end")
    else
        lastSummonTime = now
        if TalorianTP._comp then
            if TalorianTP._comp.manualDismissed then TalorianTP._comp.manualDismissed[2] = nil end
            TalorianTP._comp.lastCalledAt = now
            TalorianTP._comp.lastCalledSpell = 91200
            TalorianTP._comp.lastAnyCallAt = now
        end
        TalorianTP.ScheduleRetinueSync(0.75, 2, true)
        targetPollTimer = 4.0
        targetPollElapsed = 0
        btn:SetAttribute("macrotext", BuildTalorianSecureMacro(false))
    end
end

local function UpdateAllSecureButtonsMacro()
    if TalorianTP.IsCombatLocked() then return end
    EnsureSecureExecButton()
    RefreshTalorianOverrideBinding()
    if not mainUI then return end
    local en = TalorianTP_DB and TalorianTP_DB.enabled
    local mText = en and BuildTalorianSecureMacro(true) or ""
    if mainUI.modeBtns then
        for _, b in ipairs(mainUI.modeBtns) do b:SetAttribute("macrotext", mText) end
    end
    if mainUI.quickRaidBtns then
        for _, b in ipairs(mainUI.quickRaidBtns) do b:SetAttribute("macrotext", mText) end
    end
    if mainUI.destButtons then
        for _, b in ipairs(mainUI.destButtons) do b:SetAttribute("macrotext", mText) end
    end
end

_G.TalorianTP_SummonIfNeeded = SummonTalorianIfNeeded
_G.SummonTalorianIfNeeded = SummonTalorianIfNeeded
_G.CheckAndMarkTalorian = CheckAndMarkTalorian
_G.TalorianTP_CheckAndMark = CheckAndMarkTalorian
_G.TalorianTP_EnsureSecureExecButton = EnsureSecureExecButton
_G.TalorianTP_UpdateSecureMacro = UpdateSecureBtnMacro

---------------------------------------------------------------------------
-- Управление макросами персонажа (/macro)
---------------------------------------------------------------------------
local MAX_ACCOUNT_MACROS = _G.MAX_ACCOUNT_MACROS or 36
local MAX_CHARACTER_MACROS = _G.MAX_CHARACTER_MACROS or 18

local Utf8SubBytes = AP.Utf8SubBytes
local Utf8CropChars = AP.Utf8CropChars

local function ResolveMacroIconIndex(icon)
    if type(icon) == "number" and icon >= 1 then
        return math.floor(icon)
    end
    local total = (type(GetNumMacroIcons) == "function") and (GetNumMacroIcons() or 0) or 0
    if type(icon) == "string" and icon ~= "" and total > 0 and type(GetMacroIconInfo) == "function" then
        local target = icon:lower():gsub(".*\\", ""):gsub(".*/", ""):gsub("%.blp$", "")
        for i = 1, total do
            local tex = GetMacroIconInfo(i)
            if type(tex) == "string" then
                local clean = tex:lower():gsub(".*\\", ""):gsub(".*/", ""):gsub("%.blp$", "")
                if clean == target then
                    return i
                end
            end
        end
    end
    return 1
end

local function GetDestMacroTag(destName)
    local d = destName and FindDestByName and FindDestByName(destName) or nil
    if d and d.short and d.short ~= "" then
        local tag = "T_" .. tostring(d.short):gsub("%s+", "")
        return Utf8SubBytes(tag, 16)
    end
    local s = TalorianTP_Norm(destName):gsub("%s+", "")
    s = Utf8SubBytes(s, 12)
    return "T_" .. s
end

local function GetCharMacroIndex(macroName)
    local numAccount, numChar = GetNumMacros()
    local base = _G.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 36
    for i = (base + 1), (base + (numChar or 0)) do
        local name = GetMacroInfo(i)
        if name == macroName then return i end
    end
    for i = 1, (numAccount or 0) do
        local name = GetMacroInfo(i)
        if name == macroName then return i end
    end
    return nil
end

local function CreateOrUpdateCharMacro(name, icon, body)
    if TalorianTP.IsCombatLocked() then
        TalorianTP.Print("|cffff4444Невозможно изменять макросы в бою!|r")
        return nil
    end
    if type(CreateMacro) ~= "function" then
        TalorianTP.Print("|cffff4444API макросов недоступно.|r")
        return nil
    end

    name = Utf8SubBytes(tostring(name or "Talorian"), 16)
    body = Utf8SubBytes(tostring(body or ""), 255)
    local iconIdx = ResolveMacroIconIndex(icon)

    local idx = GetCharMacroIndex(name)
    if idx then
        local ok, res = pcall(EditMacro, idx, name, iconIdx, body)
        if not ok then
            ok, res = pcall(EditMacro, idx, name, 1, body)
        end
        if ok then
            if MacroFrame and MacroFrame:IsVisible() and type(MacroFrame_Update) == "function" then
                pcall(MacroFrame_Update)
            end
            return res or idx
        end
        TalorianTP.Print("|cffff4444Ошибка обновления макроса: " .. tostring(res) .. "|r")
        return nil
    else
        local numAccount, numChar = GetNumMacros()
        local maxAcc = _G.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 36
        local maxChar = _G.MAX_CHARACTER_MACROS or MAX_CHARACTER_MACROS or 18
        local perChar = 1
        if (numChar or 0) >= maxChar then
            if (numAccount or 0) < maxAcc then
                perChar = nil
                TalorianTP.Chat(string.format("%s|cffffd200Личные слоты (%d/%d) заполнены - сохраняю %s в Общие макросы.|r", ADDON_PREFIX, numChar or 0, maxChar, name))
            else
                TalorianTP.Chat(string.format("%s|cffff4444Все слоты макросов заняты (Персонаж: %d/%d, Общие: %d/%d)!|r", ADDON_PREFIX, numChar or 0, maxChar, numAccount or 0, maxAcc))
                return nil
            end
        end
        local ok, newIdx = pcall(CreateMacro, name, iconIdx, body, perChar)
        if not ok or not newIdx then
            ok, newIdx = pcall(CreateMacro, name, 1, body, perChar)
        end
        if ok and newIdx then
            if MacroFrame and MacroFrame:IsVisible() and type(MacroFrame_Update) == "function" then
                pcall(MacroFrame_Update)
            end
            return newIdx
        end
        TalorianTP.Print("|cffff4444Не удалось создать макрос (" .. tostring(newIdx) .. "). Проверьте /macro.|r")
        return nil
    end
end

local function DeleteCharMacro(name)
    if TalorianTP.IsCombatLocked() then
        TalorianTP.Print("|cffff4444Невозможно удалять макросы в бою!|r")
        return false
    end
    local idx = GetCharMacroIndex(name)
    if idx then
        DeleteMacro(idx)
        if MacroFrame and MacroFrame:IsVisible() and type(MacroFrame_Update) == "function" then
            pcall(MacroFrame_Update)
        end
        return true
    end
    return false
end

local function BuildCharMacroBody(luaCall)
    local castName = (type(GetSpellInfo) == "function" and GetSpellInfo(91200)) or "Призыв Талориана"
    local tgtLines = BuildTalorianTargetLines()
    local body = "#showtooltip\n/cleartarget [nocombat]\n" .. tgtLines .. "\n/cast [nocombat,nomounted,noflying,nostealth,noexists] " .. castName .. "\n" .. tgtLines .. "\n/run " .. luaCall
    if #body > 255 then
        local _, _, _, customName = IsTalorianSummoned()
        local savedCustom = TalorianTP_DB and TalorianTP_DB.customTalorianName or nil
        local prefName = (savedCustom and savedCustom ~= "" and savedCustom ~= "Талориан") and savedCustom
            or ((customName and customName ~= "" and customName ~= "Талориан") and customName or nil)
        if prefName then
            local shortTgt = "/tar [nocombat] " .. prefName
            body = "#showtooltip\n/cleartarget [nocombat]\n" .. shortTgt .. "\n/cast [nocombat,nomounted,noexists] " .. castName .. "\n" .. shortTgt .. "\n/run " .. luaCall
        end
        if #body > 255 then
            body = "#showtooltip\n/cleartarget [nocombat]\n/targetexact [nocombat] Талориан\n/cast [nocombat,nomounted,noexists] " .. castName .. "\n/targetexact [nocombat] Талориан\n/run " .. luaCall
        end
        if #body > 255 then
            body = "#showtooltip\n/cleartarget\n/targetexact Талориан\n/cast [nocombat,noexists] " .. castName .. "\n/targetexact Талориан\n/run " .. luaCall
        end
    end
    return body
end

function TalorianTP_ToggleMacroForDest(destName)
    destName = destName or (TalorianTP_DB and TalorianTP_DB.targetRaid) or "Цитадель Ледяной Короны"
    local tag = GetDestMacroTag(destName)
    local idx = GetCharMacroIndex(tag)
    if idx then
        if DeleteCharMacro(tag) then
            TalorianTP.Print("Макрос |cffffffff" .. tag .. "|r удален из вкладки персонажа.")
        end
    else
        local body = BuildCharMacroBody("TalorianTP_SetAndGo(\"" .. destName .. "\")")
        local dest = FindDestByName(destName)
        local iconRef = (dest and dest.icon) or "INV_Misc_QuestionMark"
        local created = CreateOrUpdateCharMacro(tag, iconRef, body)
        if created then
            TalorianTP.Print("Макрос |cffffd200" .. tag .. "|r (" .. destName .. ") создан в /macro.")
        end
    end
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
    if mainUI and mainUI.UpdateHeaderTarget then mainUI:UpdateHeaderTarget() end
end

function TalorianTP_CreateMacro_TopRaids()
    local topRaids = {
        { name = "Цитадель Ледяной Короны", tag = "T_ЦЛК",  icon = "Achievement_Boss_LichKing" },
        { name = "Испытание крестоносца",   tag = "T_ИК",   icon = "Achievement_Reputation_ArgentCrusader" },
        { name = "Рубиновое святилище",     tag = "T_РС",   icon = "Spell_Shadow_Twilight" },
        { name = "Наксрамас",               tag = "T_Накс", icon = "Achievement_Dungeon_Naxxramas_Normal" },
    }
    local count = 0
    for _, r in ipairs(topRaids) do
        local body = BuildCharMacroBody("TalorianTP_SetAndGo(\"" .. r.name .. "\")")
        if CreateOrUpdateCharMacro(r.tag, r.icon, body) then
            count = count + 1
        end
    end
    TalorianTP.Print("Создано " .. count .. "/4 топ-рейд макросов персонажа (ЦЛК, ИК, РС, Накс).")
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
end

function TalorianTP_Delete_TopRaids()
    local tags = { "T_ЦЛК", "T_ИК", "T_РС", "T_Накс" }
    local count = 0
    for _, tag in ipairs(tags) do
        if DeleteCharMacro(tag) then count = count + 1 end
    end
    TalorianTP.Print("Удалено " .. count .. " топ-рейд макросов персонажа.")
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
end

function TalorianTP_CreateMacro_Buffer()
    local body = BuildCharMacroBody("TalorianTP_SetModeAndGo(\"buffer\")")
    if CreateOrUpdateCharMacro("T_Баффер", "Spell_Holy_GreaterBlessingofKings", body) then
        TalorianTP.Print("Макрос Баффера (|cffffd200T_Баффер|r) создан в макросах персонажа.")
    end
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
end

function TalorianTP_DeleteAllTalorianMacros()
    if TalorianTP.IsCombatLocked() then
        TalorianTP.Print("|cffff4444Невозможно удалять макросы в бою!|r")
        return 0
    end
    local numAccount, numChar = GetNumMacros()
    local maxAcc = _G.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 36
    local count = 0
    local function deleteRange(fromIdx, toIdx)
        for i = fromIdx, toIdx, -1 do
            local name, _, body = GetMacroInfo(i)
            if name and name:find("^T_") and (body == nil or (type(body) == "string" and (body:find("TalorianTP_", 1, true) or body:find("Талориан", 1, true)))) then
                DeleteMacro(i)
                count = count + 1
            end
        end
    end
    deleteRange(maxAcc + (numChar or 0), maxAcc + 1)
    deleteRange(numAccount or 0, 1)
    if MacroFrame and MacroFrame:IsVisible() and type(MacroFrame_Update) == "function" then
        pcall(MacroFrame_Update)
    end
    TalorianTP.Print("Удалено " .. count .. " макросов TalorianTP.")
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
    return count
end

---------------------------------------------------------------------------
-- Навигация и переключение режимов
---------------------------------------------------------------------------
local function NotifyAndStartTargetPoll()
    SummonTalorianIfNeeded()

    noticeShownCount = 0
    targetConfirmedNotified = false
    local noticeMsg = BuildActionNoticeText()
    ShowTalorianNotice(noticeMsg)
    TalorianTP.Chat(noticeMsg)

    -- Если Талориан уже выбран, сразу метим без лишнего дубля оповещения
    if CheckAndMarkTalorian(false) then
        targetConfirmedNotified = true
        targetPollTimer = 0
        return
    end

    -- Запуск активного опроса появления цели (каждые 0.1 сек до 3.5 сек, максимум 2 оповещения)
    targetPollTimer = 3.5
    targetPollElapsed = 0
end

function TalorianTP:ToggleEnabled()
    TalorianTP_DB = TalorianTP_DB or {}
    ClearTeleportIntent()
    TalorianTP_DB.enabled = not TalorianTP_DB.enabled
    if not TalorianTP_DB.enabled then
        CancelPendingBuff()
        manualBufferUntil, manualBufferActive = nil, nil
        targetPollTimer = 0
        local comp = TalorianTP._comp
        comp.zoneFollowupSyncAt, comp.wasMounted = 0, nil
        if not comp.retManual and not comp.retExpectedKind then
            NS.ClearRetinueRequest()
            eventFrame:Hide()
        end
    else
        eventFrame:Show()
        SummonTalorianIfNeeded()
        targetPollTimer = 4.0
        targetPollElapsed = 0
    end
    UpdateAllSecureButtonsMacro()
    EnsureSecureExecButton()
    if mainUI then
        if mainUI.UpdateStatusButton then mainUI:UpdateStatusButton() end
        if mainUI.UpdateStatusNote then mainUI:UpdateStatusNote() end
        if mainUI.RefreshButtons then mainUI:RefreshButtons() end
    end
    local mb = TalorianTP._minimapBtn or rawget(_G, "TalorianMinimapButton")
    if mb and mb.UpdateVisualState then mb:UpdateVisualState() end
    if TalorianTP._RefreshPrimeHub then TalorianTP._RefreshPrimeHub() end
    local st = TalorianTP_DB.enabled and "|cff00ff88включен|r" or "|cffff4444выключен|r"
    TalorianTP.Print("Аддон " .. st)
end

function TalorianTP_SetTarget(destName)
    -- Проверка на null / пустую строку
    if not destName or destName == "" then return end

    ClearTeleportIntent()
    TalorianTP_DB.targetRaid = destName
    TalorianTP_DB.mode = "teleport"
    manualBufferUntil, manualBufferActive = nil, nil
    CancelPendingBuff()
    if mainUI and mainUI.UpdateModeHighlight then
        mainUI:UpdateModeHighlight()
    elseif mainUI and mainUI.UpdateHeaderTarget then
        mainUI:UpdateHeaderTarget()
    end
    if mainUI and mainUI.RefreshButtons then
        mainUI:RefreshButtons(true)
    end
    if TalorianTP._RefreshPrimeHub then TalorianTP._RefreshPrimeHub() end

    -- Если аддон отключен, не призываем, не берем в таргет и не ставим метку
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then
        targetPollTimer = 0
        UpdateAllSecureButtonsMacro()
        if _G["TalorianSecureExecBtn"] and not TalorianTP.IsCombatLocked() then
            _G["TalorianSecureExecBtn"]:SetAttribute("macrotext", "")
        end
        return
    end

    if TalorianTP_DB.autoTeleport ~= true then
        intentTarget, intentUntil = destName, Now() + TP_INTENT_SEC
    end
    NotifyAndStartTargetPoll()
end

function TalorianTP_SetMode(modeId)
    if not modeId or modeId == "" then return end
    manualBufferUntil, manualBufferActive = nil, nil
    if modeId ~= "buffer" then CancelPendingBuff() end
    ClearTeleportIntent()
    TalorianTP_DB.mode = modeId
    if mainUI and mainUI.UpdateModeHighlight then
        mainUI:UpdateModeHighlight()
    end
    if TalorianTP._RefreshPrimeHub then TalorianTP._RefreshPrimeHub() end

    if not (TalorianTP_DB and TalorianTP_DB.enabled) then
        targetPollTimer = 0
        return
    end

    local shiftHeld = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) and true or false
    if modeId == "buffer" and shiftHeld then
        CancelPendingBuff()
        manualBufferUntil = Now() + 10
    elseif modeId == "buffer" and TalorianTP_DB.bufferAutoCast ~= false then
        local ok, why = TalorianTP:TriggerBufferAutoCast("mode")
        if ok then
            CheckAndMarkTalorian(false)
            return
        elseif why ~= "empty_mask" then
            return
        end
    end

    NotifyAndStartTargetPoll()
end

function TalorianTP_SetAndGo(destName)
    TalorianTP_SetTarget(destName)
    CheckAndMarkTalorian()
end

function TalorianTP_SetModeAndGo(modeId)
    TalorianTP_SetMode(modeId)
    CheckAndMarkTalorian()
end

function TalorianTP_SetRaidDiff(diffId)
    TalorianTP_DB.raidDiff = diffId
    if mainUI and mainUI.UpdateDiffHighlight then mainUI:UpdateDiffHighlight() end
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
end

function TalorianTP_SetDungeonDiff(diffId)
    TalorianTP_DB.dungeonDiff = diffId
    if mainUI and mainUI.UpdateDiffHighlight then mainUI:UpdateDiffHighlight() end
    if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
end

do
    local resetPrompt, lastResetAt
    -- The all-lockouts chat command does not use the selective reset discount.
    -- Count every visible save for the estimate, including map 650.
    local function ResetSnapshot()
        if type(GetNumSavedInstances) ~= "function" or type(GetSavedInstanceInfo) ~= "function" then return end
        local n = GetNumSavedInstances()
        if type(n) ~= "number" or n <= 0 then return end
        local rows = {}
        for i = 1, n do
            local name, id, _, diff, locked, extended = GetSavedInstanceInfo(i)
            if not name or not id or not diff then return end
            rows[i] = table.concat({name, id, diff, locked and 1 or 0, extended and 1 or 0}, "\t")
        end
        table.sort(rows)
        return table.concat(rows, "\n"), n
    end

    function TalorianTP_ResetAllCD()
        local now = Now()
        if (lastResetAt and now - lastResetAt < 1) or (resetPrompt and now < resetPrompt.deadline) then return false end
        if TalorianTP.IsInCombat() or not (StaticPopupDialogs and StaticPopup_Show) then
            TalorianTP.Print("Сброс КД доступен вне боя с подтверждением.")
            return false
        end
        local key, n = ResetSnapshot()
        if not key then
            TalorianTP.Print("Нет списка сохранений. Проверьте КД в окне /resetcd.")
            return false
        end
        local prompt = {deadline = now + 20}
        resetPrompt = prompt
        local function cancel()
            if resetPrompt == prompt then resetPrompt = nil end
        end
        StaticPopupDialogs.TALORIANTP_RESET_ALL = {
            text = string.format("Сбросить все КД за золото?\nСохранений - %d. Оценка по списку - до %d зол. (100 за платное КД). Итог определит сервер.\n«Испытание чемпиона» может стоить золото даже при цене 0. Скидка Пепе для этой команды не подтверждена.", n, n * 100),
            button1 = "Сбросить все", button2 = CANCEL or "Отмена", timeout = 20, hideOnEscape = 1,
            OnCancel = cancel,
            OnAccept = function()
                if resetPrompt ~= prompt then return end
                cancel()
                if Now() >= prompt.deadline or TalorianTP.IsInCombat() or ResetSnapshot() ~= key then
                    TalorianTP.Print("Сброс отменён. Проверьте список КД и подтвердите заново.")
                    return
                end
                local ok, sent = pcall(SendChatMessage, ".in un all", "SAY")
                if not ok or sent == false then
                    TalorianTP.Print("Не удалось отправить запрос сброса КД.")
                    return
                end
                lastResetAt = Now()
                TalorianTP.Print("Запрос сброса всех КД отправлен (.in un all).")
            end,
        }
        if not StaticPopup_Show("TALORIANTP_RESET_ALL") then cancel(); return false end
        return true
    end
end

---------------------------------------------------------------------------
-- Сопоставление целей и Gossip навигация
---------------------------------------------------------------------------
local function IsMatch(optText, targetName, aliases)
    local oNorm = TalorianTP_Norm(optText)
    local tNorm = TalorianTP_Norm(targetName)
    if oNorm == "" or tNorm == "" then return false end
    if oNorm == tNorm then return true end
    -- A macro can pass a short destination directly, without its canonical name.
    if Utf8LenAndGenitiveStem(tNorm) <= 2 then return false end
    if tNorm == "стратхольм" and oNorm:find("очищен", 1, true) then return false end

    if aliases then
        for _, al in ipairs(aliases) do
            local aNorm = TalorianTP_Norm(al)
            if aNorm ~= "" then
                if not (aNorm == "око" and oNorm:find("вечност")) then
                    if oNorm == aNorm then return true end
                    -- Two-letter aliases such as "ЗА" and "КД" also occur in service options.
                    -- Accept them as whole destinations only, never as words within a price.
                    if Utf8LenAndGenitiveStem(aNorm) > 2 and (" " .. oNorm .. " "):find(" " .. aNorm .. " ", 1, true) then
                        return true
                    end
                end
            end
        end
    end

    if (targetName == "VIP ZONA" or tNorm:find("vip")) and (oNorm:find("vip") or oNorm:find("вип") or oNorm:find("prime")) then
        return true
    end

    local allTokensFound = true
    local tokenCount = 0
    for tok in tNorm:gmatch("%S+") do
        if #tok >= 3 then
            tokenCount = tokenCount + 1
            if not oNorm:find(tok, 1, true) then
                allTokensFound = false
                break
            end
        end
    end
    if allTokensFound and tokenCount > 0 then
        if tokenCount == 1 and tNorm == "око" and oNorm:find("вечност") then return false end
        if tNorm:find("храм") and not oNorm:find("храм") then return false end
        if tNorm:find("руин") and not oNorm:find("руин") then return false end
        if tNorm:find("вершин") and not oNorm:find("вершин") then return false end
        if tNorm:find("крепост") and not oNorm:find("крепост") then return false end
        return true
    end

    return false
end

function TalorianTP.MatchDestination(text, target, info)
    info = info or FindDestByName(target)
    return IsMatch(text, target, info and info.aliases)
end

local function ProcessGossip()
    if not (TalorianTP_DB and TalorianTP_DB.enabled) then return end
    local mode = TalorianTP_DB.mode or "teleport"
    if mode == "teleport" and not TalorianTP.TeleportArmed() then return end
    if not IsGossipForPlayersTalorian() then return end
    local count = select("#", GetGossipOptions())
    if count == 0 then return end

    TalorianTP_DB.gossipLog = TalorianTP_DB.gossipLog or {}
    local currentLog = { time = (type(date) == "function") and date("%H:%M:%S") or "", options = {} }
    local menuSigParts = {}
    for i = 1, count, 2 do
        local text = select(i, GetGossipOptions())
        local tStr = text or ""
        table.insert(currentLog.options, tStr)
        menuSigParts[#menuSigParts + 1] = tStr
    end
    table.insert(TalorianTP_DB.gossipLog, currentLog)
    if #TalorianTP_DB.gossipLog > 20 then
        table.remove(TalorianTP_DB.gossipLog, 1)
    end

    local nowG = Now()
    if (nowG - (TalorianTP._gossipLastAt or 0)) > 3.0 then
        TalorianTP._gossipHops = 0
        TalorianTP._gossipSeen = {}
    end
    TalorianTP._gossipLastAt = nowG
    local menuSig = table.concat(menuSigParts, "|")
    TalorianTP._gossipSeen = TalorianTP._gossipSeen or {}
    TalorianTP._gossipHops = (TalorianTP._gossipHops or 0) + 1
    if TalorianTP._gossipHops > 7 or TalorianTP._gossipSeen[menuSig] then
        return
    end
    TalorianTP._gossipSeen[menuSig] = true

    if mode == "buffer" then
        if manualBufferActive then return end -- leave subsequent picker pages to the player
        local shiftHeld = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) and true or false
        local manual = shiftHeld or (manualBufferUntil and nowG <= manualBufferUntil)
        manualBufferUntil = nil
        if manual then CancelPendingBuff() end
        if TalorianTP_DB.bufferAutoCast ~= false and not manual then
            local ok, why = TalorianTP:TriggerBufferAutoCast("gossip")
            if ok then
                if type(CloseGossip) == "function" then
                    pcall(CloseGossip)
                end
                return
            elseif why == "empty_mask" then
                TalorianTP.Print("|cffffd200У Талориана еще не выбраны баффы|r - открываю меню выбора.")
            end
        end
        for i = 1, count, 2 do
            local text = select(i, GetGossipOptions())
            local n = TalorianTP_Norm(text)
            if n:find("баф") then
                manualBufferActive = manual
                SelectGossipOption((i + 1) / 2)
                return
            end
        end
        return
    elseif mode == "bank" then
        for i = 1, count, 2 do
            local text = select(i, GetGossipOptions())
            local n = TalorianTP_Norm(text)
            if n:find("банк") then SelectGossipOption((i + 1) / 2); return end
        end
        return
    elseif mode == "shop" then
        for i = 1, count, 2 do
            local text = select(i, GetGossipOptions())
            local n = TalorianTP_Norm(text)
            if n:find("магаз") or n:find("торг") or n:find("ремонт") then SelectGossipOption((i + 1) / 2); return end
        end
        return
    elseif mode == "auction" then
        for i = 1, count, 2 do
            local text = select(i, GetGossipOptions())
            local n = TalorianTP_Norm(text)
            if n:find("аукцион") then SelectGossipOption((i + 1) / 2); return end
        end
        return
    end

    -- TELEPORT
    if mode ~= "teleport" then return end
    local targetDest = TalorianTP_DB.targetRaid or "Цитадель Ледяной Короны"
    local activeTab = TalorianTP_DB.activeTab or 1
    local dungeonEra = TalorianTP_DB.dungeonEra or "WotLK"

    local destInfo = FindDestByName(targetDest)
    local exp = destInfo and destInfo.exp or (activeTab == 1 and "WotLK" or dungeonEra)
    local isRaid = destInfo and destInfo.isRaid
    if isRaid == nil then isRaid = (activeTab == 1) end
    local isCapital = (destInfo ~= nil and not destInfo.isRaid and not destInfo.achieve) or (destInfo == nil and activeTab == 3)

    -- ШАГ 1: Прямое совпадение в текущем меню
    for i = 1, count, 2 do
        local text = select(i, GetGossipOptions())
        if text and TalorianTP.MatchDestination(text, targetDest, destInfo) then
            -- A gossip confirmation carries no reliable NPC + route + price identity.
            -- Consume only the destination, before any synchronous GOSSIP_SHOW.
            ClearTeleportIntent()
            SelectGossipOption((i + 1) / 2)
            return
        end
    end

    -- ШАГ 2: Категории по эрам и типам
    if not isCapital then
        if not isRaid then
            for i = 1, count, 2 do
                local text = select(i, GetGossipOptions())
                local n = TalorianTP_Norm(text)
                if exp == "WotLK" then
                    if n:find("лич") or ((n:find("подземел") or n:find("инст")) and (n:find("лк") or n:find("нордскол") or n:find("wotlk"))) then
                        SelectGossipOption((i + 1) / 2); return
                    end
                elseif exp == "TBC" then
                    if n:find("burning") or n:find("crusade") or ((n:find("подземел") or n:find("инст")) and (n:find("tbc") or n:find("бк") or n:find("запредел"))) then
                        SelectGossipOption((i + 1) / 2); return
                    end
                elseif exp == "Classic" then
                    if n:find("классическ") or ((n:find("подземел") or n:find("инст")) and (n:find("classic") or n:find("ванил") or n:find("азерот"))) then
                        SelectGossipOption((i + 1) / 2); return
                    end
                end
            end
        else
            for i = 1, count, 2 do
                local text = select(i, GetGossipOptions())
                local n = TalorianTP_Norm(text)
                if n:find("рейдов") or n:find("рейд") then
                    SelectGossipOption((i + 1) / 2); return
                end
            end
        end
    end

    -- ШАГ 3: Пагинация (Далее...)
    for i = 1, count, 2 do
        local text = select(i, GetGossipOptions())
        local n = TalorianTP_Norm(text)
        if n:find("далее") or n:find("след") or n:find(">>") or n:find("вперед") or n:find("next") then
            SelectGossipOption((i + 1) / 2); return
        end
    end

    -- ШАГ 4: Корневое "Телепорт Меню"
    for i = 1, count, 2 do
        local text = select(i, GetGossipOptions())
        local n = TalorianTP_Norm(text)
        if n:find("телепорт") or n:find("тп") then
            SelectGossipOption((i + 1) / 2); return
        end
    end

    -- ШАГ 5: Возврат назад (в т.ч. для столиц из подменю)
    for i = 1, count, 2 do
        local text = select(i, GetGossipOptions())
        local n = TalorianTP_Norm(text)
        if n:find("назад") or n:find("back") then
            SelectGossipOption((i + 1) / 2); return
        end
    end
end

---------------------------------------------------------------------------
-- Тултип для карточек
---------------------------------------------------------------------------
local FormatStatValue = AP.FormatStatValue

local ownedState = { cache = {}, dirty = true, lastTs = 0 }

local function InvalidateOwnedZoneCache()
    ownedState.dirty = true
    TalorianTP._ownedRev = (TalorianTP._ownedRev or 0) + 1
end

local function GetZoneOwnedReadyItems(zoneId)
    if not zoneId then return nil end
    local ap = rawget(_G, "AttuneParser")
    if not ap or type(ap.GetOwnedUpgradeCandidates) ~= "function" then return nil end
    local now = GetTime and GetTime() or 0
    if ownedState.dirty and (now - ownedState.lastTs) >= 1.2 then
        ownedState.dirty = false
        ownedState.lastTs = now
        ownedState.cache = {}
        local topMap = (ap.Data and ap.Data.TopMap) or {}
        local cands = ap:GetOwnedUpgradeCandidates()
        for _, it in ipairs(cands) do
            local isMk = (ap.IsMorKelItem and ap:IsMorKelItem(it.itemId)) or (ap.MORKEL_ITEMS and ap.MORKEL_ITEMS[it.itemId])
            if not isMk then
                local seenZ = {}
                if it.primaryZone and it.primaryZone > 0 then
                    seenZ[topMap[it.primaryZone] or it.primaryZone] = true
                end
                if ap.GetItemSources then
                    local sm = ap:GetItemSources(it.itemId)
                    for _, sc in ipairs((sm and sm.list) or {}) do
                        if sc.zoneId and sc.zoneId > 0 then
                            seenZ[topMap[sc.zoneId] or sc.zoneId] = true
                        end
                    end
                end
                for zid in pairs(seenZ) do
                    ownedState.cache[zid] = ownedState.cache[zid] or {}
                    table.insert(ownedState.cache[zid], it)
                end
            end
        end
    end
    local topId = (ap.Data and ap.Data.TopMap and ap.Data.TopMap[zoneId]) or zoneId
    return ownedState.cache[topId]
end

local function ShowDestTooltip(btn)
    local data = btn and btn.destData
    if not data then return end

    hoveredCardBtn = btn
    if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
    local scrRight = (UIParent and UIParent.GetRight and UIParent:GetRight()) or 1024
    local bRight = (btn.GetRight and btn:GetRight())
    if bRight and (scrRight - bRight) < 280 then
        GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
    else
        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    end
    GameTooltip:ClearLines()
    GameTooltip:AddLine(data.name, 1, 1, 1)

    local ap = rawget(_G, "AttuneParser")
    local curDiff = data.isRaid and (TalorianTP_DB and TalorianTP_DB.raidDiff or 1) or (TalorianTP_DB and TalorianTP_DB.dungeonDiff or 1)
    local za = nil

    if ap and ap.GetZoneAnalysis and data.attune then
        if ap.ScheduleTooltipRead then
            ap:ScheduleTooltipRead(GameTooltip, "zone", data.attune)
        elseif ap.RequestZoneSync then
            ap:RequestZoneSync(data.attune)
        end
        za = TalorianTP.GetZoneAnalysisCached(data, curDiff, ap, nil, true)
    end

    local expCol = "|cff94a3b8" .. (data.exp or "") .. "|r"
    local kindLabel = data.subText or data.exp or ""
    if data.isRaid then
        if za and za.isSingleDiff then
            kindLabel = expCol .. " |cff475569-|r Рейд |cff64748b(единый режим)|r"
        elseif za and (za.maxDiffs or 1) == 2 then
            kindLabel = expCol .. " |cff475569-|r Рейд (|cff7dd3fc10 / 25 об|r)"
        elseif data.attune then
            kindLabel = expCol .. " |cff475569-|r Рейд (|cff7dd3fc10/25 об|r |cff64748b/|r |cfffbbf24гер|r)"
        end
    elseif data.attune then
        if za and za.isSingleDiff then
            kindLabel = expCol .. " |cff475569-|r Подземелье |cff64748b(единый режим)|r"
        else
            kindLabel = expCol .. " |cff475569-|r Подземелье (|cff7dd3fcОб|r |cff64748b/|r |cfffbbf24Гер|r)"
        end
    end
    GameTooltip:AddLine(kindLabel, 0.78, 0.85, 0.94)

    if za then
        local diffLabels = data.isRaid
            and { "|cff7dd3fc10 об|r", "|cff7dd3fc25 об|r", "|cfffbbf2410 гер|r", "|cfffbbf2425 гер|r" }
            or  { "|cff7dd3fcОбычный|r", "|cfffbbf24Героический|r" }

        if not za.isSingleDiff and (za.maxDiffs or 1) > 1 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff94a3b8Сложности и добыча (|r|cff7dd3fcоб|r |cff94a3b8/|r |cfffbbf24гер|r|cff94a3b8):|r", 1, 1, 1)
            for dId = 1, za.maxDiffs do
                local bd = za.byDiff and za.byDiff[dId]
                local isCur = (dId == curDiff)
                local prefix = isCur and "|cfffbbf24*|r " or "  "
                local suffix = isCur and " |cff94a3b8[выбр.]|r" or ""
                if bd and bd.total > 0 then
                    if (bd.newCount or 0) == 0 and (bd.forgeCount or 0) == 0 then
                        GameTooltip:AddDoubleLine(
                            prefix .. diffLabels[dId] .. suffix,
                            string.format("|cff4ade80Все собрано (%d/%d)|r", bd.completed or 0, bd.total)
                        )
                    else
                        GameTooltip:AddDoubleLine(
                            prefix .. diffLabels[dId] .. suffix,
                            string.format("|cff4ade80%d нов.|r  |cfffbbf24%d ков.|r  |cff38bdf8+%s стат.|r",
                                bd.newCount or 0, bd.forgeCount or 0, FormatStatValue(bd.remainStats or 0))
                        )
                    end
                else
                    GameTooltip:AddDoubleLine("|cff64748b" .. prefix .. diffLabels[dId] .. suffix .. "|r", "|cff64748bНет предметов|r")
                end
            end
        elseif za.totalPool and za.totalPool > 0 then
            GameTooltip:AddLine(" ")
            local donePct = AP.Rules.Progress(za.completedCount, za.totalPool)
            GameTooltip:AddDoubleLine(
                "Прогресс по зоне",
                string.format("|cff4ade80%d из %d до 90%% (%d%%)|r", za.completedCount or 0, za.totalPool, donePct),
                0.82, 0.86, 0.92, 1, 1, 1
            )
        end

        GameTooltip:AddLine(" ")
        local function gainText(n, high)
            if not n or (za.progressReady == false and not za._fromSnapshot) then return "..." end
            return AP.GainText and AP.GainText(n, high, FormatStatValue) or FormatStatValue(n)
        end
        if za.modeAvailable == false then
            GameTooltip:AddLine("В этом рейде нет выбранной сложности (" .. (diffLabels[curDiff] or "") .. ").", 0.75, 0.45, 0.45)
        elseif (za.totalPool or 0) > 0 then
            local secTitle = (not za.isSingleDiff and diffLabels[curDiff])
                and ("Добыча (" .. diffLabels[curDiff] .. ")")
                or  "Добыча (единый режим)"
            GameTooltip:AddLine(secTitle, 0.78, 0.85, 0.94)
            if za.progressReady == false then
                GameTooltip:AddLine(za._fromSnapshot and "Сохранённые данные. Обновляем прогресс..." or "Загружается прогресс...", 1, 0.8, 0.3)
            end

            if (za.newCount or 0) > 0 then
                GameTooltip:AddDoubleLine(
                    "  Новых вещей",
                    string.format("|cff4ade80%d|r  |cff94a3b8(+%s сразу, макс +%s стат)|r",
                        za.newCount, gainText(za.newImmediateStats, za.immediateHigh), gainText(za.newMaxStats, za.newHigh)),
                    0.82, 0.86, 0.92, 1, 1, 1
                )
            else
                GameTooltip:AddDoubleLine("  Новых вещей", "|cff4ade80Все получены|r", 0.82, 0.86, 0.92, 1, 1, 1)
            end

            if (za.forgeCount or 0) > 0 then
                GameTooltip:AddDoubleLine(
                    "  До Титана 90%",
                    string.format("|cfffbbf24%d ковка|r  |cff94a3b8(+%s стат)|r",
                        za.forgeCount, gainText(za.forgeRemainStats, za.forgeHigh)),
                    0.82, 0.86, 0.92, 1, 1, 1
                )
                local fb = za.forgeByTier or {}
                local tParts = {}
                if (fb[0] or 0) > 0 then table.insert(tParts, "|cffffffffОбыч. " .. fb[0] .. "|r") end
                if (fb[1] or 0) > 0 then table.insert(tParts, "|cffc084fcЭпик " .. fb[1] .. "|r") end
                if (fb[2] or 0) > 0 then table.insert(tParts, "|cfffbbf24Лег. " .. fb[2] .. "|r") end
                if #tParts > 0 then
                    GameTooltip:AddDoubleLine("  Тиры ковки", table.concat(tParts, ", "), 0.65, 0.70, 0.78, 1, 1, 1)
                end
            else
                GameTooltip:AddDoubleLine("  До Титана 90%", "|cff4ade80Все докачано|r", 0.82, 0.86, 0.92, 1, 1, 1)
            end

            if (za.randomSuffixNew or 0) + (za.randomSuffixForge or 0) > 0 then
                GameTooltip:AddDoubleLine(
                    "  Из них с суффиксом",
                    string.format("|cffcbd5e1новых %d, ковка %d|r", za.randomSuffixNew or 0, za.randomSuffixForge or 0),
                    0.72, 0.76, 0.82, 1, 1, 1
                )
            end
            if (za.noReqCount or 0) > 0 then
                GameTooltip:AddDoubleLine("  С 1-го уровня", string.format("|cff66ffcc%d шт.|r", za.noReqCount), 0.72, 0.76, 0.82, 1, 1, 1)
            end
            if za.bestProgressItem then
                GameTooltip:AddDoubleLine(
                    string.format("  Почти готово (%d)", za.inProgressCount or 1),
                    string.format("|cfffbbf24%s (%d%%)|r", za.bestProgressItem.name or "", za.bestProgressItem.pct or 0),
                    0.78, 0.82, 0.88, 1, 1, 1
                )
            end
            local readyList = GetZoneOwnedReadyItems(data.attune)
            if readyList and #readyList > 0 then
                local rStats, plCnt, blCnt = 0, 0, 0
                for _, it in ipairs(readyList) do
                    rStats = rStats + (it.gainNowStats or 0)
                    if it.where == "petloot" then plCnt = plCnt + 1 end
                    if it.isBlacklisted then blCnt = blCnt + 1 end
                end
                local whereLbl = (plCnt > 0) and "  В наличии (Сборщик)" or "  В наличии"
                local blSuffix = (blCnt > 0) and (" |cfff87171(ЧС " .. blCnt .. ")|r") or ""
                GameTooltip:AddDoubleLine(
                    whereLbl,
                    string.format("|cff4ade80%d шт.|r |cff94a3b8(+%s стат)|r%s", #readyList, FormatStatValue(rStats), blSuffix),
                    0.78, 0.88, 0.80, 1, 1, 1
                )
            end
            local gift = ap.GetActiveDailyGift and ap:GetActiveDailyGift() or nil
            if gift and gift.isWednesday and ((za.newCount or 0) + (za.forgeCount or 0)) > 0 then
                GameTooltip:AddDoubleLine(
                    "  Дар Среды",
                    string.format("|cffc084fc%d предм. до Титана|r", (za.newCount or 0) + (za.forgeCount or 0)),
                    0.84, 0.76, 0.94, 1, 1, 1
                )
            end

            if (za.armorGain or 0) > 0 then GameTooltip:AddDoubleLine("  Броня отдельно", "+" .. FormatStatValue(za.armorGain)) end
            if (za.healthGain or 0) > 0 then GameTooltip:AddDoubleLine("  Здоровье отдельно", "+" .. FormatStatValue(za.healthGain)) end
            if (za.legacyCount or 0) > 0 then GameTooltip:AddLine("Старые метки Могу'шана могут давать другой бонус.", 1, 0.75, 0.2) end
            if za.statBreakdown then
                local stPairs = {}
                for sid, sv in pairs(za.statBreakdown) do
                    if sv > 0 then table.insert(stPairs, { id = sid, val = sv }) end
                end
                table.sort(stPairs, function(a, b) return a.val > b.val end)
                if #stPairs > 0 then
                    local parts = {}
                    for idx = 1, math.min(3, #stPairs) do
                        local nm = (ap.STAT_NAMES and ap.STAT_NAMES[stPairs[idx].id]) or ("Стат " .. stPairs[idx].id)
                        table.insert(parts, nm .. " +" .. FormatStatValue(stPairs[idx].val))
                    end
                    GameTooltip:AddDoubleLine("  Главные статы", "|cff34d399" .. table.concat(parts, ", ") .. "|r", 0.72, 0.78, 0.84, 1, 1, 1)
                end
            end

            if (za.unknownStatsCount or 0) > 0 then
                GameTooltip:AddLine("  Дозагрузка кэша статов: " .. za.unknownStatsCount .. " предм.", 0.55, 0.60, 0.68)
            end
        end
    elseif data.attune then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Модуль AttuneParser не загружен.", 0.8, 0.5, 0.3)
    end

    local tipDiff = data.isRaid and (TalorianTP_DB and TalorianTP_DB.raidDiff or 1) or (TalorianTP_DB and TalorianTP_DB.dungeonDiff or 1)
    if IsInstanceLocked(data.name, tipDiff, data.isRaid, data.exp, data.aliases) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff4ade80КД сохранено (зелёная карточка)|r", 1, 1, 1)
    end

    GameTooltip:AddLine(" ")
    local k = TalorianTP_DB and TalorianTP_DB.interactKey or "ъ"
    GameTooltip:AddLine("|cff64748bЛКМ: выбрать цель  |  Бинд [" .. k .. "]  " .. ICON_DIAMOND .. "  |  Shift+ЛКМ: Атлас|r", 1, 1, 1)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Окно оповещения по центру экрана
---------------------------------------------------------------------------
CreateNoticeFrame = function()
    if noticeFrame then return noticeFrame end
    local nf = CreateFrame("Frame", "TalorianNoticeFrame", UIParent)
    nf:SetSize(620, 36)
    nf:SetPoint("TOP", 0, -24)
    nf:SetFrameStrata("FULLSCREEN_DIALOG")
    nf:SetFrameLevel(120)
    nf:EnableMouse(false)

    PS.StyleBox(nf, 0.92, true)
    nf:SetBackdropColor(0.08, 0.07, 0.06, 0.94)

    local txt = PS.MakeText(nf, "B", 12, "GameFontNormal")
    if txt.GetFont and txt.SetFont then
        local fontPath, fontSize, fontFlags = txt:GetFont()
        if fontPath then
            txt:SetFont(fontPath, (fontSize or 14) - 2, fontFlags or "OUTLINE")
        elseif _G.STANDARD_TEXT_FONT then
            txt:SetFont(_G.STANDARD_TEXT_FONT, 12, "OUTLINE")
        end
    elseif txt.SetFont and _G.STANDARD_TEXT_FONT then
        txt:SetFont(_G.STANDARD_TEXT_FONT, 12, "OUTLINE")
    end
    txt:SetPoint("CENTER", 0, 0)
    txt:SetTextColor(1, 0.90, 0.2, 1)
    nf.txt = txt

    nf.timer = 0
    nf:SetScript("OnUpdate", function(self, elapsed)
        if self.timer > 0 then
            self.timer = self.timer - elapsed
            if self.timer <= 0 then
                self:Hide()
            elseif self.timer < 0.6 then
                self:SetAlpha(self.timer / 0.6)
            end
        end
    end)

    function nf:ShowNotice(msg)
        if not msg or msg == "" then return end
        if noticeShownCount >= MAX_NOTICES_PER_SELECTION then return end
        noticeShownCount = noticeShownCount + 1
        self.txt:SetText(msg)
        self:SetAlpha(1)
        self.timer = 4.0
        self:Show()
    end

    nf:Hide()
    noticeFrame = nf
    return nf
end

---------------------------------------------------------------------------
-- Основной интерфейс (Midnight Blue UI)
---------------------------------------------------------------------------
local RegisterSpecialFrame = AP.RegisterSpecialFrame

do
    local UI_BLOCK_DEFS = {
        {
            key = "modeBar",
            title = "Панель режимов (Телепорт / Баффер / Банк / Магазин / Аукцион)",
            desc = "Верхние кнопки выбора услуги у спутника Талориан. Скройте, если пользуетесь окном только ради телепортов.",
            default = true,
        },
        {
            key = "diffBar",
            title = "Выбор сложности и 4 быстрых рейда",
            desc = "Сложность рейда/подземелья (Обычн./Героич., 10/25 чел.) и быстрые слоты (ЦЛК, ИК, РС, Накс) + кнопка 4 макросов.",
            default = true,
        },
        {
            key = "cardProgress",
            title = "Прогресс поглощения и статы на карточках",
            desc = "Показывает на карточках инстов процент изучения, сколько новых/ковочных вещей осталось и сколько статов они дадут.",
            default = true,
        },
        {
            key = "headerUtils",
            title = "Кнопки в шапке (Сброс КД, Клавиша, Вкл/Выкл)",
            desc = "Кнопка сброса сохранений инстов (.in un all), настройка горячей клавиши взаимодействия и выключатель аддона.",
            default = true,
        },
        {
            key = "bottomTools",
            title = "Нижняя панель инструментов и подсказки",
            desc = "Показывает текущую клавишу и статус Талориана, а также кнопки «Атлас и Топ», «Вещи по инстам» и «Создать макрос».",
            default = true,
        },
        {
            key = "tabServer",
            title = "Вкладка «Спутники и Наборы»",
            desc = "Отдельная вкладка с управлением баффами помощника, дополнительными спутниками, сейфом золота, Талисманом, билдами и стрелкой.",
            default = true,
        },
        {
            key = "srvCol1",
            title = "  - Спутники: Баффы, Питомцы и Сейф золота",
            desc = "Левая колонка вкладки «Спутники»: выбор автобаффов Талориана, питомцы-помощники и быстрые переводы золота в сейф.",
            default = true,
        },
        {
            key = "srvCol2",
            title = "  - Спутники: Талисман, Сложность и Счетчик",
            desc = "Средняя колонка: быстрые наборы Талисмана на голову (Путь/Торг), доп. сложность данжей (+опыт) и счетчик урона/Paragon.",
            default = true,
        },
        {
            key = "srvCol3",
            title = "  - Спутники: Билды и Указатель цели",
            desc = "Правая колонка: 3 ячейки для быстрого переключения талантов с ковкой, 3D-стрелка к цели и подсветка выбранной цели.",
            default = true,
        },
        {
            key = "minimapBtn",
            title = "Значок у миникарты",
            desc = "Круглая иконка Talorian у миникарты (главное окно всегда можно открыть командой /ttp).",
            default = true,
        },
        {
            key = "auctionTrade",
            title = "Подсказки ковки на аукционе",
            desc = "Кнопка и боковое окно на аукционе с фильтром непоглощенных и недокованных лотов.",
            default = true,
        },
    }
    TalorianTP.UI_BLOCK_DEFS = UI_BLOCK_DEFS

    local BLOCK_PRESETS = {
        full = {},
        minimal = {
            modeBar = false,
            diffBar = true,
            cardProgress = false,
            headerUtils = false,
            bottomTools = false,
            tabServer = false,
            srvCol1 = false,
            srvCol2 = false,
            srvCol3 = false,
            minimapBtn = true,
            auctionTrade = false,
        },
        teleport_progress = {
            modeBar = true,
            diffBar = true,
            cardProgress = true,
            headerUtils = true,
            bottomTools = true,
            tabServer = false,
            srvCol1 = false,
            srvCol2 = false,
            srvCol3 = false,
            minimapBtn = true,
            auctionTrade = true,
        },
    }

    local onboardingFrame = nil

    function TalorianTP:EnsureUIDB()
        TalorianTP_DB = TalorianTP_DB or {}
        if type(TalorianTP_DB.uiBlocks) ~= "table" then
            TalorianTP_DB.uiBlocks = {}
        end
        local blk = TalorianTP_DB.uiBlocks
        for _, def in ipairs(UI_BLOCK_DEFS) do
            if blk[def.key] == nil then
                if def.key == "auctionTrade" and TalorianTP_DB.hideAuctionPanel == true then
                    blk[def.key] = false
                else
                    blk[def.key] = (def.default ~= false)
                end
            end
        end
        if TalorianTP_DB.uiOnboardingDone == nil then
            TalorianTP_DB.uiOnboardingDone = false
        end
        return blk
    end

    function TalorianTP:IsBlockEnabled(key)
        local blk = self:EnsureUIDB()
        return blk[key] ~= false
    end

    local function SyncExternalBlockState(key, val)
        if key == "auctionTrade" then
            TalorianTP_DB.hideAuctionPanel = not val
            if AP.SetSetting then
                AP:SetSetting("showAuctionUI", val)
            end
            if AP.RefreshAuctionHelper then
                AP:RefreshAuctionHelper()
            end
        elseif key == "minimapBtn" then
            local mm = rawget(_G, "TalorianMinimapButton")
            if val then
                if mm and mm.Show then mm:Show() end
            elseif mm and mm.Hide then
                mm:Hide()
            end
        end
    end

    function TalorianTP:ApplyUIBlocks()
        if mainUI and mainUI.ApplyBlockLayout then
            mainUI:ApplyBlockLayout()
        end
        local mm = rawget(_G, "TalorianMinimapButton")
        if mm then
            if self:IsBlockEnabled("minimapBtn") then mm:Show() else mm:Hide() end
        end
        if onboardingFrame and onboardingFrame:IsShown() and onboardingFrame.RefreshRows then
            onboardingFrame:RefreshRows()
        end
    end

    function TalorianTP:SetBlockEnabled(key, val, skipApply)
        local blk = self:EnsureUIDB()
        local b = val and true or false
        blk[key] = b
        SyncExternalBlockState(key, b)
        if not skipApply then
            self:ApplyUIBlocks()
        end
        return b
    end

    function TalorianTP:ApplyUIBlockPreset(presetId)
        local blk = self:EnsureUIDB()
        local map = BLOCK_PRESETS[presetId] or {}
        for _, def in ipairs(UI_BLOCK_DEFS) do
            local v = map[def.key]
            if v == nil then v = true end
            blk[def.key] = v and true or false
            SyncExternalBlockState(def.key, blk[def.key])
        end
        self:ApplyUIBlocks()
    end

    local function MakeUiCheck(parent, x, y, w, h, label, getFn, setFn, tipTitle, tipDesc)
        local row = CreateFrame("Button", nil, parent)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        row:SetSize(w, h or 20)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(row)
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(0.95, 0.78, 0.36, 0.08)
        row:SetHighlightTexture(hl)
        local chk = CreateFrame("Frame", nil, row)
        chk:SetSize(16, 16)
        chk:SetPoint("LEFT", row, "LEFT", 2, 0)
        PS.StyleBox(chk, 0.72, false)
        local mk = PS.MakeText(chk, "B", 11, "GameFontNormalSmall")
        mk:SetPoint("CENTER", 0, 0)
        local txt = PS.MakeText(row, "R", 12)
        txt:SetPoint("LEFT", chk, "RIGHT", 6, 0)
        txt:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        txt:SetJustifyH("LEFT")
        if txt.SetWordWrap then txt:SetWordWrap(false) end
        txt:SetText(label)

        row:SetScript("OnClick", function()
            setFn(not getFn())
            row:UpdateState()
        end)
        if tipDesc then
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(tipTitle or label, 1, 0.85, 0.25)
                GameTooltip:AddLine(tipDesc, 0.9, 0.9, 0.9, true)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        function row:UpdateState()
            local on = getFn()
            PS.StyleCheck(chk, mk, on)
            if on then
                txt:SetTextColor(0.95, 0.95, 0.95)
            else
                txt:SetTextColor(0.62, 0.66, 0.72)
            end
        end
        row:UpdateState()
        return row
    end

    local function CreateSimpleBtn(parent, x, y, w, h, text, kind, onClick, tip)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(w, h)
        if x and y then b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
        PS.StyleBtn(b, kind or "dark")
        local fs = PS.MakeText(b, "B", 11.5)
        fs:SetPoint("CENTER", 0, 0)
        fs:SetText(text)
        b.txt = fs
        if onClick then b:SetScript("OnClick", onClick) end
        if tip then
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(text, 1, 0.85, 0.25)
                GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b
    end

    function TalorianTP._BuildSettingsPanel(f, contentFrame)
        local sp = CreateFrame("Frame", nil, contentFrame)
        sp:SetAllPoints()
        f.settingsPanel = sp

        local sTitle = PS.MakeText(sp, "H", 15, "GameFontHighlightLarge")
        sTitle:SetPoint("TOPLEFT", 4, -2)
        sTitle:SetText("|cfffce08cНастройка интерфейса и быстрые макросы|r")

        local sDesc = PS.MakeText(sp, "R", 11.5)
        sDesc:SetPoint("TOPLEFT", 4, -22)
        sDesc:SetJustifyH("LEFT")
        sDesc:SetText("|cff94a3b8Отключайте лишние блоки интерфейса в реальном времени или создавайте макросы в /macro.|r")

        local wizardBtn = CreateSimpleBtn(sp, nil, nil, 250, 26, "|cffffd200Мастер настройки блоков интерфейса|r", "gold", function()
            TalorianTP:ShowOnboardingWizard(true)
        end, "Открывает понятный список всех панелей и вкладок с описанием и готовыми наборами.")
        PS.AttachBtnIcon(wizardBtn, "ii_faq", "Interface\\Icons\\INV_Misc_QuestionMark", 14)
        wizardBtn:SetPoint("TOPRIGHT", sp, "TOPRIGHT", -2, -6)

        local function AddDiv(p, y, pad, isGold)
            local d = p:CreateTexture(nil, "ARTWORK")
            d:SetTexture("Interface\\Buttons\\WHITE8X8")
            if isGold then
                d:SetVertexColor(0.95, 0.78, 0.28, 0.20)
            else
                d:SetVertexColor(0.68, 0.56, 0.28, 0.14)
            end
            d:SetHeight(1)
            d:SetPoint("TOPLEFT", pad or 10, y)
            d:SetPoint("TOPRIGHT", -(pad or 10), y)
            return d
        end

        AddDiv(sp, -40, 4, true)

        -- Left Top Card: Character Macros
        local macroCard = CreateFrame("Frame", nil, sp)
        macroCard:SetPoint("TOPLEFT", 2, -46)
        macroCard:SetSize(426, 154)
        PS.StyleBox(macroCard, 0.44, false)
        macroCard:SetBackdropBorderColor(0.48, 0.44, 0.34, 0.09)

        local mbTitle = PS.MakeText(macroCard, "H", 13.5, "GameFontNormal")
        mbTitle:SetPoint("TOPLEFT", 10, -8)
        mbTitle:SetText("|cffffd200Быстрые макросы персонажа (/macro)|r")

        AddDiv(macroCard, -25, 10, false)

        local btnM1 = CreateSimpleBtn(macroCard, 10, -32, 406, 24, "|cfff7dfb5Создать макрос выбранного инста|r", "dark", function()
            TalorianTP_ToggleMacroForDest()
        end)
        f.btnM1 = btnM1

        CreateSimpleBtn(macroCard, 10, -60, 200, 24, "|cffffd2004 топ-рейд макроса|r", "dark", function()
            TalorianTP_CreateMacro_TopRaids()
        end, "Создает макросы ЦЛК, ИК, РС и Наксрамас.")
        CreateSimpleBtn(macroCard, 216, -60, 200, 24, "|cff40ff40Макрос Баффера (T_Баффер)|r", "green", function()
            TalorianTP_CreateMacro_Buffer()
        end, "Макрос быстрого переключения Талориана в режим баффера.")

        AddDiv(macroCard, -90, 10, false)

        local delHint = PS.MakeText(macroCard, "R", 11, "GameFontDisableSmall")
        delHint:SetPoint("TOPLEFT", 10, -96)
        delHint:SetText("Очистка макросов TalorianTP:")

        CreateSimpleBtn(macroCard, 10, -114, 200, 24, "|cffff8080Удалить 4 топ-рейд макроса|r", "red", function()
            TalorianTP_Delete_TopRaids()
        end)
        CreateSimpleBtn(macroCard, 216, -114, 200, 24, "|cffff5555Удалить ВСЕ макросы аддона|r", "red", function()
            TalorianTP_DeleteAllTalorianMacros()
        end)

        -- Left Bottom Card: Main Window Block Visibility
        local blkCard = CreateFrame("Frame", nil, sp)
        blkCard:SetPoint("TOPLEFT", 2, -206)
        blkCard:SetPoint("BOTTOMLEFT", 2, 2)
        blkCard:SetWidth(426)
        PS.StyleBox(blkCard, 0.44, false)
        blkCard:SetBackdropBorderColor(0.48, 0.44, 0.34, 0.09)

        local bcTitle = PS.MakeText(blkCard, "H", 13.5, "GameFontNormal")
        bcTitle:SetPoint("TOPLEFT", 10, -8)
        bcTitle:SetText("|cffffd200Отображаемые блоки главного окна|r")

        CreateSimpleBtn(blkCard, 242, -5, 54, 18, "Все", "dark", function() TalorianTP:ApplyUIBlockPreset("full") end, "Включить все блоки интерфейса.")
        CreateSimpleBtn(blkCard, 300, -5, 58, 18, "Мин.", "dark", function() TalorianTP:ApplyUIBlockPreset("minimal") end, "Минимальный режим: только телепорты и столицы.")
        CreateSimpleBtn(blkCard, 362, -5, 54, 18, "Фарм", "dark", function() TalorianTP:ApplyUIBlockPreset("teleport_progress") end, "Телепорты + освоение без вкладки Спутников.")

        AddDiv(blkCard, -26, 10, false)

        local checkRows = {}
        local mainKeys = {
            { "modeBar",      "Панель режимов" },
            { "diffBar",      "Сложность и топ-рейды" },
            { "cardProgress", "Прогресс на карточках" },
            { "headerUtils",  "Сброс КД / Бинд / Статус" },
            { "bottomTools",  "Нижняя панель кнопок" },
            { "tabServer",    "Вкладка «Спутники»" },
            { "minimapBtn",   "Кнопка у миникарты" },
            { "auctionTrade", "Помощник на аукционе" },
        }
        local defByKey = {}
        for _, d in ipairs(UI_BLOCK_DEFS) do defByKey[d.key] = d end

        local function addBlockCheck(parentCard, x, y, w, h, item)
            local def = defByKey[item[1]]
            checkRows[#checkRows + 1] = MakeUiCheck(
                parentCard, x, y, w, h, item[2],
                function() return TalorianTP:IsBlockEnabled(item[1]) end,
                function(nv) TalorianTP:SetBlockEnabled(item[1], nv) end,
                def and def.title or item[2],
                def and def.desc
            )
        end

        for idx, item in ipairs(mainKeys) do
            local col = (idx - 1) % 2
            local row = math.floor((idx - 1) / 2)
            addBlockCheck(blkCard, 10 + col * 206, -32 - row * 23, 200, 22, item)
        end

        AddDiv(blkCard, -129, 10, false)

        local behTitle = PS.MakeText(blkCard, "H", 12.5, "GameFontNormal")
        behTitle:SetPoint("TOPLEFT", 10, -135)
        behTitle:SetText("|cffffd200Поведение Талориана|r")

        checkRows[#checkRows + 1] = MakeUiCheck(
            blkCard, 10, -154, 200, 22, "Метка ромба над Талорианом",
            function() return not TalorianTP_DB or TalorianTP_DB.autoMarkDiamond ~= false end,
            function(nv) TalorianTP:SetAutoMarkDiamond(nv, true) end,
            "Метка ромба над Талорианом",
            "Автоматически ставит фиолетовый ромб над вашим Талорианом.\nПри отключении сразу снимает метку ромба с Талориана (также команда /ttp mark)."
        )
        checkRows[#checkRows + 1] = MakeUiCheck(
            blkCard, 216, -154, 200, 22, "Автобафф в режиме «Баффер»",
            function() return not TalorianTP_DB or TalorianTP_DB.bufferAutoCast ~= false end,
            function(nv) TalorianTP:SetBufferAutoCast(nv, true) end,
            "Автобафф в режиме «Баффер»",
            "При выборе режима «Баффер» (или макросе T_Баффер) сразу накладывает уже выбранные баффы без открытия окна поштучного выбора.\nЗажмите Shift+ЛКМ по «Баффер», чтобы принудительно открыть меню выбора."
        )

        checkRows[#checkRows + 1] = MakeUiCheck(
            blkCard, 10, -177, 406, 20, "Автотелепорт при клике по Талориану",
            function() return TalorianTP_DB and TalorianTP_DB.autoTeleport == true end,
            function(nv) TalorianTP:SetAutoTeleport(nv, true) end,
            "Автотелепорт в режиме «Телепорт»",
            "По умолчанию открывается меню спутника. Выберите место и нажмите ПКМ по Талориану в течение минуты для одного переноса. Если включить, каждый клик повторяет маршрут. Команда /ttp autotp."
        )

        local tipFoot = PS.MakeText(blkCard, "R", 11, "GameFontDisableSmall")
        tipFoot:SetPoint("BOTTOMLEFT", 10, 6)
        tipFoot:SetPoint("BOTTOMRIGHT", -10, 6)
        tipFoot:SetJustifyH("LEFT")
        tipFoot:SetText("|cff8896a8/ttp blocks - блоки    /ttp buff - баффы    /ttp autotp - автотелепорт|r")

        -- Right Top Card: Server Tab Sub-blocks
        local srvCard = CreateFrame("Frame", nil, sp)
        srvCard:SetPoint("TOPLEFT", 436, -46)
        srvCard:SetPoint("TOPRIGHT", -2, -46)
        srvCard:SetHeight(124)
        PS.StyleBox(srvCard, 0.44, false)
        srvCard:SetBackdropBorderColor(0.48, 0.44, 0.34, 0.09)

        local scTitle = PS.MakeText(srvCard, "H", 13.5, "GameFontNormal")
        scTitle:SetPoint("TOPLEFT", 12, -8)
        scTitle:SetText("|cffffd200Блоки внутри «Спутники и Наборы»|r")

        AddDiv(srvCard, -25, 12, false)

        local srvKeys = {
            { "srvCol1", "Баффы помощника, доп. спутники и Сейф золота" },
            { "srvCol2", "Талисман на голову, Сложность данжей и Счетчик XP/DPS" },
            { "srvCol3", "Пресеты талантов/ковки и Указатель цели (3D-стрелка)" },
        }
        for idx, item in ipairs(srvKeys) do
            addBlockCheck(srvCard, 12, -32 - (idx - 1) * 26, 404, 24, item)
        end

        -- Right Bottom Card: Credits & Version Info
        local creditsBox = CreateFrame("Frame", nil, sp)
        creditsBox:SetPoint("TOPLEFT", 436, -176)
        creditsBox:SetPoint("BOTTOMRIGHT", -2, 2)
        PS.StyleBox(creditsBox, 0.44, false)
        creditsBox:SetBackdropBorderColor(0.48, 0.44, 0.34, 0.09)

        local crTitle = PS.MakeText(creditsBox, "H", 13.5, "GameFontNormal")
        crTitle:SetPoint("TOPLEFT", 12, -10)
        crTitle:SetText("|cffffd200О проекте TalorianTP|r |cff38bdf8v" .. TALORIAN_VERSION .. "|r")

        local verStatusFs = PS.MakeText(creditsBox, "B", 11)
        verStatusFs:SetPoint("TOPRIGHT", creditsBox, "TOPRIGHT", -12, -12)
        verStatusFs:SetJustifyH("RIGHT")
        verStatusFs:SetText("|cff4ade80Актуально|r")

        AddDiv(creditsBox, -27, 12, false)

        local crText = PS.MakeText(creditsBox, "R", 11.5)
        crText:SetPoint("TOPLEFT", 12, -34)
        crText:SetPoint("RIGHT", -12, 0)
        crText:SetJustifyH("LEFT")
        if crText.SetSpacing then crText:SetSpacing(5) end
        crText:SetText(
            "|cffc8bea8По вопросам писать:|r |cffffd200Sodoesqai|r\n" ..
            "|cffc8bea8Слова благодарности за мотивацию и подсказки:|r |cff40ff40Motherofgod|r\n" ..
            "|cffc8bea8Благодарность|r |cff38bdf8Дуре|r |cffc8bea8за вынос кнопки сброса кд|r\n" ..
            "|cffc8bea8По багам -|r |cff38bdf8https://t.me/sodooqie|r"
        )
        f.creditsText = crText

        local bugLabel = PS.MakeText(creditsBox, "R", 11, "GameFontDisableSmall")
        bugLabel:SetPoint("TOPLEFT", 12, -118)
        bugLabel:SetText("Обратная связь (Ctrl+C):")

        local bugEdit = CreateFrame("EditBox", "TalorianBugLinkEditBox", creditsBox)
        bugEdit:SetSize(250, 22)
        bugEdit:SetPoint("TOPLEFT", 12, -134)
        if PS.StyleInput then PS.StyleInput(bugEdit) else PS.StyleBox(bugEdit, 0.65) end
        PS.WireEditBox(bugEdit)
        PS.ApplyFont(bugEdit, "R", 11.5)
        if bugEdit.SetTextInsets then bugEdit:SetTextInsets(6, 6, 0, 0) end
        if bugEdit.SetText then bugEdit:SetText("https://t.me/sodooqie") end
        bugEdit:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
        if bugEdit.HookScript then
            bugEdit:HookScript("OnEditFocusGained", function(self) if self.HighlightText then self:HighlightText() end end)
        else
            bugEdit:SetScript("OnEditFocusGained", function(self) if self.HighlightText then self:HighlightText() end end)
        end
        bugEdit:SetScript("OnTextChanged", function(self)
            if self.GetText and self:GetText() ~= "https://t.me/sodooqie" then
                if self.SetText then self:SetText("https://t.me/sodooqie") end
                if self.HighlightText then self:HighlightText() end
            end
        end)
        bugEdit:SetScript("OnChar", function(self)
            if self.SetText then self:SetText("https://t.me/sodooqie") end
            if self.HighlightText then self:HighlightText() end
        end)

        CreateSimpleBtn(creditsBox, 268, -134, 144, 22, "Снова показать мастер", "dark", function()
            TalorianTP:ShowOnboardingWizard(true)
        end)

        AddDiv(creditsBox, -164, 12, false)

        local ghLabel = PS.MakeText(creditsBox, "R", 11, "GameFontDisableSmall")
        ghLabel:SetPoint("TOPLEFT", 12, -172)
        ghLabel:SetText("Последний релиз (GitHub, Ctrl+C):")

        local ghUrl = tostring(TalorianTP.RELEASES_URL or TalorianTP.GITHUB_URL or "https://github.com/Soodoqie/TalorianTP/releases/latest")
        local ghEdit = CreateFrame("EditBox", "TalorianGithubLinkEditBox", creditsBox)
        ghEdit:SetSize(298, 22)
        ghEdit:SetPoint("TOPLEFT", 12, -188)
        if PS.StyleInput then PS.StyleInput(ghEdit) else PS.StyleBox(ghEdit, 0.65) end
        PS.WireEditBox(ghEdit)
        PS.ApplyFont(ghEdit, "R", 11.5)
        if ghEdit.SetTextInsets then ghEdit:SetTextInsets(6, 6, 0, 0) end
        if ghEdit.SetText then ghEdit:SetText(ghUrl) end
        ghEdit:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
        if ghEdit.HookScript then
            ghEdit:HookScript("OnEditFocusGained", function(self) if self.HighlightText then self:HighlightText() end end)
        else
            ghEdit:SetScript("OnEditFocusGained", function(self) if self.HighlightText then self:HighlightText() end end)
        end
        ghEdit:SetScript("OnTextChanged", function(self)
            if self.GetText and self:GetText() ~= ghUrl then
                if self.SetText then self:SetText(ghUrl) end
                if self.HighlightText then self:HighlightText() end
            end
        end)
        ghEdit:SetScript("OnChar", function(self)
            if self.SetText then self:SetText(ghUrl) end
            if self.HighlightText then self:HighlightText() end
        end)

        local ghOpenBtn = CreateSimpleBtn(creditsBox, 316, -188, 96, 22, "Ссылка", "dark", function()
            local rem = (type(TalorianTP.GetAvailableUpdateVersion) == "function") and TalorianTP:GetAvailableUpdateVersion() or nil
            if type(TalorianTP.ShowGithubLinkDialog) == "function" then
                TalorianTP:ShowGithubLinkDialog(rem)
            end
        end, "Открывает отдельное окно с выделенной ссылкой на последний билд аддона на GitHub (Ctrl+C).")

        local ghHint = PS.MakeText(creditsBox, "R", 10.5, "GameFontDisableSmall")
        ghHint:SetPoint("TOPLEFT", 12, -216)
        ghHint:SetText("|cff8896a8Проверка версий идет в гильдии и группе (/ttp ver).|r")

        function f:UpdateSettingsUI()
            for _, r in ipairs(checkRows) do
                if r and r.UpdateState then r:UpdateState() end
            end
            local remVer = (type(TalorianTP.GetAvailableUpdateVersion) == "function") and TalorianTP:GetAvailableUpdateVersion() or nil
            if remVer then
                verStatusFs:SetText("|cfffbbf24Есть v" .. tostring(remVer) .. "!|r")
                PS.PaintBtn(ghOpenBtn, "green")
                local lbl = ghOpenBtn.txt or ghOpenBtn.label
                if lbl then lbl:SetText("Обновить") end
            else
                verStatusFs:SetText("|cff4ade80Актуально|r")
                PS.PaintBtn(ghOpenBtn, "dark")
                local lbl = ghOpenBtn.txt or ghOpenBtn.label
                if lbl then lbl:SetText("Ссылка") end
            end
        end
    end

    function TalorianTP:ShowOnboardingWizard(force)
        self:EnsureUIDB()
        if not force and TalorianTP_DB.uiOnboardingDone == true then
            return nil
        end
        if onboardingFrame then
            onboardingFrame:Show()
            if onboardingFrame.RefreshRows then onboardingFrame:RefreshRows() end
            RaiseFrameFront(onboardingFrame)
            return onboardingFrame
        end

        local wf = CreateFrame("Frame", "TalorianOnboardingFrame", UIParent)
        wf:SetSize(610, 504)
        wf:SetPoint("CENTER", 20, -10)
        wf:SetFrameStrata("DIALOG")
        wf:SetToplevel(true)
        wf:EnableMouse(true)
        wf:SetMovable(true)
        wf:RegisterForDrag("LeftButton")
        wf:SetScript("OnDragStart", wf.StartMoving)
        wf:SetScript("OnDragStop", wf.StopMovingOrSizing)
        wf:SetClampedToScreen(true)
        PS.ApplyWindow(wf)
        RegisterSpecialFrame("TalorianOnboardingFrame")

        local wEmblem = PS.MakeMedallion(wf, 28, "hi_qnav", "Interface\\Icons\\Spell_Arcane_TeleportMoonglade", true)
        wEmblem:SetPoint("TOPLEFT", wf, "TOPLEFT", 14, -12)

        local wTitle = PS.MakeText(wf, "H", 15, "GameFontHighlightLarge")
        wTitle:SetPoint("TOPLEFT", 50, -11)
        wTitle:SetText("|cfffce08cНастройка интерфейса TalorianTP v" .. TALORIAN_VERSION .. "|r")

        local wSub = PS.MakeText(wf, "R", 11.5)
        wSub:SetPoint("TOPLEFT", 50, -31)
        wSub:SetPoint("TOPRIGHT", -46, -31)
        wSub:SetJustifyH("LEFT")
        wSub:SetText("|cffc8bea8Отметьте нужные панели и вкладки (изменения применяются сразу). Открыть позже: Настройки или /ttp blocks.|r")

        local wClose = CreateFrame("Button", nil, wf)
        wClose:SetSize(24, 24)
        wClose:SetPoint("TOPRIGHT", -12, -12)
        PS.StyleClose(wClose, 24)
        wClose:SetScript("OnClick", function()
            TalorianTP:EnsureUIDB()
            TalorianTP_DB.uiOnboardingDone = true
            wf:Hide()
        end)

        -- Quick Presets Row
        local preLbl = PS.MakeText(wf, "B", 11.5, "GameFontNormalSmall")
        preLbl:SetPoint("TOPLEFT", 16, -66)
        preLbl:SetText("|cffffd200Готовые наборы:|r")

        wf.presetFullBtn = CreateSimpleBtn(wf, 128, -61, 146, 22, "Все включено (Полный)", "green", function()
            TalorianTP:ApplyUIBlockPreset("full")
        end)
        wf.presetMinBtn = CreateSimpleBtn(wf, 280, -61, 152, 22, "Только телепорт", "dark", function()
            TalorianTP:ApplyUIBlockPreset("minimal")
        end)
        wf.presetProgBtn = CreateSimpleBtn(wf, 438, -61, 156, 22, "Телепорт + освоение", "dark", function()
            TalorianTP:ApplyUIBlockPreset("teleport_progress")
        end)

        local listBox = CreateFrame("Frame", nil, wf)
        listBox:SetPoint("TOPLEFT", 14, -90)
        listBox:SetPoint("BOTTOMRIGHT", -14, 48)
        PS.StyleBox(listBox, 0.44, false)
        listBox:SetBackdropBorderColor(0.48, 0.44, 0.34, 0.09)

        local VIS = 7
        local ROW_H = 50
        local rows = {}
        local sf
        sf = PS.AttachScroll(listBox, VIS * ROW_H, ROW_H, VIS, function()
            if wf.RenderRows then wf:RenderRows() end
        end)
        sf:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        sf:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -4, 4)
        wf.sf = sf

        for i = 1, VIS do
            local r = CreateFrame("Button", nil, sf)
            r:SetHeight(ROW_H - 2)
            r:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("TOPRIGHT", sf, "TOPRIGHT", -16, -(i - 1) * ROW_H)
            local rBg = r:CreateTexture(nil, "BACKGROUND")
            rBg:SetAllPoints(r)
            rBg:SetTexture("Interface\\Buttons\\WHITE8X8")
            rBg:SetVertexColor(0.055, 0.062, 0.085, (i % 2) == 1 and 0.38 or 0.16)
            local rSep = r:CreateTexture(nil, "BORDER")
            rSep:SetHeight(1)
            rSep:SetPoint("BOTTOMLEFT", 6, 0)
            rSep:SetPoint("BOTTOMRIGHT", -6, 0)
            rSep:SetTexture("Interface\\Buttons\\WHITE8X8")
            rSep:SetVertexColor(0.42, 0.46, 0.56, 0.09)
            local rHl = r:CreateTexture(nil, "HIGHLIGHT")
            rHl:SetAllPoints(r)
            rHl:SetTexture("Interface\\Buttons\\WHITE8X8")
            rHl:SetVertexColor(0.95, 0.78, 0.36, 0.10)
            r:SetHighlightTexture(rHl)

            local chk = CreateFrame("Frame", nil, r)
            chk:SetSize(18, 18)
            chk:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -8)
            PS.StyleBox(chk, 0.72, false)
            r.chk = chk

            local mk = PS.MakeText(chk, "B", 11.5, "GameFontNormal")
            mk:SetPoint("CENTER", 0, 0)
            r.mk = mk

            local ttl = PS.MakeText(r, "B", 12, "GameFontNormalSmall")
            ttl:SetPoint("TOPLEFT", chk, "TOPRIGHT", 8, 1)
            ttl:SetPoint("RIGHT", r, "RIGHT", -8, 0)
            ttl:SetJustifyH("LEFT")
            r.ttl = ttl

            local dsc = PS.MakeText(r, "R", 11)
            dsc:SetPoint("TOPLEFT", ttl, "BOTTOMLEFT", 0, -2)
            dsc:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -8, 4)
            dsc:SetJustifyH("LEFT")
            dsc:SetJustifyV("TOP")
            dsc:SetTextColor(0.68, 0.74, 0.82)
            r.dsc = dsc

            r:SetScript("OnClick", function(self)
                if not self._def then return end
                local cur = TalorianTP:IsBlockEnabled(self._def.key)
                TalorianTP:SetBlockEnabled(self._def.key, not cur)
            end)
            rows[i] = r
        end
        wf.rows = rows

        function wf:RenderRows()
            TalorianTP:EnsureUIDB()
            local off = sf.offset or 0
            for i = 1, VIS do
                local r = rows[i]
                local def = UI_BLOCK_DEFS[off + i]
                if def then
                    r._def = def
                    local on = TalorianTP:IsBlockEnabled(def.key)
                    r.ttl:SetText(on and ("|cffffd200" .. def.title .. "|r") or ("|cff7c8594" .. def.title .. " (скрыт)|r"))
                    r.dsc:SetText(def.desc or "")
                    PS.StyleCheck(r.chk, r.mk, on)
                    r:Show()
                else
                    r._def = nil
                    r:Hide()
                end
            end
        end

        function wf:RefreshRows()
            sf:SetTotal(#UI_BLOCK_DEFS, true)
        end

        local footNote = PS.MakeText(wf, "R", 11, "GameFontDisableSmall")
        footNote:SetPoint("BOTTOMLEFT", 16, 17)
        footNote:SetText("Вы всегда можете изменить набор в Настройках.")

        wf.skipBtn = CreateSimpleBtn(wf, nil, nil, 170, 26, "Оставить все и закрыть", "dark", function()
            TalorianTP:EnsureUIDB()
            TalorianTP_DB.uiOnboardingDone = true
            TalorianTP:ApplyUIBlockPreset("full")
            wf:Hide()
        end)
        wf.skipBtn:SetPoint("BOTTOMRIGHT", wf, "BOTTOMRIGHT", -196, 12)

        wf.applyBtn = CreateSimpleBtn(wf, nil, nil, 176, 26, "|cff40ff40Применить и сохранить|r", "green", function()
            TalorianTP:EnsureUIDB()
            TalorianTP_DB.uiOnboardingDone = true
            TalorianTP:ApplyUIBlocks()
            wf:Hide()
        end)
        wf.applyBtn:SetPoint("BOTTOMRIGHT", wf, "BOTTOMRIGHT", -14, 12)

        wf:RefreshRows()
        wf:Show()
        RaiseFrameFront(wf)
        onboardingFrame = wf
        return wf
    end
end

local UI = {}

function UI.PaintActiveGroup(btns, activeId, activeB)
    local bCol = activeB or 0.45
    for _, b in ipairs(btns) do
        if b.id == activeId then
            PS.PaintBtn(b, "gold")
            b.txt:SetTextColor(1, 0.88, bCol, 1)
        else
            PS.PaintBtn(b, "dark")
            b.txt:SetTextColor(0.82, 0.78, 0.68, 1)
        end
    end
end

function UI.ClearSettingsEditFocus()
    local eb = rawget(_G, "TalorianBugLinkEditBox")
    if eb and eb.ClearFocus then eb:ClearFocus() end
    local gh = rawget(_G, "TalorianGithubLinkEditBox")
    if gh and gh.ClearFocus then gh:ClearFocus() end
end

local function StatRange(low, high)
    if low == nil then return "..." end
    return AP.GainText and AP.GainText(low, high, FormatStatValue) or FormatStatValue(low)
end

function UI.SortTopDiffList(topList)
    table.sort(topList, function(a, b)
        if a.stats ~= b.stats then return a.stats > b.stats end
        return a.rem > b.rem
    end)
end

function UI.ComputeSingleEraCounts(list, zaMap, selDest)
    local eraRem, eraStats, selRem = 0, 0, nil
    local unique = AP.NewDropSummary and AP.NewDropSummary()
    local topList = {}
    for _, item in ipairs(list) do
        local za = item.attune and zaMap[item.attune]
        if za then
            local rem = (za.newCount or 0) + (za.forgeCount or 0)
            local st = za.totalRemainStats or 0
            eraRem = eraRem + rem
            eraStats = eraStats + st
            if unique then AP.AddUniqueDrops(unique, za) end
            if selDest and selDest.name == item.name then selRem = rem end
            if rem > 0 then
                table.insert(topList, { name = item.name, rem = rem, stats = st, high = za.totalHigh, pending = za.totalRemainStats == nil })
            end
        end
    end
    UI.SortTopDiffList(topList)
    if unique and not unique.pending then
        return unique.new + unique.forge, unique.low, selRem, topList, unique.high
    end
    return eraRem, not unique and eraStats or nil, selRem, topList
end

function UI.ShowDiffBtnTooltip(btn)
    local td = btn and btn.tipData
    if not td then return end
    GameTooltip:SetOwner(btn, "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(td.title or "Сложность", 1, 0.82, 0)
    if td.subtitle and td.subtitle ~= "" then
        GameTooltip:AddLine(td.subtitle, 0.85, 0.90, 0.95, true)
    end
    if td.selName then
        GameTooltip:AddLine(" ")
        if td.selText then
            GameTooltip:AddDoubleLine("Выбранная цель (" .. td.selName .. "):", td.selText, 0.7, 0.85, 1, 1, 1, 1)
        elseif td.selMissing then
            GameTooltip:AddLine("Цель " .. td.selName .. ": данной сложности в этом инсте нет.", 0.85, 0.45, 0.45)
        end
    end
    if td.topList and #td.topList > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(td.topHeader or "Где больше всего осталось добыть:", 0.22, 0.74, 0.97)
        for idx = 1, math.min(5, #td.topList) do
            local z = td.topList[idx]
            GameTooltip:AddDoubleLine(
                string.format("  %d. %s", idx, z.name),
                string.format("|cff40ff40%d предм.|r  |cff38bdf8(+%s статов)|r", z.rem, z.pending and "..." or StatRange(z.stats, z.high)),
                0.92, 0.92, 0.92, 1, 1, 1
            )
        end
    end
    GameTooltip:Show()
end

function UI.UpdateProgressBarWidget(w, donePct, absPct)
    if not w or not w.progBg then return end
    local maxW = w._progMaxW or 264
    w.progBg:Show()
    if w.progAbsFill then
        if absPct and absPct > donePct and absPct > 0 then
            w.progAbsFill:SetWidth(math.max(2, math.floor(maxW * math.min(100, absPct) / 100 + 0.5)))
            w.progAbsFill:Show()
        else
            w.progAbsFill:Hide()
        end
    end
    if w.progFill then
        if donePct > 0 then
            w.progFill:SetWidth(math.max(2, math.floor(maxW * math.min(100, donePct) / 100 + 0.5)))
            if donePct >= 100 then
                w.progFill:SetVertexColor(0.22, 0.90, 0.42, 0.95)
            elseif donePct >= 75 then
                w.progFill:SetVertexColor(0.62, 0.88, 0.25, 0.95)
            elseif donePct >= 35 then
                w.progFill:SetVertexColor(1.00, 0.78, 0.18, 0.95)
            else
                w.progFill:SetVertexColor(0.24, 0.68, 0.98, 0.95)
            end
            w.progFill:Show()
        else
            w.progFill:Hide()
        end
    end
end

function UI.BuildHeader(f)
    local emblem = PS.MakeMedallion(f, 30, "hi_qnav", "Interface\\Icons\\Spell_Arcane_TeleportMoonglade", true)
    emblem:SetPoint("TOPLEFT", 14, -10)
    f.emblem = emblem

    local title = PS.MakeText(f, "H", 19, "GameFontHighlightLarge")
    title:SetPoint("TOPLEFT", 52, -10)
    title:SetText("|cfffce08cTalorianTP|r  |cff64748bv" .. TALORIAN_VERSION .. "|r")
    f.title = title

    local subTarget = PS.MakeText(f, "R", 11.5)
    subTarget:SetPoint("TOPLEFT", 52, -31)
    f.subTarget = subTarget

    function f:UpdateHeaderTarget()
        local cur = TalorianTP_DB and TalorianTP_DB.targetRaid or "Цитадель Ледяной Короны"
        local m = TalorianTP_DB and TalorianTP_DB.mode or "teleport"
        local modeNames = { teleport = "Телепорт", buffer = "Баффер", bank = "Банк", shop = "Магазин", auction = "Аукцион" }
        local mStr = modeNames[m] or m
        self.subTarget:SetText("|cff94a3b8Режим|r |cffffffff" .. mStr .. "|r  |cff475569-|r  |cff94a3b8Цель|r |cfffbbf24" .. cur .. "|r")

        local tag = GetDestMacroTag(cur)
        local hasMacro = GetCharMacroIndex(tag) ~= nil
        if self.createDestMacroBtn and self.createDestMacroBtn.txt then
            if hasMacro then
                self.createDestMacroBtn.txt:SetText("|cff40ff40Удалить макрос (" .. tag .. ")|r")
                PS.PaintBtn(self.createDestMacroBtn, "green")
            else
                self.createDestMacroBtn.txt:SetText("|cfff7dfb5Создать макрос (" .. tag .. ")|r")
                PS.PaintBtn(self.createDestMacroBtn, "dark")
            end
        end
        if self.btnM1 and self.btnM1.txt then
            if hasMacro then
                self.btnM1.txt:SetText("|cff40ff40Удалить макрос выбранного инста (" .. tag .. ")|r")
            else
                self.btnM1.txt:SetText("|cffffffffСоздать макрос выбранного инста (" .. tag .. ")|r")
            end
        end
    end

    local closeBtn = CreateFrame("Button", nil, f)
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -10, -10)
    local closeTxt = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    closeTxt:SetPoint("CENTER", 0, 0)
    closeTxt:SetText("|cffffffffX|r")
    PS.StyleClose(closeBtn)
    closeBtn:SetScript("OnClick", function() TalorianTP:CloseUI() end)

    local statusBtn = CreateFrame("Button", nil, f)
    statusBtn:SetSize(90, 24)
    statusBtn:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    PS.StyleBtn(statusBtn, "green")
    local statusTxt = PS.MakeText(statusBtn, "B", 11.5)
    statusTxt:SetPoint("CENTER", 0, 0)
    statusBtn.txt = statusTxt
    f.statusBtn = statusBtn

    local hdrDiv = f:CreateTexture(nil, "ARTWORK")
    hdrDiv:SetTexture("Interface\\Buttons\\WHITE8X8")
    hdrDiv:SetVertexColor(0.95, 0.78, 0.28, 0.22)
    hdrDiv:SetHeight(1)
    hdrDiv:SetPoint("TOPLEFT", 16, -46)
    hdrDiv:SetPoint("TOPRIGHT", -16, -46)

    function f:UpdateStatusButton()
        local en = TalorianTP_DB and TalorianTP_DB.enabled
        PS.PaintBtn(statusBtn, en and "green" or "red")
        statusBtn.txt:SetText(en and "|cfff7dfb5Включено|r" or "|cfff7dfb5Выключено|r")
    end
    statusBtn:SetScript("OnClick", function() TalorianTP:ToggleEnabled() end)

    local bindBtn = CreateFrame("Button", nil, f)
    bindBtn:SetSize(96, 24)
    bindBtn:SetPoint("RIGHT", statusBtn, "LEFT", -6, 0)
    PS.StyleBtn(bindBtn, "dark")
    local bindTxt = PS.MakeText(bindBtn, "B", 11.5)
    bindTxt:SetPoint("CENTER", 0, 0)
    bindBtn.txt = bindTxt
    f.bindBtn = bindBtn

    function f:UpdateBindText()
        local k = TalorianTP_DB and TalorianTP_DB.interactKey or "ъ"
        self.bindBtn.txt:SetText("|cff94a3b8Бинд|r |cffffffff[" .. k .. "]|r")
    end
    bindBtn:SetScript("OnClick", function() TalorianTP_StartKeyCapture() end)

    local resetBtn = CreateFrame("Button", nil, f)
    resetBtn:SetSize(156, 24)
    resetBtn:SetPoint("RIGHT", bindBtn, "LEFT", -6, 0)
    PS.StyleBtn(resetBtn, "dark")
    local resetTxt = PS.MakeText(resetBtn, "B", 11.5)
    resetTxt:SetPoint("CENTER", 0, 0)
    resetTxt:SetText("|cfff7dfb5Сброс всех КД |TInterface\\Icons\\INV_Misc_Coin_02:12|t|r")
    resetBtn.txt = resetTxt
    f.resetBtn = resetBtn

    function f:UpdateResetCDHighlight()
        local hasLocks = (next(lockedInstances) ~= nil)
        PS.PaintBtn(resetBtn, hasLocks and "green" or "dark")
    end
    resetBtn:SetScript("OnClick", function() TalorianTP_ResetAllCD() end)
    resetBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("Сброс КД подземелий и рейдов", 1, 0.82, 0)
        GameTooltip:AddLine("После подтверждения отправляет .in un all.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Базовая цена - 100 зол. за платное КД. Скидка Пепе не гарантирована.", 1, 0.8, 0.3, true)
        GameTooltip:AddLine("Для выбора откройте /resetcd. «Испытание чемпиона» может быть платным даже при цене 0.", 1, 0.8, 0.3, true)
        GameTooltip:Show()
    end)
    resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function UI.BuildModeBar(f)
    local modeBar = CreateFrame("Frame", nil, f)
    modeBar:SetPoint("TOPLEFT", 16, -48)
    modeBar:SetPoint("TOPRIGHT", -16, -48)
    modeBar:SetHeight(23)
    f.modeBar = modeBar

    local modeLabel = PS.MakeText(modeBar, "B", 11.5)
    modeLabel:SetPoint("LEFT", 0, 0)
    modeLabel:SetText("|cff94a3b8Режим:|r")

    local modes = {
        { id = "teleport", label = "Телепорт", prime = "hi_qnav_s",   icon = "Interface\\Icons\\Spell_Arcane_TeleportMoonglade", tip = "Выберите рейд, подземелье или столицу. Для разового переноса нажмите ПКМ по Талориану в течение минуты. Без выбора откроется меню спутника." },
        { id = "buffer",   label = "Баффер",   prime = "ii_perks",    icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", tip = "ЛКМ: сразу накладывает выбранные баффы (если включен автобафф в Настройках).\nShift+ЛКМ: открыть классическое меню выбора баффов." },
        { id = "bank",     label = "Банк",     prime = "hi_bvault_s", icon = "Interface\\Icons\\INV_Box_02", tip = "Открывает ваш личный банк через диалог со спутником." },
        { id = "shop",     label = "Магазин",  prime = "hi_store_s",  icon = "Interface\\GossipFrame\\VendorGossipIcon", tip = "Открывает торговца и починку экипировки у Талориана." },
        { id = "auction",  label = "Аукцион",  prime = "ii_vip",      icon = "Interface\\Icons\\INV_Misc_Coin_02", tip = "Открывает окно аукциона через спутника в любом месте." },
    }
    f.modeBtns = {}
    local modeX = 56
    for _, m in ipairs(modes) do
        local mb = CreateFrame("Button", nil, modeBar, "SecureActionButtonTemplate")
        mb:SetSize(108, 22)
        mb:SetPoint("LEFT", modeX, 0)
        PS.StyleTab(mb, "dark")
        mb.id = m.id

        if not TalorianTP.IsCombatLocked() then
            mb:SetAttribute("type", "macro")
            mb:SetAttribute("macrotext", BuildTalorianSecureMacro(true))
        else
            TalorianTP._pendingSecureInit = true
        end
        mb:RegisterForClicks("LeftButtonUp")

        local modeTex = PS.PrimeTex(m.prime, m.icon)
        local ic = mb:CreateTexture(nil, "ARTWORK")
        ic:SetSize(15, 15)
        ic:SetPoint("LEFT", 6, 0)
        ic:SetTexture(modeTex)
        PS.ApplyCleanCrop(ic, modeTex)
        mb.icon = ic

        local txt = PS.MakeText(mb, "B", 11.5)
        txt:SetPoint("LEFT", ic, "RIGHT", 5, 0)
        txt:SetText(m.label)
        mb.txt = txt

        mb:SetScript("PreClick", function(self) UpdateSecureBtnMacro(self) end)
        mb:SetScript("PostClick", function(_, _, down)
            if down then
                SummonTalorianIfNeeded(true)
                CheckAndMarkTalorian()
            else
                TalorianTP_SetMode(m.id)
                CheckAndMarkTalorian()
            end
        end)
        mb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("|cffffd200Режим: " .. m.label .. "|r")
            GameTooltip:AddLine(m.tip, 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        table.insert(f.modeBtns, mb)
        modeX = modeX + 113
    end

    -- Quick 1-click Auto-Buff button on the right side of ModeBar (casts selected buffs without leaving current mode)
    local abBtn = CreateFrame("Button", "TalorianQuickAutoBuffBtn", modeBar)
    abBtn:SetSize(134, 22)
    abBtn:SetPoint("RIGHT", modeBar, "RIGHT", 0, 0)
    PS.StyleBtn(abBtn, "green")
    abBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local abTex = PS.PrimeTex("ii_perks", "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings")
    local abIc = abBtn:CreateTexture(nil, "ARTWORK")
    abIc:SetSize(15, 15)
    abIc:SetPoint("LEFT", 6, 0)
    abIc:SetTexture(abTex)
    PS.ApplyCleanCrop(abIc, abTex)
    abBtn.icon = abIc
    local abTxt = PS.MakeText(abBtn, "B", 11.5)
    abTxt:SetPoint("LEFT", abIc, "RIGHT", 5, 0)
    abTxt:SetText("Автобафф")
    abBtn.txt = abTxt
    f.quickAutoBuffBtn = abBtn

    function f:UpdateModeAutoBuffBtn()
        if not self.quickAutoBuffBtn then return end
        local sc = TalorianTP.serverCtrl
        local srvAuto = sc and sc.tal and sc.tal.auto
        if sc and sc.tal and (not sc.tal.loaded or sc.tal.pendingAuto ~= nil) then
            PS.PaintBtn(self.quickAutoBuffBtn, "dark")
            self.quickAutoBuffBtn.txt:SetText("Автобафф...")
        elseif srvAuto == false then
            PS.PaintBtn(self.quickAutoBuffBtn, "dark")
            self.quickAutoBuffBtn.txt:SetText("|cfff7dfb5Баффнуть|r")
        else
            PS.PaintBtn(self.quickAutoBuffBtn, "green")
            self.quickAutoBuffBtn.txt:SetText("|cfff7dfb5Автобафф|r")
        end
    end

    abBtn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            local sc = TalorianTP.serverCtrl
            if sc and type(sc.SetTalAuto) == "function" then
                sc:SetTalAuto(not sc.tal.auto)
                if not sc.tal.loaded then TalorianTP.Print("Жду настройки Талориана. Повторите после загрузки.") end
                f:UpdateModeAutoBuffBtn()
            end
            return
        end
        TalorianTP:TriggerBufferAutoCast("btn")
    end)
    abBtn:SetScript("OnEnter", function(self)
        local sc = TalorianTP.serverCtrl
        local srvAuto = sc and sc.tal and sc.tal.auto
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("|cffffd200Быстрый автобафф Талориана|r")
        GameTooltip:AddLine("ЛКМ запрашивает выбранные баффы. Сервер проверит их совместимость.", 0.9, 0.9, 0.9, true)
        local state = sc and sc.tal and sc.tal.loaded and (srvAuto and "|cff40ff40ВКЛ|r" or "|cffff8080ВЫКЛ|r") or "ждём ответ"
        GameTooltip:AddLine("ПКМ переключает автобафф при вызове. Сейчас " .. state .. ".", 0.78, 0.86, 0.95, true)
        GameTooltip:Show()
    end)
    abBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:UpdateModeAutoBuffBtn()

    function f:UpdateModeHighlight()
        UI.PaintActiveGroup(self.modeBtns, TalorianTP_DB and TalorianTP_DB.mode or "teleport")
        self:UpdateModeAutoBuffBtn()
        self:UpdateHeaderTarget()
    end
end

function UI.UpdateRaidDiffCounts(f, ap, selDest, preList, preZaMap)
    local raidEra = TalorianTP_DB and TalorianTP_DB.raidEra or "All"
    local isEraSingle = (raidEra == "TBC" or raidEra == "Classic")
    local curDiff = TalorianTP_DB and TalorianTP_DB.raidDiff or 1
    local list = preList or GetCurrentRaidList()

    local zaMap = preZaMap or {}
    if ap and ap.GetZoneAnalysis then
        for _, r in ipairs(list) do
            if r.attune and not zaMap[r.attune] then
                TalorianTP.GetZoneAnalysisCached(r, curDiff, ap, zaMap, true)
            end
        end
    end

    if isEraSingle then
        for _, rb in ipairs(f.raidDiffBtns) do rb:Hide() end
        if f.raidSingleDiffBtn then f.raidSingleDiffBtn:Show() end
        if ap and ap.GetZoneAnalysis and f.raidSingleDiffBtn then
            local eraRem, eraStats, selRem, topList, eraHigh = UI.ComputeSingleEraCounts(list, zaMap, selDest)
            local eraTitle = (raidEra == "Classic") and "Классика" or "Burning Crusade"
            if selRem ~= nil and selDest then
                f.raidSingleDiffBtn.txt:SetText(string.format("|cff9fe88aЕдиная (%s): %d ост.  |  Всего: %d ост.|r", selDest.short or selDest.name, selRem, eraRem))
            else
                f.raidSingleDiffBtn.txt:SetText(string.format("|cff9fe88aЕдиная сложность (%s): осталось %d предм.|r", eraTitle, eraRem))
            end
            f.raidSingleDiffBtn.tipData = {
                title = "Единая сложность - Рейды (" .. eraTitle .. ")",
                subtitle = string.format("У рейдов %s только одна сложность. Всего осталось: %d предм. (+%s статов).", eraTitle, eraRem, StatRange(eraStats, eraHigh)),
                selName = (selRem ~= nil and selDest) and selDest.name or nil,
                selText = (selRem ~= nil) and string.format("%d предм. осталось", selRem) or nil,
                topHeader = "Топ рейдов (" .. eraTitle .. ") по добыче:",
                topList = topList,
            }
        end
        return
    end

    if f.raidSingleDiffBtn then f.raidSingleDiffBtn:Hide() end
    for _, rb in ipairs(f.raidDiffBtns) do rb:Show() end
    if not (ap and ap.GetZoneAnalysis) then return end

    local selZa = (selDest and selDest.isRaid and selDest.attune)
        and (zaMap[selDest.attune] or TalorianTP.GetZoneAnalysisCached(selDest, curDiff, ap, zaMap, true))
        or nil
    for _, btn in ipairs(f.raidDiffBtns) do
        local dId = btn.id
        local topList, totRem = {}, 0
        local unique = AP.NewDropSummary and AP.NewDropSummary()
        for _, r in ipairs(list) do
            local za = r.attune and zaMap[r.attune]
            if za then
                local rem, st, high = 0, 0, nil
                if za.isSingleDiff then
                    local singleDiffSlot = (za.zoneId == 3457 or za.zoneId == 3805) and 1 or 2
                    if dId == singleDiffSlot then
                        rem = (za.newCount or 0) + (za.forgeCount or 0)
                        st, high = za.totalRemainStats or 0, za.totalHigh
                        if unique then AP.AddUniqueDrops(unique, za) end
                    end
                elseif dId <= (za.maxDiffs or 1) then
                    local bd = za.byDiff and za.byDiff[dId]
                    if bd then
                        rem = (bd.newCount or 0) + (bd.forgeCount or 0)
                        st, high = bd.remainStats or 0, bd.remainHigh
                        if unique then AP.AddUniqueDrops(unique, bd) end
                    end
                end
                if rem > 0 then
                    totRem = totRem + rem
                    table.insert(topList, { name = r.name, rem = rem, stats = st, high = high, pending = za.totalRemainStats == nil })
                end
            end
        end
        UI.SortTopDiffList(topList)
        if unique and not unique.pending then totRem = unique.new + unique.forge end

        local selRem, selStats, selMissing, selHigh
        if selZa then
            if selZa.isSingleDiff then
                local singleDiffSlot = (selZa.zoneId == 3457 or selZa.zoneId == 3805) and 1 or 2
                if dId == singleDiffSlot then
                    selRem = (selZa.newCount or 0) + (selZa.forgeCount or 0)
                    selStats, selHigh = selZa.totalRemainStats, selZa.totalHigh
                    btn.txt:SetText(string.format("%s (%d)", btn.baseLabel, selRem))
                else
                    selMissing = true
                    btn.txt:SetText(btn.baseLabel .. " (-)")
                end
            elseif dId <= (selZa.maxDiffs or 1) then
                local bd = selZa.byDiff and selZa.byDiff[dId]
                selRem = bd and ((bd.newCount or 0) + (bd.forgeCount or 0)) or 0
                selStats, selHigh = bd and selZa.totalRemainStats and bd.remainStats, bd and bd.remainHigh
                btn.txt:SetText(string.format("%s (%d)", btn.baseLabel, selRem))
            else
                selMissing = true
                btn.txt:SetText(btn.baseLabel .. " (-)")
            end
        else
            btn.txt:SetText(string.format("%s (%d)", btn.baseLabel, totRem))
        end

        btn.tipData = {
            title = "Рейдовая сложность: " .. btn.fullLabel,
            subtitle = string.format("Суммарно доступно в выбранном фильтре: %d предм.", totRem),
            selName = (selDest and selDest.isRaid) and selDest.name or nil,
            selText = (not selMissing and selRem ~= nil) and string.format("%d предм. (+%s статов)", selRem, StatRange(selStats, selHigh)) or nil,
            selMissing = selMissing,
            topHeader = "Где больше всего добычи в " .. btn.fullLabel .. ":",
            topList = topList,
        }
    end
end

function UI.UpdateDungeonDiffCounts(f, ap, selDest, preList, preZaMap)
    local dungeonEra = TalorianTP_DB and TalorianTP_DB.dungeonEra or "WotLK"
    local curDiff = TalorianTP_DB and TalorianTP_DB.dungeonDiff or 1
    local list = preList or GetCurrentDungeonList()
    local zaMap = preZaMap or {}
    if ap and ap.GetZoneAnalysis then
        for _, d in ipairs(list) do
            if d.attune and not zaMap[d.attune] then
                TalorianTP.GetZoneAnalysisCached(d, curDiff, ap, zaMap, true)
            end
        end
    end

    if dungeonEra == "Classic" then
        for _, db in ipairs(f.dungeonDiffBtns) do db:Hide() end
        if f.dungeonSingleDiffBtn then f.dungeonSingleDiffBtn:Show() end
        if ap and ap.GetZoneAnalysis and f.dungeonSingleDiffBtn then
            local eraRem, eraStats, selRem, topList, eraHigh = UI.ComputeSingleEraCounts(list, zaMap, selDest)
            if selRem ~= nil and selDest then
                f.dungeonSingleDiffBtn.txt:SetText(string.format("|cff9fe88aЕдиная (%s): %d ост.  |  Всего: %d ост.|r", selDest.short or selDest.name, selRem, eraRem))
            else
                f.dungeonSingleDiffBtn.txt:SetText(string.format("|cff9fe88aЕдиная сложность (Классика): осталось %d предм.|r", eraRem))
            end
            f.dungeonSingleDiffBtn.tipData = {
                title = "Классические подземелья (единая сложность)",
                subtitle = string.format("Всего осталось: %d предм. (+%s статов).", eraRem, StatRange(eraStats, eraHigh)),
                selName = (selRem ~= nil and selDest) and selDest.name or nil,
                selText = (selRem ~= nil) and string.format("%d предм. осталось", selRem) or nil,
                topHeader = "Топ классических подземелий:",
                topList = topList,
            }
        end
        return
    end

    if f.dungeonSingleDiffBtn then f.dungeonSingleDiffBtn:Hide() end
    for _, db in ipairs(f.dungeonDiffBtns) do db:Show() end
    if not (ap and ap.GetZoneAnalysis) then return end

    local selInEra = (selDest and not selDest.isRaid and selDest.attune and selDest.exp == dungeonEra)
    local selZa = selInEra and (zaMap[selDest.attune] or TalorianTP.GetZoneAnalysisCached(selDest, curDiff, ap, zaMap, true)) or nil
    for _, btn in ipairs(f.dungeonDiffBtns) do
        local dId = btn.id
        local topList, totRem = {}, 0
        local unique = AP.NewDropSummary and AP.NewDropSummary()
        for _, d in ipairs(list) do
            local za = d.attune and zaMap[d.attune]
            local bd = za and za.byDiff and za.byDiff[dId]
            if bd then
                local rem = (bd.newCount or 0) + (bd.forgeCount or 0)
                if rem > 0 then
                    totRem = totRem + rem
                    if unique then AP.AddUniqueDrops(unique, bd) end
                    table.insert(topList, { name = d.name, rem = rem, stats = bd.remainStats or 0, high = bd.remainHigh, pending = za.totalRemainStats == nil })
                end
            end
        end
        UI.SortTopDiffList(topList)
        if unique and not unique.pending then totRem = unique.new + unique.forge end
        local selRem, selStats, selHigh
        if selZa and selZa.byDiff and selZa.byDiff[dId] then
            selRem = (selZa.byDiff[dId].newCount or 0) + (selZa.byDiff[dId].forgeCount or 0)
            selStats, selHigh = selZa.totalRemainStats and selZa.byDiff[dId].remainStats, selZa.byDiff[dId].remainHigh
            btn.txt:SetText(string.format("%s (%d ост.)", btn.baseLabel, selRem))
        else
            btn.txt:SetText(string.format("%s (%d ост.)", btn.baseLabel, totRem))
        end
        btn.tipData = {
            title = "Подземелья (" .. dungeonEra .. "): " .. btn.fullLabel,
            subtitle = string.format("Всего в этой сложности (%s): %d предм.", dungeonEra, totRem),
            selName = selInEra and selDest.name or nil,
            selText = (selRem ~= nil) and string.format("%d предм. (+%s статов)", selRem, StatRange(selStats, selHigh)) or nil,
            topHeader = "Топ подземелий (" .. btn.baseLabel .. "):",
            topList = topList,
        }
    end
end

function UI.BuildDiffBar(f)
    local diffBar = CreateFrame("Frame", nil, f)
    diffBar:SetPoint("TOPLEFT", 16, -80)
    diffBar:SetPoint("TOPRIGHT", -16, -80)
    diffBar:SetHeight(24)
    f.diffBar = diffBar

    local diffLabel = PS.MakeText(diffBar, "B", 11.5)
    diffLabel:SetPoint("LEFT", 0, 0)
    diffLabel:SetText("|cffffd200Сложность:|r")
    f.diffLabel = diffLabel

    local function makeDiffButtons(defs, btnW, stepX, setFn)
        local out, x = {}, 74
        for _, d in ipairs(defs) do
            local btn = CreateFrame("Button", nil, diffBar)
            btn:SetSize(btnW, 22)
            btn:SetPoint("LEFT", x, 0)
            PS.StylePill(btn, "dark")
            btn.id = d.id
            btn.baseLabel = d.label
            btn.fullLabel = d.full
            btn.txt = PS.MakeText(btn, "B", 11.5)
            btn.txt:SetPoint("CENTER", 0, 0)
            btn.txt:SetText(d.label)
            btn:SetScript("OnClick", function() setFn(d.id) end)
            btn:SetScript("OnEnter", UI.ShowDiffBtnTooltip)
            btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
            table.insert(out, btn)
            x = x + stepX
        end
        return out, x
    end

    local function makeSingleDiffBtn(w, text)
        local btn = CreateFrame("Button", nil, diffBar)
        btn:SetSize(w, 22)
        btn:SetPoint("LEFT", 74, 0)
        PS.StyleBtn(btn, "green")
        btn.txt = PS.MakeText(btn, "B", 11.5)
        btn.txt:SetPoint("CENTER", 0, 0)
        btn.txt:SetText(text)
        btn:SetScript("OnEnter", UI.ShowDiffBtnTooltip)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        btn:Hide()
        return btn
    end

    local rDiffX
    f.raidDiffBtns, rDiffX = makeDiffButtons({
        { id = 1, label = "|cff7dd3fc10 об|r",  full = "10 обычная" },
        { id = 2, label = "|cff7dd3fc25 об|r",  full = "25 обычная" },
        { id = 3, label = "|cfffbbf2410 гер|r", full = "10 героическая" },
        { id = 4, label = "|cfffbbf2425 гер|r", full = "25 героическая" },
    }, 92, 95, TalorianTP_SetRaidDiff)
    f.raidSingleDiffBtn = makeSingleDiffBtn(377, "|cff9fe88aЕдиная сложность (для всех вещей)|r")

    f.dungeonDiffBtns = makeDiffButtons({
        { id = 1, label = "|cff7dd3fcОбычный|r",     full = "Обычный (5 игроков)" },
        { id = 2, label = "|cfffbbf24Героический|r", full = "Героический (5 игроков)" },
    }, 184, 190, TalorianTP_SetDungeonDiff)
    f.dungeonSingleDiffBtn = makeSingleDiffBtn(374, "|cff9fe88aЕдиная сложность (обычный режим)|r")

    -- 4 быстрые кнопки топ-рейдов (ЦЛК, ИК, РС, Накс) - SECURE ACTION!
    local quickRaids = {
        { name = "Цитадель Ледяной Короны", label = "ЦЛК" },
        { name = "Испытание крестоносца",   label = "ИК" },
        { name = "Рубиновое святилище",     label = "РС" },
        { name = "Наксрамас",               label = "Накс" },
    }
    f.quickRaidBtns = {}
    local quickX = rDiffX + 12
    for _, qr in ipairs(quickRaids) do
        local qBtn = CreateFrame("Button", nil, diffBar, "SecureActionButtonTemplate")
        qBtn:SetSize(60, 22)
        qBtn:SetPoint("LEFT", quickX, 0)
        PS.StyleBtn(qBtn, "dark")
        qBtn.destName = qr.name

        if not TalorianTP.IsCombatLocked() then
            qBtn:SetAttribute("type", "macro")
            qBtn:SetAttribute("macrotext", BuildTalorianSecureMacro(true))
        else
            TalorianTP._pendingSecureInit = true
        end
        qBtn:RegisterForClicks("LeftButtonUp")

        qBtn.txt = PS.MakeText(qBtn, "B", 11.5)
        qBtn.txt:SetPoint("CENTER", 0, 0)
        qBtn.txt:SetText("|cffffd200" .. qr.label .. "|r")

        local qProgBg = CreateFrame("Frame", nil, qBtn)
        qProgBg:SetPoint("TOPLEFT", qBtn, "BOTTOMLEFT", 2, -1)
        qProgBg:SetPoint("TOPRIGHT", qBtn, "BOTTOMRIGHT", -2, -1)
        qProgBg:SetHeight(3)
        qProgBg:SetBackdrop(PS.BD_SOLID_1)
        qProgBg:SetBackdropColor(0.05, 0.05, 0.08, 0.78)
        qProgBg:SetBackdropBorderColor(0.32, 0.27, 0.16, 0.28)
        local qProgFill = qProgBg:CreateTexture(nil, "OVERLAY")
        qProgFill:SetPoint("TOPLEFT", qProgBg, "TOPLEFT", 1, -1)
        qProgFill:SetPoint("BOTTOMLEFT", qProgBg, "BOTTOMLEFT", 1, 1)
        qProgFill:SetTexture("Interface\\Buttons\\WHITE8X8")
        qProgFill:SetVertexColor(0.22, 0.88, 0.42, 0.95)
        qProgFill:Hide()
        qProgBg:Hide()
        qBtn.progBg = qProgBg
        qBtn.progFill = qProgFill
        qBtn._progMaxW = 54

        qBtn:SetScript("PreClick", function(self) UpdateSecureBtnMacro(self) end)
        qBtn:SetScript("PostClick", function(self, _, down)
            if down then
                SummonTalorianIfNeeded(true)
                CheckAndMarkTalorian()
            elseif self.destName then
                TalorianTP_SetTarget(self.destName)
                CheckAndMarkTalorian()
            end
        end)
        qBtn:SetScript("OnEnter", nil)
        table.insert(f.quickRaidBtns, qBtn)
        quickX = quickX + 64
    end

    local fourMacroBtn = CreateFrame("Button", nil, diffBar)
    fourMacroBtn:SetSize(52, 22)
    fourMacroBtn:SetPoint("LEFT", quickX + 4, 0)
    PS.StyleBtn(fourMacroBtn, "dark")
    local fmtTxt = PS.MakeText(fourMacroBtn, "B", 11)
    fmtTxt:SetPoint("CENTER", 0, 0)
    fmtTxt:SetText("|cffffd200+4M|r")
    fourMacroBtn.txt = fmtTxt
    fourMacroBtn:SetScript("OnClick", function() TalorianTP_CreateMacro_TopRaids() end)
    fourMacroBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("Создать 4 топ-рейд макроса персонажа", 1, 0.82, 0)
        GameTooltip:AddLine("Создает макросы: T_ЦЛК, T_ИК, T_РС, T_Накс во вкладке персонажа (/macro).", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)
    fourMacroBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.fourMacroBtn = fourMacroBtn

    function f:UpdateDiffHighlight()
        UI.PaintActiveGroup(self.raidDiffBtns, TalorianTP_DB and TalorianTP_DB.raidDiff or 1, 0.35)
        UI.PaintActiveGroup(self.dungeonDiffBtns, TalorianTP_DB and TalorianTP_DB.dungeonDiff or 1, 0.35)
    end

    function f:UpdateDiffButtonCounts(preList, preZaMap)
        local activeTab = TalorianTP_DB and TalorianTP_DB.activeTab or 1
        if activeTab ~= 1 and activeTab ~= 2 then return end
        local ap = rawget(_G, "AttuneParser")
        local selDest = FindDestByName(TalorianTP_DB and TalorianTP_DB.targetRaid)
        if activeTab == 1 then
            UI.UpdateRaidDiffCounts(self, ap, selDest, preList, preZaMap)
        else
            UI.UpdateDungeonDiffCounts(self, ap, selDest, preList, preZaMap)
        end
    end
end

function UI.BuildEraBar(f, defs, btnW, dbKey, onSelectFn, needTip)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 16, -138)
    bar:SetPoint("TOPRIGHT", -16, -138)
    bar:SetHeight(24)

    local btns = {}
    for i, ed in ipairs(defs) do
        local eBtn = CreateFrame("Button", nil, bar)
        eBtn:SetSize(btnW, 21)
        eBtn:SetPoint("LEFT", (i - 1) * (btnW + 5), 0)
        PS.StyleTab(eBtn, "dark")
        eBtn.id = ed.id
        local txt = PS.MakeText(eBtn, "B", 11.5)
        txt:SetPoint("CENTER", 0, 0)
        txt:SetText(ed.label)
        eBtn.txt = txt
        eBtn:SetScript("OnClick", function()
            TalorianTP_DB[dbKey] = ed.id
            onSelectFn()
            f:UpdateDiffHighlight()
            if f.RefreshButtons then f:RefreshButtons() end
        end)
        table.insert(btns, eBtn)
    end

    local nb = CreateFrame("Button", nil, bar)
    nb:SetSize(166, 21)
    nb:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    PS.StylePill(nb, "dark")
    local nbt = PS.MakeText(nb, "B", 11)
    nbt:SetPoint("CENTER", 0, 0)
    nbt:SetText("Только нужные")
    nb.txt = nbt
    nb:SetScript("OnClick", function()
        TalorianTP_DB.onlyNeeded = not (TalorianTP_DB.onlyNeeded == true)
        if f.RefreshButtons then f:RefreshButtons() end
    end)
    nb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("|cfffbbf24Фильтр «Только нужные»|r")
        GameTooltip:AddLine(needTip, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    nb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return bar, btns, nb
end

function UI.BuildTabsAndEraBars(f)
    local capCount = #GetCurrentCapitalList()
    local tabDefs = {
        { id = 1, label = "Рейды (" .. #RAID_DESTS .. ")",
          tip = "Телепорты ко входам в рейды. Выберите карточку и нажмите ПКМ по Талориану; зеленым отмечены рейды с активным КД, снизу виден прогресс поглощения вещей." },
        { id = 2, label = "Подземелья (52)",
          tip = "Подземелья на 5 игроков по дополнениям (WotLK, TBC, Классика). Выберите дополнение, режим сложности и кликните по нужному инсту." },
        { id = 3, label = "Столицы и VIP (" .. capCount .. ")",
          tip = "Быстрое перемещение в столицы фракций, нейтральные города, Танарис и VIP-зону сервера." },
        { id = 4, label = "Настройки",
          tip = "Клавиша взаимодействия с Талорианом, автопризыв, метка, сортировка карточек и настройка видимости блоков интерфейса." },
        { id = 5, label = "Спутники и Наборы",
          tip = "Пульт управления сервером без ручных макросов: автобаффы Талориана, сейф золота, бонусы Пепе на голову, сложность 1-4 и наборы талантов." },
    }
    f.tabs = {}
    local tabW = (MAIN_W - 32 - 16) / 5
    for i, td in ipairs(tabDefs) do
        local tab = CreateFrame("Button", nil, f)
        tab:SetSize(tabW, 26)
        tab:SetPoint("TOPLEFT", 16 + (i - 1) * (tabW + 4), -108)
        PS.StyleTab(tab, "dark")
        tab.id = td.id
        local txt = PS.MakeText(tab, "B", 12.5)
        txt:SetPoint("CENTER", 0, 0)
        txt:SetText(td.label)
        tab.txt = txt
        tab:SetScript("OnClick", function()
            TalorianTP_DB.activeTab = td.id
            f:SwitchTab(td.id)
        end)
        tab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(td.label, 1, 0.82, 0)
            if td.tip then GameTooltip:AddLine(td.tip, 0.90, 0.90, 0.90, true) end
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
        table.insert(f.tabs, tab)
    end

    local cntW, cntT, cntC = 0, 0, 0
    for _, r in ipairs(RAID_DESTS) do
        if r.exp == "WotLK" then cntW = cntW + 1
        elseif r.exp == "TBC" then cntT = cntT + 1
        elseif r.exp == "Classic" then cntC = cntC + 1 end
    end
    f.raidEraBar, f.raidEraBtns, f.needRaidBtn = UI.BuildEraBar(f, {
        { id = "All",     label = "Все рейды (" .. #RAID_DESTS .. ")" },
        { id = "WotLK",   label = "WotLK (" .. cntW .. ")" },
        { id = "TBC",     label = "Burning Crusade (" .. cntT .. ")" },
        { id = "Classic", label = "Классика (" .. cntC .. ")" },
    }, 148, "raidEra", function() f:UpdateRaidEraHighlight() end,
        "Скрывает рейды и подземелья, где все вещи уже освоены на 90% или нет выбранной сложности.")

    f.dungeonEraBar, f.eraBtns, f.needDungBtn = UI.BuildEraBar(f, {
        { id = "WotLK",   label = "WotLK (" .. #DUNGEONS_WOTLK .. ")" },
        { id = "TBC",     label = "Burning Crusade (" .. #DUNGEONS_TBC .. ")" },
        { id = "Classic", label = "Классика (" .. #DUNGEONS_VANILLA .. ")" },
    }, 192, "dungeonEra", function() f:UpdateDungeonEraHighlight() end,
        "Скрывает подземелья, где все вещи уже освоены на 90% или нет выбранной сложности.")

    function f:UpdateRaidEraHighlight()
        UI.PaintActiveGroup(self.raidEraBtns, TalorianTP_DB and TalorianTP_DB.raidEra or "All")
    end
    function f:UpdateDungeonEraHighlight()
        UI.PaintActiveGroup(self.eraBtns, TalorianTP_DB and TalorianTP_DB.dungeonEra or "WotLK")
    end
end

function UI.BuildDestCard(contentFrame, i, cols, btnW, btnH)
    local col = (i - 1) % cols
    local row = math.floor((i - 1) / cols)

    local btn = CreateFrame("Button", "TalorianDestBtn_" .. i, contentFrame, "SecureActionButtonTemplate")
    btn:SetSize(btnW, btnH)
    btn:SetPoint("TOPLEFT", col * (btnW + 6), -row * (btnH + 7))
    btn:SetBackdrop(PS.BD_SOLID_1)
    PS.StyleCardRow(btn)

    local hlTex = btn:CreateTexture(nil, "HIGHLIGHT")
    hlTex:SetAllPoints()
    hlTex:SetTexture("Interface\\Buttons\\WHITE8X8")
    hlTex:SetVertexColor(0.95, 0.78, 0.34, 0.08)
    btn._hlTex = hlTex

    local selBar = btn:CreateTexture(nil, "OVERLAY")
    selBar:SetWidth(2)
    selBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -4)
    selBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 4)
    selBar:SetTexture("Interface\\Buttons\\WHITE8X8")
    selBar:SetVertexColor(0.95, 0.78, 0.34, 0.90)
    selBar:Hide()
    btn.selBar = selBar

    if not TalorianTP.IsCombatLocked() then
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("shift-type1", "")
        btn:SetAttribute("macrotext", BuildTalorianSecureMacro(true))
    else
        TalorianTP._pendingSecureInit = true
    end
    btn:RegisterForClicks("LeftButtonUp")

    local ic = btn:CreateTexture(nil, "ARTWORK")
    ic:SetSize(26, 26)
    ic:SetPoint("LEFT", 7, 1)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = ic

    local icRim = CreateFrame("Frame", nil, btn)
    icRim:SetPoint("TOPLEFT", ic, "TOPLEFT", -1, 1)
    icRim:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 1, -1)
    icRim:SetBackdrop(PS.BD_EDGE_1)
    icRim:SetBackdropBorderColor(0.45, 0.38, 0.25, 0.30)

    local t = PS.MakeText(btn, "B", 12)
    t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 6, -1)
    t:SetPoint("RIGHT", btn, "RIGHT", -96, 0)
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    btn.title = t

    local sub = PS.MakeText(btn, "R", 11, "GameFontDisableSmall")
    sub:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 6, 1)
    sub:SetPoint("RIGHT", btn, "RIGHT", -96, 0)
    sub:SetJustifyH("LEFT")
    if sub.SetWordWrap then sub:SetWordWrap(false) end
    btn.subtitle = sub

    local statBadge = PS.MakeText(btn, "B", 11.5)
    statBadge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -32, -4)
    statBadge:SetJustifyH("RIGHT")
    btn.statBadge = statBadge

    local badge = PS.MakeText(btn, "R", 11)
    badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -32, 6)
    badge:SetJustifyH("RIGHT")
    btn.badge = badge

    local progBg = CreateFrame("Frame", nil, btn)
    progBg:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 8, 2)
    progBg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -8, 2)
    progBg:SetHeight(3)
    progBg:SetBackdrop(PS.BD_FILL)
    progBg:SetBackdropColor(0.03, 0.03, 0.05, 0.72)

    local progBarTex = PS.PbgTex("bar_fill", "Interface\\Buttons\\WHITE8X8")
    local progAbsFill = progBg:CreateTexture(nil, "ARTWORK")
    progAbsFill:SetPoint("TOPLEFT", progBg, "TOPLEFT", 0, 0)
    progAbsFill:SetPoint("BOTTOMLEFT", progBg, "BOTTOMLEFT", 0, 0)
    progAbsFill:SetTexture(progBarTex)
    progAbsFill:SetVertexColor(0.85, 0.58, 0.14, 0.55)
    progAbsFill:Hide()

    local progFill = progBg:CreateTexture(nil, "OVERLAY")
    progFill:SetPoint("TOPLEFT", progBg, "TOPLEFT", 0, 0)
    progFill:SetPoint("BOTTOMLEFT", progBg, "BOTTOMLEFT", 0, 0)
    progFill:SetTexture(progBarTex)
    progFill:SetVertexColor(0.22, 0.88, 0.42, 0.95)
    progFill:Hide()

    progBg:Hide()
    btn.progBg = progBg
    btn.progAbsFill = progAbsFill
    btn.progFill = progFill
    btn._progMaxW = math.max(20, math.floor(btnW - 16))

    local mBtn = CreateFrame("Button", nil, btn)
    mBtn:SetSize(24, 18)
    mBtn:SetPoint("RIGHT", btn, "RIGHT", -5, 0)
    PS.StyleBtn(mBtn, "dark")
    local mTxt = PS.MakeText(mBtn, "B", 10.5)
    mTxt:SetPoint("CENTER", 0, 0)
    mTxt:SetText("|cffffd200+M|r")
    mBtn.txt = mTxt

    mBtn:SetScript("OnClick", function()
        if not btn.destData then return end
        local mTag = GetDestMacroTag(btn.destData.name)
        if GetCharMacroIndex(mTag) then
            if DeleteCharMacro(mTag) then
                TalorianTP.Print("Макрос |cffffffff" .. mTag .. "|r удален.")
            end
        else
            TalorianTP_ToggleMacroForDest(btn.destData.name)
        end
        if mainUI and mainUI.RefreshButtons then mainUI:RefreshButtons() end
    end)
    mBtn:SetScript("OnEnter", function(self)
        self:SetAlpha(1.0)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        if btn.destData then
            local mTag = GetDestMacroTag(btn.destData.name)
            if GetCharMacroIndex(mTag) then
                GameTooltip:AddLine("Макрос: " .. mTag .. " [Создан]", 0.2, 1, 0.4)
                GameTooltip:AddLine("Клик: удалить макрос персонажа", 1, 0.5, 0.5)
            else
                GameTooltip:AddLine("Создать макрос", 1, 0.82, 0)
                GameTooltip:AddLine("Клик: создать " .. mTag .. " в макросах персонажа (/macro)", 0.9, 0.9, 0.9)
            end
        end
        GameTooltip:Show()
    end)
    mBtn:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        if btn.destData and GetCharMacroIndex(GetDestMacroTag(btn.destData.name)) then
            self:SetAlpha(1.0)
        else
            self:SetAlpha(0.58)
        end
    end)
    btn.mBtn = mBtn

    btn:SetScript("PreClick", function(self)
        if not IsShiftKeyDown() then UpdateSecureBtnMacro(self) end
    end)
    btn:SetScript("PostClick", function(self, mouseBtn, down)
        if down then
            SummonTalorianIfNeeded(true)
            CheckAndMarkTalorian()
            return
        end
        if not mouseBtn or mouseBtn == "LeftButton" then
            if IsShiftKeyDown() then
                if rawget(_G, "AttuneAtlas_Toggle") then
                    AttuneAtlas_Toggle()
                    local af = rawget(_G, "AttuneAtlasFrame")
                    if af and af:IsShown() then RaiseFrameFront(af) end
                end
            else
                if self.destData then TalorianTP_SetTarget(self.destData.name) end
                CheckAndMarkTalorian()
            end
        end
    end)
    btn:SetScript("OnEnter", function(self) ShowDestTooltip(self) end)
    btn:SetScript("OnLeave", function()
        if hoveredCardBtn == btn then hoveredCardBtn = nil end
        GameTooltip:Hide()
    end)

    return btn
end

function UI.BuildCardGrid(f)
    local contentFrame = CreateFrame("Frame", nil, f)
    contentFrame:SetPoint("TOPLEFT", 16, -162)
    contentFrame:SetPoint("BOTTOMRIGHT", -16, 44)
    f.contentFrame = contentFrame

    local eb = CreateFrame("Frame", nil, contentFrame)
    eb:SetSize(380, 82)
    eb:SetPoint("CENTER", contentFrame, "CENTER", 0, 14)
    eb:Hide()
    local et = PS.MakeText(eb, "R", 12)
    et:SetPoint("TOP", eb, "TOP", 0, -4)
    et:SetWidth(368)
    et:SetJustifyH("CENTER")
    et:SetText("|cff94a3b8Все инсты в этой выборке уже закрыты или недоступны для текущей сложности.|r")
    local rb = CreateFrame("Button", nil, eb)
    rb:SetSize(166, 24)
    rb:SetPoint("BOTTOM", eb, "BOTTOM", 0, 4)
    PS.StyleBtn(rb, "dark")
    local rbt = PS.MakeText(rb, "B", 11.5)
    rbt:SetPoint("CENTER", 0, 0)
    rbt:SetText("Показать все инсты")
    rb:SetScript("OnClick", function()
        TalorianTP_DB.onlyNeeded = false
        if f.RefreshButtons then f:RefreshButtons() end
    end)
    f._emptyBox = eb

    local COLS, ROWS = 3, 8
    local btnW, btnH = (MAIN_W - 32 - 12) / COLS, 38
    f.destButtons = {}
    for i = 1, (COLS * ROWS) do
        table.insert(f.destButtons, UI.BuildDestCard(contentFrame, i, COLS, btnW, btnH))
    end

    TalorianTP._BuildSettingsPanel(f, contentFrame)
    f.serverPanel = (type(TalorianTP.BuildServerCtrlPanel) == "function")
        and TalorianTP.BuildServerCtrlPanel(contentFrame, f)
        or CreateFrame("Frame", nil, contentFrame)
end

function UI.HideDiffAndEraBars(f, inCombat)
    f.raidEraBar:Hide()
    f.dungeonEraBar:Hide()
    f.diffLabel:Hide()
    for _, rb in ipairs(f.raidDiffBtns) do rb:Hide() end
    for _, db in ipairs(f.dungeonDiffBtns) do db:Hide() end
    if f.raidSingleDiffBtn then f.raidSingleDiffBtn:Hide() end
    if f.dungeonSingleDiffBtn then f.dungeonSingleDiffBtn:Hide() end
    if not inCombat then
        for _, qb in ipairs(f.quickRaidBtns) do qb:Hide() end
    end
    f.fourMacroBtn:Hide()
end

function UI.RenderDestCardProgress(btn, data, curD, showCardProg, ap, zaCache)
    if not (showCardProg and ap and ap.GetZoneAnalysis and data.attune) then
        btn.badge:SetText("")
        if btn.statBadge then btn.statBadge:SetText("") end
        if btn.progBg then btn.progBg:Hide() end
        return
    end
    local za = TalorianTP.GetZoneAnalysisCached(data, curD, ap, zaCache, true)
    if za and za.modeAvailable == false then
        btn.badge:SetText("|cff666666-|r")
        btn.badge:SetTextColor(0.5, 0.5, 0.5, 1)
        if btn.statBadge then btn.statBadge:SetText("|cff666666Нет сложности|r") end
        if btn.progBg then btn.progBg:Hide() end
        return
    end
    if not (za and za.totalPool and za.totalPool > 0) then
        btn.badge:SetText("")
        if btn.statBadge then btn.statBadge:SetText("") end
        if btn.progBg then btn.progBg:Hide() end
        return
    end

    local remStats = za.totalRemainStats or 0
    local nNew = za.newCount or 0
    local nForge = za.forgeCount or 0
    local doneCnt = za.completedCount or 0
    local donePct = AP.Rules.Progress(doneCnt, za.totalPool)
    local absCnt = math.max(doneCnt, math.min(za.totalPool, doneCnt + nForge))
    local absPct = AP.Rules.Progress(absCnt, za.totalPool)
    local pCol = (donePct >= 100) and "|cff4ade80"
        or (donePct >= 75 and "|cffa3e635"
        or (donePct >= 35 and "|cfffbbf24" or "|cff7dd3fc"))
    btn.subtitle:SetText(string.format("%s%d%%|r |cff94a3b8(%d/%d)|r  |cff475569-|r  |cff94a3b8%s|r",
        pCol, donePct, doneCnt, za.totalPool, data.short or data.exp))

    UI.UpdateProgressBarWidget(btn, donePct, absPct)

    btn.badge:SetTextColor(1, 1, 1, 1)
    if nNew == 0 and nForge == 0 then
        btn.badge:SetText(string.format("|cff4ade80%d / %d|r", doneCnt, za.totalPool))
        if btn.statBadge then btn.statBadge:SetText("|cff4ade80Готово 100%|r") end
        return
    end

    if nNew > 0 and nForge > 0 then
        btn.badge:SetText(string.format("|cff4ade80+%d нов.|r  |cfffbbf24%d ков.|r", nNew, nForge))
    elseif nNew > 0 then
        btn.badge:SetText(string.format("|cff4ade80+%d новых|r", nNew))
    else
        btn.badge:SetText(string.format("|cfffbbf24%d ковки|r", nForge))
    end
    if btn.statBadge then
        if za.totalRemainStats == nil or (za.progressReady == false and not za._fromSnapshot) then
            btn.statBadge:SetText("Загрузка...")
        elseif za.totalHigh and za.totalHigh ~= remStats then
            btn.statBadge:SetText("|cff38bdf8+" .. AP.GainText(remStats, za.totalHigh) .. "|r")
        elseif remStats >= 1000 then
            btn.statBadge:SetText(string.format("|cff38bdf8+%.1fк стат.|r", remStats / 1000))
        elseif remStats > 0 then
            btn.statBadge:SetText(string.format("|cff38bdf8+%d стат.|r", remStats))
        else
            btn.statBadge:SetText("")
        end
    end
end

function UI.AttachLayoutAndRefresh(f)
    function f:ApplyBlockLayout()
        TalorianTP:EnsureUIDB()
        local inCombat = TalorianTP.IsCombatLocked()
        if inCombat then TalorianTP._pendingLayoutRefresh = true end
        local hdrOn = TalorianTP:IsBlockEnabled("headerUtils")
        if self.resetBtn then if hdrOn then self.resetBtn:Show() else self.resetBtn:Hide() end end
        if self.bindBtn then if hdrOn then self.bindBtn:Show() else self.bindBtn:Hide() end end
        if self.statusBtn then if hdrOn then self.statusBtn:Show() else self.statusBtn:Hide() end end

        local curY = -48
        if TalorianTP:IsBlockEnabled("modeBar") then
            if not inCombat then
                self.modeBar:ClearAllPoints()
                self.modeBar:SetPoint("TOPLEFT", 16, curY)
                self.modeBar:SetPoint("TOPRIGHT", -16, curY)
                self.modeBar:Show()
            end
            curY = curY - 26
        elseif not inCombat then
            self.modeBar:Hide()
        end

        local srvTabOn = TalorianTP:IsBlockEnabled("tabServer")
        local visTabs = {}
        for _, tab in ipairs(self.tabs) do
            if tab.id ~= 5 or srvTabOn then
                visTabs[#visTabs + 1] = tab
                tab:Show()
            else
                tab:Hide()
            end
        end
        local nVis = math.max(1, #visTabs)
        local tW = (MAIN_W - 32 - (nVis - 1) * 4) / nVis
        for idx, tab in ipairs(visTabs) do
            tab:SetSize(tW, 24)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", 16 + (idx - 1) * (tW + 4), curY)
        end
        curY = curY - 28
        if not self._navDiv then
            local nd = self:CreateTexture(nil, "BORDER")
            nd:SetHeight(1)
            nd:SetTexture("Interface\\Buttons\\WHITE8X8")
            nd:SetVertexColor(0.62, 0.52, 0.28, 0.14)
            self._navDiv = nd
        end
        self._navDiv:ClearAllPoints()
        self._navDiv:SetPoint("TOPLEFT", 18, curY + 2)
        self._navDiv:SetPoint("TOPRIGHT", -18, curY + 2)
        self.afterTabsY = curY - 2

        if self.statusBar then
            if TalorianTP:IsBlockEnabled("bottomTools") then self.statusBar:Show() else self.statusBar:Hide() end
        end

        if TalorianTP_DB and TalorianTP_DB.activeTab == 5 and not srvTabOn then
            TalorianTP_DB.activeTab = 1
        end
        self:SwitchTab((TalorianTP_DB and TalorianTP_DB.activeTab) or 1)

        if self.serverPanel and self.serverPanel.RefreshLayout then self.serverPanel:RefreshLayout() end
        if self.UpdateSettingsUI then self:UpdateSettingsUI() end
    end

    function f:SwitchTab(tabId)
        local inCombat = TalorianTP.IsCombatLocked()
        if inCombat then
            TalorianTP._pendingLayoutRefresh = true
            local prevTab = self._activeTabId or (TalorianTP_DB and TalorianTP_DB.activeTab) or 1
            if (prevTab == 4 or prevTab == 5) ~= (tabId == 4 or tabId == 5) then
                TalorianTP_DB.activeTab = tabId
                TalorianTP.Print("|cffffd200Переключение этой вкладки завершится после выхода из боя.|r")
                return
            end
        end
        self._activeTabId = tabId
        UI.PaintActiveGroup(self.tabs, tabId)

        local y = self.afterTabsY or -108
        local showDiff = (tabId == 1 or tabId == 2) and TalorianTP:IsBlockEnabled("diffBar")
        local botPad = TalorianTP:IsBlockEnabled("bottomTools") and 46 or 14

        if showDiff and self.diffBar then
            if not inCombat then
                self.diffBar:ClearAllPoints()
                self.diffBar:SetPoint("TOPLEFT", 16, y)
                self.diffBar:SetPoint("TOPRIGHT", -16, y)
                self.diffBar:Show()
            end
            y = y - 26
        elseif self.diffBar and not inCombat then
            self.diffBar:Hide()
        end

        if tabId == 1 then
            self.raidEraBar:ClearAllPoints()
            self.raidEraBar:SetPoint("TOPLEFT", 16, y)
            self.raidEraBar:SetPoint("TOPRIGHT", -16, y)
            self.raidEraBar:Show()
            self:UpdateRaidEraHighlight()
            y = y - 26
            self.dungeonEraBar:Hide()
            if showDiff then
                self.diffLabel:Show()
                for _, db in ipairs(self.dungeonDiffBtns) do db:Hide() end
                if self.dungeonSingleDiffBtn then self.dungeonSingleDiffBtn:Hide() end
                if not inCombat then
                    for _, qb in ipairs(self.quickRaidBtns) do qb:Show() end
                end
                self.fourMacroBtn:Show()
            end
            self.settingsPanel:Hide()
            if self.serverPanel then self.serverPanel:Hide() end
            if not inCombat then for _, btn in ipairs(self.destButtons) do btn:Show() end end
        elseif tabId == 2 then
            self.raidEraBar:Hide()
            self.dungeonEraBar:ClearAllPoints()
            self.dungeonEraBar:SetPoint("TOPLEFT", 16, y)
            self.dungeonEraBar:SetPoint("TOPRIGHT", -16, y)
            self.dungeonEraBar:Show()
            self:UpdateDungeonEraHighlight()
            y = y - 26
            if showDiff then
                self.diffLabel:Show()
                for _, rb in ipairs(self.raidDiffBtns) do rb:Hide() end
                if self.raidSingleDiffBtn then self.raidSingleDiffBtn:Hide() end
                if not inCombat then
                    for _, qb in ipairs(self.quickRaidBtns) do qb:Hide() end
                end
                self.fourMacroBtn:Hide()
            end
            self.settingsPanel:Hide()
            if self.serverPanel then self.serverPanel:Hide() end
            if not inCombat then for _, btn in ipairs(self.destButtons) do btn:Show() end end
        elseif tabId == 3 then
            UI.HideDiffAndEraBars(self, inCombat)
            self.settingsPanel:Hide()
            if self.serverPanel then self.serverPanel:Hide() end
            if not inCombat then for _, btn in ipairs(self.destButtons) do btn:Show() end end
        elseif tabId == 4 then
            UI.HideDiffAndEraBars(self, inCombat)
            if not inCombat then for _, btn in ipairs(self.destButtons) do btn:Hide() end end
            if self.serverPanel then self.serverPanel:Hide() end
            if self.UpdateSettingsUI then self:UpdateSettingsUI() end
            self.settingsPanel:Show()
        elseif tabId == 5 then
            UI.HideDiffAndEraBars(self, inCombat)
            if not inCombat then for _, btn in ipairs(self.destButtons) do btn:Hide() end end
            self.settingsPanel:Hide()
            if self.serverPanel then
                self.serverPanel:Show()
                if self.serverPanel.RefreshLayout then self.serverPanel:RefreshLayout() end
                if self.serverPanel.Refresh then self.serverPanel:Refresh() end
            end
        end

        if not inCombat then
            self.contentFrame:ClearAllPoints()
            self.contentFrame:SetPoint("TOPLEFT", 16, y)
            self.contentFrame:SetPoint("BOTTOMRIGHT", -16, botPad)
        end
        if tabId ~= 4 then UI.ClearSettingsEditFocus() end

        self:UpdateDiffHighlight()
        self:RefreshButtons()
    end

    function f:RefreshButtons(selectionOnly)
        local activeTab = TalorianTP_DB and TalorianTP_DB.activeTab or 1
        if activeTab == 4 or activeTab == 5 then return end

        local targetRaid = TalorianTP_DB and TalorianTP_DB.targetRaid or "Цитадель Ледяной Короны"
        local raidDiff = TalorianTP_DB and TalorianTP_DB.raidDiff or 1
        local dungeonDiff = TalorianTP_DB and TalorianTP_DB.dungeonDiff or 1
        local ap = rawget(_G, "AttuneParser")
        local showCardProg = TalorianTP:IsBlockEnabled("cardProgress")
        local eraKey = (activeTab == 1 and (TalorianTP_DB and TalorianTP_DB.raidEra or "All"))
            or (activeTab == 2 and (TalorianTP_DB and TalorianTP_DB.dungeonEra or "WotLK")) or ""
        local onlyNeed = (TalorianTP_DB and TalorianTP_DB.onlyNeeded == true) and "1" or "0"
        local renderSig = string.format("%s:%s:%s:%s:%s:%s:%s:%s",
            tostring(activeTab), eraKey, tostring(raidDiff), tostring(dungeonDiff),
            onlyNeed, showCardProg and "1" or "0",
            tostring(TalorianTP._lockEpoch or 0), tostring((ap and ap._zoneEpoch) or 0))

        if selectionOnly and self._lastRenderSig == renderSig and type(self._lastList) == "table" then
            for slotIdx = 1, #self.destButtons do
                local btn = self.destButtons[slotIdx]
                local data = self._lastList[slotIdx]
                if data and btn.destData then
                    PS.PaintCardRow(btn, data.name == targetRaid, btn._cachedLock == true)
                end
            end
            if self.UpdateDiffButtonCounts then
                self:UpdateDiffButtonCounts(self._lastList, self._lastZaCache)
            end
            return
        end

        if self.tabs and self.tabs[3] and self.tabs[3].txt then
            self.tabs[3].txt:SetText("Столицы и VIP (" .. #GetCurrentCapitalList() .. ")")
        end

        local currentList = (activeTab == 2 and GetCurrentDungeonList())
            or (activeTab == 3 and GetCurrentCapitalList())
            or GetCurrentRaidList()

        local inCombat = TalorianTP.IsCombatLocked()
        if inCombat then TalorianTP._pendingLayoutRefresh = true end
        local zaCache = {}

        for slotIdx = 1, #self.destButtons do
            local btn = self.destButtons[slotIdx]
            local data = currentList[slotIdx]
            if data then
                btn.destData = data
                btn.icon:SetTexture(ResolveIcon(data.icon))
                btn.title:SetText(data.name)
                btn.subtitle:SetText(data.subText or (data.exp .. " - " .. data.short))

                local curD = data.isRaid and raidDiff or dungeonDiff
                local isSelected = (data.name == targetRaid)
                local hasLock = IsInstanceLocked(data.name, curD, data.isRaid, data.exp, data.aliases)
                btn._cachedLock = hasLock
                PS.PaintCardRow(btn, isSelected, hasLock)

                UI.RenderDestCardProgress(btn, data, curD, showCardProg, ap, zaCache)

                local sTxt = btn.statBadge and btn.statBadge:GetText() or ""
                local bTxt = btn.badge and btn.badge:GetText() or ""
                local sW = (sTxt ~= "" and btn.statBadge.GetStringWidth and (btn.statBadge:GetStringWidth() or 0)) or 0
                local bW = (bTxt ~= "" and btn.badge.GetStringWidth and (btn.badge:GetStringWidth() or 0)) or 0
                local tPad = (sW > 0) and (36 + math.ceil(sW)) or 32
                local bPad = (bW > 0) and (36 + math.ceil(bW)) or 32
                btn.title:ClearAllPoints()
                btn.title:SetPoint("TOPLEFT", btn.icon, "TOPRIGHT", 6, -1)
                btn.title:SetPoint("RIGHT", btn, "RIGHT", -tPad, 0)
                btn.subtitle:ClearAllPoints()
                btn.subtitle:SetPoint("BOTTOMLEFT", btn.icon, "BOTTOMRIGHT", 6, 1)
                btn.subtitle:SetPoint("RIGHT", btn, "RIGHT", -bPad, 0)

                local mTag = GetDestMacroTag(data.name)
                if GetCharMacroIndex(mTag) then
                    PS.PaintBtn(btn.mBtn, "green")
                    btn.mBtn:SetAlpha(0.92)
                    btn.mBtn.txt:SetText("|cff4ade80-M|r")
                else
                    PS.PaintBtn(btn.mBtn, "dark")
                    btn.mBtn:SetAlpha(0.40)
                    btn.mBtn.txt:SetText("|cff64748b+M|r")
                end
                if not inCombat then btn:Show() end
            else
                btn.destData = nil
                btn._cachedLock = false
                if not inCombat then btn:Hide() end
            end
        end

        if self.quickRaidBtns then
            for _, qBtn in ipairs(self.quickRaidBtns) do
                local dest = qBtn.destName and FindDestByName(qBtn.destName) or nil
                local za = (showCardProg and dest and dest.attune) and TalorianTP.GetZoneAnalysisCached(dest, raidDiff, ap, zaCache, true) or nil
                if qBtn.progBg and za and za.totalPool and za.totalPool > 0 and za.modeAvailable ~= false then
                    local qDone = za.completedCount or 0
                    local pct = AP.Rules.Progress(qDone, za.totalPool)
                    local qAbs = math.max(qDone, math.min(za.totalPool, qDone + (za.forgeCount or 0)))
                    UI.UpdateProgressBarWidget(qBtn, pct, AP.Rules.Progress(qAbs, za.totalPool))
                elseif qBtn.progBg then
                    qBtn.progBg:Hide()
                end
            end
        end

        self:UpdateResetCDHighlight()
        local onNeed = TalorianTP_DB and TalorianTP_DB.onlyNeeded == true
        local nLabel = onNeed and ("|cff4ade80Только нужные (" .. #currentList .. ")|r") or "|cff94a3b8Только нужные|r"
        for _, nb in ipairs({ self.needRaidBtn, self.needDungBtn }) do
            if nb then
                PS.PaintBtn(nb, onNeed and "green" or "dark")
                nb.txt:SetText(nLabel)
            end
        end
        if self._emptyBox then
            if activeTab <= 2 and #currentList == 0 then self._emptyBox:Show() else self._emptyBox:Hide() end
        end
        if self.UpdateDiffButtonCounts then self:UpdateDiffButtonCounts(currentList, zaCache) end
        self._lastRenderSig = renderSig
        self._lastList = currentList
        self._lastZaCache = zaCache
    end
end

function UI.BuildStatusBar(f)
    local statusBar = CreateFrame("Frame", nil, f)
    statusBar:SetPoint("BOTTOMLEFT", 16, 10)
    statusBar:SetPoint("BOTTOMRIGHT", -16, 10)
    statusBar:SetHeight(24)
    f.statusBar = statusBar

    local statusNote = PS.MakeText(statusBar, "R", 11.5)
    statusNote:SetPoint("LEFT", 0, 0)
    statusNote:SetJustifyH("LEFT")
    if statusNote.SetWordWrap then statusNote:SetWordWrap(false) end
    f.statusNote = statusNote

    function f:UpdateStatusNote()
        local _, foundPet = IsTalorianSummoned()
        if not foundPet then
            self.statusNote:SetText("|cffff9494Талориан не призван|r |cff64748b- сейчас доступен только просмотр прогресса вещей|r")
            return
        end
        local k = TalorianTP_DB and TalorianTP_DB.interactKey or "ъ"
        local en = TalorianTP_DB and TalorianTP_DB.enabled and "|cff4ade80ВКЛ|r" or "|cfff87171ВЫКЛ|r"
        self.statusNote:SetText("|cff94a3b8Бинд|r |cffffffff[" .. k .. "]|r (" .. en .. ")  |cff475569-|r  |cff94a3b8Метка|r " .. ICON_DIAMOND .. "  |cff475569-|r  |cff64748bЛКМ по карточке: цель, ПКМ по спутнику: ТП|r")
    end

    local createDestMacroBtn = CreateFrame("Button", nil, statusBar)
    createDestMacroBtn:SetSize(192, 22)
    createDestMacroBtn:SetPoint("RIGHT", 0, 0)
    PS.StyleBtn(createDestMacroBtn, "dark")
    local cdmTxt = PS.MakeText(createDestMacroBtn, "B", 11.5)
    cdmTxt:SetPoint("CENTER", 0, 0)
    cdmTxt:SetText("|cfff7dfb5Создать макрос|r")
    createDestMacroBtn.txt = cdmTxt
    createDestMacroBtn:SetScript("OnClick", function() TalorianTP_ToggleMacroForDest() end)
    createDestMacroBtn:SetScript("OnEnter", function(self)
        local cur = TalorianTP_DB and TalorianTP_DB.targetRaid or "Цитадель Ледяной Короны"
        local tag = GetDestMacroTag(cur)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        if GetCharMacroIndex(tag) then
            GameTooltip:AddLine("Макрос " .. tag .. " уже создан", 0.2, 1, 0.4)
            GameTooltip:AddLine("Клик: удалить макрос для " .. cur, 1, 0.5, 0.5)
        else
            GameTooltip:AddLine("Создать макрос для " .. cur, 1, 0.82, 0)
            GameTooltip:AddLine("Создаст макрос " .. tag .. " в /macro (призыв Талориана + телепорт).", 0.9, 0.9, 0.9, true)
        end
        GameTooltip:Show()
    end)
    createDestMacroBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.createDestMacroBtn = createDestMacroBtn

    local analysisBtn = CreateFrame("Button", nil, statusBar)
    analysisBtn:SetSize(134, 22)
    analysisBtn:SetPoint("RIGHT", createDestMacroBtn, "LEFT", -6, 0)
    PS.StyleBtn(analysisBtn, "dark")
    local abTxt = PS.MakeText(analysisBtn, "B", 11.5)
    abTxt:SetPoint("CENTER", 0, 0)
    abTxt:SetText("|cfff7dfb5Вещи по инстам|r")
    analysisBtn.txt = abTxt
    PS.AttachBtnIcon(analysisBtn, "ii_world", "Interface\\Icons\\INV_Misc_Map_01", 13)
    analysisBtn:SetScript("OnClick", function() if TalorianTP_ToggleAnalysisWindow then TalorianTP_ToggleAnalysisWindow() end end)
    analysisBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("Вещи по рейдам и подземельям", 1, 0.82, 0)
        GameTooltip:AddLine("Просмотр списка добычи по каждому инсту, процента ковки и прибавки характеристик.", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    analysisBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local atlasBtn = CreateFrame("Button", nil, statusBar)
    atlasBtn:SetSize(122, 22)
    atlasBtn:SetPoint("RIGHT", analysisBtn, "LEFT", -6, 0)
    statusNote:SetPoint("RIGHT", atlasBtn, "LEFT", -8, 0)
    PS.StyleBtn(atlasBtn, "dark")
    atlasBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local atlTxt = PS.MakeText(atlasBtn, "B", 11.5)
    atlTxt:SetPoint("CENTER", 0, 0)
    atlTxt:SetText("|cffffd200Атлас и Топ|r")
    atlasBtn.txt = atlTxt
    PS.AttachBtnIcon(atlasBtn, "ii_attune", "Interface\\Icons\\INV_Enchant_EssenceCosmicGreater", 13)

    local function toggleAtlas()
        if AP.OpenAtlas and AP:OpenAtlas() then return end
        if rawget(_G, "AttuneAtlas_Toggle") then
            AttuneAtlas_Toggle()
            local af = rawget(_G, "AttuneAtlasFrame")
            if af and af:IsShown() then RaiseFrameFront(af) end
        else
            TalorianTP.Print("Серверный Атлас Поглощения недоступен.")
        end
    end
    atlasBtn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            if AP.OpenAtlas and AP:OpenAtlas() then return end
            if rawget(_G, "AttuneAtlas_Toggle") then toggleAtlas()
            elseif TalorianTP_ToggleTopWindow then TalorianTP_ToggleTopWindow()
            else TalorianTP.Print("Серверный Атлас Поглощения недоступен.") end
        elseif type(AP.OpenUI) == "function" then
            AP:OpenUI("top")
            RaiseFrameFront(rawget(_G, "AttuneParserFrame"))
        elseif TalorianTP_ToggleTopWindow then
            TalorianTP_ToggleTopWindow()
        else
            toggleAtlas()
        end
    end)
    atlasBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("Атлас и Топ рекомендаций (AttuneParser)", 1, 0.82, 0)
        GameTooltip:AddLine("ЛКМ: открыть окно AttuneParser (Топ инстов / Путеводитель)", 0.2, 1, 0.4)
        GameTooltip:AddLine("ПКМ: открыть Атлас Поглощения", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    atlasBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function InitTalorianUI()
    if mainUI then return mainUI end

    local f = CreateFrame("Frame", "TalorianMainFrame", UIParent)
    f:SetSize(MAIN_W, 578)
    f:SetScript("OnShow", function(self)
        SummonTalorianIfNeeded(true)
        local sc = TalorianTP.serverCtrl
        -- RequestAllStates checks each state independently and paces retries.
        if sc and type(sc.RequestAllStates) == "function" then
            sc:RequestAllStates(false)
        end
        if self._skipNextShowRefresh then
            self._skipNextShowRefresh = false
            return
        end
        if self.UpdateDiffButtonCounts then self:UpdateDiffButtonCounts() end
    end)
    f:SetPoint("CENTER", 0, 0)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not TalorianTP.IsCombatLocked() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        if not TalorianTP.IsCombatLocked() then self:StopMovingOrSizing() end
    end)
    f:SetClampedToScreen(true)
    f:SetScript("OnHide", UI.ClearSettingsEditFocus)

    PS.ApplyWindow(f)
    RegisterSpecialFrame("TalorianMainFrame")

    UI.BuildHeader(f)
    UI.BuildModeBar(f)
    UI.BuildDiffBar(f)
    UI.BuildTabsAndEraBars(f)
    UI.BuildCardGrid(f)
    UI.AttachLayoutAndRefresh(f)
    UI.BuildStatusBar(f)

    f:UpdateHeaderTarget()
    f:UpdateStatusButton()
    f:UpdateBindText()
    f:UpdateModeHighlight()
    f:UpdateStatusNote()
    f:ApplyBlockLayout()

    f._skipNextShowRefresh = true
    f:HookScript("OnShow", function(self) RaiseFrameFront(self) end)
    f:Hide()
    mainUI = f
    return f
end

function TalorianTP:OpenUI(tabId)
    TalorianTP_DB = TalorianTP_DB or {}
    self:EnsureUIDB()
    if tabId then
        if tabId ~= 5 or self:IsBlockEnabled("tabServer") then
            TalorianTP_DB.activeTab = tabId
        end
    end
    if TalorianTP.IsCombatLocked() then
        TalorianTP._pendingOpenUI = tabId or true
        TalorianTP._pendingCloseUI = nil
        TalorianTP.Print("|cffffd200Окно откроется автоматически после выхода из боя.|r")
        return mainUI
    end
    TalorianTP._pendingOpenUI = nil
    TalorianTP._pendingCloseUI = nil
    local alreadyInit = (mainUI ~= nil)
    local ui = InitTalorianUI()
    if alreadyInit and ui.ApplyBlockLayout then
        ui:ApplyBlockLayout()
    end
    ui._skipNextShowRefresh = true
    ui:Show()
    RaiseFrameFront(ui)
    if TalorianTP_DB and not TalorianTP_DB.uiOnboardingDone and not self._onboardingAutoOpened then
        self._onboardingAutoOpened = true
        self:ShowOnboardingWizard(false)
    end
    return ui
end

function TalorianTP:CloseUI()
    if not mainUI or not mainUI:IsShown() then
        self._pendingCloseUI = nil
        return false
    end
    if TalorianTP.IsCombatLocked() then
        self._pendingCloseUI = true
        self._pendingOpenUI = nil
        TalorianTP.Print("|cffffd200Окно закроется автоматически после выхода из боя.|r")
        return false
    end
    self._pendingCloseUI = nil
    mainUI:Hide()
    return true
end

function TalorianTP:ToggleUI()
    if mainUI and mainUI:IsVisible() then
        return self:CloseUI()
    end
    return self:OpenUI()
end

---------------------------------------------------------------------------
-- Модальное окно захвата клавиши бинда (клавиатура и кнопки мыши)
---------------------------------------------------------------------------
local keyCaptureFrame = nil

local function CreateKeyCaptureFrame()
    if keyCaptureFrame then return keyCaptureFrame end

    local kf = CreateFrame("Frame", "TalorianKeyCaptureFrame", UIParent)
    kf:SetSize(340, 150)
    kf:SetPoint("CENTER", 0, 0)
    kf:SetFrameStrata("FULLSCREEN_DIALOG")
    kf:SetToplevel(true)
    kf:EnableMouse(true)
    kf:EnableKeyboard(true)

    PS.ApplyWindow(kf)

    local title = PS.MakeText(kf, "H", 14.5, "GameFontHighlight")
    title:SetPoint("TOP", 0, -18)
    title:SetText("|cfffce08cНазначение клавиши взаимодействия|r")

    local desc = PS.MakeText(kf, "R", 12)
    if desc.SetSpacing then desc:SetSpacing(3) end
    desc:SetPoint("TOP", 0, -48)
    desc:SetText("|cffede3c7Нажмите любую клавишу клавиатуры\nили кнопку мыши (BUTTON3, 4, 5)...|r")

    local cancelBtn = CreateFrame("Button", nil, kf)
    cancelBtn:SetSize(100, 24)
    cancelBtn:SetPoint("BOTTOM", 0, 16)
    PS.StyleBtn(cancelBtn, "red")
    local cancelTxt = PS.MakeText(cancelBtn, "B", 12)
    cancelTxt:SetPoint("CENTER", 0, 0)
    cancelTxt:SetText("Отмена")
    cancelBtn:SetScript("OnClick", function() kf:Hide() end)

    local function ApplyCapturedKey(chosenKey)
        if chosenKey and chosenKey ~= "ESCAPE" then
            if TalorianTP.IsCombatLocked() then
                TalorianTP.Print("|cffff4444Невозможно изменить бинд в бою! Повторите вне боя.|r")
                kf:Hide()
                return
            end
            local oldKey = TalorianTP_DB and TalorianTP_DB.interactKey
            if oldKey and oldKey ~= chosenKey and type(GetBindingAction) == "function" and GetBindingAction(oldKey) == "INTERACTTARGET" then
                pcall(SetBinding, oldKey)
            end
            TalorianTP_DB.interactKey = chosenKey
            TalorianTP_DB.interactKeyInited = true
            SetBinding(chosenKey, "INTERACTTARGET")
            SaveBindings(GetCurrentBindingSet())
            TalorianTP.Print("Клавиша взаимодействия установлена: |cffffd200" .. chosenKey .. "|r")
            if mainUI and mainUI.UpdateBindText then mainUI:UpdateBindText() end
            if mainUI and mainUI.UpdateStatusNote then mainUI:UpdateStatusNote() end
        end
        kf:Hide()
    end

    kf:SetScript("OnShow", function(self)
        if self.EnableKeyboard then self:EnableKeyboard(true) end
    end)
    kf:SetScript("OnHide", function(self)
        if self.EnableKeyboard then self:EnableKeyboard(false) end
    end)

    kf:SetScript("OnKeyDown", function(self, key)
        if not key or key == "UNKNOWN" or key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then
            return
        end
        if key == "ESCAPE" then
            self:Hide()
        else
            ApplyCapturedKey(key)
        end
    end)

    kf:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" or button == "RightButton" then
            return
        end
        local mapped = (button == "MiddleButton" and "BUTTON3") or (type(button) == "string" and button:upper()) or button
        ApplyCapturedKey(mapped)
    end)

    kf:Hide()
    keyCaptureFrame = kf
    return kf
end

function TalorianTP_StartKeyCapture()
    local kf = CreateKeyCaptureFrame()
    kf:Show()
    if kf.EnableKeyboard then kf:EnableKeyboard(true) end
end

---------------------------------------------------------------------------
-- Кнопка миникарты
---------------------------------------------------------------------------
local function UpdateMinimapPos(btn)
    if not btn or not Minimap then return end
    local angle = math.rad(TalorianTP_DB and TalorianTP_DB.minimapPos or 192)
    local radius = 80
    local x = math.cos(angle) * radius
    local y = math.sin(angle) * radius
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local minimapButton = nil

local function CreateMinimapButton()
    if not Minimap then return minimapButton end
    local mmOn = (type(TalorianTP.IsBlockEnabled) ~= "function") or TalorianTP:IsBlockEnabled("minimapBtn")
    if minimapButton then
        UpdateMinimapPos(minimapButton)
        if minimapButton.UpdateVisualState then minimapButton:UpdateVisualState() end
        if mmOn then minimapButton:Show() else minimapButton:Hide() end
        return minimapButton
    end
    local btn = CreateFrame("Button", "TalorianMinimapButton", Minimap)
    btn:SetSize(31, 31)
    -- Inherit the map's stratum so ordinary panels can cover the icon.
    btn:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
    btn:EnableMouse(true)
    btn:SetMovable(true)
    btn:SetClampedToScreen(true)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 6, -6)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0, 0, 0, 0.85)
    btn._mmBg = bg

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 6, -6)
    icon:SetTexture("Interface\\Icons\\Spell_Arcane_TeleportMoonglade")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    btn._mmBorder = border
    if btn.SetHighlightTexture then
        btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    end

    function btn:UpdateVisualState()
        local en = not TalorianTP_DB or TalorianTP_DB.enabled ~= false
        if self.icon and self.icon.SetDesaturated then
            self.icon:SetDesaturated(not en)
        end
        if self._mmBorder and self._mmBorder.SetVertexColor then
            if en then
                self._mmBorder:SetVertexColor(1, 1, 1, 1)
            else
                self._mmBorder:SetVertexColor(0.55, 0.55, 0.55, 0.85)
            end
        end
    end
    btn:UpdateVisualState()

    UpdateMinimapPos(btn)

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    btn:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self:SetScript("OnUpdate", function(self)
            if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
                self:SetScript("OnUpdate", nil)
                self.isDragging = false
                return
            end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not scale or scale <= 0 then return end
            cx, cy = cx / scale, cy / scale
            local deg = math.deg(math.atan2(cy - my, cx - mx))
            if deg < 0 then deg = deg + 360 end
            TalorianTP_DB = TalorianTP_DB or {}
            TalorianTP_DB.minimapPos = deg
            UpdateMinimapPos(self)
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self.isDragging = false
    end)

    btn:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        self.isDragging = false
    end)

    btn:SetScript("OnClick", function(self, mouseBtn)
        if self.isDragging then return end
        if mouseBtn == "LeftButton" then
            TalorianTP:ToggleUI()
        elseif mouseBtn == "RightButton" then
            TalorianTP:ToggleEnabled()
        end
    end)

    btn:SetScript("OnEnter", function(self)
        local en = not TalorianTP_DB or TalorianTP_DB.enabled ~= false
        local m = (TalorianTP_DB and TalorianTP_DB.mode) or "teleport"
        local mNames = { teleport = "Телепорт", buffer = "Баффер", bank = "Банк", shop = "Магазин", auction = "Аукцион" }
        local curTgt = (TalorianTP_DB and TalorianTP_DB.targetRaid) or "Цитадель Ледяной Короны"
        local k = (TalorianTP_DB and TalorianTP_DB.interactKey) or "ъ"
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd200TalorianTP|r |cff94a3b8v" .. TALORIAN_VERSION .. "|r", 1, 1, 1)
        GameTooltip:AddLine("Статус: " .. (en and "|cff40ff40Включен|r" or "|cffff6060Выключен|r") .. " | Бинд: [|cffffffff" .. k .. "|r]", 0.92, 0.94, 0.97)
        if m == "teleport" then
            GameTooltip:AddLine("Режим: |cff38bdf8Телепорт|r -> |cffffd200" .. curTgt .. "|r", 0.92, 0.94, 0.97)
            local state = TalorianTP_DB and TalorianTP_DB.autoTeleport and "включён"
                or (TalorianTP.TeleportArmed() and "разовый перенос" or "выключен")
            GameTooltip:AddLine("Автотелепорт: " .. state, 0.92, 0.94, 0.97)
        else
            GameTooltip:AddLine("Режим: |cff38bdf8" .. (mNames[m] or m) .. "|r", 0.92, 0.94, 0.97)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff94a3b8ЛКМ: открыть или закрыть окно\nПКМ: быстро включить/выключить\nЗажать ЛКМ: перенести кнопку по кругу|r", 1, 1, 1)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    if mmOn then btn:Show() else btn:Hide() end
    minimapButton = btn
    TalorianTP._minimapBtn = btn
    return btn
end

---------------------------------------------------------------------------
-- Главный фрейм событий и запуск
---------------------------------------------------------------------------
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
eventFrame:RegisterEvent("PLAYER_FOCUS_CHANGED")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_ALIVE")
eventFrame:RegisterEvent("PLAYER_UNGHOST")
eventFrame:RegisterEvent("GOSSIP_SHOW")
eventFrame:RegisterEvent("GOSSIP_CLOSED")
eventFrame:RegisterEvent("MERCHANT_SHOW")
eventFrame:RegisterEvent("UPDATE_BINDINGS")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("UPDATE_INSTANCE_INFO")
eventFrame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
eventFrame:RegisterEvent("COMPANION_UPDATE")
eventFrame:RegisterEvent("COMPANION_LEARNED")
eventFrame:RegisterEvent("UNIT_PET")
eventFrame:RegisterEvent("UI_ERROR_MESSAGE")
eventFrame:RegisterEvent("BAG_UPDATE")
eventFrame:RegisterEvent("BANKFRAME_OPENED")
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")

local function EnsureAttuneParserBridge()
    local ap = rawget(_G, "AttuneParser")
    if not ap or not ap.RegisterCallback then return false end
    if not ap._talorianCallbacksDone then
        ap._talorianCallbacksDone = true
        local function DoUiRefresh()
            if mainUI and mainUI:IsVisible() and mainUI.RefreshButtons then
                mainUI:RefreshButtons()
            end
            if hoveredCardBtn and hoveredCardBtn:IsVisible() then
                ShowDestTooltip(hoveredCardBtn)
            end
            if _G.TalorianAnalysisFrame and _G.TalorianAnalysisFrame:IsShown() and TalorianTP_RefreshAnalysisLive then
                TalorianTP_RefreshAnalysisLive()
            end
        end
        local function OnTopMetaUpdate()
            if _G.TalorianTopFrame and _G.TalorianTopFrame:IsShown() then
                AfterOnce(0.12, TalorianTP_RefreshTopLive, "ttp_top_refresh")
            end
        end
        local function OnParserUpdate()
            InvalidateOwnedZoneCache()
            OnTopMetaUpdate()
            if (mainUI and mainUI:IsVisible()) or (hoveredCardBtn and hoveredCardBtn:IsVisible())
                or (_G.TalorianAnalysisFrame and _G.TalorianAnalysisFrame:IsShown()) then
                AfterOnce(0.15, DoUiRefresh, "ttp_ui_refresh")
            end
        end
        ap:RegisterCallback("ATTUNE_UPDATED", OnParserUpdate)
        ap:RegisterCallback("ZONE_UPDATED", OnParserUpdate)
        ap:RegisterCallback("FORGE_UPDATED", OnParserUpdate)
        ap:RegisterCallback("ITEM_SOURCES_UPDATED", OnParserUpdate)
        ap:RegisterCallback("SCAN_COMPLETE", OnParserUpdate)
        ap:RegisterCallback("MILESTONES_UPDATED", OnTopMetaUpdate)
        ap:RegisterCallback("DAILY_GIFT_UPDATED", OnTopMetaUpdate)
        ap:RegisterCallback("XP_MODIFIERS_UPDATED", OnTopMetaUpdate)
        ap:RegisterCallback("RUN_PREVIEW_UPDATED", OnTopMetaUpdate)
        ap:RegisterCallback("SETTINGS_UPDATED", function(_, key)
            if key == "scope" or key == "diffFilter" then
                OnTopMetaUpdate()
            elseif key == "excludeGreen" or key == "excludeHeavyQuests" then
                OnParserUpdate()
            end
        end)
    end
    if type(ap.RegisterTalorianBridge) == "function" and not ap._talorianBridgeDone then
        ap._talorianBridgeDone = true
        ap:RegisterTalorianBridge({
            HasPet = function()
                local isSumm, foundPet = IsTalorianSummoned()
                return foundPet == true, isSumm == true
            end,
            IsAvailable = function()
                local _, foundPet = IsTalorianSummoned()
                return foundPet == true and (not TalorianTP_DB or TalorianTP_DB.enabled ~= false)
            end,
            CanSelectZone = function(zoneId)
                return TalorianTP.TeleportDestination and TalorianTP.TeleportDestination(zoneId) ~= nil
            end,
            SelectZone = function(zoneId, zoneName)
                if type(_G.TalorianTP_SelectZone) == "function" then
                    return _G.TalorianTP_SelectZone(zoneId, zoneName)
                end
                return false
            end,
            OpenUI = function()
                if TalorianTP and type(TalorianTP.OpenUI) == "function" then
                    TalorianTP:OpenUI()
                    return true
                elseif mainUI then
                    mainUI:Show()
                    if mainUI.RefreshButtons then mainUI:RefreshButtons() end
                    return true
                elseif SlashCmdList["TALORIANTP"] then
                    SlashCmdList["TALORIANTP"]("")
                    return true
                end
                return false
            end,
        })
        if TalorianTP_DB and not TalorianTP_DB._apSettingsMigrated and type(ap.EnsureSettings) == "function" then
            local st = ap:EnsureSettings()
            if TalorianTP_DB.hideAuctionPanel == true then
                st.showAuctionUI = false
            end
            if type(TalorianTP_DB.aucBtnPos) == "table" and not st.aucBtnPos then
                local pos = TalorianTP_DB.aucBtnPos
                st.aucBtnPos = { point = pos.pt, relPoint = pos.relPt or pos.pt, x = pos.x or 0, y = pos.y or 0 }
            end
            TalorianTP_DB._apSettingsMigrated = true
        end
    end
    if not ap._talorianPrioSynced and ap.After and ap.RequestZoneSync then
        ap._talorianPrioSynced = true
        -- Sync only the active target destination after login sync settles; other zones load lazily on hover/browse
        ap.After(6.0, function()
            if TalorianTP_DB and TalorianTP_DB.enabled == false then return end
            local cur = FindDestByName(TalorianTP_DB and TalorianTP_DB.targetRaid)
            if cur and cur.attune and not (ap.serverZoneItems and ap.serverZoneItems[cur.attune]) then
                ap:RequestZoneSync(cur.attune)
            end
        end, "ttp_prio_zone_sync")
    end
    return true
end
TalorianTP.EnsureAttuneParserBridge = EnsureAttuneParserBridge

local function RegisterTalorianPrimeHub(forceKeep)
    local ph = rawget(_G, "PrimeHub")
    if not ph then return end
    local db = rawget(_G, "PrimeHubDB")
    if type(db) == "table" and (forceKeep or (TalorianTP_DB and not TalorianTP_DB.minimapKeepInit)) then
        db.keep = db.keep or {}
        db.keep["TalorianMinimapButton"] = true
        if TalorianTP_DB then TalorianTP_DB.minimapKeepInit = true end
        if forceKeep and ph.Shelf and type(ph.Shelf.Rescan) == "function" then
            pcall(ph.Shelf.Rescan)
        end
    end
    if type(ph.Register) == "function" and not _G._talorianPrimeHubReg then
        _G._talorianPrimeHubReg = true
        pcall(ph.Register, ph, {
            id = "talorian_tp",
            title = "Талориан ТП",
            icon = PS.PrimeTex("hi_qnav", "Interface\\Icons\\Spell_Arcane_TeleportMoonglade"),
            iconSmall = PS.PrimeTex("hi_qnav_s", "Interface\\Icons\\Spell_Arcane_TeleportMoonglade"),
            order = 37,
            status = function()
                if not (TalorianTP_DB and TalorianTP_DB.enabled) then return "Выключен" end
                local m = TalorianTP_DB.mode or "teleport"
                if m == "teleport" then
                    local dest = FindDestByName(TalorianTP_DB.targetRaid)
                    local lbl = (dest and (dest.short or dest.name)) or TalorianTP_DB.targetRaid or "ЦЛК"
                    return "ТП: " .. Utf8CropChars(lbl, 14)
                end
                local mMap = { buffer = "Баффер", bank = "Банк", shop = "Магазин", auction = "Аукцион" }
                return mMap[m] or "Активен"
            end,
            open = function()
                TalorianTP:ToggleUI()
            end,
        })
    end
end

function TalorianTP._RefreshPrimeHub()
    local ph = rawget(_G, "PrimeHub")
    if ph and type(ph.Refresh) == "function" then
        pcall(ph.Refresh, ph)
    end
end

local function RefreshCompanions()
    if not TalorianTP_DB.enabled then return end
    local isSumm, foundPet = IsTalorianSummoned()
    if not foundPet then
        targetPollTimer = 0
        if mainUI and mainUI:IsVisible() and mainUI.UpdateStatusNote then
            mainUI:UpdateStatusNote()
        end
    elseif isSumm then
        CheckAndMarkTalorian(false)
    end
    UpdateAllSecureButtonsMacro()
end

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == "AttuneParser" then
        pcall(EnsureAttuneParserBridge)
    elseif event == "ADDON_LOADED" and arg1 == "PrimeHub" then
        RegisterTalorianPrimeHub(false)
    elseif event == "ADDON_LOADED" and arg1 == "TalorianTP" then
        TalorianTP_DB = TalorianTP_DB or {}
        if TalorianTP_DB.enabled == nil then TalorianTP_DB.enabled = true end
        if TalorianTP_DB.enabled then eventFrame:Show() else eventFrame:Hide() end
        if not TalorianTP_DB.targetRaid then TalorianTP_DB.targetRaid = "Цитадель Ледяной Короны" end
        if not TalorianTP_DB.mode then TalorianTP_DB.mode = "teleport" end
        local firstSetup = TalorianTP_DB.autoTeleport == nil
        TalorianTP_DB.autoTeleport = TalorianTP_DB.autoTeleport == true
        ClearTeleportIntent()
        if not TalorianTP_DB.raidDiff then TalorianTP_DB.raidDiff = 4 end -- 25 гер по умолчанию
        if not TalorianTP_DB.dungeonDiff then TalorianTP_DB.dungeonDiff = 2 end -- Героический по умолчанию
        if not TalorianTP_DB.activeTab then TalorianTP_DB.activeTab = 1 end
        if not TalorianTP_DB.raidEra then TalorianTP_DB.raidEra = "All" end
        if not TalorianTP_DB.dungeonEra then TalorianTP_DB.dungeonEra = "WotLK" end
        if not TalorianTP_DB.interactKey then TalorianTP_DB.interactKey = "ъ" end
        if not TalorianTP_DB.minimapPos then TalorianTP_DB.minimapPos = 192 end
        TalorianTP:EnsureUIDB()

        EnsureSecureExecButton()

        CreateMinimapButton()
        noticeFrame = CreateNoticeFrame()
        pcall(RefreshRaidLocks)
        RegisterTalorianPrimeHub(false)

        pcall(EnsureAttuneParserBridge)

        if TalorianTP_DB.enabled then
            local now = Now()
            TalorianTP._comp.zoneGraceUntil = now + 2.8
            targetPollTimer = 4.0
            targetPollElapsed = 0
        end

        local k = TalorianTP_DB.interactKey or "ъ"
        if firstSetup then
            TalorianTP.Print("ПКМ по спутнику открывает меню. Для разового телепорта выберите место в /ttp. Повторять маршрут при каждом клике: |cffffd200/ttp autotp|r.")
        end
        TalorianTP.Print("v" .. TALORIAN_VERSION .. " загружен. Открыть: |cffffd200/ttp|r | Блоки UI: |cff40ff40/ttp blocks|r | Бинд: [|cffffffff" .. k .. "|r]")
    elseif event == "PLAYER_LOGIN" then
        pcall(EnsureAttuneParserBridge)
        CreateMinimapButton()
        RegisterTalorianPrimeHub(false)
        if not rawget(_G, "AttuneParser") and type(RequestRaidInfo) == "function" then
            local nowR = Now()
            if (nowR - (TalorianTP._lastRaidInfoReqAt or 0)) >= 15 then
                TalorianTP._lastRaidInfoReqAt = nowR
                pcall(RequestRaidInfo)
            end
        end
        RefreshRaidLocks()
        EnsureSecureExecButton()
        RefreshTalorianOverrideBinding()
        local k = TalorianTP_DB and TalorianTP_DB.interactKey or "ъ"
        if TalorianTP_DB and not TalorianTP_DB.interactKeyInited and not TalorianTP.IsCombatLocked() and type(GetCurrentBindingSet) == "function" and type(SetBinding) == "function" then
            TalorianTP_DB.interactKeyInited = true
            local curAct = (type(GetBindingAction) == "function") and GetBindingAction(k) or nil
            if not curAct or curAct == "" then
                pcall(SetBinding, k, "INTERACTTARGET")
                pcall(SaveBindings, GetCurrentBindingSet())
            end
        end
        if TalorianTP_DB and TalorianTP_DB.enabled then
            local now = Now()
            TalorianTP._comp.zoneGraceUntil = math.max(TalorianTP._comp.zoneGraceUntil or 0, now + 2.8)
            targetPollTimer = 4.0
            targetPollElapsed = 0
        end
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
        CheckAndMarkTalorian(true)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        CheckAndMarkTalorian(false, "mouseover")
    elseif event == "UPDATE_BINDINGS" then
        RefreshTalorianOverrideBinding()
    elseif event == "PLAYER_REGEN_DISABLED" then
        CancelPendingBuff()
        manualBufferUntil, manualBufferActive = nil, nil
        -- В бою убираем TalorianMainFrame из UISpecialFrames, чтобы ESC не вызывал ADDON_ACTION_BLOCKED на защищённых кнопках
        if type(_G.UISpecialFrames) == "table" then
            for idx = #_G.UISpecialFrames, 1, -1 do
                if _G.UISpecialFrames[idx] == "TalorianMainFrame" then
                    table.remove(_G.UISpecialFrames, idx)
                    TalorianTP._restoreSpecialMain = true
                end
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if TalorianTP._restoreSpecialMain or mainUI then
            TalorianTP._restoreSpecialMain = nil
            RegisterSpecialFrame("TalorianMainFrame")
        end
        -- Не вызываем CallCompanion мгновенно при выходе из боя (часто ещё идёт ГКД -> «Способность пока недоступна»)
        local now = Now()
        TalorianTP._comp.combatDeferUntil = math.max(TalorianTP._comp.combatDeferUntil or 0, now + 1.8)
        if TalorianTP._pendingSecureInit and mainUI then
            TalorianTP._pendingSecureInit = nil
            for _, b in ipairs(mainUI.modeBtns or {}) do b:SetAttribute("type", "macro") end
            for _, b in ipairs(mainUI.quickRaidBtns or {}) do b:SetAttribute("type", "macro") end
            for _, b in ipairs(mainUI.destButtons or {}) do
                b:SetAttribute("type", "macro")
                b:SetAttribute("shift-type1", "")
            end
        end
        UpdateAllSecureButtonsMacro()
        if TalorianTP._pendingLayoutRefresh and mainUI and mainUI.ApplyBlockLayout then
            TalorianTP._pendingLayoutRefresh = nil
            mainUI:ApplyBlockLayout()
        end
        if TalorianTP._pendingCloseUI then
            TalorianTP._pendingCloseUI = nil
            TalorianTP:CloseUI()
        elseif TalorianTP._pendingOpenUI then
            local pTab = TalorianTP._pendingOpenUI
            TalorianTP._pendingOpenUI = nil
            TalorianTP:OpenUI(type(pTab) == "number" and pTab or nil)
        end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        local now = Now()
        TalorianTP._comp.zoneGraceUntil = math.max(TalorianTP._comp.zoneGraceUntil or 0, now + 2.5)
        TalorianTP._comp.errorBackoffUntil = 0
        TalorianTP._comp.errorStreak = 0
        TalorianTP.ScheduleRetinueSync(0.65)
    elseif event == "UI_ERROR_MESSAGE" then
        local now = Now()
        local comp = TalorianTP._comp
        if comp and (now - (comp.lastCalledAt or 0)) < COMP_CONST.SUMMON_ERR_WINDOW_SEC then
            local streak = (comp.errorStreak or 0) + 1
            comp.errorStreak = streak
            local backoffs = COMP_CONST.SUMMON_BACKOFF_SEC
            local delay = backoffs[streak] or backoffs[#backoffs]
            comp.errorBackoffUntil = math.max(comp.errorBackoffUntil or 0, now + delay)
        end
    elseif event == "GOSSIP_SHOW" then
        CheckAndMarkTalorian(false)
        ProcessGossip()
    elseif event == "MERCHANT_SHOW" then
        CheckAndMarkTalorian(false)
    elseif event == "GOSSIP_CLOSED" then
        manualBufferActive = nil
        TalorianTP._gossipHops = 0
        TalorianTP._gossipSeen = {}
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        pcall(EnsureAttuneParserBridge)
        local ap = rawget(_G, "AttuneParser")
        if event == "ZONE_CHANGED_NEW_AREA" and ap and ap.RequestRaidInfoSync
            and not (TalorianTP_DB and TalorianTP_DB.enabled == false) then
            ap:RequestRaidInfoSync(15)
        elseif (event == "ZONE_CHANGED_NEW_AREA" or not ap) and type(RequestRaidInfo) == "function"
            and not (TalorianTP_DB and TalorianTP_DB.enabled == false) then
            local nowR = Now()
            if (nowR - (TalorianTP._lastRaidInfoReqAt or 0)) >= 15 then
                TalorianTP._lastRaidInfoReqAt = nowR
                pcall(RequestRaidInfo)
            end
        end
        RefreshRaidLocks()
        local now = Now()
        TalorianTP._comp.critterCache = nil
        TalorianTP._comp.zoneGraceUntil = now + 2.8
        TalorianTP._comp.errorBackoffUntil = 0
        TalorianTP._comp.errorStreak = 0
        local isInitialPew = (event == "PLAYER_ENTERING_WORLD" and not TalorianTP._didInitialPew)
        if event == "PLAYER_ENTERING_WORLD" then
            TalorianTP._didInitialPew = true
        end
        if not isInitialPew and TalorianTP_DB.enabled then
            TalorianTP._comp.zoneFollowupSyncAt = now + 2.25
            TalorianTP.ScheduleRetinueSync(0.65)
        end
        if TalorianTP_DB and TalorianTP_DB.enabled then
            local _, foundPet = IsTalorianSummoned()
            if foundPet then
                targetPollTimer = 4.0
                targetPollElapsed = 0
            else
                targetPollTimer = 0
            end
        else
            targetPollTimer = 0
        end
        if mainUI and mainUI:IsVisible() and mainUI.RefreshButtons then
            mainUI:RefreshButtons()
        end
    elseif event == "UPDATE_INSTANCE_INFO" then
        RefreshRaidLocks()
        -- AttuneParser already schedules the visible UI via ATTUNE_UPDATED.
        if not AP._talorianCallbacksDone and mainUI and mainUI:IsVisible() and mainUI.RefreshButtons then
            mainUI:RefreshButtons()
        end
    elseif event == "BAG_UPDATE" or event == "BANKFRAME_OPENED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        InvalidateOwnedZoneCache()
    elseif event == "COMPANION_UPDATE" or event == "COMPANION_LEARNED" or (event == "UNIT_PET" and arg1 == "player") then
        local now = Now()
        TalorianTP._comp.critterCache = nil
        TalorianTP._comp.combatDeferUntil = math.max(TalorianTP._comp.combatDeferUntil or 0, now + 2.0)
        TalorianTP.ScheduleRetinueSync(0.55)
        if TalorianTP_DB.enabled then AfterOnce(0, RefreshCompanions, "ttp_companions") end
        -- AttuneParser owns COMPANION_UPDATE / LEARNED notifications.
        if event == "UNIT_PET" then
            if AP.ScheduleTalorianBridgeUpdate then AP.ScheduleTalorianBridgeUpdate()
            else AP:Fire("TALORIAN_BRIDGE_UPDATED", AP._talorianBridge) end
        end
    end
end)

local function ProcessRetinueRequest(comp, now)
    local observed = AP.GetReadSerial and AP:GetReadSerial("ACMSG_PRIMERET", "get")
    if not comp.retExpectedKind and observed and comp.retScheduledSerial and observed > comp.retScheduledSerial then
        NS.ClearRetinueRequest()
        return
    end

    local sc = TalorianTP.serverCtrl
    local lastRef = math.max(comp.retLastReqAt or 0, (sc and sc.ret and sc.ret.lastRecvAt) or 0)
    if comp.retExpectedKind and AP.GetLastReadAt then
        lastRef = math.max(lastRef, AP:GetLastReadAt("ACMSG_PRIMERET", "get") or 0)
    end
    local lastWhisp = tonumber(AP._lastAddonWhispAt) or 0
    local holdUntil = tonumber(AP._whisperHoldUntil) or 0
    if now - lastRef < 2.5 then
        comp.retReqPendingAt = lastRef + 2.55
    elseif now < holdUntil then
        comp.retReqPendingAt = holdUntil + 0.06
    elseif now - lastWhisp < 0.36 then
        comp.retReqPendingAt = lastWhisp + 0.38
    elseif NS.IsServerWorkBusy() then
        comp.retReqPendingAt = now + 0.50
    else
        NS.ClearRetinueRequest()
        if AP.SendServerWhisp("ACMSG_PRIMERET", "get") ~= false then comp.retLastReqAt = now end
    end
end

local function CheckMount(comp, now)
    local mounted = type(IsMounted) == "function" and IsMounted() or false
    if comp.wasMounted and not mounted then
        comp.combatDeferUntil = math.max(comp.combatDeferUntil or 0, now + 1.8)
        TalorianTP.ScheduleRetinueSync(0.65)
    end
    comp.wasMounted = mounted
end

local periodicSummonTimer, mountTimer = 0, 0
eventFrame:SetScript("OnUpdate", function(self, elapsed)
    local comp = TalorianTP._comp
    local enabled = TalorianTP_DB.enabled
    if enabled then
        mountTimer = mountTimer + elapsed
        periodicSummonTimer = periodicSummonTimer + elapsed
    end
    local pending = comp.retReqPendingAt or 0
    if pending <= 0 and not enabled then
        self:Hide()
        return
    end
    if pending <= 0 and targetPollTimer <= 0 and mountTimer < 0.25
        and periodicSummonTimer < 2.5 then return end

    local now = Now()
    -- Merge a dismount or zone follow-up into the pending read before dispatch.
    local due = pending > 0 and now >= pending
    if enabled and (mountTimer >= 0.25 or due) then
        mountTimer = 0
        CheckMount(comp, now)
    end
    if enabled and (comp.zoneFollowupSyncAt or 0) > 0 and now >= comp.zoneFollowupSyncAt then
        comp.zoneFollowupSyncAt = 0
        local sc = TalorianTP.serverCtrl
        local ret = sc and sc.ret
        if not (ret and ret.loaded and ret.lastRecvAt and now - ret.lastRecvAt < 4.5) then
            TalorianTP.ScheduleRetinueSync(0.05)
        end
    end

    if due then ProcessRetinueRequest(comp, now) end
    if not enabled then return end
    if targetPollTimer > 0 then
        targetPollTimer = math.max(0, targetPollTimer - elapsed)
        targetPollElapsed = targetPollElapsed + elapsed
        if targetPollElapsed >= 0.1 then
            targetPollElapsed = 0
            if CheckAndMarkTalorian(true) then targetPollTimer = 0 end
        end
    end

    if periodicSummonTimer >= 2.5 then
        periodicSummonTimer = 0
        if not TalorianTP.IsInCombat() then
            SummonTalorianIfNeeded(true)
            TalorianTP.SummonKladboshaIfNeeded(true)
        end
    end
end)

---------------------------------------------------------------------------
-- Слэш-команды
---------------------------------------------------------------------------
SLASH_TALORIANTP1 = "/ttp"
SLASH_TALORIANTP2 = "/talorian"
SlashCmdList["TALORIANTP"] = function(msg)
    msg = msg and msg:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    if msg == "summon" then
        local isSumm, inList = IsTalorianSummoned()
        TalorianTP.Print(string.format("Статус спутника: в списке=%s, призван=%s", tostring(inList), tostring(isSumm)))
        local ok = SummonTalorianIfNeeded()
        TalorianTP.Print("Вызов SummonTalorianIfNeeded: " .. tostring(ok))
        return
    elseif msg == "mark" or msg == "mark toggle" then
        TalorianTP:SetAutoMarkDiamond(TalorianTP_DB and TalorianTP_DB.autoMarkDiamond == false)
        return
    elseif msg == "mark on" or msg == "mark 1" then
        TalorianTP:SetAutoMarkDiamond(true)
        return
    elseif msg == "mark off" or msg == "mark 0" or msg == "nomark" then
        TalorianTP:SetAutoMarkDiamond(false)
        return
    elseif msg == "buff" then
        TalorianTP:TriggerBufferAutoCast("slash")
        return
    elseif msg == "autotp" then
        TalorianTP:SetAutoTeleport(not (TalorianTP_DB and TalorianTP_DB.autoTeleport))
        return
    elseif msg == "autobuff" then
        TalorianTP:SetBufferAutoCast(TalorianTP_DB and TalorianTP_DB.bufferAutoCast == false)
        return
    elseif msg == "parse" or msg == "attune" or msg == "stat" then
        TalorianTP_ToggleAnalysisWindow()
        TalorianTP_PrintAnalysisToChat()
        return
    elseif msg == "gossip" then
        TalorianTP.Print("|cffffd200История госсип-меню (последние записи):|r")
        local logs = TalorianTP_DB and TalorianTP_DB.gossipLog or {}
        if #logs == 0 then
            TalorianTP.Chat("История госсипа пуста. Поговорите с Талорианом.")
        else
            for idx, entry in ipairs(logs) do
                TalorianTP.Chat(string.format("|cff38bdf8[%s] Меню #%d:|r", entry.time or "??", idx))
                for optIdx, opt in ipairs(entry.options) do
                    TalorianTP.Chat(string.format("  %d. %s", optIdx, opt))
                end
            end
        end
    elseif msg == "blocks" or msg == "setup" or msg == "wizard" or msg == "master" then
        TalorianTP:ShowOnboardingWizard(true)
        return
    elseif msg == "minimap" then
        TalorianTP_DB = TalorianTP_DB or {}
        if not TalorianTP_DB.minimapPos then TalorianTP_DB.minimapPos = 192 end
        TalorianTP:SetBlockEnabled("minimapBtn", true)
        CreateMinimapButton()
        RegisterTalorianPrimeHub(true)
        TalorianTP.Print("Кнопка у миникарты показана.")
        return
    elseif msg:find("^rec") or msg:find("^recommend") or msg:find("^совет") or msg:find("^топ") then
        local subCmd = msg:match("%s+(%S+)$") or "ALL"
        subCmd = subCmd:lower()
        local ap = rawget(_G, "AttuneParser")
        local pac = rawget(_G, "PrimeAttuneCore")
        if ap and ap.GetRecommendations then
            if ap.IsAttuneReady and not ap:IsAttuneReady() then TalorianTP.Chat("Загружается прогресс...") return end
            local newRecs = ap:GetRecommendations({ mode = "new", onlyInstances = true, limit = 6 })
            local forgeRecs = ap:GetRecommendations({ mode = "forge", onlyInstances = true, limit = 6 })
            TalorianTP.Chat("|cffffd200=== ТОП ИНСТОВ: НОВЫЕ ПРЕДМЕТЫ (AttuneParser) ===|r")
            if #newRecs == 0 then
                TalorianTP.Chat("  |cffaaaaaa(Все базовые предметы поглощены)|r")
            else
                for idx, z in ipairs(newRecs) do
                    TalorianTP.Chat(string.format("  |cffffd200#%d|r |cffffffff%s|r: |cff40ff40+%d новых|r (+%s статов сразу, макс +%s)", idx, z.zoneName, z.newCount or 0, StatRange(z.newImmediateStats, z.immediateHigh), StatRange(z.newMaxStats, z.newHigh)))
                end
            end
            TalorianTP.Chat("|cffffd200=== ТОП ИНСТОВ: КОВКА ДО ТИТАНИЧЕСКОГО (90%) ===|r")
            if #forgeRecs == 0 then
                TalorianTP.Chat("  |cffaaaaaa(Все доступные предметы докачаны до Титанического)|r")
            else
                for idx, z in ipairs(forgeRecs) do
                    TalorianTP.Chat(string.format("  |cffffd200#%d|r |cffffffff%s|r: |cffffd200%d на ковку|r (осталось +%s статов)", idx, z.zoneName, z.forgeCount or 0, StatRange(z.forgeRemainStats, z.forgeHigh)))
                end
            end
        elseif pac and pac.GetTopRecommendedZones then
            local specKey = pac:DetectPlayerSpec()
            local specProfile = pac.SpecProfiles and pac.SpecProfiles[specKey]
            local specName = (specProfile and specProfile.name) or specKey

            local function PrintZoneRow(idx, z)
                local zName = z.zoneName or ("Зона " .. z.zoneId)
                TalorianTP.Chat(string.format("  |cffffd200#%d|r |cffffffff%s|r |cffaaccff[%s]|r: |cff38bdf8%d очков|r (До Титана: %d, Не погл: %d) |cff33ff99%s|r",
                    idx, zName, z.diffLabel or "", z.totalScore, z.remainToTitanic or 0, z.unabsorbedCount or 0, z.statSummaryStr or ""))
            end

            local function PrintGroup(title, list)
                TalorianTP.Chat("|cffffd200=== " .. title .. " (" .. specName .. ") ===|r")
                if not list or #list == 0 then
                    TalorianTP.Chat("  |cffaaaaaa(Все предметы поглощены или сложность недоступна)|r")
                else
                    for idx, z in ipairs(list) do
                        PrintZoneRow(idx, z)
                    end
                end
            end

            if subCmd == "25h" or subCmd == "25хм" then
                local top25h = pac:GetTopRecommendedZones(6, specKey, "25h")
                PrintGroup("ТОП 25 ХМ (Рейды)", top25h)
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("25h") end
            elseif subCmd == "25" or subCmd == "25n" or subCmd == "25об" then
                local top25 = pac:GetTopRecommendedZones(6, specKey, "25")
                PrintGroup("ТОП 25 ОБ (Рейды)", top25)
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("25") end
            elseif subCmd == "10h" or subCmd == "10хм" then
                local top10h = pac:GetTopRecommendedZones(6, specKey, "10h")
                PrintGroup("ТОП 10 ХМ (Рейды)", top10h)
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("10h") end
            elseif subCmd == "10" or subCmd == "10n" or subCmd == "10об" then
                local top10 = pac:GetTopRecommendedZones(6, specKey, "10")
                PrintGroup("ТОП 10 ОБ (Рейды)", top10)
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("10") end
            elseif subCmd == "5h" or subCmd == "5гер" then
                local top5h = pac:GetTopRecommendedZones(6, specKey, "5h")
                PrintGroup("ТОП 5 ГЕР (Подземелья)", top5h)
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("5h") end
            elseif subCmd == "5" or subCmd == "5об" or subCmd == "данж" or subCmd == "dungeon" then
                local top5 = pac:GetTopRecommendedZones(6, specKey, "5")
                PrintGroup("ТОП 5 ОБ (Подземелья)", top5)
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("5") end
            else
                local top1List = pac:GetTop1PerDifficulty(specKey)
                TalorianTP.Chat("|cffffd200=== ТОП 1 ПО КАЖДОЙ СЛОЖНОСТИ (" .. specName .. ") ===|r")
                if not top1List or #top1List == 0 then
                    TalorianTP.Chat("  |cffaaaaaa(Все предметы поглощены до Титанического)|r")
                else
                    for idx, z in ipairs(top1List) do
                        PrintZoneRow(idx, z)
                    end
                end
                TalorianTP.Chat("|cff888888Подсказка: /ttp rec 25h, 25, 10h, 10, 5h, 5 для топа сложности|r")
                if pac.ToggleAtlasUI then pac:ToggleAtlasUI("ALL") end
            end
        else
            TalorianTP.Print("|cffff0000Дополнительный модуль анализа не подключен.|r")
        end
        return
    elseif msg == "auc" or msg == "auction" then
        TalorianTP_DB = TalorianTP_DB or {}
        local curOn = AP.GetSetting and AP:GetSetting("showAuctionUI") ~= false
        local nw = not curOn
        if AP.SetSetting then AP:SetSetting("showAuctionUI", nw) end
        if type(TalorianTP.SetBlockEnabled) == "function" then
            TalorianTP:SetBlockEnabled("auctionTrade", nw, true)
        end
        TalorianTP_DB.hideAuctionPanel = not nw
        TalorianTP.Print("Панель ковки аукциона: " .. (nw and "|cff40ff40включена|r" or "|cffff6060скрыта|r"))
        return
    elseif msg == "aucreset" then
        TalorianTP_DB = TalorianTP_DB or {}
        TalorianTP_DB.aucBtnPos = nil
        TalorianTP_DB.hideAuctionPanel = false
        if type(TalorianTP.SetBlockEnabled) == "function" then
            TalorianTP:SetBlockEnabled("auctionTrade", true)
        end
        if AP.SetSetting then AP:SetSetting("showAuctionUI", true) end
        if AP.ResetAuctionPos then AP:ResetAuctionPos() end
        TalorianTP.Print("Позиция кнопки и панели аукциона сброшена.")
        return
    elseif msg == "view" then
        local ap = rawget(_G, "AttuneParser")
        if ap and ap.GetInspectTradeCandidates then
            local cands = ap:GetInspectTradeCandidates()
            TalorianTP.Print("Кандидаты в обмене/осмотре: " .. #cands)
            for i = 1, math.min(8, #cands) do
                local it = cands[i]
                TalorianTP.Chat(string.format("  [%s] %s (%s -> +%d%%, +%s статов)",
                    it.viewCtx or "?", it.name or ("#" .. it.itemId), it.instanceTierName or "?", it.gainNowPct or 0, FormatStatValue(it.gainNowStats or 0)))
            end
        end
        return
    elseif msg == "info" then
        local ap = rawget(_G, "AttuneParser")
        if ap and ap.GetAccountCatalogSummary then
            local cat = ap:GetAccountCatalogSummary()
            local par = ap.GetParagonInfo and ap:GetParagonInfo() or {}
            local sp = ap.GetPlayerSpecInfo and ap:GetPlayerSpecInfo() or {}
            local as = ap.GetAutoSwapSummary and ap:GetAutoSwapSummary() or {}
            TalorianTP.Chat(string.format("%sКаталог: %d/%d (%d%%) | Аккаунт: %d, Герой: %d | Доп. уровень %d (%d/%d) | Спек: %s | Черный список авторазбора: %d",
                ADDON_PREFIX, cat.doneBase or 0, cat.totalBase or 0, cat.pctBase or 0, cat.acc or 0, cat.hero or 0,
                par.level or 0, par.curXP or 0, par.maxXP or 0, sp.specName or "?", as.blacklistCount or 0))
        end
        return
    elseif msg == "show" then
        TalorianTP:OpenUI()
    elseif msg == "reset" then
        TalorianTP_DB = nil
        ReloadUI()
    else
        TalorianTP:ToggleUI()
    end
end

---------------------------------------------------------------------------
-- Shared internal namespace for modular TalorianTP files
---------------------------------------------------------------------------
NS.ADDON_PREFIX = ADDON_PREFIX
NS.RAID_DESTS = RAID_DESTS
NS.DUNGEONS_WOTLK = DUNGEONS_WOTLK
NS.DUNGEONS_TBC = DUNGEONS_TBC
NS.DUNGEONS_VANILLA = DUNGEONS_VANILLA
NS.PS = PS
NS.FindDestByName = FindDestByName
NS.FormatStatValue = FormatStatValue
NS.IsInstanceLocked = IsInstanceLocked
NS.RaiseFrameFront = RaiseFrameFront
NS.RegisterSpecialFrame = RegisterSpecialFrame
NS.ResolveIcon = ResolveIcon
NS.ShowDestTooltip = ShowDestTooltip
NS.TalorianTP_Norm = TalorianTP_Norm
NS.CheckAndMarkTalorian = CheckAndMarkTalorian
NS.UpdateAllSecureButtonsMacro = UpdateAllSecureButtonsMacro
NS.Utf8CropChars = Utf8CropChars
NS.GetMainUI = function() return mainUI end
NS.GetHoveredCardBtn = function() return hoveredCardBtn end
