#Requires -Version 5.1

<#
.SYNOPSIS
    PowerShell 5.1 Wrapper / Launcher for W11UI.cmd
.DESCRIPTION
    Parses W11UI.ini, provides an interactive menu to configure options,
    and launches W11UI.cmd. Core complex CMD logic is preserved.
.NOTES
    Must be run as Administrator.
#>

# 1. Инициализация путей и переменных
$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
$CmdScript = Join-Path -Path $ScriptDir -ChildPath "W11UI.cmd"
$IniFile   = Join-Path -Path $ScriptDir -ChildPath "W11UI.ini"
$LogFile   = Join-Path -Path $ScriptDir -ChildPath "W11UI_PS_Transcript.log"

# Проверка наличия необходимых файлов
if (-not (Test-Path $CmdScript)) {
    Write-Host "ERROR: W11UI.cmd not found in $ScriptDir" -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit 1
}
if (-not (Test-Path $IniFile)) {
    Write-Host "ERROR: W11UI.ini not found in $ScriptDir" -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit 1
}

# 2. Проверка прав администратора
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "ERROR: Administrator privileges required." -ForegroundColor Red
    Write-Host "Please right-click PowerShell and select 'Run as administrator'." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit 1
}

# 3. Функции для работы с INI (с сохранением оригинального форматирования)
function Read-W11UIIni {
    $config = @{}
    $lines = Get-Content -Path $IniFile
    foreach ($line in $lines) {
        if ($line -match '^\s*([^=]+)=(.*)$') {
            $rawKey = $matches[1]
            $key = $rawKey.Trim()
            $val = $matches[2].Trim()
            # Сохраняем сырой ключ (с пробелами) и значение
            $config[$key] = @{ RawKey = $rawKey; Value = $val }
        }
    }
    return $config
}

function Save-W11UIIni {
    param ($config)
    $lines = Get-Content -Path $IniFile
    $newLines = @()
    foreach ($line in $lines) {
        if ($line -match '^\s*([^=]+)=(.*)$') {
            $rawKey = $matches[1]
            $key = $rawKey.Trim()
            if ($config.ContainsKey($key)) {
                # Восстанавливаем строку с оригинальными пробелами до '='
                $newLines += "$($config[$key].RawKey)=$($config[$key].Value)"
            } else {
                $newLines += $line
            }
        } else {
            $newLines += $line
        }
    }
    $newLines | Set-Content -Path $IniFile -Encoding UTF8
}

# Вспомогательные функции для быстрого доступа к значениям
function Get-Cfg { param($k) return $config[$k].Value }
function Set-Cfg { param($k, $v) $config[$k].Value = $v }

# 4. Интерактивное меню
function Show-Menu {
    param ($config)
    while ($true) {
        Clear-Host
        Write-Host "====================== W11UI PS5.1 Wrapper ======================" -ForegroundColor Cyan
        Write-Host "Target        : $(Get-Cfg 'Target')"
        Write-Host "Repo          : $(Get-Cfg 'Repo')"
        Write-Host "Net35         : $(Get-Cfg 'Net35')"
        Write-Host "Cleanup       : $(Get-Cfg 'Cleanup')"
        Write-Host "ResetBase     : $(Get-Cfg 'ResetBase')"
        Write-Host "WinRE         : $(Get-Cfg 'WinRE')"
        Write-Host "LCUwinre      : $(Get-Cfg 'LCUwinre')"
        Write-Host "LCUmsuExpand  : $(Get-Cfg 'LCUmsuExpand')"
        Write-Host "UpdtBootFiles : $(Get-Cfg 'UpdtBootFiles')"
        Write-Host "SkipEdge      : $(Get-Cfg 'SkipEdge')"
        Write-Host "SkipWebView   : $(Get-Cfg 'SkipWebView')"
        Write-Host "ISO           : $(Get-Cfg 'ISO')"
        Write-Host "AutoStart     : $(Get-Cfg 'AutoStart')"
        Write-Host "===============================================================" -ForegroundColor Cyan

        Write-Host "[1] Target (Path/WIM/OS)   [2] Repo (Updates Location)"
        Write-Host "[3] Net35 (Enable/Disable) [4] Cleanup System Image"
        Write-Host "[5] Reset Image Base       [6] Update WinRE.wim"
        Write-Host "[7] Skip Edge/WebView      [8] Create ISO"
        Write-Host "[9] AutoStart (Yes/No)     [0] START PROCESS"
        Write-Host "[Q] Quit" -ForegroundColor Red
        Write-Host "===============================================================" -ForegroundColor Cyan

        $choice = Read-Host "Select an option"
        switch ($choice) {
            '1' { Set-Cfg 'Target' (Read-Host "Enter Target path (or leave blank for current OS)") }
            '2' { Set-Cfg 'Repo' (Read-Host "Enter Updates Repo path") }
            '3' { Set-Cfg 'Net35' $(if (Get-Cfg 'Net35') { '0' } else { '1' }) }
            '4' { Set-Cfg 'Cleanup' $(if (Get-Cfg 'Cleanup') { '0' } else { '1' }) }
            '5' {
                $rb = Read-Host "ResetBase (0=No, 1=Yes, 2=Extra)"
                if ($rb -eq '0' -or $rb -eq '1' -or $rb -eq '2') { Set-Cfg 'ResetBase' $rb }
            }
            '6' { Set-Cfg 'WinRE' $(if (Get-Cfg 'WinRE') { '0' } else { '1' }) }
            '7' {
                Set-Cfg 'SkipEdge' $(if (Get-Cfg 'SkipEdge') { '0' } else { '1' })
                Set-Cfg 'SkipWebView' $(if (Get-Cfg 'SkipWebView') { '0' } else { '1' })
            }
            '8' { Set-Cfg 'ISO' $(if (Get-Cfg 'ISO') { '0' } else { '1' }) }
            '9' { Set-Cfg 'AutoStart' $(if (Get-Cfg 'AutoStart') { '0' } else { '1' }) }
            '0' {
                Save-W11UIIni -config $config
                return
            }
            {$_ -eq 'Q' -or $_ -eq 'q'} { exit 0 }
            default { Write-Host "Invalid choice." -ForegroundColor Yellow; Start-Sleep -Seconds 1 }
        }
    }
}

# 5. Главный цикл выполнения
$config = Read-W11UIIni

# Показываем меню для настройки (если AutoStart не был включен ранее)
Show-Menu -config $config

# Запуск логирования всех действий PowerShell
Start-Transcript -Path $LogFile -Append | Out-Null
Write-Host "Starting W11UI.cmd process..." -ForegroundColor Green
Write-Host "Log file: $LogFile" -ForegroundColor Gray

# Настройка процесса для вызова CMD
$pinfo = New-Object System.Diagnostics.ProcessStartInfo
$pinfo.FileName = "cmd.exe"
# /c закроет CMD после завершения, /k оставит открытым. Используем /c, т.к. W11UI сам управляет паузами.
$pinfo.Arguments = "/c `"$CmdScript`""
$pinfo.WorkingDirectory = $ScriptDir
$pinfo.UseShellExecute = $false # Позволяет CMD работать в текущем окне консоли

$p = New-Object System.Diagnostics.Process
$p.StartInfo = $pinfo
$p.Start() | Out-Null
$p.WaitForExit()

Stop-Transcript
Write-Host "Process finished. Exit code: $($p.ExitCode)" -ForegroundColor Green
Read-Host "Press Enter to exit"