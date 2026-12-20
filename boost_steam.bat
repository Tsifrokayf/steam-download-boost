@echo off
chcp 65001 >nul
title Steam Download Boost — Ускорение загрузки Steam на ПК

:menu
cls
echo ===============================================================
echo   Steam Download Boost (SteamCache + многопоточные соединения)
echo ===============================================================
echo.
echo   [1] Применить оптимизацию (HTTP/1.1 + SteamCache) [Рекомендуется]
echo   [2] Применить оптимизацию (HTTP/2 + увеличенные окна 8/32 МБ)
echo   [3] Проверить пинг до серверов Valve SteamCache
echo   [4] Откатить изменения (удалить steam_dev.cfg)
echo   [0] Выход
echo.
set /p choice=Выберите пункт [0-4]: 

if "%choice%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0apply_steam_boost.ps1" -Mode http1
    pause
    goto menu
)
if "%choice%"=="2" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0apply_steam_boost.ps1" -Mode http2
    pause
    goto menu
)
if "%choice%"=="3" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0apply_steam_boost.ps1" -PingTest
    pause
    goto menu
)
if "%choice%"=="4" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0apply_steam_boost.ps1" -Mode revert
    pause
    goto menu
)
if "%choice%"=="0" exit /b 0
goto menu
