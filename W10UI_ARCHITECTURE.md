Обзор
W10UI.cmd — это комплексный batch-скрипт (версия 10.67) для автоматизации интеграции обновлений Windows 10/11 в offline-образы (WIM/ISO) или текущую операционную систему. Скрипт поддерживает работу с Cumulative Updates (LCU), Servicing Stack Updates (SSU), .NET Framework, Edge Chromium, драйверами и другими компонентами.
Архитектура скрипта
1. Инициализация и конфигурация
1.1. Переменные окружения и пути:

    @setlocal DisableDelayedExpansion
    @set uiv=v10.67

Ключевые переменные:
Target — целевой образ (путь к WIM, ISO или текущая ОС)
Repo — расположение файлов обновлений
DismRoot — путь к dism.exe (по умолчанию системный)
_CabDir — временная директория для распаковки (W10UItemp)
MountDir — точка монтирования WIM-образов (W10UImount)
WinreMount — точка монтирования WinRE.wim (W10UImountre)
1.2. Конфигурация через W10UI.ini
Скрипт читает конфигурацию из файла W10UI.ini в секции [W10UI-Configuration]:
    [W10UI-Configuration]
    Target        =                    # Путь к образу или пусто для текущей ОС
    Repo          =                    # Путь к обновлениям
    Net35         =1                   # Включить .NET Framework 3.5
    Cleanup       =0                   # Очистка устаревших компонентов
    ResetBase     =0                   # Сброс базы компонентов (0/1/2)
    WinRE         =1                   # Обновлять WinRE.wim
    LCUwinre      =0                   # Принудительно обновлять WinRE с LCU
    LCUmsuExpand  =0                   # Распаковывать LCU из MSU (0/1/2/3)
    UpdtBootFiles =0                   # Обновлять загрузочные файлы
    SkipEdge      =0                   # Пропустить Edge Chromium (0/1/2)
    SkipWebView   =0                   # Пропустить Edge WebView
    UseWimlib     =0                   # Использовать wimlib-imagex вместо DISM
    ISO           =1                   # Создать ISO после интеграции
    AutoStart     =0                   # Автоматический запуск без меню
    AddDrivers    =0                   # Добавить драйверы

2. Определение архитектуры и версии
2.1. Определение архитектуры хоста
set "xOS=amd64"
    if /i "%PROCESSOR_ARCHITECTURE%"=="arm64" set "xOS=arm64"
    if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if "%PROCESSOR_ARCHITEW6432%"==" " set "xOS=x86"

Поддерживаемые архитектуры:
x86 — 32-битная
amd64 — 64-битная x86
arm64 — ARM64
2.2. Определение версии Windows
    for /f "tokens=6 delims=[]. " %%# in ('ver') do set winbuild=%%#

Критические версии сборки:
10240 — минимальная поддерживаемая (Windows 10 RTM)
17763 — Windows 10 1809 / Server 2019
19041 — Windows 10 2004
22000 — Windows 11 21H2
22621 — Windows 11 22H2
26052 — новые форматы обновлений (MumX v2)
26100 — Windows 11 24H2

3. Основные режимы работы
3.1. Целевые объекты (Target)
Типы целей:
1. Online OS — текущая операционная система
    set dismtarget=/online

2. Offline Image — смонтированный offline-образ
    set dismtarget=/image:"!mountdir!"

3. WIM File — файл WIM (install.wim, boot.wim, winre.wim)
    set wim=1

4. DVD Distribution — распакованный ISO/USB
   set dvd=1

 3.2. Определение типа цели
    if /i "!target!"=="%SystemDrive%" (
    set online=1
    ) else if /i "%target:~-4%"==".wim" (
        set wim=1
    ) else if exist "!target!\sources\install.wim" (
        set dvd=1
    ) else if exist "!target!\Windows\regedit.exe" (
        set offline=1
    )

4. Обработка обновлений
4.1. Типы обновлений
Классификация пакетов:
SSU (Servicing Stack Update) — обновления стека обслуживания
LCU (Latest Cumulative Update) — накопительные обновления
NetFx — .NET Framework
EdgeChromium — Microsoft Edge
SafeOS DU — обновления WinRE/WinPE
Enablement Package — пакеты активации функций
Defender — определения антивируса
Drivers — драйверы устройств
4.2. Форматы контейнеров обновлений
Поддерживаемые форматы:
1. CAB — стандартные CAB-файлы
    Windows10.0-KB5001234-x64.cab

2. MSU — Microsoft Update Standalone
    Windows10.0-KB5001234-x64.msu

3. PSF/WIM — новые форматы с delta-компрессией (build 22621+)
    Windows10.0-KB5001234-x64.wim
    Windows10.0-KB5001234-x64.psf

4.3. Распаковка обновлений
Алгоритм обработки MSU:
    :cab1
    :: Извлечение KB-номера из имени файла
    for /f "tokens=2 delims=-" %%V in ('echo "!package!"') do set kb=%%V

    :: Проверка наличия PSF (delta-компрессия)
    expand.exe -d -f:Windows.psf "!repo!!package!" | findstr /i %arch%.psf
    if %errorlevel%==0 (
        set uupmsu=1
        set msuwim=2
    )

    :: Распаковка CAB из MSU
    %_exp% -f:Windows.cab "!repo!!package!" "!repo!"

Обработка PSF (PSFExtractor):
    :cabpsf:
    function P($CabFile, $DllFile = 'msdelta.dll') {
        # Применение delta-компрессии через msdelta.dll
        [void]$Win32::ApplyDeltaB(0, $src, $dlt, [ref]$trg)
    }

5. Работа с WIM-образами
5.1. Монтирование образов
    :mount
    %_dism2%:"!_cabdir!" /Mount-Wim /Wimfile:%_wimfile% /Index:%%# /MountDir:"!mountdir!"

Параллельная обработка индексов:
    for %%# in (%indices%) do (
        echo Mounting %_wimfile% - index %%#/%imgcount%
        # Монтирование, обновление, размонтирование
    )

5.2. Оптимизация и экспорт
    :: Стандартный DISM
    %_dism2%:"!_cabdir!" /Export-Image /SourceImageFile:%_wimfile% /All /DestinationImageFile:temp.wim

    :: Альтернатива через wimlib-imagex
    !_wimlib! export %_wimfile% all temp.wim --compress=LZX

5.3. Конвертация форматов
    :: WIM → ESD (высокое сжатие)
    %_dism2%:"!_cabdir!" /Export-Image /SourceImageFile:sources\install.wim /All /DestinationImageFile:sources\install.esd /Compress:Recovery

    :: Split WIM (для FAT32)
    %_dism2%:"!_cabdir!" /Split-Image /ImageFile:sources\install.wim /SWMFile:sources\install.swm /FileSize:3500

6. Интеграция обновлений
6.1. Порядок установки
Критически важный порядок:
SSU (Servicing Stack) — первым
LCU (Cumulative) — после SSU
NetFx (.NET Framework) — с повторной установкой LCU
Edge/WebView — в конце
SafeOS (WinRE) — отдельно для WinRE.wim
    :doupdate
    :: Установка SSU
    if defined servicingstack (
        %_dism2%:"!_cabdir!" %dismtarget% /Add-Package %servicingstack%
    )

    :: Установка LCU
    if defined cumulative (
        %_dism2%:"!_cabdir!" %dismtarget% /Add-Package %cumulative%
    )

    :: Повторная установка LCU после .NET 3.5
    if defined net35source (
        %_dism2%:"!_cabdir!" %dismtarget% /Add-Package %netlcu%
    )

6.2. Обработка .NET Framework 3.5
    :enablenet35
    %_dism2%:"!_cabdir!" %dismtarget% /Enable-Feature /FeatureName:NetFx3 /All /LimitAccess /Source:!net35source!

    :: Повторная установка LCU после активации .NET
    if defined netlcu (
        %_dism2%:"!_cabdir!" %dismtarget% /Add-Package %netlcu%
    )

6.3. Обновление WinRE.wim
    :winre
    :: Копирование WinRE из смонтированного образа
    copy /y "!mountdir!\Windows\System32\Recovery\winre.wim" "!_work!\winre.wim"

    :: Монтирование WinRE
    %_dism2%:"!_cabdir!" /Mount-Wim /Wimfile:winre.wim /Index:1 /MountDir:"!winremount!"

    :: Применение обновлений SafeOS
    call :doupdate winre

    :: Размонтирование и оптимизация
    %_dism2%:"!_cabdir!" /Unmount-Wim /MountDir:"!winremount!" /Commit
    !_wimlib! optimize winre.wim

    :: Копирование обратно
    copy /y "!_work!\winre.wim" "!mountdir!\Windows\System32\Recovery"

7. Работа с реестром
7.1. Загрузка кустов реестра
    :hiveON
    reg.exe load HKLM\uiSOFTWARE "!mumtarget!\Windows\System32\Config\SOFTWARE"
    reg.exe load HKLM\uiCOMPONENTS "!mumtarget!\Windows\System32\Config\COMPONENTS"

    :hiveOFF
    reg.exe unload HKLM\uiSOFTWARE
    reg.exe unload HKLM\uiCOMPONENTS

7.2. Управление компонентами SideBySide
    :sbsconfig
    :: Настройка поведения очистки компонентов
    reg.exe add "%_sbs%" /v SupersededActions /t REG_DWORD /d %1 /f
    reg.exe add "%_sbs%" /v DisableResetbase /t REG_DWORD /d %2 /f
    reg.exe add "%_sbs%" /v DisableComponentBackups /t REG_DWORD /d %3 /f

7.3. Обработка Baseline пакетов (build 26052+)
    :regBase
    :: Поиск baseline-пакетов
    reg.exe query "%_CBS%" /s /v Baseline | findstr /i Package_for_RollupFix

    :: Установка Baseline флага
    (echo New-ItemProperty '%p%%%G' Baseline -Value 1 -Force -EA 0) >> "!_cabdir!\W10UIreg.txt"

8. Очистка и оптимизация
8.1. Cleanup Image
    :cleanup
    :: Стандартная очистка
    %_dism2%:"!_cabdir!" %dismtarget% /Cleanup-Image /StartComponentCleanup

    :: С сбросом базы (удаление возможности отката)
    %_dism2%:"!_cabdir!" %dismtarget% /Cleanup-Image /StartComponentCleanup /ResetBase

8.2. Уровни ResetBase
0 — не выполнять сброс
1 — стандартный сброс после всех обновлений
2 — сброс после каждого LCU (build 26052+)
    if %ResetBase% equ 2 if %_build% geq 26052 (
        call :rebase  # Сброс после каждого LCU
    )

9. Создание ISO
9.1. Определение даты и метки
    :DATEISO
    :: Извлечение даты из setuphost.exe
    for /f "tokens=6 delims=.) " %%# in ('powershell "(gi '!_fvr1!').VersionInfo.FileVersion"') do set "_ddd=%%#"
    set "isodate=%_ddd%"

    :: Формирование имени файла
    set "_label=%isover%.%isodate%.%isolab%"
    if %_SrvEdt% equ 1 (set _label=%_label%_SERVER) else (set _label=%_label%_CLIENT)

9.2. Создание загрузочного ISO
    :ISO
    :: Через oscdimg.exe
    !_ff! -bootdata:%b% -o -m -u2 -udfver102 -l "%isover%" . "%isofile%"

    :: Альтернатива через PowerShell (IMAPI)
    call :DIR2ISO . "%isofile%" %u% "%isover%"

Параметры загрузочных образов:
    :: BIOS + UEFI
    set "b=2#p0,e,b".\boot\etfsboot.com"#pEF,e,b".\efi\microsoft\boot\efisys.bin""

    :: Только UEFI (ARM64)
    set "b=1#pEF,e,b".\efi\microsoft\boot\efisys.bin""

10. Встроенные PowerShell-функции
10.1. PSFExtractor (Delta Compression)
    :cabpsf:
    function Native($DllFile) {
        # Динамическое создание P/Invoke для msdelta.dll
        [void]$Class.DefinePInvokeMethod('ApplyDeltaB', $Lib, ...)
    }

    function ApplyDelta($dBuffer, $dFile) {
        # Применение delta-компрессии
        [void]$Win32::ApplyDeltaB(0, $src, $dlt, [ref]$trg)
    }

    function P($CabFile, $DllFile = 'msdelta.dll') {
        # Основная функция распаковки PSF
        foreach ($DeltaFile in $DeltaList.Values) {
            if ($DeltaFile.stype -eq "PA30" -or $DeltaFile.stype -eq "PA31") {
                ApplyDelta $Buffer $WhereFile
            }
        }
    }

10.2. WIM Extraction
    :wimmsu:
    function E($WimPath, $InnFile, $OutFile) {
        # Извлечение файлов из WIM через wimgapi.dll
        $hWim = $WIMG::WIMCreateFile($WimPath, "0x80000000", 3, ...)
        $hImage = $WIMG::WIMLoadImage($hWim, 1)
        [void]$WIMG::WIMExtractImagePath($hImage, $InnFile, $OutFile, 0)
    }

10.3. CBS Registry Manipulation
    :cbsreg:
    # Получение токена TrustedInstaller
    $tiProc = [Diagnostics.Process]::GetProcessById(([WMI]'Win32_Service.Name=''TrustedInstaller''').ProcessId)
    [void]$Win32::OpenProcessToken($tiProc.Handle, 46, [ref]$tiTkn)
    [void]$Win32::SetThreadToken(0, $dupTkn)

    # Выполнение команд реестра с правами TI
    iex ([IO.File]::ReadAllText($r)) | Out-Null

10.4. ISO Creation (IMAPI)
    $:DIR2ISO:
    function :DIR2ISO ($dir, $iso, $efi=0, $vol='DVD_ROM') {
        # Создание ISO через IMAPI2
        $fsi=new-object -ComObject IMAPI2FS.MsftFileSystemImage
        $fsi.FileSystemsToCreate=4  # UDF
        $fsi.UDFRevision=0x102

        # Добавление загрузочных образов
        if ($bootable) {
            $fsi.BootImageOptionsArray=$BOOT
        }

        $obj=$fsi.CreateResultImage()
        [dir2iso]::Create($iso,[ref]$obj.ImageStream,$obj.BlockSize,$obj.TotalBlocks)
    }

11. Обработка ошибок и отладка
11.1. Режим отладки
    set _Debug=0
    if %_Debug% equ 0 (
        set "_Nul1=1 >nul"
        set "_Pause=pause >nul"
    ) else (
        set "_Nul1="
        set "_Pause="
        @echo on
        @prompt $G
    )

11.2. Логирование
    set "_dLog=%SystemRoot%\Logs\DISM"
    %_dism2%:"!_cabdir!" %dismtarget% /LogPath:"%_dLog%\DismSSU.log" /Add-Package ...

11.3. Обработка ошибок монтирования
    :E_MOUNT
    dism.exe /Unmount-Wim /MountDir:"!winremount!" /Discard
    dism.exe /Unmount-Wim /MountDir:"!mountdir!" /Discard
    dism.exe /Cleanup-Mountpoints
    dism.exe /Cleanup-Wim

12. Особенности работы с разными версиями
12.1. Windows 10 (build 10240-19045)
Стандартные CAB/MSU форматы
Edge Legacy (не Chromium)
Поддержка .NET 3.5
12.2. Windows 11 21H2/22H2 (build 22000-22631)
Новые форматы PSF/WIM
MumX контейнеры
LCUmsuExpand для распаковки
12.3. Windows 11 24H2+ (build 26052+)
MumX v2 контейнеры
Автоматическая распаковка LCU
ResetBase после каждого LCU
Baseline пакеты
HotPatch обновления
    if %_build% geq 26052 (
        if %LCUmsuExpand% equ 2 (set LCUmsuExpand=0)
        else if %LCUmsuExpand% equ 3 (set LCUmsuExpand=0)
        else (set LCUmsuExpand=1)  # Авто-включение

        # Обработка MumX v2
        if exist "!_cabdir!\mum_x*.mumx.???" (
            powershell "$bb = Get-Content '!_cabdir!\mum_x%%#' -Encoding Byte -Total 216; if ('77 85 77 88' -eq $bb[208..211]) {$bb[215].ToString()}"
        )
    )

13. Внешние зависимости
13.1. Обязательные компоненты
DISM.exe (Windows 10 ADK или системный)
PowerShell 5.1+ (для PSF-обработки)
expand.exe (системный)
13.2. Опциональные компоненты
wimlib-imagex.exe — быстрая альтернатива DISM
oscdimg.exe / cdimage.exe — создание ISO (из ADK)
PSFExtractor.exe — альтернативный PSF-экстрактор
13.3. Системные DLL
msdelta.dll — delta-компрессия
UpdateCompression.dll — новые алгоритмы сжатия (build 26052+)
wimgapi.dll — работа с WIM
dpx.dll — delta patching
14. Поток выполнения (Execution Flow)
1. Инициализация
   ├─ Проверка прав администратора
   ├─ Чтение W10UI.ini
   └─ Определение архитектуры и версии

2. Определение цели
   ├─ Online OS?
   ├─ Offline Image?
   ├─ WIM File?
   └─ DVD Distribution?

3. Подготовка
   ├─ Создание временных директорий
   ├─ Проверка наличия обновлений
   ├─ Определение типа обновлений (SSU/LCU/NetFx/etc)
   └─ Распаковка PSF/MSU контейнеров

4. Обработка образа
   ├─ Монтирование WIM (если требуется)
   ├─ Загрузка кустов реестра
   └─ Настройка SideBySide параметров

5. Интеграция обновлений
   ├─ Установка SSU
   ├─ Установка LCU
   ├─ Активация .NET 3.5 (если нужно)
   ├─ Повторная установка LCU
   ├─ Обновление WinRE.wim
   └─ Добавление драйверов (если нужно)

6. Очистка и оптимизация
   ├─ Cleanup Image
   ├─ ResetBase (если включено)
   └─ Оптимизация WIM

7. Финализация
   ├─ Размонтирование образов
   ├─ Конвертация WIM → ESD (если нужно)
   ├─ Создание ISO
   └─ Очистка временных файлов

15. Ограничения и известные проблемы
Требования к диску:
Минимум 10 GB свободного места для распаковки
NTFS для монтирования WIM
Ограничения версий:
ResetBase ломает "Reset this PC" для build < 1809
HotPatch обновления не поддерживаются
Совместимость:
Требуется PowerShell 5.1+
Для старых ОС нужен Windows 10 ADK
Производительность:
WIM → ESD конвертация потребляет много CPU/RAM
PSF-распаковка медленнее стандартной

16. Расширение функционала
16.1. Добавление новых типов обновлений
    :: В функции :procmum добавить проверку
    if exist "%dest%\new-update-type.manifest" (
        set "newtype=!newtype! /PackagePath:%dest%\update.mum"
    )

16.2. Поддержка новых форматов
    # Добавить обработку в :cabpsf:
    function NewFormat($File) {
        # Логика распаковки нового формата
    }

Заключение
W10UI.cmd представляет собой мощный инструмент автоматизации интеграции обновлений Windows, поддерживающий все современные форматы и особенности servicing stack. Скрипт сочетает в себе batch-логику для управления процессом и PowerShell для сложной обработки delta-компрессии и работы с реестром.

Ключевые преимущества:
Полная автоматизация процесса
Поддержка всех версий Windows 10/11
Работа с новыми форматами PSF/MumX
Гибкая конфигурация через INI
Встроенная обработка ошибок

Рекомендации по использованию:
Всегда тестировать на тестовых образах
Использовать ResetBase=1 только для финальных образов
Проверять наличие всех необходимых DLL
Мониторить свободное место на диске