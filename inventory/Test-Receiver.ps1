<#
.SYNOPSIS
    Проверка приёмника: отправляет одну тестовую запись и показывает ответ.

.DESCRIPTION
    Отправляет на адрес веб-приложения Apps Script ровно такой же JSON, как
    Inventory.exe, и печатает то, что ответил сервер — с расшифровкой.

    Тестовая запись помечена хостом TEST-RECEIVER: в таблице появится строка
    «Тест приёмника», её потом можно удалить. Если приёмник не ответил,
    строка не появится.

.PARAMETER Endpoint
    URL веб-приложения (заканчивается на /exec).

.PARAMETER Secret
    Код доступа — тот же, что в Code.gs / Code-tiny.gs.

.EXAMPLE
    .\Test-Receiver.ps1 -Endpoint 'https://script.google.com/macros/s/AKfy.../exec' -Secret 'nordic-inv-7f3k'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Endpoint,
    [string]$Secret = ''
)

$ErrorActionPreference = 'Continue'
$Endpoint = $Endpoint.Trim().Trim("'").Trim('"')

Write-Host ''
Write-Host 'Проверка приёмника инвентаризации' -ForegroundColor Cyan
Write-Host ('Адрес:  {0}' -f $Endpoint)
Write-Host ('Секрет: {0}' -f $(if ($Secret) { 'задан' } else { 'пустой' }))
Write-Host ''

if ($Endpoint -match 'docs\.google\.com/spreadsheets') {
    Write-Host 'ЭТО ССЫЛКА НА ТАБЛИЦУ, а нужен адрес веб-приложения Apps Script.' -ForegroundColor Red
    Write-Host 'Откройте таблицу - Расширения - Apps Script - Развернуть - Управление развёртываниями,' -ForegroundColor Yellow
    Write-Host 'скопируйте "URL веб-приложения" (заканчивается на /exec).' -ForegroundColor Yellow
    exit 2
}
if ($Endpoint -notmatch '^https://') {
    Write-Host 'Адрес должен начинаться с https://' -ForegroundColor Red
    exit 2
}
if ($Endpoint -notmatch '/exec$') {
    Write-Host 'Внимание: адрес не заканчивается на /exec — возможно, это не веб-приложение.' -ForegroundColor Yellow
    Write-Host ''
}

$fields = @(
    'ФИО Сотрудника', 'Тип', 'Имя пользователя', 'Имя устройства', 'Инвентарный номер',
    'Версия ОС', 'Серийный номер', 'IP Адрес', 'Производитель', 'Модель',
    'Производитель (МП)', 'Модель (МП)', 'Процессор', 'DDR', 'Размер (ОЗУ)', 'Слоты',
    'Модель диска', 'Размер диска', 'Тип диска', 'Видеокарта', 'Объём видеопамяти',
    'Модель монитора', 'Серийный номер монитора'
)

$row = [ordered]@{}
foreach ($f in $fields) { $row[$f] = 'тест' }
$row['ФИО Сотрудника'] = 'Тест приёмника'
$row['Имя устройства'] = 'TEST-RECEIVER'

$payload = [ordered]@{
    secret      = $Secret
    employee    = 'Тест приёмника'
    hostname    = 'TEST-RECEIVER'
    collectedAt = (Get-Date).ToString('s')
    row         = [pscustomobject]$row
    values      = @($fields | ForEach-Object { 'тест' })
    details     = [ordered]@{ BiosSerial = 'TEST'; BoardSerial = 'TEST' }
}

$json = $payload | ConvertTo-Json -Depth 8
$utf8 = [System.Text.Encoding]::UTF8.GetBytes($json)

$answer = $null
$status = 'unknown'
$errorText = ''

Write-Host 'Отправляю тестовую запись...' -ForegroundColor Cyan
try {
    $resp = Invoke-RestMethod -Uri $Endpoint -Method Post -Body $utf8 -ContentType 'application/json; charset=utf-8' -TimeoutSec 30 -ErrorAction Stop
    $answer = ($resp | ConvertTo-Json -Compress -Depth 5)
    $status = 'answered'
}
catch {
    $errorText = $_.Exception.Message
    # Apps Script отвечает редиректом — читаем тело ответа без перехода
    try {
        $raw = Invoke-WebRequest -Uri $Endpoint -Method Post -Body $utf8 `
                 -ContentType 'application/json; charset=utf-8' `
                 -MaximumRedirection 0 -TimeoutSec 30 -UseBasicParsing -ErrorAction Stop
        $status = 'http'
        $answer = ('HTTP {0}; тело: {1}' -f [int]$raw.StatusCode, (($raw.Content | Out-String).Trim()))
    }
    catch {
        $webEx = $_
        $respObj = $null
        try { $respObj = $webEx.Exception.Response } catch { }
        if ($respObj -and $respObj.StatusCode) {
            $status = 'http'
            $answer = ('HTTP {0}' -f [int]$respObj.StatusCode)
            try {
                $reader = New-Object System.IO.StreamReader($respObj.GetResponseStream())
                $body = $reader.ReadToEnd()
                $reader.Close()
                if ($body) { $answer = $answer + '; тело: ' + $body.Trim() }
            }
            catch { }
        }
        else {
            $status = 'neterror'
            $answer = $errorText
        }
    }
}

Write-Host ''
Write-Host '--- ответ приёмника ---' -ForegroundColor DarkGray
Write-Host $answer
Write-Host ''

$verdict = ''

if ($answer -and $answer -match '"ok"\s*:\s*true') {
    $verdict = 'УСПЕХ. Тестовая запись принята: в таблице появился лист «Ответы» (или строка имени TEST-RECEIVER). Если строка не появилась — скрипт развёрнут не в той таблице: открывайте Apps Script через Расширения из нужной таблицы.'
}
elseif ($answer -and $answer -match 'bad\s+secret') {
    $verdict = 'ПРИЁМНИК РАБОТАЕТ, но код доступа не совпадает. Впишите в Code.gs тот же секрет, что вводите здесь, сохраните и разверните новую версию (Развернуть - Управление развёртываниями - карандаш - Версия: Новая).'
}
elseif ($answer -and $answer -match '(?i)(accounts\.google\.com|Войти|Sign in|ServiceLogin)') {
    $verdict = 'ДОСТУП ЗАКРЫТ. В развёртывании стоит не «Все», поэтому Google требует вход. Развернуть - Управление развёртываниями - карандаш - "У кого есть доступ: Все" - Развернуть.'
}
elseif ($answer -and $answer -match '(?i)Authorization is required|Script function not found') {
    $verdict = 'РАЗВЁРНУТО НЕ ТО. Скорее всего в развёртывании выбран тип не «Веб-приложение» либо развёрнута старая версия без doPost. Сделайте: Развернуть - Новое развёртывание - шестерёнка - Веб-приложение.'
}
elseif ($answer -and $answer -match 'HTTP 40[34]') {
    $verdict = 'АДРЕС НЕВЕРНЫЙ (404/403). Скопируйте URL веб-приложения заново из "Управление развёртываниями" — он заканчивается на /exec и содержит длинный идентификатор.'
}
elseif ($status -eq 'neterror') {
    $verdict = 'СЕТЬ. Компьютер не достучался до script.google.com: нет интернета, блокировка прокси/файрвола или запрет Google. Проверьте, открывается ли https://script.google.com в браузере на этой машине.'
}
else {
    $verdict = 'ОТВЕТ НЕ РАСПОЗНАН. Скопируйте текст ответа выше и покажите администратору.'
}

Write-Host '--- что это значит ---' -ForegroundColor DarkGray
Write-Host $verdict -ForegroundColor Yellow
Write-Host ''

if ($verdict -like 'УСПЕХ*') { exit 0 }
else { exit 1 }
