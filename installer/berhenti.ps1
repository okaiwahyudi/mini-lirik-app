# Dipakai installer: menghentikan Mini Lirik yang berjalan dari folder -Dir.
# Dengan -Copot, shortcut autostart juga dihapus, tapi hanya kalau shortcut itu memang menunjuk ke folder -Dir.
# Dengan -Semua (dipakai saat memasang), Mini Lirik dari folder mana pun ikut dihentikan supaya versi baru yang berjalan.
param([Parameter(Mandatory)][string]$Dir, [switch]$Copot, [switch]$Semua)
$Dir = $Dir.TrimEnd('\')
$ps1 = $(if ($Semua) { '\mini-lirik.ps1' } else { Join-Path $Dir 'mini-lirik.ps1' })
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($ps1, [StringComparison]::OrdinalIgnoreCase) -ge 0 } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
# peluncur MiniLirik.exe (versi 1.3 ke atas)
Get-CimInstance Win32_Process -Filter "Name='MiniLirik.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $Semua -or ($_.ExecutablePath -and $_.ExecutablePath.StartsWith($Dir + '\', [StringComparison]::OrdinalIgnoreCase)) } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
if ($Copot) {
  $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Mini Lirik.lnk'
  if (Test-Path $lnk) {
    try {
      $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
      if ("$($s.Arguments) $($s.TargetPath)".IndexOf($Dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) { Remove-Item $lnk -Force }
    } catch {}
  }
}
