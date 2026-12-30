<div align="center">

<a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><img src=".github/assets/banner-live.svg" alt="TalorianTP — Animated Drain Gothic Banner" width="100%" /></a>

<br/>

<p>
  <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><img src=".github/assets/btn-download.svg" height="42" alt="Скачать ZIP v4.7.0" /></a>
  <a href="https://github.com/Soodoqie/AttuneParser/releases/latest"><img src=".github/assets/btn-core.svg" height="42" alt="Ядро AttuneParser" /></a>
  <a href="#features"><img src=".github/assets/btn-features.svg" height="42" alt="Возможности" /></a>
  <a href="CHANGELOG.md"><img src=".github/assets/btn-changelog.svg" height="42" alt="Changelog" /></a>
  <a href="https://t.me/sodooqie"><img src=".github/assets/btn-tg.svg" height="42" alt="Telegram @sodooqie" /></a>
</p>

<p>
  <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><img src="https://img.shields.io/github/v/release/Soodoqie/TalorianTP?style=flat-square&color=d4d4d8&labelColor=09090b&label=release" alt="Release" /></a>
  <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><img src="https://img.shields.io/github/downloads/Soodoqie/TalorianTP/total?style=flat-square&color=27272a&labelColor=09090b&label=downloads" alt="Downloads" /></a>
  <a href="https://github.com/Soodoqie/AttuneParser/releases/latest"><img src="https://img.shields.io/badge/requires-AttuneParser-27272a?style=flat-square&labelColor=09090b" alt="Requires AttuneParser" /></a>
  <a href="https://github.com/Soodoqie/TalorianTP/actions"><img src="https://img.shields.io/github/actions/workflow/status/Soodoqie/TalorianTP/release.yml?style=flat-square&color=27272a&labelColor=09090b&label=ci" alt="CI" /></a>
</p>

<img src=".github/assets/terminal-live.svg" alt="TalorianTP live bridge terminal" width="100%" />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="520" />
</picture>

</div>

**TalorianTP** — центр управления спутником **Талориан**, быстрых телепортов и серверных помощников для **WoW 3.3.5a (WoW Prime)**. Работает поверх единого ядра [**AttuneParser**](https://github.com/Soodoqie/AttuneParser) — без дублирования базы, без двойных запросов на логине и с мгновенным `/reload` за счёт кэш-эпох и ленивой догрузки.

> [!IMPORTANT]
> **Требуется [`AttuneParser`](https://github.com/Soodoqie/AttuneParser/releases/latest)** (`Dependencies: AttuneParser`) — оба аддона делят единую базу предметов, общую очередь серверных запросов и синхронизированные фильтры.

<a id="features"></a>

### `// 01. FEATURES`

<table>
<tr>
<td width="50%" valign="top">

#### `†` Телепорты через Талориана
- **Все рейды, подземелья, столицы и VIP-зоны** Классики, TBC и WotLK с фильтрами по эре и сложности.
- **По умолчанию** в режиме телепорта клик по Талориану открывает его меню. Чтобы переместиться, выберите цель в TTP, ATP или макросом и нажмите ПКМ по спутнику в течение 60 секунд. Подтверждение в игровом диалоге остаётся за вами.
- **Повторять маршрут** можно через «Настройки» → «Автотелепорт при клике по Талориану» или командой `/ttp autotp`. Кнопки призыва и метки работают как раньше.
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
- **Баффы помощника.** Выберите нужные эффекты и одно благословение. Если сервер поддерживает купленные заклинания, появится кнопка «Купленные». Слева выбирают версии пяти баффов, справа включают до трёх дополнительных заклинаний. Купленная версия действует на героя. Группа и питомцы сохраняют обычные эффекты.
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
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="460" />
</picture>
</div>

<a id="install"></a>

### `// 02. INSTALL & COMMANDS`

1. Полностью закройте WoW и установите [**AttuneParser 1.8.0 или новее**](https://github.com/Soodoqie/AttuneParser/releases/latest) (папка `AttuneParser` в `Interface\AddOns\`).
2. Скачайте **`TalorianTP-v*.zip`** со страницы [**Releases**](https://github.com/Soodoqie/TalorianTP/releases/latest) и распакуйте `TalorianTP` в `Interface\AddOns\`.
3. Запустите WoW заново. Введите `/ttp ver` и проверьте номер версии и отметку `RSA OK`.

<details>
<summary><strong><code>›</code> Список слэш-команд (/ttp)</strong></summary>

<br/>

| Команда | Действие |
| --- | --- |
| `/ttp` | Открыть / закрыть главное окно TalorianTP |
| `/ttp autotp` | Включить или выключить повторный перенос по клику на спутника |
| `/ttp blocks` | Мастер настройки блоков интерфейса |
| `/ttp server` | Открыть вкладку «Спутники и Наборы» |
| `/ttp hud` | Включить / выключить 3D-стрелку к цели |
| `/ttp minimap` | Показать / скрыть значок у миникарты |
| `/ttp ver` | Проверить актуальность версии и ссылки на релиз |

</details>

<div align="center">

<br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/divider-live-dark.svg" />
  <img src=".github/assets/divider-live-light.svg" alt="" width="380" />
</picture>

<br/>

<sub>† <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><strong>Latest ZIP</strong></a> · <a href="https://github.com/Soodoqie/AttuneParser/releases/latest">AttuneParser Core</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="https://t.me/sodooqie">t.me/sodooqie</a> · <a href="https://github.com/Soodoqie"><code>./soodoesqai.sh</code></a> †</sub>

</div>
