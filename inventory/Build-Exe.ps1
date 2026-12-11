<#
.SYNOPSIS
    Собирает Inventory.exe для раздачи сотрудникам.

.DESCRIPTION
    Берёт Collect-Inventory.ps1, подставляет адрес приёмника и пароль,
    упаковывает через модуль ps2exe в dist\Inventory.exe.

    Нужен Windows и интернет при первом запуске (модуль ps2exe ставится
    из PowerShell Gallery в профиль текущего пользователя).

.PARAMETER Endpoint
    URL веб-приложения Apps Script (заканчивается на /exec) или любой
    HTTP-приёмник, отвечающий на POST {"ok":true}.

.PARAMETER Secret
    Общий пароль. Должен совпадать с SECRET в Code.gs.

.PARAMETER OutputName
    Имя файла на выходе.

.PARAMETER HideConsole
    Собрать без чёрного окна консоли (останется только диалог ввода имени
    и итоговое сообщение).

.EXAMPLE
    .\Build-Exe.ps1 -Endpoint 'https://script.google.com/macros/s/AKfy…/exec' -Secret 'nordic-inv-7f3k'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Endpoint,
    [string]$Secret = '',
    [string]$OutputName = 'Inventory.exe',
    [switch]$HideConsole
)

$ErrorActionPreference = 'Stop'

$Endpoint = $Endpoint.Trim().Trim("'").Trim('"')

if ($Endpoint -match 'docs\.google\.com/spreadsheets') {
    throw ('Это ссылка на саму Google-таблицу, а нужен адрес веб-приложения Apps Script.' + [Environment]::NewLine +
           'Откройте таблицу - Расширения - Apps Script - Развернуть - Развернуть (Управление развёртываниями),' + [Environment]::NewLine +
           'скопируйте "URL веб-приложения". Он длинный, начинается с https://script.google.com/macros/s/ и заканчивается на /exec.')
}

if ($Endpoint -notmatch '^https://') {
    throw 'Endpoint должен начинаться с https:// — иначе данные уйдут открытым текстом.'
}

if ($Endpoint -match 'docs\.google\.com/forms') {
    if ($Endpoint -notmatch 'entry\.\d+') {
        throw ('Ссылка на Google Форму должна быть предзаполненной: в ней есть entry.<цифры>.' + [Environment]::NewLine +
               'В форме: три точки (справа сверху) - Получить предзаполненную ссылку - вписать любой текст - Получить ссылку - Копировать.')
    }
}
elseif ($Endpoint -notmatch '/exec$') {
    Write-Host 'Внимание: адрес не заканчивается на /exec. Проверьте, что это URL веб-приложения, а не редактора скрипта.' -ForegroundColor Yellow
}

$source = Join-Path $PSScriptRoot 'Collect-Inventory.ps1'
if (-not (Test-Path -LiteralPath $source)) {
    throw "Не найден исходный скрипт: $source"
}

$distDir = Join-Path $PSScriptRoot 'dist'
if (-not (Test-Path -LiteralPath $distDir)) {
    New-Item -ItemType Directory -Path $distDir | Out-Null
}

# --- подстановка адреса и пароля в копию скрипта ---
$buildScript = Join-Path $distDir 'Inventory.build.ps1'
$content = [System.IO.File]::ReadAllText($source, [System.Text.Encoding]::UTF8)
$lines = $content -split "`r?`n"

$endpointValue = $Endpoint.Replace("'", "''")
$secretValue = $Secret.Replace("'", "''")

for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*\$DefaultEndpoint\s*=') {
        $lines[$i] = '$DefaultEndpoint = ' + "'" + $endpointValue + "'"
    }
    elseif ($lines[$i] -match '^\s*\$DefaultSecret\s*=') {
        $lines[$i] = '$DefaultSecret   = ' + "'" + $secretValue + "'"
    }
}

$patched = $lines -join "`r`n"
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
[System.IO.File]::WriteAllText($buildScript, $patched, $utf8Bom)
Write-Host ("Подготовлен скрипт сборки: {0}" -f $buildScript) -ForegroundColor DarkGray

# --- ps2exe ---
if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    Write-Host 'Модуль ps2exe не найден, устанавливаю из PowerShell Gallery...' -ForegroundColor Yellow
    if (-not (Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue)) {
        Install-PackageProvider -Name NuGet -Scope CurrentUser -Force | Out-Null
    }
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
    Install-Module -Name ps2exe -Scope CurrentUser -Force -AllowClobber
}
Import-Module ps2exe -Force

$target = Join-Path $distDir $OutputName
$noConsole = [bool]$HideConsole

Invoke-PS2EXE -InputFile $buildScript `
              -OutputFile $target `
              -Title 'Инвентаризация рабочего места' `
              -Description 'Сбор инвентаризации ПК и отправка администратору' `
              -Company 'Admin' `
              -Product 'Inventory' `
              -Version '1.1.0.0' `
              -RequireAdmin:$false `
              -noConsole:$noConsole

Write-Host ''
Write-Host ("Готово: {0}" -f $target) -ForegroundColor Green
Write-Host 'Раздайте этот файл сотрудникам: при запуске они вводят фамилию, дальше всё само.' -ForegroundColor Cyan
