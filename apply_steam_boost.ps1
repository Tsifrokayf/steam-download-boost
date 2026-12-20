<#
.SYNOPSIS
    Ускорение загрузки игр в Steam на ПК через steam_dev.cfg (SteamCache + многопоточные соединения).
.DESCRIPTION
    Автоматически находит папку Steam через реестр Windows, сохраняет резервную копию
    существующего steam_dev.cfg (если был), записывает оптимизированные параметры
    (проверенные в steamclient64.dll) и аккуратно перезапускает Steam.
.EXAMPLE
    .\apply_steam_boost.ps1
    Применить рекомендуемый профиль (SteamCache + HTTP/1.1 + 16..24 стартовых соединений).
.EXAMPLE
    .\apply_steam_boost.ps1 -Mode http2
    Применить профиль с HTTP/2 и увеличенными окнами приёма (8 МБ / 32 МБ).
.EXAMPLE
    .\apply_steam_boost.ps1 -PingTest
    Проверить пинг до основных кластеров Valve SteamCache для выбора лучшего региона загрузки.
.EXAMPLE
    .\apply_steam_boost.ps1 -Mode revert
    Откатить изменения (восстановить резервную копию или удалить steam_dev.cfg).
#>
[CmdletBinding()]
param(
    [ValidateSet("http1", "http2", "revert")]
    [string]$Mode = "http1",

    [string]$SteamPath = "",

    [switch]$NoRestart,

    [switch]$PingTest
)

$ErrorActionPreference = "Stop"

function Resolve-SteamPath {
    param([string]$ExplicitPath)

    if ($ExplicitPath -and (Test-Path (Join-Path $ExplicitPath "steam.exe"))) {
        return (Resolve-Path $ExplicitPath).Path
    }

    $regPaths = @(
        @{ Key = "HKCU:\Software\Valve\Steam"; Name = "SteamPath" },
        @{ Key = "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam"; Name = "InstallPath" },
        @{ Key = "HKLM:\SOFTWARE\Valve\Steam"; Name = "InstallPath" }
    )

    foreach ($rp in $regPaths) {
        try {
            $val = (Get-ItemProperty -Path $rp.Key -Name $rp.Name -ErrorAction Stop).($rp.Name)
            if ($val) {
                $norm = $val -replace '/', '\'
                if (Test-Path (Join-Path $norm "steam.exe")) {
                    return (Resolve-Path $norm).Path
                }
            }
        } catch {
            # Пробуем следующий путь
        }
    }

    $fallbacks = @(
        "C:\Program Files (x86)\Steam",
        "C:\Program Files\Steam",
        "D:\Steam",
        "E:\Steam"
    )
    foreach ($fb in $fallbacks) {
        if (Test-Path (Join-Path $fb "steam.exe")) {
            return $fb
        }
    }

    throw "Не удалось автоматически найти папку Steam. Укажите путь вручную: .\apply_steam_boost.ps1 -SteamPath 'C:\Program Files (x86)\Steam'"
}

function Test-SteamCacheRegions {
    Write-Host ""
    Write-Host "=== Проверка пинга до серверов Valve SteamCache ===" -ForegroundColor Cyan
    $regions = @(
        @{ Region = "Южная Корея — Сеул";      Host = "cache1-seo1.steamcontent.com" },
        @{ Region = "Гонконг";                  Host = "cache1-hkg1.steamcontent.com" },
        @{ Region = "Япония — Токио";           Host = "cache1-tyo1.steamcontent.com" },
        @{ Region = "Сингапур";                 Host = "cache1-sgp1.steamcontent.com" },
        @{ Region = "Швеция — Стокгольм";       Host = "cache1-sto2.steamcontent.com" },
        @{ Region = "Германия — Франкфурт";     Host = "cache1-fra1.steamcontent.com" },
        @{ Region = "Нидерланды — Амстердам";   Host = "cache1-ams1.steamcontent.com" },
        @{ Region = "Польша — Варшава";         Host = "cache1-waw1.steamcontent.com" },
        @{ Region = "Великобритания — Лондон";  Host = "cache1-lhr1.steamcontent.com" }
    )

    $results = @()
    foreach ($r in $regions) {
        $ping = Test-Connection -ComputerName $r.Host -Count 2 -ErrorAction SilentlyContinue
        if ($ping) {
            $avg = [Math]::Round((($ping | Measure-Object -Property ResponseTime -Average).Average), 1)
            $results += [PSCustomObject]@{ Region = $r.Region; Host = $r.Host; PingMs = $avg }
        } else {
            $results += [PSCustomObject]@{ Region = $r.Region; Host = $r.Host; PingMs = 9999 }
        }
    }

    $results | Sort-Object PingMs | ForEach-Object {
        if ($_.PingMs -lt 9999) {
            $color = if ($_.PingMs -le 75) { "Green" } elseif ($_.PingMs -le 120) { "Yellow" } else { "Gray" }
            Write-Host ("  {0,-28} {1,-32} {2,6} ms" -f $_.Region, $_.Host, $_.PingMs) -ForegroundColor $color
        } else {
            Write-Host ("  {0,-28} {1,-32}  нет ICMP" -f $_.Region, $_.Host) -ForegroundColor DarkGray
        }
    }
    Write-Host ""
    Write-Host "Совет: выберите регион с минимальным пингом в Steam -> Настройки -> Загрузки -> Регион загрузки." -ForegroundColor Gray
}

function Restart-SteamClient {
    param([string]$RootPath)

    $steamExe = Join-Path $RootPath "steam.exe"
    $running = Get-Process -Name "steam" -ErrorAction SilentlyContinue
    if ($running) {
        Write-Host "Аккуратно закрываем Steam (-shutdown)..." -ForegroundColor Yellow
        Start-Process -FilePath $steamExe -ArgumentList "-shutdown" -NoNewWindow
        for ($i = 0; $i -lt 40; $i++) {
            if (-not (Get-Process -Name "steam" -ErrorAction SilentlyContinue)) {
                break
            }
            Start-Sleep -Milliseconds 500
        }
        if (Get-Process -Name "steam" -ErrorAction SilentlyContinue) {
            Write-Host "Steam не закрылся за 20 сек — принудительно завершаем процесс..." -ForegroundColor Yellow
            Stop-Process -Name "steam" -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 2
        }
    }

    Write-Host "Запускаем Steam..." -ForegroundColor Green
    Start-Process -FilePath $steamExe
}

if ($PingTest) {
    Test-SteamCacheRegions
    exit 0
}

$resolvedSteam = Resolve-SteamPath -ExplicitPath $SteamPath
$cfgPath = Join-Path $resolvedSteam "steam_dev.cfg"
$bakPath = Join-Path $resolvedSteam "steam_dev.cfg.bak"

Write-Host "Найдена папка Steam: $resolvedSteam" -ForegroundColor Cyan

if ($Mode -eq "revert") {
    if (Test-Path $bakPath) {
        Move-Item -Path $bakPath -Destination $cfgPath -Force
        Write-Host "Восстановлен исходный steam_dev.cfg из резервной копии." -ForegroundColor Green
    } elseif (Test-Path $cfgPath) {
        Remove-Item -Path $cfgPath -Force
        Write-Host "Файл steam_dev.cfg удалён — возвращены стандартные настройки Steam." -ForegroundColor Green
    } else {
        Write-Host "Файл steam_dev.cfg не найден, откатывать нечего." -ForegroundColor Yellow
    }

    if (-not $NoRestart) {
        Restart-SteamClient -RootPath $resolvedSteam
    }
    exit 0
}

if ((Test-Path $cfgPath) -and -not (Test-Path $bakPath)) {
    Copy-Item -Path $cfgPath -Destination $bakPath -Force
    Write-Host "Создана резервная копия существующего конфига: $bakPath" -ForegroundColor Gray
}

if ($Mode -eq "http1") {
    $lines = @(
        "@ForceContentServerType SteamCache",
        "@cMaxContentServersToRequest 40",
        "@cDefaultInitialDownloadSources 16",
        "@cMaxInitialDownloadSources 24",
        "@fMinDataRateToAttemptTwoConnectionsMbps 0.1",
        "@fDownloadRateImprovementToAddAnotherConnection 0.01",
        "@nClientDownloadEnableHTTP2PlatformWindows 0"
    )
    Write-Host "Профиль: SteamCache + HTTP/1.1 + 16..24 стартовых соединений (рекомендуемый)" -ForegroundColor Green
} else {
    $lines = @(
        "@ForceContentServerType SteamCache",
        "@cMaxContentServersToRequest 40",
        "@cDefaultInitialDownloadSources 16",
        "@cMaxInitialDownloadSources 24",
        "@fMinDataRateToAttemptTwoConnectionsMbps 0.1",
        "@fDownloadRateImprovementToAddAnotherConnection 0.01",
        "@nClientDownloadEnableHTTP2PlatformWindows 1",
        "@nClientDownloadInitWindowSizeHTTP2Stream 8000000",
        "@nClientDownloadInitWindowSizeHTTP2Connection 32000000"
    )
    Write-Host "Профиль: SteamCache + HTTP/2 (окна 8 МБ / 32 МБ) + 16..24 стартовых соединений" -ForegroundColor Green
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($cfgPath, (($lines -join "`r`n") + "`r`n"), $utf8NoBom)

Write-Host ""
Write-Host "Записано в ${cfgPath}:" -ForegroundColor Cyan
Get-Content $cfgPath | ForEach-Object { Write-Host "  $_" }
Write-Host ""

if (-not $NoRestart) {
    Restart-SteamClient -RootPath $resolvedSteam
} else {
    Write-Host "Перезапустите Steam вручную, чтобы параметры применились." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Готово! Проверить работу можно в файле: $(Join-Path $resolvedSteam 'logs\content_log.txt')" -ForegroundColor Green
Write-Host "В логе должны появиться строки 'Moving to source priority class 7' (SteamCache) и 20+ соединений." -ForegroundColor Gray
