# Mengompilasi MiniLirik.exe (peluncur dengan logo Mini Lirik) memakai csc bawaan .NET Framework 4 di Windows.
# Hasil: ..\otomatis\MiniLirik.exe (diletakkan di samping mini-lirik.ps1)
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
$sma = [System.Management.Automation.PSObject].Assembly.Location
$out = Join-Path $PSScriptRoot '..\otomatis\MiniLirik.exe'
$ico = Join-Path $PSScriptRoot 'mini-lirik.ico'
$src = Join-Path $PSScriptRoot 'MiniLirik.cs'
& $csc /nologo /target:winexe /platform:anycpu /optimize+ "/out:$out" "/win32icon:$ico" "/reference:$sma" $src
if ($LASTEXITCODE -ne 0) { throw "csc gagal ($LASTEXITCODE)" }
"exe: $((Resolve-Path $out).Path)"
