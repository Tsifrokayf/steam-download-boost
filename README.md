# Steam Download Boost (PC)

Готовый скрипт и подробный ручной мануал по ускорению скачивания игр в **Steam на ПК** (Windows / Linux / Steam Deck) через официальный конфиг `steam_dev.cfg`.

Все параметры проверены непосредственно по актуальным консольным переменным внутри `steamclient64.dll` и не требуют сторонних программ, прав администратора или модификации файлов игры (безопасно для VAC).

---

## Зачем это нужно и почему Steam качает медленнее канала

В стандартной конфигурации десктопный Steam часто не дожимает канал — особенно на высоком пинге (100+ мс) и у провайдеров, где сторонние CDN режутся или теряют пакеты:

1. **Простой на сторонних CDN.** По умолчанию Steam сначала подключается к сторонним CDN (`edgenext`, `alibaba`, `steampipe.akamaized.net`, `fastly`). На ряде провайдеров они отдают `0.00 Mbps` или сбрасывают соединения (`Received 0 (Invalid) HTTP response`), и Steam теряет 15–60 секунд, прежде чем перейти на собственные кэш-серверы Valve (`SteamCache`).
2. **Консервативный разгон потоков.** В клиенте по умолчанию стоит порог `@fDownloadRateImprovementToAddAnotherConnection = 1.2` (добавлять ещё одно соединение только при скачке скорости на +20%). В итоге Steam останавливается на ~10–12 соединениях и не догружает канал до 100%.
3. **HTTP/2 на длинном плече.** При пинге 100–150 мс один TCP-сокет HTTP/2 при малейших потерях пакетов тормозит все мультиплексированные потоки (head-of-line blocking), а стандартное окно потока HTTP/2 ограничено 2 МБ.

**Результат на практике (тест на 100 Мбит/с канале):**
- **До:** 15–60 сек отвалов CDN, 12 соединений, **~78–84 Мбит/с** с просадками.
- **После:** мгновенный старт напрямую со **`SteamCache` (class 7)** без ошибок CDN, **25–26 соединений**, стабильно **91+ Мбит/с** в клиенте Steam (**~95 Мбит/с** на сетевой карте — фактический потолок 100-мегабитной линии).

---

## Способ 1: Автоматический скрипт (Windows)

### Вариант А — двойной клик (самый простой)
1. Скачайте репозиторий (**Code → Download ZIP**) и распакуйте.
2. Запустите **`boost_steam.bat`**.
3. В меню нажмите **`1`** (рекомендуемый профиль `HTTP/1.1 + SteamCache`).

Скрипт сам:
- найдёт папку Steam через реестр Windows;
- сделает бэкап существующего `steam_dev.cfg` (если он был) в `steam_dev.cfg.bak`;
- запишет оптимизированный `steam_dev.cfg` в кодировке UTF-8 без BOM;
- аккуратно перезапустит Steam (`steam.exe -shutdown` → запуск).

### Вариант Б — одна команда в PowerShell (без скачивания ZIP)
Откройте **PowerShell** и выполните:

```powershell
irm https://raw.githubusercontent.com/Tsifrokayf/steam-download-boost/main/apply_steam_boost.ps1 -OutFile "$env:TEMP\apply_steam_boost.ps1"; powershell -ExecutionPolicy Bypass -File "$env:TEMP\apply_steam_boost.ps1"
```

### Все ключи `apply_steam_boost.ps1`

```powershell
# Рекомендуемый профиль: SteamCache + HTTP/1.1 + 16..24 стартовых соединений
.\apply_steam_boost.ps1

# Альтернатива: SteamCache + HTTP/2 с увеличенными окнами (8 МБ / 32 МБ)
.\apply_steam_boost.ps1 -Mode http2

# Замерить пинг до основных кластеров Valve SteamCache (поможет выбрать регион)
.\apply_steam_boost.ps1 -PingTest

# Указать папку Steam вручную (если не нашлась через реестр)
.\apply_steam_boost.ps1 -SteamPath "D:\Steam"

# Применить без автоматического перезапуска Steam
.\apply_steam_boost.ps1 -NoRestart

# Полный откат к стандартным настройкам Steam
.\apply_steam_boost.ps1 -Mode revert
```

---

## Способ 2: Ручной мануал (Windows)

Если вы предпочитаете всё сделать вручную без скриптов:

### Шаг 1. Найдите корневую папку Steam
Откройте папку, где лежит `steam.exe` (обычно `C:\Program Files (x86)\Steam`, либо ваш диск, например `D:\Steam`).

### Шаг 2. Создайте файл `steam_dev.cfg`
Создайте рядом с `steam.exe` текстовый файл с точным именем **`steam_dev.cfg`** (убедитесь, что Windows не дописала скрытое расширение `.txt`, т.е. не `steam_dev.cfg.txt`!).

Можно просто скопировать готовый файл [`steam_dev.cfg`](./steam_dev.cfg) из этого репозитория или вставить текст вручную:

#### Профиль 1 — HTTP/1.1 + SteamCache (рекомендуется для большинства сетей)
```ini
@ForceContentServerType SteamCache
@cMaxContentServersToRequest 40
@cDefaultInitialDownloadSources 16
@cMaxInitialDownloadSources 24
@fMinDataRateToAttemptTwoConnectionsMbps 0.1
@fDownloadRateImprovementToAddAnotherConnection 0.01
@nClientDownloadEnableHTTP2PlatformWindows 0
```

#### Профиль 2 — HTTP/2 с увеличенными окнами (альтернатива для гигабита / низкого пинга)
Если на вашем провайдере HTTP/2 работает стабильнее HTTP/1.1, используйте [`steam_dev_http2.cfg`](./steam_dev_http2.cfg) (переименовав в `steam_dev.cfg`):
```ini
@ForceContentServerType SteamCache
@cMaxContentServersToRequest 40
@cDefaultInitialDownloadSources 16
@cMaxInitialDownloadSources 24
@fMinDataRateToAttemptTwoConnectionsMbps 0.1
@fDownloadRateImprovementToAddAnotherConnection 0.01
@nClientDownloadEnableHTTP2PlatformWindows 1
@nClientDownloadInitWindowSizeHTTP2Stream 8000000
@nClientDownloadInitWindowSizeHTTP2Connection 32000000
```

### Шаг 3. Полностью перезапустите Steam
Нажмите **Steam → Выход** (в трее клиент тоже должен закрыться), затем снова запустите Steam.

---

## За что отвечает каждый параметр

| Параметр | Значение по умолчанию | Наше значение | Что делает |
|---|---:|---:|---|
| `@ForceContentServerType` | *(любой)* | `SteamCache` | Отключает сторонние CDN (`edgenext`, `alibaba`, `akamai`, `fastly`) и сразу берёт кэш-серверы Valve `*.steamcontent.com`. |
| `@cMaxContentServersToRequest` | `20` | `40` | Запрашивает у Valve расширенный список серверов `SteamCache` для региона. |
| `@cDefaultInitialDownloadSources` | `3–4` | `16` | Сразу стартует с 16 параллельных источников вместо медленного разгона с 3. |
| `@cMaxInitialDownloadSources` | `6–10` | `24` | Позволяет на старте открыть до 24 источников. |
| `@fMinDataRateToAttemptTwoConnectionsMbps` | `1.5` | `0.1` | Убирает порог для быстрого подключения дополнительных потоков. |
| `@fDownloadRateImprovementToAddAnotherConnection` | `1.2` (+20%) | `0.01` (+1%) | Не даёт Steam остановиться на 10–12 соединениях — клиент добирает потоки до полного насыщения канала. |
| `@nClientDownloadEnableHTTP2PlatformWindows` | `1` | `0` | Переключает загрузку на HTTP/1.1 (независимые TCP-потоки без блокировки HTTP/2 при потерях пакетов). |
| `@nClientDownloadInitWindowSizeHTTP2Stream` | `2000000` (2 МБ) | `8000000` (8 МБ) | *(Только для профиля HTTP/2)* Увеличивает окно приёма одного HTTP/2-потока. |
| `@nClientDownloadInitWindowSizeHTTP2Connection` | `10000000` (10 МБ) | `32000000` (32 МБ) | *(Только для профиля HTTP/2)* Увеличивает общее окно HTTP/2-соединения. |

---

## Шаг 4. Как проверить, что всё сработало

Откройте файл **`<папка Steam>\logs\content_log.txt`** во время скачивания игры и посмотрите последние строки.

При успешной работе вы увидите:
```text
Moving to source priority class '7'
Created download interface of type 'SteamCache' (7) to host cache1-sto2.steamcontent.com
...
Increasing target number of download connections to 25 (...)
Increasing target number of download connections to 26 (...)
Current download rate: 91.049 Mbps
```

Ключевые признаки успеха:
- Нет строк `Created download interface of type 'CDN'` и ошибок `0.00 Mbps` на `edgenext`/`alibaba`/`akamaized`.
- Сразу идёт `Moving to source priority class '7'` (`SteamCache`).
- Целевое число соединений поднимается до **20–26+**.

---

## Дополнительно: выбор лучшего региона загрузки

Если скорость одного потока всё равно ограничена большим расстоянием до Европы (например, 115–140 мс до Стокгольма/Франкфурта с Дальнего Востока или Сибири), проверьте пинг до серверов Valve:
- через пункт **`[3]`** в `boost_steam.bat`, или
- вручную в командной строке:
  ```cmd
  ping -n 2 cache1-seo1.steamcontent.com
  ping -n 2 cache1-hkg1.steamcontent.com
  ping -n 2 cache1-sto2.steamcontent.com
  ping -n 2 cache1-fra1.steamcontent.com
  ```
Затем выберите регион с наименьшим пингом в **Steam → Настройки → Загрузки → Регион загрузки**.

Также убедитесь, что в **Настройки → Загрузки** выключен пункт **«Ограничить скорость загрузки»**.

---

## Linux / Steam Deck

В репозитории есть скрипт [`apply_steam_boost.sh`](./apply_steam_boost.sh):

```bash
chmod +x apply_steam_boost.sh
./apply_steam_boost.sh          # HTTP/1.1 + SteamCache
./apply_steam_boost.sh --http2  # HTTP/2 + увеличенные окна
./apply_steam_boost.sh --revert # Откат
```

---

## Как полностью откатить изменения

- **Скриптом:** запустите `boost_steam.bat` → выберите пункт **`4`** (или `.\apply_steam_boost.ps1 -Mode revert`).
- **Вручную:** просто удалите файл `steam_dev.cfg` из папки Steam и перезапустите клиент.
