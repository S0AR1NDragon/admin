#requires -version 5.1
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  [Windows.Forms.MessageBox]::Show('Запустите программу от имени администратора.','Требуются права администратора') | Out-Null; exit 1
}
$f = New-Object Windows.Forms.Form
$f.Text = 'Мультизагрузочная флешка для администратора'; $f.Size = New-Object Drawing.Size(920,720); $f.StartPosition = 'CenterScreen'
function LabelAt($text,$x,$y,$w,$h) { $c=New-Object Windows.Forms.Label; $c.Text=$text; $c.SetBounds($x,$y,$w,$h); $f.Controls.Add($c); return $c }
function ButtonAt($text,$x,$y,$w,$h) { $c=New-Object Windows.Forms.Button; $c.Text=$text; $c.SetBounds($x,$y,$w,$h); $f.Controls.Add($c); return $c }
$l=LabelAt '1. Укажите распакованный официальный Ventoy2Disk.exe (версия 1.0.86 или новее):' 12 12 870 22
$ventoy=New-Object Windows.Forms.TextBox; $ventoy.SetBounds(12,38,730,25); $f.Controls.Add($ventoy)
$browse=ButtonAt 'Выбрать...' 750 36 135 28
$browse.Add_Click({ $d=New-Object Windows.Forms.OpenFileDialog; $d.Filter='Ventoy2Disk.exe|Ventoy2Disk.exe'; if($d.ShowDialog() -eq 'OK') {$ventoy.Text=$d.FileName} })
$l=LabelAt '2. Отметьте USB-диски. ВСЕ данные на выбранных дисках будут удалены!' 12 76 870 22
$disks=New-Object Windows.Forms.CheckedListBox; $disks.SetBounds(12,101,873,110); $disks.CheckOnClick=$true; $f.Controls.Add($disks)
$refresh=ButtonAt 'Обновить диски' 12 216 160 30
$l=LabelAt '3. Добавьте скачанные ISO (можно несколько). Для пустой флешки список оставьте пустым:' 12 254 870 22
$isos=New-Object Windows.Forms.ListBox; $isos.SetBounds(12,280,873,105); $f.Controls.Add($isos)
$add=ButtonAt 'Добавить ISO' 12 390 140 30; $remove=ButtonAt 'Убрать выбранный' 160 390 160 30
$add.Add_Click({$d=New-Object Windows.Forms.OpenFileDialog; $d.Multiselect=$true; $d.Filter='ISO образы|*.iso'; if($d.ShowDialog() -eq 'OK') {foreach($p in $d.FileNames){if(-not $isos.Items.Contains($p)) {[void]$isos.Items.Add($p)}}}})
$remove.Add_Click({if($isos.SelectedIndex -ge 0){$isos.Items.RemoveAt($isos.SelectedIndex)}})
$l=LabelAt 'Официальные источники (откроются в браузере):' 12 432 870 20
$links=@(@('Ventoy','https://github.com/ventoy/Ventoy/releases'),@('Windows 10','https://www.microsoft.com/software-download/windows10ISO'),@('Windows 11','https://www.microsoft.com/software-download/windows11'),@('Ubuntu','https://ubuntu.com/download/desktop'),@('Kaspersky','https://www.kaspersky.com/downloads/free-rescue-disk'),@('WinPE','https://learn.microsoft.com/windows-hardware/manufacture/desktop/winpe-create-usb-bootable-drive'))
$x=12; foreach($link in $links){$b=ButtonAt $link[0] $x 454 140 27; $b.Tag=$link[1]; $b.Add_Click({param($sender,$e) Start-Process $sender.Tag}); $x+=145}
$run=ButtonAt 'Подготовить выбранные флешки' 12 495 300 38
$log=New-Object Windows.Forms.TextBox; $log.Multiline=$true; $log.ReadOnly=$true; $log.ScrollBars='Vertical'; $log.SetBounds(12,542,873,125); $f.Controls.Add($log)
function Log($s){$log.AppendText("$s`r`n"); [Windows.Forms.Application]::DoEvents()}
function Get-SafeDisks { @(Get-Disk -ErrorAction Stop | Where-Object { $_.BusType -eq 'USB' -and -not $_.IsBoot -and -not $_.IsSystem -and $_.Number -ne $null -and $_.UniqueId -and $_.Size -gt 0 }) }
function RefreshDisks { $disks.Items.Clear(); try {foreach($disk in (Get-SafeDisks)){ $item=New-Object PSObject -Property @{ Number=[int]$disk.Number; Id=[string]$disk.UniqueId; Size=[long]$disk.Size; Model=[string]$disk.FriendlyName }; $item | Add-Member ScriptMethod ToString { 'Диск {0} | {1:N1} ГБ | {2} | ID: {3}' -f $this.Number, ($this.Size/1GB), $this.Model, $this.Id } -Force; [void]$disks.Items.Add($item) }} catch {Log "Ошибка списка дисков: $_"} }
$refresh.Add_Click({RefreshDisks})
$run.Add_Click({
  $selected=@($disks.CheckedItems | ForEach-Object {$_}); $files=@($isos.Items | ForEach-Object {[string]$_}); $exe=$ventoy.Text
  if($selected.Count -eq 0 -or -not (Test-Path -LiteralPath $exe -PathType Leaf) -or [IO.Path]::GetFileName($exe) -ne 'Ventoy2Disk.exe') {[Windows.Forms.MessageBox]::Show('Выберите USB-диски и официальный Ventoy2Disk.exe.'); return}
  try {
    foreach($p in $files){if(-not (Test-Path -LiteralPath $p -PathType Leaf)){throw "Файл не найден: $p"}}
    $basenames=@($files | ForEach-Object {[IO.Path]::GetFileName($_)})
    if(($basenames | Select-Object -Unique).Count -ne $basenames.Count){throw 'Одинаковые имена ISO; переименуйте файлы.'}
    $needed=0; foreach($p in $files){$needed+=(Get-Item -LiteralPath $p).Length}
    foreach($disk in $selected){if($needed -gt ($disk.Size - 256MB)){throw "На диске $($disk.Number) недостаточно места для ISO."}}
    # A source on a target disk would be destroyed. Resolve each source volume back to a physical disk.
    foreach($p in @($files)+@($exe)) {
      $root=[IO.Path]::GetPathRoot((Resolve-Path -LiteralPath $p).Path)
      if($root -notmatch '^[A-Za-z]:\\$'){throw "Источник должен находиться на локальном диске: $p"}
      $part=Get-Partition -DriveLetter $root[0] -ErrorAction Stop
      if(@($selected | Where-Object {$_.Number -eq $part.DiskNumber}).Count){throw "Источник находится на выбранной флешке: $p"}
    }
  } catch {[Windows.Forms.MessageBox]::Show("Проверка источников: $_"); return}
  $names=($selected | ForEach-Object {$_.ToString()}) -join "`r`n"
  $answer=[Windows.Forms.MessageBox]::Show("ВСЕ ДАННЫЕ БУДУТ УДАЛЕНЫ с каждого диска ниже:`r`n`r`n$names`r`n`r`nПродолжить?",'ОПАСНО: полное удаление данных','YesNo','Warning')
  if($answer -ne 'Yes'){return}
  $confirm=New-Object Windows.Forms.Form; $confirm.Text='Последнее подтверждение'; $confirm.Size=New-Object Drawing.Size(500,170); $confirm.StartPosition='CenterParent'
  $cl=New-Object Windows.Forms.Label; $cl.Text='Введите УДАЛИТЬ, чтобы начать форматирование:'; $cl.SetBounds(15,15,450,25); $confirm.Controls.Add($cl)
  $ct=New-Object Windows.Forms.TextBox; $ct.SetBounds(15,45,440,25); $confirm.Controls.Add($ct)
  $cb=New-Object Windows.Forms.Button; $cb.Text='Подтвердить'; $cb.SetBounds(15,80,140,30); $cb.DialogResult='OK'; $confirm.Controls.Add($cb); $confirm.AcceptButton=$cb
  if($confirm.ShowDialog($f) -ne 'OK' -or $ct.Text -cne 'УДАЛИТЬ'){return}
  $run.Enabled=$false; $refresh.Enabled=$false; $add.Enabled=$false; $remove.Enabled=$false; $browse.Enabled=$false; $disks.Enabled=$false; $ventoy.Enabled=$false
  try { foreach($target in $selected){
    try {
      $current=@(Get-SafeDisks | Where-Object {$_.Number -eq $target.Number -and $_.UniqueId -ceq $target.Id -and $_.Size -eq $target.Size -and $_.FriendlyName -ceq $target.Model})
      if($current.Count -ne 1){throw 'Диск изменился или больше не является безопасным USB-устройством; пропущен.'}
      $dir=Split-Path -Parent $exe; $done=Join-Path $dir 'cli_done.txt'
      if(Test-Path -LiteralPath $done){Remove-Item -LiteralPath $done -Force -ErrorAction Stop}
      Log "Диск $($target.Number): установка Ventoy..."
      $proc=Start-Process -FilePath $exe -ArgumentList @('VTOYCLI','/I',"/PhyDrive:$($target.Number)") -WorkingDirectory $dir -Wait -PassThru
      if(-not (Test-Path -LiteralPath $done) -or (Get-Content -LiteralPath $done -Raw).Trim() -ne '0'){throw "Ventoy сообщил ошибку или не создал cli_done.txt (код процесса $($proc.ExitCode)); ISO не копируются."}
      if($files.Count -gt 0){
        $volume=$null
        for($i=0;$i -lt 20;$i++){Start-Sleep -Seconds 1; $current=@(Get-SafeDisks | Where-Object {$_.Number -eq $target.Number -and $_.UniqueId -ceq $target.Id -and $_.Size -eq $target.Size}); if($current.Count -ne 1){throw 'Диск отключен или изменился.'}; $volume=@(Get-Partition -DiskNumber $target.Number | Where-Object {$_.PartitionNumber -eq 1 -and $_.DriveLetter}); if($volume.Count -eq 1){break}}
        if($volume.Count -ne 1){throw 'Раздел Ventoy не получил букву диска. Скопируйте ISO вручную.'}
        $dest=([string]$volume[0].DriveLetter)+':\'
        $total=($files | ForEach-Object {(Get-Item -LiteralPath $_).Length} | Measure-Object -Sum).Sum
        $v=Get-Volume -DriveLetter $volume[0].DriveLetter -ErrorAction Stop
        if($v.SizeRemaining -lt $total){throw 'Недостаточно места для выбранных ISO.'}
        $basenames=@($files | ForEach-Object {[IO.Path]::GetFileName($_)})
        if(($basenames | Select-Object -Unique).Count -ne $basenames.Count){throw 'Одинаковые имена ISO; переименуйте файлы перед копированием.'}
        foreach($p in $files){$out=Join-Path $dest ([IO.Path]::GetFileName($p)); if(Test-Path -LiteralPath $out){throw "Файл уже существует: $out"}; Log "Копирование: $p"; Copy-Item -LiteralPath $p -Destination $out -ErrorAction Stop; if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $out -Algorithm SHA256).Hash){throw "Ошибка проверки SHA-256: $out"}; Log "Проверено SHA-256: $out"}
      }
      Log "Диск $($target.Number): готов."
    } catch {Log "Диск $($target.Number): ОШИБКА: $_"}
  }} finally {$run.Enabled=$true; $refresh.Enabled=$true; $add.Enabled=$true; $remove.Enabled=$true; $browse.Enabled=$true; $disks.Enabled=$true; $ventoy.Enabled=$true; RefreshDisks}
})
RefreshDisks
[void]$f.ShowDialog()
