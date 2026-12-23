# Membuat ulang setup.exe Mini Lirik dari file di folder otomatis. Hasilnya ada di installer\output.
$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe", "$env:ProgramFiles\Inno Setup 7\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe",
          "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { Write-Error 'Inno Setup (ISCC.exe) tidak ditemukan.'; exit 1 }
if (-not (Test-Path (Join-Path $PSScriptRoot 'mini-lirik.ico')) -or -not (Test-Path (Join-Path $PSScriptRoot 'setup-okai.ico'))) { & (Join-Path $PSScriptRoot 'buat-ikon-baru.ps1') }
# MiniLirik.exe dikompilasi ulang supaya ikonnya selalu sama dengan mini-lirik.ico
& (Join-Path $PSScriptRoot 'buat-exe.ps1')
& $iscc /Q (Join-Path $PSScriptRoot 'MiniLirik.iss')
if ($LASTEXITCODE -eq 0) { Get-ChildItem (Join-Path $PSScriptRoot 'output') -Filter '*.exe' | Sort-Object LastWriteTime | Select-Object -Last 1 | ForEach-Object { "Selesai: $($_.FullName)" } }
