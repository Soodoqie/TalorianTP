<div align="center">

<img src=".github/assets/banner.svg" alt="TalorianTP — WoW 3.3.5a / WoW Prime Companion Suite" width="100%" />

<br/>

[![Latest Release](https://img.shields.io/github/v/release/Soodoqie/TalorianTP?style=for-the-badge&logo=github&color=c084fc&labelColor=131029)](https://github.com/Soodoqie/TalorianTP/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Soodoqie/TalorianTP/total?style=for-the-badge&color=f59e0b&labelColor=131029&label=Скачивания)](https://github.com/Soodoqie/TalorianTP/releases/latest)
[![Requires AttuneParser](https://img.shields.io/badge/Требует-AttuneParser-38bdf8?style=for-the-badge&labelColor=131029)](https://github.com/Soodoqie/AttuneParser/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/Soodoqie/TalorianTP/release.yml?style=for-the-badge&logo=githubactions&color=34d399&labelColor=131029&label=Build)](https://github.com/Soodoqie/TalorianTP/actions)
[![Telegram](https://img.shields.io/badge/Telegram-@sodooqie-26A5E4?style=for-the-badge&logo=telegram&logoColor=white&labelColor=131029)](https://t.me/sodooqie)

<p>
  <a href="https://github.com/Soodoqie/TalorianTP/releases/latest"><strong>Скачать последний релиз (ZIP)</strong></a>
  &nbsp;•&nbsp;
  <a href="#что-умеет-аддон">Возможности</a>
  &nbsp;•&nbsp;
  <a href="#установка">Установка</a>
  &nbsp;•&nbsp;
  <a href="#полезные-команды">Команды</a>
  &nbsp;•&nbsp;
  <a href="CHANGELOG.md">История изменений</a>
</p>

</div>

---

**TalorianTP** — центр управления спутником **Талориан**, быстрых телепортов и серверных помощников для **WoW 3.3.5a (WoW Prime)**. Начиная с `v4.5.0`, работает поверх общего ядра [**AttuneParser**](https://github.com/Soodoqie/AttuneParser) — без дублирования базы, без двойных запросов к серверу и с мгновенным `/reload` за счёт кэш-эпох и ленивой догрузки.

> [!IMPORTANT]
> **Требуется [`AttuneParser`](https://github.com/Soodoqie/AttuneParser/releases/latest)** (`Dependencies: AttuneParser`) — оба аддона делят единую базу предметов, очередь серверных запросов и общие настройки фильтров.

---

## Что умеет аддон

<table>
<tr>
<td width="50%" valign="top">

### Телепорт в 128 локаций за 2 клика
- **Все рейды, подземелья, столицы и VIP-зоны** Классики, TBC и WotLK с фильтрами по эре и сложности.
- **Автопризыв и метка `Ромб`:** при выборе цели аддон сам призывает Талориана, ставит на него метку и автоматически проходит gossip-меню телепорта.
- **Все режимы сверху окна:** мгновенное переключение между **Телепортом**, **Баффером**, **Банком**, **Магазином** и **Аукционом**.

</td>
<td width="50%" valign="top">

### Прогресс поглощения и браузер лута
- **Карточки рейдов с живой полосой прогресса** напрямую из ядра **AttuneParser**: видно число новых вещей, вещей до ковки 90% и прирост характеристик.
- **Окно «Вещи по рейдам и подземельям»** с поиском, фильтрами по статусу и кнопкой **«Без зелени»** (синхронизирована с `AttuneParser`).
- **Снапшот `zoneCache` и кэш-эпохи:** окно открывается мгновенно без фризов и повторного пересчёта.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Вкладка «Спутники и Наборы»
- **Баффы помощника** и автобафф с удобными переключателями.
- **Личный сейф золота** (внесение, снятие и сброс излишков) + управление дополнительными спутниками и Кладбошей.
- **Талисман Пепе на голову** с пресетами (*«Путь и Фарм»*, *«Торг и Ремонт»*, автопереключение у торговца).
- **Сложность подземелий** (`1: Необычная` – `4: Титаническая`), Эпохальный режим **M+** и автолут **AoE**.

</td>
<td width="50%" valign="top">

### Макросы, билды и 3D-указатель
- **Генератор персональных макросов** в 1 клик (`+M` на карточке: `T_ЦЛК`, `T_ИК`, `T_РС`, `T_Накс`, `T_Баффер`) без combat taint.
- **3 ячейки наборов талантов и ковки** с безопасным переключением вне боя.
- **3D-стрелка к цели (`/ttp hud`)** и подсветка цели/фокуса + фирменная плитка в **PrimeHub (`/hub`)** и иконка у миникарты.

</td>
</tr>
</table>

---

## Первый запуск и мастер блоков

Чтобы окно не перегружало экран, при первом запуске открывается **Мастер настройки блоков**:
- Готовые пресеты: **«Всё включено»**, **«Только телепорт»**, **«Телепорт + освоение»**.
- Любой блок можно скрыть вручную — сетка и высота окна перестроятся автоматически без пустых промежутков.
- Повторно открыть мастер: кнопка в **Настройках** или команда **`/ttp blocks`**.

---

## Полезные команды

<details>
<summary><strong>Показать список слэш-команд</strong></summary>

| Команда | Действие |
| --- | --- |
| `/ttp` | Открыть / закрыть главное окно TalorianTP |
| `/ttp blocks` | Мастер настройки блоков интерфейса |
| `/ttp server` | Открыть вкладку «Спутники и Наборы» |
| `/ttp hud` | Включить / выключить 3D-стрелку к цели |
| `/ttp minimap` | Показать / скрыть значок у миникарты |
| `/ttp ver` | Проверить актуальность версии и ссылки на релиз |

</details>

---

## Установка

1. Установите [**AttuneParser**](https://github.com/Soodoqie/AttuneParser/releases/latest) (папка `AttuneParser` в `Interface\AddOns\`).
2. Скачайте **`TalorianTP-v*.zip`** со страницы [**Releases**](https://github.com/Soodoqie/TalorianTP/releases/latest) и распакуйте папку `TalorianTP` в `Interface\AddOns\`.
3. Перезапустите клиент WoW (при обновлении поверх существующих файлов достаточно `/reload`).

---

## Поддержка и обратная связь

- **Скачать последний релиз:** https://github.com/Soodoqie/TalorianTP/releases/latest
- **Требуемое ядро:** https://github.com/Soodoqie/AttuneParser/releases/latest
- **История изменений:** [CHANGELOG.md](CHANGELOG.md)
- **Баги, идеи и предложения (Telegram):** https://t.me/sodooqie
