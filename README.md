<div align="center">

<img src=".github/assets/banner-drain.jpg" alt="TalorianTP — 128 Teleports // Talorian // Server Hub // 3.3.5a" width="100%" />

<br/>

[![Latest Release](https://img.shields.io/github/v/release/Soodoqie/TalorianTP?style=for-the-badge&logo=github&logoColor=e4e4e7&color=18181b&labelColor=050505&label=RELEASE)](https://github.com/Soodoqie/TalorianTP/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Soodoqie/TalorianTP/total?style=for-the-badge&color=18181b&labelColor=050505&label=DOWNLOADS)](https://github.com/Soodoqie/TalorianTP/releases/latest)
[![Requires AttuneParser](https://img.shields.io/badge/CORE-ATTUNEPARSER-d4d4d8?style=for-the-badge&labelColor=050505)](https://github.com/Soodoqie/AttuneParser/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/Soodoqie/TalorianTP/release.yml?style=for-the-badge&logo=githubactions&logoColor=e4e4e7&color=18181b&labelColor=050505&label=BUILD)](https://github.com/Soodoqie/TalorianTP/actions)
[![Telegram](https://img.shields.io/badge/TG-@sodooqie-18181b?style=for-the-badge&logo=telegram&logoColor=e4e4e7&labelColor=050505)](https://t.me/sodooqie)

<p>
  <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><strong>† Скачать ZIP</strong></a>
  &nbsp;·&nbsp;
  <a href="#features">Возможности</a>
  &nbsp;·&nbsp;
  <a href="#install">Установка и команды</a>
  &nbsp;·&nbsp;
  <a href="CHANGELOG.md">Changelog</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-dark.png" />
  <img src=".github/assets/divider-light.png" alt="" width="520" />
</picture>

</div>

**TalorianTP** — центр управления спутником **Талориан**, быстрых телепортов и серверных помощников для **WoW 3.3.5a (WoW Prime)**. Работает поверх единого ядра [**AttuneParser**](https://github.com/Soodoqie/AttuneParser) — без дублирования базы, без двойных запросов на логине и с мгновенным `/reload` за счёт кэш-эпох и ленивой догрузки.

> [!IMPORTANT]
> **Требуется [`AttuneParser`](https://github.com/Soodoqie/AttuneParser/releases/latest)** (`Dependencies: AttuneParser`) — оба аддона делят единую базу предметов, общую очередь серверных запросов и синхронизированные фильтры.

---

<a id="features"></a>

### `// 01. FEATURES`

<table>
<tr>
<td width="50%" valign="top">

#### `†` Телепорты в 128 локаций за 2 клика
- **Все рейды, подземелья, столицы и VIP-зоны** Классики, TBC и WotLK с фильтрами по эре и сложности.
- **Автопризыв и метка `Ромб`:** при выборе цели аддон сам призывает Талориана, ставит метку и автоматически проходит gossip-меню телепорта.
- **Все режимы сверху окна:** мгновенное переключение между **Телепортом**, **Баффером**, **Банком**, **Магазином** и **Аукционом**.

</td>
<td width="50%" valign="top">

#### `†` Прогресс поглощения и браузер лута
- **Карточки рейдов с живой полосой прогресса** напрямую из ядра **AttuneParser**: видно число новых вещей, ковки до 90% и прирост статов.
- **Окно «Вещи по рейдам и подземельям»** с поиском, фильтрами и кнопкой **«Без зелени»** (синхронизирована с `AttuneParser`).
- **Снапшот `zoneCache` и кэш-эпохи:** окно открывается мгновенно без фризов и повторных вычислений.

</td>
</tr>
<tr>
<td width="50%" valign="top">

#### `†` Вкладка «Спутники и Наборы»
- **Баффы помощника** и автобафф с удобными переключателями.
- **Личный сейф золота** (внесение, снятие, сброс излишков) + управление спутниками и Кладбошей.
- **Талисман Пепе на голову** с пресетами (*«Путь и Фарм»*, *«Торг и Ремонт»*, автопереключение у торговца).
- **Сложность подземелий** (`1: Необычная` – `4: Титаническая`), Эпохальный режим **M+** и автолут **AoE**.

</td>
<td width="50%" valign="top">

#### `†` Макросы, билды и 3D-указатель
- **Генератор персональных макросов** в 1 клик (`+M` на карточке: `T_ЦЛК`, `T_ИК`, `T_РС`, `T_Накс`, `T_Баффер`) без combat taint.
- **3 ячейки наборов талантов и ковки** с безопасным переключением вне боя.
- **3D-стрелка к цели (`/ttp hud`)**, подсветка цели/фокуса, **Мастер блоков (`/ttp blocks`)** и фирменная плитка в **PrimeHub (`/hub`)**.

</td>
</tr>
</table>

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-dark.png" />
  <img src=".github/assets/divider-light.png" alt="" width="460" />
</picture>
</div>

<a id="install"></a>

### `// 02. INSTALL & COMMANDS`

1. Установите [**AttuneParser**](https://github.com/Soodoqie/AttuneParser/releases/latest) (папка `AttuneParser` в `Interface\AddOns\`).
2. Скачайте **`TalorianTP-v*.zip`** со страницы [**Releases**](https://github.com/Soodoqie/TalorianTP/releases/latest) и распакуйте `TalorianTP` в `Interface\AddOns\`.
3. Перезапустите клиент WoW (при обновлении поверх существующих файлов достаточно `/reload`).

<details>
<summary><strong><code>›</code> Список слэш-команд (/ttp)</strong></summary>

| Команда | Действие |
| --- | --- |
| `/ttp` | Открыть / закрыть главное окно TalorianTP |
| `/ttp blocks` | Мастер настройки блоков интерфейса |
| `/ttp server` | Открыть вкладку «Спутники и Наборы» |
| `/ttp hud` | Включить / выключить 3D-стрелку к цели |
| `/ttp minimap` | Показать / скрыть значок у миникарты |
| `/ttp ver` | Проверить актуальность версии и ссылки на релиз |

</details>

<div align="center">

<br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-dark.png" />
  <img src=".github/assets/divider-light.png" alt="" width="380" />
</picture>

<br/>

<sub>† <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><strong>Latest ZIP</strong></a> · <a href="https://github.com/Soodoqie/AttuneParser/releases/latest">AttuneParser Core</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="https://t.me/sodooqie">t.me/sodooqie</a> · <a href="https://github.com/Soodoqie"><code>./soodoesqai.sh</code></a> †</sub>

</div>
