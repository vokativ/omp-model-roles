@echo off
setlocal enabledelayedexpansion

:: ============================================================================
:: omp-wt: Universal Windows launcher for Git Worktree Manager for OMP
:: Supports CMD, PowerShell, Windows Terminal, and automated harnesses
:: ============================================================================

where pwsh.exe >nul 2>&1
if %ERRORLEVEL% equ 0 (
    pwsh.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0omp-wt.ps1" %*
    exit /b !ERRORLEVEL!
)

where powershell.exe >nul 2>&1
if %ERRORLEVEL% equ 0 (
    powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0omp-wt.ps1" %*
    exit /b !ERRORLEVEL!
)

echo Error: Neither pwsh.exe nor powershell.exe was found in PATH. >&2
exit /b 1
