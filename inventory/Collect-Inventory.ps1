<#
.SYNOPSIS
    Сбор инвентаризации рабочего места в формате листа «Рабочие места».

.DESCRIPTION
    Собирает сведения о ПК/ноутбуке через CIM (WMI) и формирует одну строку
    ровно в том порядке колонок, что и в Google-таблице «Инвентаризация Нордик».

    Серийный номер выбирается по правилу вендора:
      * Huawei/Honor  -> серийный номер материнской платы (baseboard);
      * ASUS, MSI и др. -> серийный номер из BIOS (system serial);
      * если значение является заглушкой (Default string, BSS-0123456789 и т.п.) -
        берётся альтернативное поле;
      * если оба поля — заглушки (самосборный ПК на ASRock и подобное) — номер платы.

    Режимы:
      * раздача (Endpoint задан) — сотрудник видит одно окно с полем «фамилия и имя»
        и кнопкой «Завершить»; дальше программа молчит, ход работы пишется в
        %LOCALAPPDATA%\Inventory\inventory.log;
      * локальный (-NoSend) — подробный вывод в консоль и буфер обмена.

    Результат:
      * строка в консоли (для проверки глазами);
      * CSV в папке скрипта (разделитель «;», UTF-8 с BOM — открывается в Excel);
      * JSON со всеми исходными значениями (BIOS/плата/мониторы и т.д.);
      * строка в буфере обмена (Tab-разделитель) — можно сразу вставить в таблицу.

.PARAMETER OutDir
    Куда сохранять файлы. По умолчанию — папка скрипта.

.PARAMETER NoClipboard
    Не копировать строку в буфер обмена.

.EXAMPLE
    .\Collect-Inventory.ps1
    .\Collect-Inventory.ps1 -OutDir C:\Temp -NoClipboard
#>
[CmdletBinding()]
param(
    [string]$Employee = '',
    [string]$Endpoint = '',
    [string]$Secret = '',
    [string]$OutDir = '',
    [switch]$NoSend,
    [switch]$NoGui,
    [switch]$Clipboard,
    [switch]$NoClipboard
)

# ======================= НАСТРОЙКИ РАСПРОСТРАНЕНИЯ =======================
# Эти две строки подставляет Build-Exe.ps1 при сборке exe.
# Можно также править руками или передавать параметрами -Endpoint / -Secret.
$DefaultEndpoint = ''
$DefaultSecret   = ''
# ========================================================================

if ([string]::IsNullOrWhiteSpace($Endpoint)) { $Endpoint = $DefaultEndpoint }
if ([string]::IsNullOrWhiteSpace($Secret))   { $Secret   = $DefaultSecret }

$ErrorActionPreference = 'Continue'

function Report-Failure {
    # Сотруднику ничего не показываем: ошибка уходит в отчёт (статус + текст)
    # и в журнал, чтобы администратор видел, что именно не получилось.
    param([string]$Message, [string]$Where = '')

    $errText = [string]$Message
    if ($Where) { $errText = $errText + ' | ' + $Where }
    $errText = ($errText -replace '\s+', ' ').Trim()
    if ($errText.Length -gt 900) { $errText = $errText.Substring(0, 900) }

    $full = ('шаг "{0}": {1}' -f $script:Stage, $errText)
    try { Write-Log ('ОШИБКА. ' + $full) } catch { }

    if ([string]::IsNullOrWhiteSpace($Endpoint)) { return }
    if (-not (Get-Command Send-InventoryPayload -ErrorAction SilentlyContinue)) { return }

    $payload = [ordered]@{
        secret      = $Secret
        employee    = [string]$script:EmployeeName
        hostname    = [string]$script:DeviceName
        collectedAt = (Get-Date).ToString('s')
        status      = 'error'
        error       = $full
        row         = $null
        values      = @()
        details     = [ordered]@{ Stage = $script:Stage }
    }
    $json = $payload | ConvertTo-Json -Depth 6

    if (Send-InventoryPayload -Uri $Endpoint -Json $json) { return }

    $queueDir = $null
    if (Get-Command Get-PendingDir -ErrorAction SilentlyContinue) { $queueDir = Get-PendingDir }
    if (-not $queueDir) { return }
    try {
        $name = ('error_{0}_{1}.json' -f $script:DeviceName, (Get-Date -Format 'yyyyMMdd-HHmmss'))
        $utf8Bom = New-Object System.Text.UTF8Encoding($true)
        [System.IO.File]::WriteAllText((Join-Path $queueDir $name), $json, $utf8Bom)
    }
    catch { }
}

# Любая непойманная ошибка не должна показываться сотруднику диалогом.
trap {
    try {
        $msg = [string]$_.Exception.Message
        $where = ''
        try {
            $line = $_.InvocationInfo.ScriptLineNumber
            if ($line) { $where = 'строка ' + $line }
        }
        catch { }
        if (Get-Command Report-Failure -ErrorAction SilentlyContinue) {
            Report-Failure -Message $msg -Where $where
        }
        else {
            try { Write-Log ('ОШИБКА. ' + $msg) } catch { }
        }
    }
    catch { }
    exit 0
}

# --- режим «раздача»: сотруднику не показываем ничего лишнего ---
# В локальном режиме (-NoSend) всё печатается в консоль как раньше.
$script:Quiet = $true
if ($NoSend) { $script:Quiet = $false }

# Куда писать локальные файлы. В exe $PSScriptRoot пустой — нужен запасной путь.
if ([string]::IsNullOrWhiteSpace($OutDir)) {
    if ($PSScriptRoot) { $OutDir = $PSScriptRoot }
    elseif ($env:LOCALAPPDATA) { $OutDir = Join-Path $env:LOCALAPPDATA 'Inventory' }
    else { $OutDir = $env:TEMP }
}

# Стадия работы — попадает в отчёт, если что-то сломается.
$script:Stage = 'запуск'
$script:EmployeeName = ''
$script:DeviceName = [string]$env:COMPUTERNAME

function Write-Info {
    param(
        [Parameter(Position = 0)][string]$Text = '',
        [string]$ForegroundColor = 'Gray'
    )
    if ($script:Quiet) { return }
    if ([string]::IsNullOrEmpty($Text)) { Write-Host ''; return }
    Write-Host $Text -ForegroundColor $ForegroundColor
}

function Write-Log {
    param([string]$Text)
    try {
        $dir = Join-Path $env:LOCALAPPDATA 'Inventory'
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
        $line = '{0}  {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Text
        Add-Content -LiteralPath (Join-Path $dir 'inventory.log') -Value $line -Encoding UTF8
    }
    catch { }
}
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

# ============================ вспомогательные функции ============================

$script:PlaceholderSerials = @(
    'default string', 'to be filled by o.e.m.', 'to be filled by oem',
    'system serial number', 'none', 'not applicable', 'n/a', 'invalid',
    'bss-0123456789', '0', '0000000000', '0000000000000000', 'ffffffff',
    'system serial', 'oem', 'chassis serial number'
)

function Test-RealSerial {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    $t = $Value.Trim()
    if ($t.Length -lt 4) { return $false }
    if ($script:PlaceholderSerials -contains $t.ToLower()) { return $false }
    if ($t -match '^0+$') { return $false }
    if ($t -match '^[Ff]+$') { return $false }
    return $true
}

function Resolve-DeviceSerial {
    param([string]$Vendor, [string]$BiosSerial, [string]$BoardSerial)

    $biosOk  = Test-RealSerial $BiosSerial
    $boardOk = Test-RealSerial $BoardSerial
    $isHuawei = $Vendor -match '(?i)huawei|honor'

    if ($isHuawei) {
        if ($boardOk) { return $BoardSerial.Trim() }
        if ($biosOk)  { return $BiosSerial.Trim() }
    }
    else {
        if ($biosOk)  { return $BiosSerial.Trim() }
        if ($boardOk) { return $BoardSerial.Trim() }
    }
    return '-'
}

function Normalize-Vendor {
    param([string]$Vendor)
    if ([string]::IsNullOrWhiteSpace($Vendor)) { return '' }
    switch -Regex ($Vendor) {
        'ASUSTeK|ASUS'   { return 'Asus' }
        'Micro-Star|MSI' { return 'MSI' }
        'HUAWEI'         { return 'Huawei' }
        'ASRock'         { return 'ASRock' }
        'LENOVO'         { return 'Lenovo' }
        'Hewlett|HP '    { return 'HP' }
        'Dell'           { return 'Dell' }
        'Acer'           { return 'Acer' }
        'Gigabyte'       { return 'Gigabyte' }
        default          { return $Vendor.Trim() }
    }
}

function Normalize-DeviceModel {
    param([string]$Model)
    if ([string]::IsNullOrWhiteSpace($Model)) { return '' }
    $m = $Model -replace '_', ' '
    $m = $m -replace '\s+', ' '
    $m = $m -replace '(?i)\s*ASUSLaptop\s*', ' '
    $m = $m -replace '(?i)\s*ADL-P\s*', ' '
    $m = $m -replace '\s*\(MS-[A-Za-z0-9]+\)\s*$', ''
    $m = $m.Trim()
    $parts = @($m -split ' ')
    if ($parts.Count -ge 2 -and $parts[-1] -eq $parts[-2]) {
        $m = ($parts[0..($parts.Count - 2)] -join ' ')
    }
    return $m.Trim()
}

function Normalize-Cpu {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    $c = $Name
    $c = $c -replace '\s*CPU\s*@.*$', ''
    $c = $c -replace '^\s*\d+(st|nd|rd|th)\s+Gen\s+', ''
    $c = $c -replace '\((R|TM|C)\)', ''
    $c = $c -replace '\s+\d+-Core Processor\s*$', ''
    $c = $c -replace '\s+with\s+.*(Graphics|Radeon).*$', ''
    $c = $c -replace '\s+', ' '
    return $c.Trim()
}

function Normalize-Gpu {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
    $g = $Name -replace '\((R|TM|C)\)', ''
    $g = $g -replace '(?i)\s+Laptop GPU\s*$', ''
    $g = $g -replace '\s+', ' '
    return $g.Trim()
}

function ConvertFrom-UInt16Array {
    param($Data)
    if ($null -eq $Data) { return '' }
    $chars = @()
    foreach ($code in $Data) {
        if ($code -ne 0) { $chars += [char]$code }
    }
    if ($chars.Count -eq 0) { return '' }
    return ((-join $chars).Trim())
}

function Format-SizeText {
    param([double]$Bytes)
    if (-not $Bytes -or $Bytes -le 0) { return '-' }
    $gb = $Bytes / 1073741824
    if ($gb -ge 1024) {
        return ('{0} ТБ' -f [math]::Round($gb / 1024, 0))
    }
    if ($gb -ge 10) {
        return ('{0} ГБ' -f [math]::Round($gb, 0))
    }
    return ('{0:0.#} ГБ' -f $gb)
}

function Get-MemoryTypeName {
    param($Modules)
    $types = @()
    foreach ($m in $Modules) {
        $code = 0
        if ($m.SMBIOSMemoryType) { $code = [int]$m.SMBIOSMemoryType }
        elseif ($m.MemoryType)   { $code = [int]$m.MemoryType }

        $name = ''
        switch ($code) {
            20 { $name = 'DDR' }
            21 { $name = 'DDR2' }
            24 { $name = 'DDR3' }
            26 { $name = 'DDR4' }
            27 { $name = 'LPDDR' }
            28 { $name = 'LPDDR2' }
            29 { $name = 'LPDDR3' }
            30 { $name = 'LPDDR4' }
            34 { $name = 'DDR5' }
            35 { $name = 'LPDDR5' }
            default { $name = '' }
        }
        if ($name -eq 'LPDDR4') {
            $speed = 0
            if ($m.Speed) { $speed = [int]$m.Speed }
            if ($speed -ge 4266) { $name = 'LPDDR4x' }
        }
        if ($name) { $types += $name }
    }
    if ($types.Count -eq 0) { return '-' }
    $top = $types | Group-Object | Sort-Object Count -Descending | Select-Object -First 1
    return $top.Name
}

function Get-DeviceType {
    param($Enclosure, $Battery)
    $codes = @()
    if ($Enclosure -and $Enclosure.ChassisTypes) {
        foreach ($c in $Enclosure.ChassisTypes) { $codes += [int]$c }
    }
    foreach ($c in $codes) {
        if ($c -eq 13) { return 'Моноблок' }
        if ($c -in 8, 9, 10, 14) { return 'Ноутбук' }
        if ($c -in 30, 31, 32) { return 'Планшет' }
    }
    foreach ($c in $codes) {
        if ($c -in 3, 4, 5, 6, 7, 15, 16) { return 'ПК' }
    }
    if ($Battery) { return 'Ноутбук' }
    return 'ПК'
}

function Get-PrimaryIPv4 {
    $candidates = @()
    try {
        foreach ($cfg in (Get-NetIPConfiguration -ErrorAction SilentlyContinue)) {
            if (-not $cfg.IPv4Address) { continue }
            if (-not $cfg.IPv4DefaultGateway) { continue }
            foreach ($addr in $cfg.IPv4Address) {
                $ip = [string]$addr.IPAddress
                if ([string]::IsNullOrWhiteSpace($ip)) { continue }
                if ($ip -like '169.254.*') { continue }
                if ($ip -like '172.19.*') { continue }
                if ($ip -like '26.*')     { continue }
                if ($ip -like '127.*')    { continue }
                $candidates += $ip
            }
        }
    }
    catch { }
    if ($candidates.Count -eq 0) { return '-' }
    foreach ($ip in $candidates) { if ($ip -like '192.168.*') { return $ip } }
    foreach ($ip in $candidates) { if ($ip -like '10.*')      { return $ip } }
    return $candidates[0]
}

function Get-SystemDiskInfo {
    $result = [pscustomobject]@{
        Model = ''
        Size  = 0
        Type  = ''
    }
    try {
        $letter = ([string]$env:SystemDrive).TrimEnd(':')
        $part = Get-Partition -DriveLetter $letter -ErrorAction Stop
        $disk = Get-Disk -Number $part.DiskNumber -ErrorAction Stop
        $result.Model = [string]$disk.FriendlyName
        $result.Size  = [double]$disk.Size
        $bus  = [string]$disk.BusType
        $media = ''
        try { $media = [string]$disk.MediaType } catch { }
        if ($media -match '(?i)hdd')      { $result.Type = 'HDD' }
        elseif ($bus -match '(?i)nvme')   { $result.Type = 'NVMe' }
        elseif ($bus -match '(?i)usb')    { $result.Type = 'USB' }
        else                              { $result.Type = 'SSD' }
        if ($result.Model -and $result.Size -gt 0) { return $result }
    }
    catch { }

    # резервный путь — через Win32_DiskDrive
    try {
        $drives = Get-CimInstance Win32_DiskDrive -ErrorAction SilentlyContinue |
                  Where-Object { $_.MediaType -notmatch '(?i)removable' -and $_.Size -gt 0 } |
                  Sort-Object Size -Descending
        $d = $drives | Select-Object -First 1
        if ($d) {
            $result.Model = [string]$d.Model
            $result.Size  = [double]$d.Size
            if ($d.Model -match '(?i)nvme') { $result.Type = 'NVMe' }
            elseif ($d.MediaType -match '(?i)ssd') { $result.Type = 'SSD' }
            elseif ($d.MediaType -match '(?i)fixed') { $result.Type = 'SSD' }
            else { $result.Type = 'HDD' }
        }
    }
    catch { }
    return $result
}

function Get-GpuVramBytes {
    param([string]$GpuName)
    $base = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    try {
        $keys = Get-ChildItem $base -ErrorAction SilentlyContinue |
                Where-Object { $_.PSChildName -match '^\d{4}$' }
        foreach ($k in $keys) {
            $props = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
            if (-not $props) { continue }
            $desc = [string]$props.DriverDesc
            if ($desc -and $GpuName -and $desc -notmatch [regex]::Escape($GpuName)) { continue }
            $raw = $props.'HardwareInformation.qwMemorySize'
            if ($null -eq $raw) { continue }
            if ($raw -is [byte[]] -and $raw.Length -ge 8) {
                return [double]([BitConverter]::ToUInt64($raw, 0))
            }
            return [double]$raw
        }
    }
    catch { }
    return 0
}

function Get-MonitorInfo {
    $result = [pscustomobject]@{ Model = 'Встроенный'; Serial = '-' }
    try {
        $mons = Get-CimInstance -Namespace 'root\wmi' -ClassName WmiMonitorID -ErrorAction SilentlyContinue
        if (-not $mons) { return $result }
        $items = @()
        foreach ($m in $mons) {
            $name = ConvertFrom-UInt16Array $m.UserFriendlyName
            $ser  = ConvertFrom-UInt16Array $m.SerialNumberID
            $inst = [string]$m.InstanceName
            $internal = $inst -match '(?i)BOE|CMN|AUO|CSO|LGD|SHP|IVO|SDC'
            $items += [pscustomobject]@{ Name = $name; Serial = $ser; Internal = $internal }
        }
        $external = $items | Where-Object { -not $_.Internal -and $_.Name } | Select-Object -First 1
        if ($external) {
            $result.Model = $external.Name
            if ($external.Serial) { $result.Serial = $external.Serial } else { $result.Serial = '-' }
        }
    }
    catch { }
    return $result
}

function Get-PendingDir {
    $dir = Join-Path $env:LOCALAPPDATA 'Inventory\pending'
    if (-not (Test-Path -LiteralPath $dir)) {
        try { New-Item -ItemType Directory -Path $dir -Force | Out-Null } catch { return $null }
    }
    return $dir
}

function Get-FormTarget {
    param([string]$Link)
    if ([string]::IsNullOrWhiteSpace($Link)) { return $null }
    $entry = $null
    if ($Link -match 'entry\.(\d+)') { $entry = $Matches[1] }
    $formId = $null
    if ($Link -match '/forms/d/e/([A-Za-z0-9_\-]+)') { $formId = $Matches[1] }
    elseif ($Link -match '/forms/d/([A-Za-z0-9_\-]+)') { $formId = $Matches[1] }
    if (-not $entry -or -not $formId) { return $null }
    return [pscustomobject]@{
        Entry  = $entry
        Action = ('https://docs.google.com/forms/d/e/{0}/formResponse' -f $formId)
    }
}

function Send-FormResponse {
    param([string]$Link, [string]$Json)
    $target = Get-FormTarget -Link $Link
    if (-not $target) { return $false }
    $body = 'entry.{0}={1}' -f $target.Entry, [System.Uri]::EscapeDataString($Json)
    try {
        $resp = Invoke-WebRequest -Uri $target.Action -Method Post -Body $body `
                    -ContentType 'application/x-www-form-urlencoded' `
                    -TimeoutSec 30 -UseBasicParsing -MaximumRedirection 5
        $code = 0
        try { $code = [int]$resp.StatusCode } catch { }
        if ($code -ge 200 -and $code -lt 400) { return $true }
    }
    catch {
        $webResp = $_.Exception.Response
        if ($webResp) {
            try {
                $code = [int]$webResp.StatusCode
                if ($code -ge 200 -and $code -lt 400) { return $true }
            }
            catch { }
        }
    }
    return $false
}

function Send-InventoryPayload {
    param([string]$Uri, [string]$Json)
    if ([string]::IsNullOrWhiteSpace($Uri)) { return $false }
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

    # Google Форма (вариант без Apps Script): отправка как ответ формы
    if ($Uri -match 'docs\.google\.com/forms') {
        return (Send-FormResponse -Link $Uri -Json $Json)
    }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Json)

    # основной путь: обычный POST, ждём ответ {"ok":true}
    try {
        $resp = Invoke-RestMethod -Uri $Uri -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec 25
        if ($null -ne $resp) {
            if ($resp -is [string]) {
                if ($resp -match '"ok"\s*:\s*true') { return $true }
            }
            elseif ($resp.ok -eq $true) {
                return $true
            }
        }
    }
    catch { }

    # резервный путь: Apps Script отвечает 302 — это тоже успех
    try {
        $null = Invoke-WebRequest -Uri $Uri -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec 25 -MaximumRedirection 0 -UseBasicParsing
        return $true
    }
    catch {
        $webResp = $_.Exception.Response
        if ($webResp) {
            $code = 0
            try { $code = [int]$webResp.StatusCode } catch { }
            if (($code -in 301, 302, 303, 307, 308) -and ($Uri -match 'script\.google\.com')) { return $true }
        }
    }
    return $false
}

function Send-PendingQueue {
    param([string]$Uri)
    $dir = Get-PendingDir
    if (-not $dir) { return 0 }
    $sent = 0
    $files = Get-ChildItem -LiteralPath $dir -Filter '*.json' -ErrorAction SilentlyContinue
    foreach ($file in $files) {
        try {
            $payload = [System.IO.File]::ReadAllText($file.FullName, [System.Text.Encoding]::UTF8)
            if (Send-InventoryPayload -Uri $Uri -Json $payload) {
                Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
                $sent++
            }
        }
        catch { }
    }
    return $sent
}

function Read-EmployeeNameGui {
    param([string]$Default)

    # Окно запускаем в отдельном STA-потоке: PowerShell-хост внутри exe
    # не гарантирует STA, а WinForms без него падает.
    $uiScript = @'
param([string]$Default)
try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Инвентаризация'
    $form.ClientSize = New-Object System.Drawing.Size(430, 120)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Введите фамилию и имя:'
    $label.AutoSize = $true
    $label.Location = New-Object System.Drawing.Point(18, 20)
    $form.Controls.Add($label)

    $box = New-Object System.Windows.Forms.TextBox
    $box.Location = New-Object System.Drawing.Point(18, 46)
    $box.Size = New-Object System.Drawing.Size(394, 24)
    $box.Text = $Default
    $form.Controls.Add($box)

    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = 'Завершить'
    $btn.Size = New-Object System.Drawing.Size(130, 30)
    $btn.Location = New-Object System.Drawing.Point(282, 78)
    $btn.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Controls.Add($btn)
    $form.AcceptButton = $btn

    $form.Add_Shown({
        $box.Focus()
        $box.SelectAll()
    })

    $result = $form.ShowDialog()
    $answer = [string]$box.Text
    $form.Dispose()

    if ($result -ne [System.Windows.Forms.DialogResult]::OK) { return '' }
    return $answer
}
catch {
    return $null
}
'@

    try {
        $rs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $rs.ApartmentState = 'STA'
        $rs.ThreadOptions = 'ReuseThread'
        $rs.Open()

        $ps = [System.Management.Automation.PowerShell]::Create()
        $ps.Runspace = $rs
        [void]$ps.AddScript($uiScript).AddArgument($Default)
        $out = $ps.Invoke()
        $ps.Dispose()
        $rs.Close()
        $rs.Dispose()

        if ($null -eq $out -or $out.Count -eq 0) { return $null }
        $answer = [string]$out[0]
        if ($out.Count -gt 1) { $answer = [string]$out[$out.Count - 1] }
        return $answer
    }
    catch {
        # если окно не удалось — пробуем простой InputBox
        try {
            Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction Stop
            $answer = [Microsoft.VisualBasic.Interaction]::InputBox(
                'Введите фамилию и имя:',
                'Инвентаризация',
                $Default)
            return [string]$answer
        }
        catch { return $null }
    }
}

function Read-EmployeeNameConsole {
    param([string]$Default)
    $answer = Read-Host ('Введите вашу фамилию и имя [{0}]' -f $Default)
    if ([string]::IsNullOrWhiteSpace($answer)) { return $Default }
    return $answer.Trim()
}

function Show-FinalMessage {
    param([string]$Text)
    Write-Log $Text
    Write-Info ''
    Write-Info $Text -ForegroundColor Cyan
}

function Get-UserFullName {
    param([string]$UserName)
    try {
        $accounts = Get-CimInstance Win32_UserAccount -Filter "LocalAccount=True" -ErrorAction SilentlyContinue
        if (-not $accounts) { return '' }
        if ($UserName) {
            foreach ($a in $accounts) {
                if ($a.Name -eq $UserName -and -not [string]::IsNullOrWhiteSpace($a.FullName)) {
                    return [string]$a.FullName
                }
            }
        }
        $shared = '^(IT|office|Офис|user|User|admin|Администратор|Гость|Guest|defaultuser0|vzlet|DefaultAccount|WDAGUtilityAccount)$'
        $withName = @($accounts | Where-Object {
            -not [string]::IsNullOrWhiteSpace($_.FullName) -and $_.Name -notmatch $shared
        })
        if ($withName.Count -eq 1) { return [string]$withName[0].FullName }
    }
    catch { }
    return ''
}

function Clear-CellText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    $t = $Text -replace "[\t\r\n]+", ' '
    return $t.Trim()
}

# ================================ сбор данных ================================

Write-Info ''
$script:Stage = 'сбор данных'
Write-Info 'Сбор сведений о компьютере...' -ForegroundColor Cyan

$cs       = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
$os       = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$board    = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue
$bios     = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue
$cpu      = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
$modules  = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
$memArray = Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction SilentlyContinue | Select-Object -First 1
$enclos   = Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue | Select-Object -First 1
$battery  = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
$gpus     = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)

# --- устройство ---
$vendorRaw = ''
if ($cs) { $vendorRaw = [string]$cs.Manufacturer }
$vendor = Normalize-Vendor $vendorRaw
if (-not $vendor -and $board) { $vendor = Normalize-Vendor ([string]$board.Manufacturer) }

$modelRaw = ''
if ($cs) { $modelRaw = [string]$cs.Model }
$model = Normalize-DeviceModel $modelRaw

$deviceName = [string]$env:COMPUTERNAME

$osName = ''
if ($os) {
    $osName = [string]$os.Caption
    $osName = $osName -replace '(?i)^Майкрософт\s+|^Microsoft\s+', ''
    $osName = $osName.Trim()
}

$biosSerial  = ''
$boardSerial = ''
if ($bios)  { $biosSerial  = [string]$bios.SerialNumber }
if ($board) { $boardSerial = [string]$board.SerialNumber }
$deviceSerial = Resolve-DeviceSerial -Vendor $vendorRaw -BiosSerial $biosSerial -BoardSerial $boardSerial

$ip = Get-PrimaryIPv4

$type = Get-DeviceType -Enclosure $enclos -Battery $battery

# --- процессор ---
$cpuName = ''
if ($cpu) { $cpuName = Normalize-Cpu ([string]$cpu.Name) }

# --- память ---
$ramBytes = 0
foreach ($m in $modules) { if ($m.Capacity) { $ramBytes += [double]$m.Capacity } }
if ($ramBytes -le 0 -and $cs) { $ramBytes = [double]$cs.TotalPhysicalMemory }
$ramText = Format-SizeText $ramBytes

$memType = Get-MemoryTypeName $modules

$slotsUsed = $modules.Count
$slotsTotal = 0
if ($memArray -and $memArray.MemoryDevices) { $slotsTotal = [int]$memArray.MemoryDevices }
$slotsText = '-'
if ($slotsTotal -gt 0 -and $slotsTotal -ge $slotsUsed) {
    $slotsText = ('{0}\{1}' -f $slotsUsed, $slotsTotal)
}

# --- диск ---
$disk = Get-SystemDiskInfo
$diskSizeText = Format-SizeText $disk.Size

# --- видеокарта ---
$primaryGpu = $null
$filteredGpus = @()
foreach ($g in $gpus) {
    $n = [string]$g.Name
    if (-not $n) { continue }
    if ($n -match '(?i)basic display|remote|dameware|virtual|parsec|spacedesk|meta') { continue }
    $filteredGpus += $g
}
foreach ($g in $filteredGpus) {
    if ([string]$g.Name -match '(?i)nvidia|geforce|radeon rx|radeon pro|\barc\b') { $primaryGpu = $g; break }
}
if (-not $primaryGpu -and $filteredGpus.Count -gt 0) { $primaryGpu = $filteredGpus[0] }

$gpuName = ''
$gpuVram = 0
if ($primaryGpu) {
    $gpuName = Normalize-Gpu ([string]$primaryGpu.Name)
    $gpuVram = Get-GpuVramBytes -GpuName ([string]$primaryGpu.Name)
    if ($gpuVram -le 0 -and $primaryGpu.AdapterRAM) { $gpuVram = [double]$primaryGpu.AdapterRAM }
}
$gpuVramText = Format-SizeText $gpuVram

# --- монитор ---
$monitor = Get-MonitorInfo

# --- пользователь ---
$userName = ''
if ($cs -and $cs.UserName) {
    $userName = ([string]$cs.UserName -split '\\')[-1]
}
if (-not $userName) {
    try {
        $profDir = Get-ChildItem 'C:\Users' -Directory -ErrorAction SilentlyContinue |
                   Where-Object { $_.Name -notmatch '(?i)^(public|default|default user|all users|администратор)$' } |
                   Sort-Object LastWriteTime -Descending |
                   Select-Object -First 1
        if ($profDir) { $userName = $profDir.Name }
    }
    catch { }
}
$autoName = Get-UserFullName -UserName $userName
if ([string]::IsNullOrWhiteSpace($autoName)) { $autoName = $userName }

$employeeName = ''
if (-not [string]::IsNullOrWhiteSpace($Employee)) {
    $employeeName = $Employee.Trim()
}
elseif (-not $NoGui -and [Environment]::UserInteractive) {
    $employeeName = Read-EmployeeNameGui -Default $autoName
    if ($null -eq $employeeName) { $employeeName = '' }
    if ([string]::IsNullOrWhiteSpace($employeeName)) {
        Show-FinalMessage 'Ввод отменён — данные не собраны и не отправлены.'
        return
    }
    $employeeName = $employeeName.Trim()
}
else {
    $employeeName = Read-EmployeeNameConsole -Default $autoName
}
$script:EmployeeName = [string]$employeeName

# ================================ формирование строки ================================

$row = [ordered]@{}
$row['ФИО Сотрудника']          = Clear-CellText $employeeName
$row['Тип']                     = Clear-CellText $type
$row['Имя пользователя']        = Clear-CellText $userName
$row['Имя устройства']          = Clear-CellText $deviceName
$row['Инвентарный номер']       = ''
$row['Версия ОС']               = Clear-CellText $osName
$row['Серийный номер']          = Clear-CellText $deviceSerial
$row['IP Адрес']                = Clear-CellText $ip
$row['Производитель']           = Clear-CellText $vendor
$row['Модель']                  = Clear-CellText $model
$row['Производитель (МП)']      = Clear-CellText ([string]$board.Manufacturer)
$row['Модель (МП)']             = Clear-CellText ([string]$board.Product)
$row['Процессор']               = Clear-CellText $cpuName
$row['DDR']                     = Clear-CellText $memType
$row['Размер (ОЗУ)']            = Clear-CellText $ramText
$row['Слоты']                   = Clear-CellText $slotsText
$row['Модель диска']            = Clear-CellText $disk.Model
$row['Размер диска']            = Clear-CellText $diskSizeText
$row['Тип диска']               = Clear-CellText $disk.Type
$row['Видеокарта']              = Clear-CellText $gpuName
$row['Объём видеопамяти']       = Clear-CellText $gpuVramText
$row['Модель монитора']         = Clear-CellText $monitor.Model
$row['Серийный номер монитора'] = Clear-CellText $monitor.Serial

$rowObject = [pscustomobject]$row

# ================================ вывод ================================

Write-Info ''
Write-Info ('=' * 70) -ForegroundColor DarkGray
foreach ($key in $row.Keys) {
    $value = $row[$key]
    if ([string]::IsNullOrWhiteSpace($value)) { $value = '—' }
    Write-Info ('{0,-24} {1}' -f ($key + ':'), $value)
}
Write-Info ('=' * 70) -ForegroundColor DarkGray
Write-Info ''
Write-Info ('Источник серийного номера: BIOS = "{0}", плата = "{1}"' -f $biosSerial, $boardSerial) -ForegroundColor DarkGray

# --- файлы ---
$script:Stage = 'сохранение файлов'
if (-not [string]::IsNullOrWhiteSpace($OutDir)) {
    if (-not (Test-Path -LiteralPath $OutDir)) {
        try { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null } catch { $OutDir = '' }
    }
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
$baseName = 'inventory_{0}_{1}' -f $deviceName, $stamp
$csvPath  = ''
$jsonPath = ''
if (-not [string]::IsNullOrWhiteSpace($OutDir)) {
    $csvPath  = Join-Path $OutDir ($baseName + '.csv')
    $jsonPath = Join-Path $OutDir ($baseName + '.json')
}

if ($csvPath) {
    try {
        $csvLine = $rowObject | ConvertTo-Csv -Delimiter ';' -NoTypeInformation
        $csvLine | Set-Content -LiteralPath $csvPath -Encoding UTF8
        Write-Info ('CSV сохранён:  {0}' -f $csvPath) -ForegroundColor Green
    }
    catch {
        Write-Info ('Не удалось сохранить CSV: {0}' -f $_.Exception.Message) -ForegroundColor Red
        try { Write-Log ('Не удалось сохранить CSV: ' + $_.Exception.Message) } catch { }
    }
}

$details = [ordered]@{
    CollectedAt      = (Get-Date).ToString('s')
    HostName         = $deviceName
    VendorRaw        = $vendorRaw
    ModelRaw         = $modelRaw
    BiosSerial       = $biosSerial
    BoardSerial      = $boardSerial
    BiosVersion      = [string]$bios.SMBIOSBIOSVersion
    BoardProduct     = [string]$board.Product
    BiosVendor       = [string]$bios.Manufacturer
    SerialRule       = 'Huawei/Honor -> плата; остальные -> BIOS; заглушки пропускаются'
    ChassisTypes     = @($enclos.ChassisTypes)
    Monitors         = @(Get-CimInstance -Namespace 'root\wmi' -ClassName WmiMonitorID -ErrorAction SilentlyContinue |
                         ForEach-Object {
                             [pscustomobject]@{
                                 Instance = [string]$_.InstanceName
                                 Name     = (ConvertFrom-UInt16Array $_.UserFriendlyName)
                                 Serial   = (ConvertFrom-UInt16Array $_.SerialNumberID)
                             }
                         })
    VideoControllers = @($gpus | ForEach-Object { [string]$_.Name })
    GpuAdapterRAM    = $(if ($primaryGpu) { [string]$primaryGpu.AdapterRAM } else { '' })
    Row              = $rowObject
}
if ($jsonPath) {
    try {
        $details | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
        Write-Info ('JSON сохранён: {0}' -f $jsonPath) -ForegroundColor Green
    }
    catch {
        Write-Info ('Не удалось сохранить JSON: {0}' -f $_.Exception.Message) -ForegroundColor Red
        try { Write-Log ('Не удалось сохранить JSON: ' + $_.Exception.Message) } catch { }
    }
}

# --- отправка данных ---
$sendStatus = 'skipped'
if (-not $NoSend) {
    if ([string]::IsNullOrWhiteSpace($Endpoint)) {
        $sendStatus = 'no-endpoint'
        Write-Info 'Адрес приёма не задан — данные сохранены только локально.' -ForegroundColor Yellow
    }
    else {
        Write-Info 'Отправка данных...' -ForegroundColor Cyan
        $flushed = Send-PendingQueue -Uri $Endpoint
        if ($flushed -gt 0) {
            Write-Info ('Дослано ранее сохранённых записей: {0}' -f $flushed) -ForegroundColor Green
        }

        $valuesList = @()
        foreach ($key in $row.Keys) { $valuesList += [string]$row[$key] }

        $script:Stage = 'отправка'
        $script:EmployeeName = [string]$employeeName

        $payload = [ordered]@{
            secret      = $Secret
            employee    = $employeeName
            hostname    = $deviceName
            collectedAt = (Get-Date).ToString('s')
            status      = 'ok'
            error       = ''
            row         = $rowObject
            values      = $valuesList
            details     = $details
        }
        $jsonPayload = $payload | ConvertTo-Json -Depth 8

        if (Send-InventoryPayload -Uri $Endpoint -Json $jsonPayload) {
            $sendStatus = 'sent'
            try { Write-Log ('отправлено: ' + [string]$deviceName) } catch { }
            Write-Info 'Данные отправлены администратору.' -ForegroundColor Green
        }
        else {
            $sendStatus = 'queued'
            $queueDir = Get-PendingDir
            if ($queueDir) {
                $pendingPath = Join-Path $queueDir ($baseName + '.json')
                try {
                    $utf8Bom = New-Object System.Text.UTF8Encoding($true)
                    [System.IO.File]::WriteAllText($pendingPath, $jsonPayload, $utf8Bom)
                    Write-Info ('Отправить не удалось. Данные сохранены: {0}' -f $pendingPath) -ForegroundColor Yellow
                }
                catch {
                    Write-Info 'Отправить не удалось, локальная копия тоже не сохранилась.' -ForegroundColor Red
                }
            }
            else {
                Write-Info 'Отправить не удалось (нет сети?).' -ForegroundColor Red
            }
        }
    }
}

# --- буфер обмена (полезно в локальном режиме администратора) ---
if (-not $NoClipboard -and ($Clipboard -or $NoSend)) {
    try {
        $values = @()
        foreach ($key in $row.Keys) { $values += [string]$row[$key] }
        ($values -join "`t") | Set-Clipboard
        Write-Info 'Строка скопирована в буфер обмена (вставьте в таблицу: Ctrl+V).' -ForegroundColor Green
    }
    catch {
        Write-Info 'Не удалось скопировать в буфер обмена (продолжаем).' -ForegroundColor Yellow
    }
}

$finalText = 'Готово.'
switch ($sendStatus) {
    'sent'        { $finalText = 'Готово. Данные инвентаризации отправлены администратору.' }
    'queued'      { $finalText = 'Данные сохранены, но отправить их сейчас не удалось. Запустите файл ещё раз, когда появится интернет.' }
    'no-endpoint' { $finalText = 'Сбор завершён. Результат сохранён в файл рядом с программой.' }
    default       { $finalText = 'Готово.' }
}
Show-FinalMessage $finalText
Write-Info ''
