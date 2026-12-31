@echo off
chcp 65001 >nul
title פורטל ישיבה - פתיחה מקומית
cd /d "%~dp0"
echo.
echo   פורטל ישיבה תיכונית - פתיחה מקומית
echo   http://localhost:3055
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0open-website.ps1"
set EXIT_CODE=%ERRORLEVEL%
if %EXIT_CODE% NEQ 0 (
    echo.
    echo   ההרצה נכשלה. ראה את ההודעות למעלה.
    pause
    exit /b %EXIT_CODE%
)
