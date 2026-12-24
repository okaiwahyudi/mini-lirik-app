# Mini Lirik - lirik otomatis untuk Apple Music di Windows
# Tiga tampilan: Jendela, Minimal, dan Taskbar. Membaca lagu dari kontrol media Windows,
# mengambil lirik dari lrclib.net dan sampul dari katalog iTunes,
# muncul sendiri saat Apple Music dibuka dan sembunyi saat Apple Music ditutup.
# Jalankan lewat MiniLirik.exe (atau "Mulai Mini Lirik.vbs"). Pengaturan ada di menu ... atau ikon tray.

param([switch]$Pengaturan)
$ErrorActionPreference = 'Stop'
$Root     = $PSScriptRoot
# $Root dipakai lagi untuk elemen jendela (Grid "Root"), jadi folder program disimpan juga di $AppDir
$AppDir   = $PSScriptRoot
$CacheDir = Join-Path $Root 'cache'
$ArtDir   = Join-Path $CacheDir 'sampul'
$FontDir  = Join-Path $Root 'font'
$LogFile  = Join-Path $Root 'log.txt'
$CfgFile  = Join-Path $Root 'pengaturan.json'
$StartLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Mini Lirik.lnk'
$ExePath  = Join-Path $Root 'MiniLirik.exe'
$IcoPath  = Join-Path $Root 'mini-lirik.ico'
# versi aplikasi (diubah oleh installer\buat-update.ps1) dan link file update bawaan
$AppVersion = '1.6.2'
# edisi: 'pribadi' atau 'umum'. Edisi umum dibuat oleh installer\buat-edisi-umum.ps1 dan mengambil
# versi baru dari GitHub ($UpdGit); lirik di kedua edisi diambil dari folder Drive ($UpdUrlDefault).
$Edisi = 'umum'
$UpdGit = 'https://github.com/okaiwahyudi/mini-lirik-app/releases/latest/download/MiniLirik-update.mlu'
$UpdUrlDefault = 'https://drive.google.com/drive/folders/1pYktO5CcPP151J1U2Ep-pcKz36oAYbW2'
# kunci publik untuk memeriksa tanda tangan file update (kunci rahasianya hanya di PC pembuat)
$UpdPub = '<RSAKeyValue><Modulus>1ByiCAMul5A4qteS+NDRlxFFTY2Wzkf3a4i7y8SJmTfnNZN8zmOjvWEVXM2AZxmrRvM7NR1P1m/R4dXYWs5KxE2GI8AJ+sUBxm7bG2ftpkHwwuH19s3Eo5UfehLrpYgmhGdRiIW9AaV98iG0e9wLpEb9At5pz1iYZamGI2gp+Mxmp+Ik5pnTN7caa3W2oAYbjCCHJd+fseYZHwYYneNdgSnSbcS3iQ9XI2Sv6GvcvcpZtCmq0tjJt111q/Ccp+HhRzmYqktIOEb0tsJxuTCkGWZb7a12PD8AXmU43AjyOs4yV6f1J+CzyQ5ecWc+GJyiKbrZhVH7YGeGNmCRRaBCOETaJgmQOR1WUskmf+b/DJd6cTKCWk4ignJY6osQxDm/idLOHqTHYNIwT4ADiz2eI0ks8L4/FZsa5S10U0cs/hlYnmoKF8cln1MfdWz2sYA3QNYwQoSV54eOPH8c4UNJBJ9pi0tXU9o4XlLbAci0LS9H2O30APwHe+vP8+zuoAMJ</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
New-Item -ItemType Directory -Force $ArtDir, $FontDir | Out-Null

$script:lastLog = ''
function Log($m) {
  if ("$m" -eq $script:lastLog) { return }
  $script:lastLog = "$m"
  try { Add-Content -Path $LogFile -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $m) -Encoding UTF8 } catch {}
}

# ---------- satu instance saja ----------
$created = $false
$Mutex   = New-Object System.Threading.Mutex($true, 'Local\MiniLirikAppleMusic', [ref]$created)
$ShowEvt = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\MiniLirikTampil')
$SetEvt  = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\MiniLirikPengaturan')
if (-not $created) { if ($Pengaturan) { $SetEvt.Set() | Out-Null } else { $ShowEvt.Set() | Out-Null }; exit }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing, System.Runtime.WindowsRuntime, UIAutomationClient, UIAutomationTypes
Add-Type @"
using System; using System.Text; using System.Runtime.InteropServices;
public static class MiniWin {
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr FindWindow(string c, string t);
  public struct RECT { public int L, T, R, B; }
  public static bool ForegroundIsFullscreen(int sw, int sh) {
    IntPtr h = GetForegroundWindow(); if (h == IntPtr.Zero) return false;
    var sb = new StringBuilder(64); GetClassName(h, sb, 64); string c = sb.ToString();
    if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd") return false;
    RECT r; if (!GetWindowRect(h, out r)) return false;
    return r.L <= 0 && r.T <= 0 && r.R >= sw && r.B >= sh;
  }
  public static bool FullscreenOn(int l, int t, int r, int b) {
    IntPtr h = GetForegroundWindow(); if (h == IntPtr.Zero) return false;
    var sb = new StringBuilder(64); GetClassName(h, sb, 64); string c = sb.ToString();
    if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd" || c == "Shell_SecondaryTrayWnd") return false;
    RECT w; if (!GetWindowRect(h, out w)) return false;
    return w.L <= l && w.T <= t && w.R >= r && w.B >= b;
  }
  public static bool Iconic(IntPtr h) { return IsIconic(h); }
  public static int[] TaskbarRect() { RECT r; GetWindowRect(FindWindow("Shell_TrayWnd", null), out r); return new int[] { r.L, r.T, r.R, r.B }; }
  public static void KeepTop(IntPtr h) { SetWindowPos(h, new IntPtr(-1), 0, 0, 0, 0, 0x0013); }
  public static void Focus(IntPtr h) { if (IsIconic(h)) ShowWindow(h, 9); SetForegroundWindow(h); }
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
  // klik dan mouse tembus ke jendela di bawahnya (video), tidak pernah aktif, tidak muncul di Alt+Tab
  public static void ClickThrough(IntPtr h) { SetWindowLong(h, -20, GetWindowLong(h, -20) | 0x20 | 0x80 | 0x08000000); }
  [DllImport("dwmapi.dll")] static extern int DwmExtendFrameIntoClientArea(IntPtr h, ref MARGINS m);
  public struct MARGINS { public int L, R, T, B; }
  public delegate IntPtr SubProc(IntPtr h, uint msg, IntPtr w, IntPtr l, UIntPtr id, UIntPtr data);
  [DllImport("comctl32.dll")] static extern bool SetWindowSubclass(IntPtr h, SubProc p, UIntPtr id, UIntPtr data);
  [DllImport("comctl32.dll")] static extern IntPtr DefSubclassProc(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  static SubProc keepProc = KeepActive; static bool hooked, glassOn;
  // efek kaca Windows memudar saat jendela tidak aktif; jendela ini dibuat selalu tampak aktif selama tema kaca
  static IntPtr KeepActive(IntPtr h, uint msg, IntPtr w, IntPtr l, UIntPtr id, UIntPtr data) {
    if (msg == 0x86 && glassOn) return DefSubclassProc(h, msg, new IntPtr(1), l);
    return DefSubclassProc(h, msg, w, l);
  }
  public static void Backdrop(IntPtr h, bool glass, bool dark) {
    if (!hooked) { hooked = SetWindowSubclass(h, keepProc, new UIntPtr(7), UIntPtr.Zero); }
    glassOn = glass;
    int d = dark ? 1 : 0; DwmSetWindowAttribute(h, 20, ref d, 4);
    MARGINS m = new MARGINS(); if (glass) { m.L = -1; m.R = -1; m.T = -1; m.B = -1; }
    DwmExtendFrameIntoClientArea(h, ref m);
    int b = glass ? 3 : 1; DwmSetWindowAttribute(h, 38, ref b, 4);
    SendMessage(h, 0x86, new IntPtr(1), IntPtr.Zero);
  }}

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MLDeviceEnumerator {}
[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int a, int b, out IntPtr c); [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMLDevice dev); }
[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLDevice { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
[ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLSessionManager2 { [PreserveSig] int GetAudioSessionControl(IntPtr a, int b, out IntPtr c); [PreserveSig] int GetSimpleAudioVolume(IntPtr a, int b, out IntPtr c); [PreserveSig] int GetSessionEnumerator(out IMLSessionEnumerator e); }
[ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLSessionEnumerator { [PreserveSig] int GetCount(out int n); [PreserveSig] int GetSession(int i, out IMLSessionControl2 s); }
[ComImport, Guid("bfb7ff88-7239-4fc9-8fa2-07c950be9c6d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLSessionControl2 {
  [PreserveSig] int GetState(out int s); [PreserveSig] int GetDisplayName(out IntPtr p); [PreserveSig] int SetDisplayName(IntPtr a, IntPtr b);
  [PreserveSig] int GetIconPath(out IntPtr p); [PreserveSig] int SetIconPath(IntPtr a, IntPtr b); [PreserveSig] int GetGroupingParam(out Guid g);
  [PreserveSig] int SetGroupingParam(IntPtr a, IntPtr b); [PreserveSig] int RegisterAudioSessionNotification(IntPtr a); [PreserveSig] int UnregisterAudioSessionNotification(IntPtr a);
  [PreserveSig] int GetSessionIdentifier(out IntPtr p); [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr p); [PreserveSig] int GetProcessId(out uint pid);
}
[ComImport, Guid("1C158861-B533-4B30-B1CF-E853E51C59B8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLChannelVolume { [PreserveSig] int GetChannelCount(out uint n); [PreserveSig] int SetChannelVolume(uint i, float v, ref Guid g); [PreserveSig] int GetChannelVolume(uint i, out float v); }
[ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMLMeter { [PreserveSig] int GetPeakValue(out float v); }
public static class AmVol {
  // pemutar yang sedang diikuti: Apple Music (suara lewat AMPLibraryAgent.exe) atau Spotify
  static string kind = "am";
  public static string Kind { get { return kind; } set { if (kind != value) { kind = value; meters = null; } } }
  static readonly string[] browsers = { "chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "aeri", "ytm-rs" };
  static bool Match(string pn) {
    if (kind == "sp") return pn.IndexOf("Spotify", StringComparison.OrdinalIgnoreCase) >= 0;
    if (kind == "yt") { foreach (var b in browsers) if (pn.Equals(b, StringComparison.OrdinalIgnoreCase)) return true; return false; }
    return pn.IndexOf("AMPLibraryAgent", StringComparison.OrdinalIgnoreCase) >= 0 || pn.IndexOf("AppleMusic", StringComparison.OrdinalIgnoreCase) >= 0;
  }
  // suara Apple Music keluar lewat AMPLibraryAgent.exe (bisa lebih dari satu sesi audio)
  static System.Collections.Generic.List<IMLChannelVolume> Find(out IMLChannelVolume active) {
    var list = new System.Collections.Generic.List<IMLChannelVolume>(); active = null;
    var en = (IMLDeviceEnumerator)(new MLDeviceEnumerator());
    IMLDevice dev; if (en.GetDefaultAudioEndpoint(0, 1, out dev) != 0) return list;
    Guid iid = typeof(IMLSessionManager2).GUID; object o;
    if (dev.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) return list;
    IMLSessionEnumerator se; ((IMLSessionManager2)o).GetSessionEnumerator(out se);
    int n; se.GetCount(out n);
    for (int i = 0; i < n; i++) {
      IMLSessionControl2 c; se.GetSession(i, out c); uint pid; c.GetProcessId(out pid);
      if (pid == 0) continue;
      string pn = ""; try { pn = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; } catch { continue; }
      if (!Match(pn)) continue;
      var v = c as IMLChannelVolume; if (v == null) continue; list.Add(v);
      int st; c.GetState(out st); if (st == 1 || active == null) active = v;
    }
    return list;
  }
  public static float Get() { IMLChannelVolume a; Find(out a); if (a == null) return -1; float f; if (a.GetChannelVolume(0, out f) != 0) return -1; return f; }
  public static bool Set(float f) {
    IMLChannelVolume a; var l = Find(out a); Guid g = Guid.Empty;
    foreach (var v in l) { uint n; v.GetChannelCount(out n); for (uint i = 0; i < n; i++) v.SetChannelVolume(i, f, ref g); }
    return l.Count > 0;
  }
  // level suara (puncak) sesi audio Apple Music, 0..1; -1 kalau tidak terbaca
  static System.Collections.Generic.List<IMLMeter> FindMeters() {
    var list = new System.Collections.Generic.List<IMLMeter>();
    var en = (IMLDeviceEnumerator)(new MLDeviceEnumerator());
    IMLDevice dev; if (en.GetDefaultAudioEndpoint(0, 1, out dev) != 0) return list;
    Guid iid = typeof(IMLSessionManager2).GUID; object o;
    if (dev.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) return list;
    IMLSessionEnumerator se; ((IMLSessionManager2)o).GetSessionEnumerator(out se);
    int n; se.GetCount(out n);
    for (int i = 0; i < n; i++) {
      IMLSessionControl2 c; se.GetSession(i, out c); uint pid; c.GetProcessId(out pid);
      if (pid == 0) continue;
      string pn = ""; try { pn = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; } catch { continue; }
      if (!Match(pn)) continue;
      var m = c as IMLMeter; if (m != null) list.Add(m);
    }
    return list;
  }
  static System.Collections.Generic.List<IMLMeter> meters; static DateTime metersAt = DateTime.MinValue;
  public static float Peak() {
    if (meters == null || (DateTime.Now - metersAt).TotalSeconds > 5) {
      metersAt = DateTime.Now;
      try { meters = FindMeters(); } catch { meters = null; return -1; }
    }
    float best = 0; bool ok = false;
    foreach (var m in meters) { float v; try { if (m.GetPeakValue(out v) == 0) { ok = true; if (v > best) best = v; } } catch {} }
    if (!ok) { meters = null; return -1; }
    return best;
  }
}
// permintaan web di latar, supaya beberapa sumber lirik bisa ditanya bersamaan. Hasil: { isi, galat }; galat "404" = memang tidak ada
public static class MlNet {
  public static System.Threading.Tasks.Task<string[]> Go(string url, string body, string ctype, string ua, int ms) {
    return System.Threading.Tasks.Task.Factory.StartNew<string[]>(delegate { return Get(url, body, ctype, ua, ms); }, System.Threading.CancellationToken.None, System.Threading.Tasks.TaskCreationOptions.LongRunning, System.Threading.Tasks.TaskScheduler.Default);
  }
  static string[] Get(string url, string body, string ctype, string ua, int ms) {
    try {
      var q = (System.Net.HttpWebRequest)System.Net.WebRequest.Create(url);
      q.UserAgent = ua; q.Timeout = ms; q.ReadWriteTimeout = ms; q.ServicePoint.ConnectionLimit = 8;
      if (!string.IsNullOrEmpty(body)) {
        q.Method = "POST"; q.ContentType = ctype; var b = Encoding.UTF8.GetBytes(body); q.ContentLength = b.Length;
        using (var o = q.GetRequestStream()) o.Write(b, 0, b.Length);
      }
      using (var a = q.GetResponse()) using (var t = new System.IO.StreamReader(a.GetResponseStream(), Encoding.UTF8)) return new string[] { t.ReadToEnd(), "" };
    } catch (System.Net.WebException e) {
      var h = e.Response as System.Net.HttpWebResponse; string c = "x";
      if (h != null) { c = ((int)h.StatusCode).ToString(); h.Close(); }
      return new string[] { null, c };
    } catch { return new string[] { null, "x" }; }
  }
}
"@
Log 'Mini Lirik mulai'

# ---------- pengaturan ----------
$Cfg = @{ mode = 'jendela'; floatStyle = 'jendela'; Left = $null; Top = $null
          jW = 440; jH = 200; mW = 440; mH = 132
          font = 'Segoe UI Variable Display'; fontSrc = 'system'; size = 16; bold = $true; dim = $true
          cover = 'B'; theme = 'warna'; glassK = -1; upNext = $true; trans = $true; rom = $false; romOnly = $false; lyrSrc = ''
          notchPos = 'c'; notchMon = 'u'; notchBg = 100; source = 'auto'; autoQueue = $false; ambient = 1; spec = 'bottom'
          lead = 0.25; oneLine = $false; oneStyle = 'geser'; ambStyle = 'aurora'; specStyle = 'batang'; coverFx = 'off'; fsLayout = 'panggung'; fsPhoto = $false
          lyr = $true; onTop = $true; minTask = $true; updUrl = ''; updAuto = $true; updLast = ''; off = @{}; anc = @{}; srcLogo = $true
          fadeEnd = $false; fadeRest = ''; fadeOut = 15; fadeIn = 3; ytOv = $false; ovSize = 'besar'; ovPos = 72; ovBg = 'pita'; taskMon = 'p'
          dual = $false; dualP = 'taskbar'; dualS = 'minimal'; w2L = $null; w2T = $null; w2jW = 440; w2jH = 200; w2mW = 440; w2mH = 132 }
if (Test-Path $CfgFile) {
  try {
    $j = [IO.File]::ReadAllText($CfgFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($p in $j.PSObject.Properties) {
      if ($p.Name -eq 'off') { foreach ($q in $p.Value.PSObject.Properties) { $Cfg.off[$q.Name] = [double]$q.Value } }
      elseif ($p.Name -eq 'anc') { foreach ($q in $p.Value.PSObject.Properties) { $Cfg.anc[$q.Name] = "$($q.Value)" } }
      elseif ($p.Name -eq 'Width') { $Cfg.jW = $p.Value } elseif ($p.Name -eq 'Height') { $Cfg.jH = $p.Value }
      else { $Cfg[$p.Name] = $p.Value }
    }
  } catch { Log "Pengaturan rusak: $_" }
}
# waktu lirik bawaan sekarang +0,25 d untuk semua lagu; geseran per lagu yang lama dikurangi 0,25 supaya totalnya tetap sama
$script:migrated = $false
if (-not $Cfg.leadV) {
  foreach ($k in @($Cfg.off.Keys)) { $v = [Math]::Round([double]$Cfg.off[$k] - 0.25, 2); if ([Math]::Abs($v) -lt 0.001) { $Cfg.off.Remove($k) } else { $Cfg.off[$k] = $v } }
  $Cfg.leadV = 1; $script:migrated = $true
}
$GoogleFonts = @('Plus Jakarta Sans', 'Poppins', 'Inter', 'Nunito', 'Playfair Display', 'Caveat')

# ---------- kontrol media Windows (WinRT) ----------
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
$AsTaskOp = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) {
  $task = $AsTaskOp.MakeGenericMethod($t).Invoke($null, @($op))
  if (-not $task.Wait(3000)) { return $null }
  $task.Result
}
$TMgr  = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]
$TProp = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties]
$Mgr   = Await ($TMgr::RequestAsync()) $TMgr
function Player-Of($s) {
  $id = "$($s.SourceAppUserModelId)"
  if ($id -like '*AppleMusic*') { return 'am' }
  if ($id -like '*Spotify*') { return 'sp' }
  if ($id -match '(?i)aeri|ytm-rs') { return 'yt' }
  if (Browser-Proc $id) { return 'yt' }
  ''
}
# browser dikenali dari ID aplikasinya (Firefox memakai kode 16 huruf/angka)
function Browser-Proc([string]$id) {
  switch -regex ($id) {
    'msedge|microsoftedge' { 'msedge'; break } 'chrome' { 'chrome'; break } 'brave' { 'brave'; break }
    'opera' { 'opera'; break } 'vivaldi' { 'vivaldi'; break } 'firefox|^[0-9a-f]{16}$' { 'firefox'; break } default { '' }
  }
}
function Browser-Label { switch ("$($script:ytProc)") { 'aeri' { 'Aeri' } 'msedge' { 'Edge' } 'firefox' { 'Firefox' } 'brave' { 'Brave' } 'opera' { 'Opera' } 'vivaldi' { 'Vivaldi' } default { 'Chrome' } } }
function Player-Proc { switch ($script:player) { 'sp' { 'Spotify' } 'yt' { $(if ($script:ytProc) { $script:ytProc } else { 'chrome' }) } default { 'AppleMusic' } } }
function Player-Name { switch ($script:player) { 'sp' { 'Spotify' } 'yt' { "YouTube ($(Browser-Label))" } default { 'Apple Music' } } }
function Src-Name { switch ("$($Cfg.source)") { 'sp' { 'Spotify' } 'yt' { 'YouTube di browser' } 'aeri' { 'Aeri' } 'auto' { 'Apple Music, Spotify, YouTube, atau Aeri' } default { 'Apple Music' } } }
# judul video YouTube dirapikan jadi artis + judul lagu supaya lirik dan sampul bisa dicari
function YT-Track($p) {
  $t = "$($p.Title)"; $a = "$($p.Artist)"; $al = "$($p.AlbumTitle)"
  # channel "- Topic" (YouTube Music) dan video yang punya album: nama artisnya pasti benar
  $sure = [bool]$al -or $a -match '\s*-\s*Topic$'
  $music = $sure -or ("$($p.Title)" -match '(?i)official|audio|lyric|lirik|\bmv\b|m/v|visuali[sz]er|music video|video klip|acoustic|akustik|live session')
  $a = ($a -replace '\s*-\s*Topic$', '') -replace '(?i)\s*(VEVO|official(\s+(channel|music|artist channel|youtube channel))?|music|channel|tv)$', ''
  if (-not $al) {
    $kw = '(?i)official|video|audio|lyric|lirik|\bmv\b|m/v|\bhd\b|\b4k\b|visuali[sz]er|music|klip|clip|\blive\b|version|versi|karaoke|remaster|teaser|performance'
    $t = [regex]::Replace($t, '[\(\[\{]([^\)\]\}]*)[\)\]\}]', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) if ($m.Groups[1].Value -match $kw) { '' } else { $m.Value } })
    # "Artis | Judul" (mis. "Sore | Musim Ujan"): bagian setelah | dipakai sebagai judul, kecuali isinya
    # keterangan video/nama channel ("Judul | Official Video", "Judul | Nama Channel Sessions")
    $segs = @(($t -split '\s+[|/]\s+') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $na = ("$a".ToLowerInvariant() -replace '[^\p{L}\p{N}]', '')
    $segs2 = @($segs | Select-Object -Skip 1 | Where-Object {
      $sn = ($_.ToLowerInvariant() -replace '[^\p{L}\p{N}]', '')
      $_ -notmatch $kw -and $_ -notmatch '(?i)session|episode|\beps?\b|#' -and -not ($na -and $sn -and ($sn.Contains($na) -or $na.Contains($sn)))
    })
    # "Live Session" adalah bagian identitas versi lagu, bukan embel-embel video.
    # Pertahankan agar versi live tidak tertukar dengan rekaman studio di Lirik Saya.
    $sessionSeg = @($segs | Select-Object -Skip 1 | Where-Object { $_ -match '(?i)\bsession\b' } | Select-Object -First 1)
    # "Judul | Nama Artis" dengan nama artis = nama channel: jelas sebuah lagu
    if ($na -and $segs.Count -gt 1) { foreach ($sg in $segs) { $sn = ($sg.ToLowerInvariant() -replace '[^\p{L}\p{N}]', ''); if ($sn -and ($sn.Contains($na) -or $na.Contains($sn))) { $music = $true } } }
    $t = $(if ($segs.Count) { $segs[0] } else { $t })
    if ($segs2.Count -and $t -notmatch '\s+[-\u2013\u2014~]\s+' -and $t -notmatch '["\u201C]') { $t = "$t - $($segs2[0])" }
    if ($sessionSeg.Count -and $t -notmatch '(?i)\bsession\b') { $t += ' | ' + $sessionSeg[0] }
    $t = $t -replace '#\S+', ''
    $t = $t -replace '(?i)\s*\b(official\s+(music\s+)?video|official\s+audio|lyric\s+video|video\s+lirik|music\s+video|lirik)\s*$', ''
    $q = [regex]::Match($t, '^(.+?)\s+["\u201C](.+?)["\u201D]')
    $parts = $t -split '\s+[-\u2013\u2014~]\s+', 2
    if ($q.Success) { $a = $q.Groups[1].Value; $t = $q.Groups[2].Value; $music = $true }
    elseif ($parts.Count -eq 2 -and $parts[0].Trim() -and $parts[1].Trim()) { $a = $parts[0]; $t = $parts[1]; $music = $true }
  }
  $t = ($t -replace '\s+', ' ').Trim(' ', '-', '"', "'", [char]0x201C, [char]0x201D)
  $a = ($a -replace '\s+', ' ').Trim(' ', '-')
  @{ title = $t; artist = $a; album = $al; k = "$a|$t"; sure = $sure; music = [bool]$music }
}
# video yang bukan lagu (lirik tidak ditemukan) dan iklan tidak diikuti
function YT-NotMusic($s) {
  try {
    $tl = $s.GetTimelineProperties(); $d = ($tl.EndTime - $tl.StartTime).TotalSeconds
    if ($d -gt 0 -and $d -lt 60) { return 'ad' }
  } catch {}
  if (-not $script:ytSkip.Count) { return '' }
  $ms = $SW.ElapsedMilliseconds
  if ($ms - $script:ytProbeAt -ge 1500) {
    $script:ytProbeAt = $ms
    $p = Await ($s.TryGetMediaPropertiesAsync()) $TProp
    $script:ytProbeK = $(if ($p -and $p.Title) { (YT-Track $p).k } else { '' })
  }
  $(if ($script:ytSkip.ContainsKey($script:ytProbeK)) { 'skip' } else { '' })
}
# beberapa tab YouTube: tiap tab dinilai (sedang memutar, lagu yang sedang diikuti, bukan iklan/bukan lagu)
$script:ytMultiAt = -99999; $script:ytMultiKeys = @(); $script:ytMultiN = 0
function YT-Pick($yts) {
  if ($yts.Count -eq 1) { return @{ s = $yts[0]; why = (YT-NotMusic $yts[0]) } }
  $ms = $SW.ElapsedMilliseconds
  if ($ms - $script:ytMultiAt -ge 1500 -or $script:ytMultiN -ne $yts.Count) {
    $script:ytMultiAt = $ms; $script:ytMultiN = $yts.Count
    $script:ytMultiKeys = @(foreach ($s in $yts) { $k = ''; try { $p = Await ($s.TryGetMediaPropertiesAsync()) $TProp; if ($p -and $p.Title) { $k = (YT-Track $p).k } } catch {}; $k })
  }
  $best = $null; $bs = -999; $bw = ''
  for ($i = 0; $i -lt $yts.Count; $i++) {
    $s = $yts[$i]; $k = "$($script:ytMultiKeys[$i])"
    $st = ''; try { $st = "$($s.GetPlaybackInfo().PlaybackStatus)" } catch {}
    $ad = $false; try { $tl = $s.GetTimelineProperties(); $d = ($tl.EndTime - $tl.StartTime).TotalSeconds; $ad = $d -gt 0 -and $d -lt 60 } catch {}
    $skip = $k -and $script:ytSkip.ContainsKey($k)
    $sc = $(if ($st -eq 'Playing') { 10 } else { 0 }) + $(if ($k -and $k -eq $script:key) { 5 } else { 0 }) + $(if ($skip) { -20 } else { 0 }) + $(if ($ad) { -1 } else { 0 })
    if ($sc -gt $bs) { $bs = $sc; $best = $s; $bw = $(if ($ad) { 'ad' } elseif ($skip) { 'skip' } else { '' }) }
  }
  @{ s = $best; why = $bw }
}
# sesi yang diikuti: sesuai pilihan Sumber musik; Otomatis = yang sedang memutar (kalau dua-duanya, yang terakhir mulai)
function Get-AM {
  $found = @{}; $yts = @()
  foreach ($s in $Mgr.GetSessions()) {
    $k = Player-Of $s
    if ($k -eq 'yt') { $yts += $s } elseif ($k -and -not $found.ContainsKey($k)) { $found[$k] = $s }
  }
  if ($Cfg.source -eq 'aeri') { $yts = @($yts | Where-Object { "$($_.SourceAppUserModelId)" -match '(?i)aeri|ytm-rs' }) }
  elseif ($Cfg.source -eq 'yt') { $yts = @($yts | Where-Object { Browser-Proc "$($_.SourceAppUserModelId)" }) }
  if ($yts.Count -and ($Cfg.source -eq 'yt' -or $Cfg.source -eq 'aeri' -or $Cfg.source -eq 'auto')) {
    $pk = YT-Pick $yts; $y = $pk.s; $why = $pk.why
    $script:ytProc = Browser-Proc "$($y.SourceAppUserModelId)"
    if (-not $script:ytProc -and "$($y.SourceAppUserModelId)" -match '(?i)aeri|ytm-rs') { $script:ytProc = 'aeri' }
    if (-not $why) { $found['yt'] = $y; $script:ytLostAt = 0 }
  } else { $why = 'gone' }
  if (-not $found.ContainsKey('yt') -and $why -ne 'skip' -and $Cfg.source -eq 'auto' -and $script:player -eq 'yt' -and $script:cur) {
    if ($true) {
      # iklan atau jeda antarvideo: tahan lagu YouTube terakhir selama pemutar lain tidak sedang memutar
      if (-not $script:ytLostAt) { $script:ytLostAt = $SW.ElapsedMilliseconds }
      $other = $false
      foreach ($k in 'am', 'sp') { if ($found.ContainsKey($k)) { try { if ("$($found[$k].GetPlaybackInfo().PlaybackStatus)" -eq 'Playing') { $other = $true } } catch {} } }
      $lim = $(if ($why -eq 'ad') { 120000 } else { 5000 })
      if (-not $other -and $SW.ElapsedMilliseconds - $script:ytLostAt -lt $lim) { return 'hold' }
    }
  }
  $script:ytLive = $found.ContainsKey('yt')
  $src = "$($Cfg.source)"
  $pick = $null
  if ($src -eq 'am' -or $src -eq 'sp' -or $src -eq 'yt') { $pick = $src }
  elseif ($src -eq 'aeri') { $pick = 'yt' }
  else {
    $on = @()
    foreach ($k in @('am', 'sp', 'yt')) {
      $st = ''
      if ($found.ContainsKey($k)) { try { $st = "$($found[$k].GetPlaybackInfo().PlaybackStatus)" } catch {} }
      if ($st -eq 'Playing') { if ($script:prevStat[$k] -ne 'Playing') { $script:playStart[$k] = $SW.ElapsedMilliseconds }; $on += $k }
      $script:prevStat[$k] = $st
    }
    # Apple Music dan Spotify didahulukan; YouTube diikuti kalau sudah memutar 1,5 detik (tidak bolak-balik)
    $ap = @($on | Where-Object { $_ -ne 'yt' })
    if ($ap.Count -eq 1) { $pick = $ap[0] }
    elseif ($ap.Count -gt 1) { $pick = $(if ([double]$script:playStart['sp'] -gt [double]$script:playStart['am']) { 'sp' } else { 'am' }) }
    elseif ($on -contains 'yt' -and ($script:player -eq 'yt' -or $SW.ElapsedMilliseconds - [double]$script:playStart['yt'] -ge 1500)) { $pick = 'yt' }
    elseif ($found.ContainsKey($script:lastPlayer)) { $pick = $script:lastPlayer }
    elseif ($found.Count) { $pick = $(if ($found.ContainsKey('am')) { 'am' } elseif ($found.ContainsKey('sp')) { 'sp' } else { 'yt' }) }
  }
  if ($pick) { Set-Player $pick }
  if ($pick -and $found.ContainsKey($pick)) { return $found[$pick] }
  $null
}

# ---------- pekerja latar: lirik (lrclib.net) & sampul (iTunes) ----------
$Worker = {
  param($mode, $title, $artist, $album, $dur, $fresh, $CacheDir, $ArtDir, $pref, $inAeri)
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $md5 = New-Object Security.Cryptography.MD5CryptoServiceProvider
  function HashText($s) { [BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes("$s".ToLowerInvariant()))).Replace('-', '') }
  # Permintaan yang sudah pasti (atau sangat mungkin) dipakai dimulai lebih dulu dengan Pre / Pre-Post; Web-Get dan
  # Web-PostJson lalu tinggal mengambil hasilnya. Alamat yang sama hanya diminta sekali. $net.bad = ada layanan yang gagal dihubungi.
  $pre = @{}; $net = @{ bad = $false }
  function Pre($u, [int]$ms = 15000) { if (-not $pre.ContainsKey("$u")) { $pre["$u"] = [MlNet]::Go("$u", $null, $null, 'MiniLirik/1.0', $ms) } }
  function Pre-Post($u, $body, $ctype, $ua, [int]$ms) { $k = "$u`n$body"; if (-not $pre.ContainsKey($k)) { $pre[$k] = [MlNet]::Go("$u", "$body", $ctype, $ua, $ms) } }
  function Pre-Take($k) {
    $r = $pre[$k].Result
    if ($r[1] -and $r[1] -ne '404') { $net.bad = $true }
    if ($null -eq $r[0]) { return $null }
    $r[0]
  }
  # batas waktu supaya layanan yang lambat tidak menahan lirik terlalu lama
  function Web-Get($u, [int]$ms = 15000) { Pre $u $ms; Pre-Take "$u" }
  function Web-PostJson($u, $body, [int]$ms = 15000) { Pre-Post $u $body 'application/json; charset=UTF-8' 'Mozilla/5.0 MiniLirik/1.0' $ms; Pre-Take "$u`n$body" }
  function Ytm-OwnLyrics($id) {
    if (-not $id) { return '' }
    $ver = '1.20261201.01.00'
    $ctx = @{ context = @{ client = @{ clientName = 'WEB_REMIX'; clientVersion = $ver; hl = 'id'; gl = 'ID' } }; videoId = $id; enablePersistentPlaylistPanel = $true; isAudioOnly = $true } | ConvertTo-Json -Compress -Depth 5
    $next = Web-PostJson 'https://music.youtube.com/youtubei/v1/next?prettyPrint=false' $ctx 12000
    if (-not $next) { return '' }
    $bm = [regex]::Match($next, '"browseId"\s*:\s*"(MPLYt[^"]+)"[^}]{0,500}?"params"\s*:\s*"([^"]+)"')
    if (-not $bm.Success) { $bm = [regex]::Match($next, '"browseId"\s*:\s*"(MPLYt[^"]+)"') }
    if (-not $bm.Success) { return '' }
    $browse = @{ context = @{ client = @{ clientName = 'WEB_REMIX'; clientVersion = $ver; hl = 'id'; gl = 'ID' } }; browseId = $bm.Groups[1].Value }
    if ($bm.Groups[2].Success) { $browse.params = $bm.Groups[2].Value }
    $bj = Web-PostJson 'https://music.youtube.com/youtubei/v1/browse?prettyPrint=false' ($browse | ConvertTo-Json -Compress -Depth 5) 12000
    if (-not $bj) { return '' }
    try {
      $obj = ConvertFrom-Json $bj
      $stack = New-Object System.Collections.Stack; $stack.Push($obj)
      while ($stack.Count) {
        $node = $stack.Pop()
        if ($node -is [System.Collections.IDictionary] -or $node -is [pscustomobject]) {
          $prop = $node.PSObject.Properties['musicDescriptionShelfRenderer']
          if ($prop) { $d = $prop.Value.description; if ($d.simpleText) { return "$($d.simpleText)" }; if ($d.runs) { return (@($d.runs | ForEach-Object { $_.text }) -join '') } }
          foreach ($p in $node.PSObject.Properties) { if ($p.Value -is [pscustomobject] -or $p.Value -is [System.Collections.IEnumerable] -and $p.Value -isnot [string]) { $stack.Push($p.Value) } }
        } elseif ($node -is [System.Collections.IEnumerable] -and $node -isnot [string]) { foreach ($it in $node) { if ($it) { $stack.Push($it) } } }
      }
    } catch {}
    ''
  }
  function E($s) { [Uri]::EscapeDataString("$s") }
  function Clean($t) {
    $t = "$t" -replace '\s*[\(\[](feat\.?|ft\.?|with|from|remaster|remastered|live|explicit)[^\)\]]*[\)\]]', ''
    ($t -replace '\s+-\s+(single|ep|remaster.*)$', '').Trim()
  }
  function Norm($s) { ("$s".ToLowerInvariant() -replace '[^\p{L}\p{N}]', '') }
  function Ttml-Sec([string]$v) {
    $m = [regex]::Match($v, '^(\d+):(\d{2}):(\d{2})(?:[.,](\d+))?$')
    if ($m.Success) { return ([int]$m.Groups[1].Value * 3600 + [int]$m.Groups[2].Value * 60 + [double]$m.Groups[3].Value + $(if ($m.Groups[4].Success) { [double]::Parse('0.' + $m.Groups[4].Value, [Globalization.CultureInfo]::InvariantCulture) } else { 0.0 })) }
    $m = [regex]::Match($v, '^(\d+):(\d{2})(?:[.,](\d+))?$')
    if ($m.Success) { return ([int]$m.Groups[1].Value * 60 + [double]$m.Groups[2].Value + $(if ($m.Groups[3].Success) { [double]::Parse('0.' + $m.Groups[3].Value, [Globalization.CultureInfo]::InvariantCulture) } else { 0.0 })) }
    $m = [regex]::Match($v, '^(\d+(?:\.\d+)?)s?$')
    if ($m.Success) { return [double]::Parse($m.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture) }
    $m = [regex]::Match($v, '^(\d+)ms$')
    if ($m.Success) { return [double]$m.Groups[1].Value / 1000 }
    -1.0
  }
  function Lrc-T([double]$s) { $cs = [int][Math]::Round($s * 100); '{0:00}:{1:00}.{2:00}' -f [int][Math]::Floor($cs / 6000), [int][Math]::Floor(($cs % 6000) / 100), ($cs % 100) }
  # teks dan waktu per kata dari satu baris TTML; terjemahan dan romanisasi dilewati
  function Ttml-Words($node, $sb, $st) {
    foreach ($c in $node.ChildNodes) {
      if ($c.NodeType -ne 'Element') { [void]$sb.Append("$($c.Value)"); continue }
      if ($c.LocalName -eq 'br') { [void]$sb.Append(' '); continue }
      if ("$($c.GetAttribute('role', 'http://www.w3.org/ns/ttml#metadata'))" -match 'translation|roman') { continue }
      # vokal latar dipisah spasi dari kata sebelumnya
      if ("$($c.GetAttribute('role', 'http://www.w3.org/ns/ttml#metadata'))" -eq 'x-bg') { [void]$sb.Append(' ') }
      $b = Ttml-Sec $c.GetAttribute('begin')
      if ($b -ge 0 -and -not $c.SelectSingleNode(".//*[local-name()='span' and @begin]")) {
        $b = [Math]::Max($b, $st.t); $st.t = $b; $st.n++
        [void]$sb.Append('<' + (Lrc-T $b) + '>').Append($c.InnerText)
        $st.e = [Math]::Max($st.e, (Ttml-Sec $c.GetAttribute('end')))
      } else { Ttml-Words $c $sb $st }
    }
  }
  function Ttml-Lrc([string]$xml) {
    # spasi antar kata harus dipertahankan, kalau tidak kata-katanya menempel
    $doc = New-Object System.Xml.XmlDocument; $doc.PreserveWhitespace = $true; $doc.XmlResolver = $null
    try { $doc.LoadXml($xml) } catch { return '' }
    $out = New-Object System.Collections.ArrayList
    foreach ($p in $doc.SelectNodes("//*[local-name()='p']")) {
      $begin = $p.GetAttribute('begin')
      if (-not $begin) { $sp = $p.SelectSingleNode(".//*[local-name()='span' and @begin]"); if ($sp) { $begin = $sp.GetAttribute('begin') } }
      $sec = Ttml-Sec $begin
      if ($sec -lt 0) { continue }
      $sb = New-Object System.Text.StringBuilder; $st = @{ t = $sec; e = -1.0; n = 0 }
      Ttml-Words $p $sb $st
      $txt = [regex]::Replace($sb.ToString(), '\s+', ' ').Trim()
      if ($st.n -ge 2) { if ($st.e -gt $st.t) { $txt += '<' + (Lrc-T $st.e) + '>' } } else { $txt = [regex]::Replace($txt, '<\d+:\d+\.\d+>', '').Trim() }
      if (-not [regex]::Replace($txt, '<\d+:\d+\.\d+>', '').Trim()) { continue }
      [void]$out.Add("[$(Lrc-T $sec)] $txt")
    }
    $out -join "`n"
  }
  # huruf Latin (romanisasi) yang dibawa TTML, sebagai LRC dengan waktu baris yang sama:
  # daftar transliteration (dicocokkan lewat key baris) atau span x-roman di dalam barisnya
  function Ttml-Rom([string]$xml) {
    if ($xml -notmatch 'transliteration|x-roman') { return '' }
    $doc = New-Object System.Xml.XmlDocument; $doc.PreserveWhitespace = $true; $doc.XmlResolver = $null
    try { $doc.LoadXml($xml) } catch { return '' }
    $byKey = @{}
    foreach ($n in $doc.SelectNodes("//*[local-name()='transliteration']/*[@for]")) { $byKey[$n.GetAttribute('for')] = $n }
    $out = New-Object System.Collections.ArrayList
    foreach ($p in $doc.SelectNodes("//*[local-name()='p']")) {
      $begin = $p.GetAttribute('begin')
      if (-not $begin) { $sp = $p.SelectSingleNode(".//*[local-name()='span' and @begin]"); if ($sp) { $begin = $sp.GetAttribute('begin') } }
      $sec = Ttml-Sec $begin
      if ($sec -lt 0) { continue }
      $src = $null
      foreach ($at in $p.Attributes) { if ($at.LocalName -eq 'key' -and $byKey.ContainsKey($at.Value)) { $src = $byKey[$at.Value] } }
      if (-not $src) { foreach ($c in $p.SelectNodes(".//*[local-name()='span']")) { if ("$($c.GetAttribute('role', 'http://www.w3.org/ns/ttml#metadata'))" -match 'roman') { $src = $c; break } } }
      if (-not $src) { continue }
      $sb = New-Object System.Text.StringBuilder; $st = @{ t = $sec; e = -1.0; n = 0 }
      Ttml-Words $src $sb $st
      $txt = [regex]::Replace($sb.ToString(), '\s+', ' ').Trim()
      if ($st.n -ge 2) { if ($st.e -gt $st.t) { $txt += '<' + (Lrc-T $st.e) + '>' } } else { $txt = [regex]::Replace($txt, '<\d+:\d+\.\d+>', '').Trim() }
      if ($txt) { [void]$out.Add("[$(Lrc-T $sec)] $txt") }
    }
    $out -join "`n"
  }
  function Has-Words([string]$lrc) { $lrc -match '<\d+:\d+(?:[.:]\d+)?>[^<\r\n]+<\d+:\d+' }
  # lirik berwaktu yang baris terakhirnya lewat dari akhir lagu berarti milik versi lain
  function Fits-Song([string]$lrc) {
    if ($dur -le 0) { return $true }
    $tl = [regex]::Matches($lrc, '(?m)^\s*\[(\d+):(\d+(?:\.\d+)?)\][ \t]*\S')
    if (-not $tl.Count) { return $true }
    $q = $tl[$tl.Count - 1]
    ([int]$q.Groups[1].Value * 60 + [double]::Parse($q.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture)) -le $dur + 3
  }
  # selisih waktu (detik, median) antara dua lirik, dihitung dari baris yang kata-katanya sama; $null = tidak bisa dibandingkan
  function Lrc-Gap([string]$a, [string]$b) {
    $maps = foreach ($s in $a, $b) {
      $h = @{}
      foreach ($m in [regex]::Matches($s, '(?m)^\s*\[(\d+):(\d+(?:\.\d+)?)\]([^\r\n]*)')) {
        $x = Norm ([regex]::Replace($m.Groups[3].Value, '<[^>]*>', ''))
        if ($x.Length -ge 6 -and -not $h.ContainsKey($x)) { $h[$x] = [int]$m.Groups[1].Value * 60 + [double]::Parse($m.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture) }
      }
      $h
    }
    $g = @(foreach ($x in $maps[0].Keys) { if ($maps[1].ContainsKey($x)) { $maps[0][$x] - $maps[1][$x] } }) | Sort-Object
    $g = @($g); if ($g.Count -lt 3) { return $null }
    [Math]::Abs($g[[int][Math]::Floor($g.Count / 2)])
  }
  # Sumber cadangan kadang memberi lirik rekaman lain yang waktunya bergeser beberapa detik. LRCLIB dipilih
  # menurut durasi lagu, jadi dipakai sebagai pembanding; sumber utama (rank 0, 1, 6) tidak diperiksa.
  function Pick-Cand($list) {
    if (-not $raw) { $raw = Aeri-Raw }
    $ord = @(Src-Order $raw $videoId); $pin = Aeri-Pin $raw $videoId
    $use = @($list | Where-Object { $ord -contains $_.key }); if ($use.Count) { $list = $use }
    $list = @($list | Sort-Object { $x = [Array]::IndexOf($ord, $_.key); if ($x -lt 0) { 99 } else { $x } }, { $_.rank }); $pick = $list[0]
    if ($pin -and $pick.key -eq $pin) { return $pick }
    $ref = $list | Where-Object { $_.rank -eq 9 } | Select-Object -First 1
    if (-not $ref -or -not $pick.synced -or $pick.rank -in 0, 1, 6, 9) { return $pick }
    foreach ($c in $list) {
      if (-not $c.synced) { continue }
      if ($c.rank -eq 9) { return $c }
      $g = Lrc-Gap $c.synced $ref.synced
      if ($null -eq $g -or $g -le 1.5) { return $c }
    }
    $pick
  }
  # ID lagu dari pencarian lagu YouTube Music (saringan "Lagu", jadi video klip tidak ikut).
  # Judul lengkap, artis, dan durasi harus cocok; tanpa yang cocok hasilnya kosong.
  function No-Feat([string]$s) { $s -replace '\s*[\(\[](feat\.?|ft\.?|with)[^\)\]]*[\)\]]', '' }
  function Find-Id([string]$js) {
    $wt = Norm (No-Feat $title); $wa = Norm $artist; $best = ''; $bs = 1e9
    if (-not $js -or -not $wt -or -not $wa) { return '' }
    $parts = $js -split '"musicResponsiveListItemRenderer":'
    for ($i = 1; $i -lt $parts.Count; $i++) {
      $id = [regex]::Match($parts[$i], '"videoId":\s*"([\w-]{11})"').Groups[1].Value
      if (-not $id) { continue }
      $tx = @([regex]::Matches($parts[$i], '"text":\s*"((?:[^"\\]|\\.)*)"') | Select-Object -First 14 | ForEach-Object { try { ConvertFrom-Json ('"' + $_.Groups[1].Value + '"') } catch { $_.Groups[1].Value } })
      if ($tx.Count -lt 3 -or (Norm (No-Feat $tx[0])) -ne $wt) { continue }
      $okA = $false; $len = 0
      # artis ada di antara judul dan tanda titik pertama; durasi berbentuk 3:27
      foreach ($y in $tx[1..($tx.Count - 1)]) {
        $xa = Norm $y
        if (-not $len -and "$y".Contains([string][char]0x2022)) { $len = -1 }
        if ($len -eq 0 -and $xa.Length -ge 2 -and ($wa.Contains($xa) -or $xa.Contains($wa))) { $okA = $true }
        if ("$y" -match '^(?:(\d+):)?(\d+):(\d{2})$') { $len = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [int]$Matches[3]; break }
      }
      if (-not $okA) { continue }
      $df = $(if ($dur -gt 0 -and $len -gt 0) { $dur - $len } else { 0 })
      if ($df -lt -5 -or $df -gt $(if ($browser) { 30 } else { 5 })) { continue }
      if ([Math]::Abs($df) -lt $bs) { $best = $id; $bs = [Math]::Abs($df); $lib.len = $len }
    }
    $best
  }
  # --- sumber lirik: nama, urutan, dan pilihan (kuncinya sama dengan yang dipakai Aeri) ---
  $provKey = @{ BLyricsRich = 'bLyrics-richsynced'; UnisonRich = 'unison-richsynced'; BinimumRich = 'binimum-richsynced'; UnisonWord = 'unison-wordsynced'; PortatoRich = 'portato-richsynced'; NeteaseWord = 'netease-wordsynced'; BLyricsSynced = 'bLyrics-synced'; UnisonSynced = 'unison-synced'; BinimumSynced = 'binimum-synced'; LrclibSynced = 'lrclib-synced'; LegatoSynced = 'legato-synced'; NeteaseSynced = 'netease-synced'; OriginalRetimed = 'original-retimed'; UnisonPlain = 'unison-plain'; LrclibPlain = 'lrclib-plain'; NeteasePlain = 'netease-plain'; YoutubePlain = 'yt-lyrics' }
  $rankKey = @{ 0 = 'bLyrics-richsynced'; 1 = 'unison-richsynced'; 2 = 'binimum-richsynced'; 3 = 'unison-wordsynced'; 4 = 'portato-richsynced'; 6 = 'bLyrics-synced'; 7 = 'unison-synced'; 8 = 'binimum-synced'; 9 = 'lrclib-synced'; 10 = 'legato-synced'; 15 = 'lrclib-plain' }
  function Prov-Name([string]$k) {
    switch -regex ($k) { '^bLyrics' { 'Better Lyrics'; break } '^unison' { 'Unison'; break } '^binimum' { 'BiniLyrics'; break } '^portato' { 'QQ Music'; break } '^netease' { 'NetEase'; break } '^lrclib' { 'LRCLIB'; break } '^legato' { 'KuGou'; break } '^yt-' { 'YouTube Music'; break } default { 'Aeri' } }
  }
  function Aeri-Raw {
    foreach ($n in 'ytm-rs', 'aeri') { $p = Join-Path $env:APPDATA "$n\data\app.ron"; if (Test-Path -LiteralPath $p) { try { return [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) } catch {} } }
    ''
  }
  # pilihan sumber di Aeri untuk satu lagu + urutannya; dipakai juga untuk mengenali perubahan (lihat Aeri-Sig)
  function Aeri-Pin([string]$raw, [string]$id) { if ($id) { $m = [regex]::Match($raw, '"lyric_pins"\s*:\s*"((?:\\.|[^"\\])*)"'); [regex]::Match($m.Groups[1].Value, '\\"' + [regex]::Escape($id) + '\\"\s*:\s*\\"([\w-]+)\\"').Groups[1].Value } else { '' } }
  function Aeri-Order([string]$raw) { [regex]::Match($raw, '"lyric_providers"\s*:\s*"([^"]*)"').Groups[1].Value }
  # urutan sumber: pilihan di Pengaturan dulu, lalu pilihan Aeri untuk lagu ini, lalu urutan Aeri (atau bawaan)
  function Src-Order([string]$raw, [string]$id) {
    $all = @((Aeri-Order $raw) -split ',' | Where-Object { $_ -and -not $_.StartsWith('d_') })
    if (-not $all.Count) { $all = 'bLyrics-richsynced,unison-richsynced,binimum-richsynced,unison-wordsynced,portato-richsynced,bLyrics-synced,unison-synced,binimum-synced,lrclib-synced,legato-synced,unison-plain,lrclib-plain,yt-lyrics'.Split(',') }
    $pin = Aeri-Pin $raw $id; if ($pin) { $all = @($pin) + $all }
    if ($pref) { $all = @(@($rankKey.Values) + $all | Where-Object { $_ -like "$pref-*" -and $_ -notlike '*-plain' } | Sort-Object { $q = $_; @($rankKey.Keys | Where-Object { $rankKey[$_] -eq $q })[0] }) + $all }
    @($all | Select-Object -Unique)
  }
  # semua calon lirik untuk satu ID lagu, tiap calon diberi kunci sumbernya
  # potongan 8 huruf dari teks lirik (tanpa waktu dan tag), untuk membandingkan isi dua lirik dalam bahasa apa pun
  function Lyr-Grams([string]$t) {
    $x = Norm ([regex]::Replace([regex]::Replace($t, '(?m)^\s*\[[a-z]+:[^\]]*\]', ''), '<[^>]*>|\[[\d:.]+\]', ''))
    $h = New-Object 'System.Collections.Generic.HashSet[string]'
    for ($i = 0; $i -le $x.Length - 8; $i++) { [void]$h.Add($x.Substring($i, 8)) }
    @{ h = $h; latin = $(if ($x.Length) { [regex]::Matches($x, '[a-z]').Count / $x.Length } else { 0.0 }) }
  }
  # Server lirik kadang mengirim lirik lagu lain untuk satu video (Hong Kong mendapat Blinding Lights). Isinya
  # dicocokkan dengan LRCLIB yang judul dan artisnya sama. Dibuang hanya kalau tidak mirip satu pun, hurufnya
  # sejenis (bukan romanisasi), dan ada sumber lain yang cocok atau sedikitnya dua pembanding.
  $lib = @{ all = @() }
  function Url-Ref { 'https://lrclib.net/api/search?track_name=' + (E (Clean $title)) + '&artist_name=' + (E $artist) }
  function Url-Get { 'https://lrclib.net/api/get?track_name=' + (E $title) + '&artist_name=' + (E $artist) + '&album_name=' + (E $album) + '&duration=' + [int]$dur }
  function Url-Uni([string]$id) { $u = 'https://unison.betterlyrics.org/lyrics?v=' + (E $id) + '&song=' + (E (Clean $title)) + '&artist=' + (E $artist) + '&duration=' + [int]$dur; if ($album) { $u += '&album=' + (E $album) }; $u }
  # putaran pertama: semua sumber untuk ID lagu ini, pembanding LRCLIB, dan LRCLIB menurut durasi
  function Pre-Main([string]$id) {
    Pre (Url-Ref) 8000; Pre (Url-Get)
    if ($id) { Pre (Url-Uni $id) 10000 }
  }
  # putaran kedua, kalau putaran pertama tidak memberi lirik berwaktu: pencarian LRCLIB yang lebih longgar dan lrc.cx
  function Pre-More {
    $g = Web-Get (Url-Get); if ($g -and $g -match '"syncedLyrics"\s*:\s*"') { return }
    Pre ('https://lrclib.net/api/search?track_name=' + (E $title) + '&artist_name=' + (E $artist)); Pre (Url-Ref); Pre ('https://lrclib.net/api/search?track_name=' + (E (Clean $title)))
    if ($yt) { Pre ('https://lrclib.net/api/search?track_name=' + (E (Clean $artist)) + '&artist_name=' + (E $title)); if ($dur -gt 0) { Pre ('https://lrclib.net/api/search?q=' + (E (Clean $title))) } }
    if ((Norm (Clean $title)) -and (Norm $artist)) { $q = 'title=' + (E (Clean $title)) + '&artist=' + (E $artist); Pre "https://api.lrc.cx/jsonapi?$q" 8000; Pre "https://api.lrc.cx/lyrics?$q" 8000 }
  }
  function Drop-Wrong($list) {
    $list = @($list); $wt = Norm (Clean $title); $wa = Norm $artist
    if (-not $list.Count -or -not $wt -or -not $wa) { return $list }
    $refs = @()
    try {
      $lj = Web-Get (Url-Ref) 8000
      if ($lj) { $lib.all = @(($lj | ConvertFrom-Json) | ForEach-Object { $_ }) }
      foreach ($x in $lib.all) {
        $xa = Norm $x.artistName; $t = $(if ($x.plainLyrics) { "$($x.plainLyrics)" } else { "$($x.syncedLyrics)" })
        if ((Norm (Clean $x.trackName)) -ne $wt -or -not $xa -or -not ($xa.Contains($wa) -or $wa.Contains($xa))) { continue }
        $g = Lyr-Grams $t; if ($g.h.Count -ge 60) { $refs += $g }; if ($refs.Count -ge 6) { break }
      }
    } catch {}
    if (-not $refs.Count) { return $list }
    $ok = 0
    foreach ($c in $list) {
      $g = Lyr-Grams $(if ($c.synced) { "$($c.synced)" } else { "$($c.plain)" }); $c.sim = -1.0
      if ($g.h.Count -lt 60) { continue }
      foreach ($r in $refs) {
        if ([Math]::Abs($g.latin - $r.latin) -gt 0.5) { $c.sim = 1.0; break }
        $n = 0; foreach ($q in $g.h) { if ($r.h.Contains($q)) { $n++ } }
        $c.sim = [Math]::Max([double]$c.sim, $n / [Math]::Min($g.h.Count, $r.h.Count))
      }
      if ($c.sim -ge 0.3) { $ok++ }
    }
    if (-not $ok -and $refs.Count -lt 2) { return $list }
    @($list | Where-Object { $_.sim -lt 0 -or $_.sim -ge 0.08 })
  }
  # Video dengan pembuka panjang: lirik sumber lain mengikuti rekaman albumnya, jadi waktunya bergeser. LRCLIB kadang
  # punya versi videonya dengan judul "Artis - Judul". Dicari hanya kalau durasi video beda dari rekaman lagunya, dan
  # dipakai kalau durasinya sama dengan video dan waktunya jelas beda dari pilihan sekarang.
  function Video-Lrc([string]$cur) {
    $wt = Norm (Clean $title); $wa = Norm $artist; $hit = $null
    if (-not $browser -or $dur -le 0 -or -not $cur -or -not $wt -or -not $wa) { return $null }
    $ds = @($lib.all | Where-Object { $_ -and [double]$_.duration -gt 0 } | ForEach-Object { [double]$_.duration } | Sort-Object)
    if (-not $ds.Count -or [Math]::Abs($ds[[int][Math]::Floor($ds.Count / 2)] - $dur) -lt 5) { return $null }
    $js = Web-Get ('https://lrclib.net/api/search?track_name=' + (E "$artist - $(Clean $title)")) 8000
    if (-not $js) { return $null }
    try { $all = @(($js | ConvertFrom-Json) | ForEach-Object { $_ }) } catch { return $null }
    foreach ($x in $all) {
      if (-not $x -or -not $x.syncedLyrics -or [Math]::Abs([double]$x.duration - $dur) -gt 2) { continue }
      $xa = Norm $x.artistName; $xt = Norm $x.trackName
      if (-not $xt.Contains($wt) -or -not $xt.Contains($wa) -or -not $xa -or -not ($xa.Contains($wa) -or $wa.Contains($xa)) -or -not (Fits-Song "$($x.syncedLyrics)")) { continue }
      $g = Lrc-Gap $cur "$($x.syncedLyrics)"; if ($null -eq $g) { continue }
      if ($g -lt 3) { return $null }
      if (-not $hit) { $hit = $x }
    }
    $hit
  }
  function Get-Cands([string]$videoId) {
    $candidates = New-Object System.Collections.ArrayList
    Pre-Main $videoId
    $uu = Url-Uni $videoId
    $uj = Web-Get $uu 10000
    if ($uj) { try { $ud = (ConvertFrom-Json $uj).data; $ul = ''; $rank = 7; if ("$($ud.format)" -eq 'ttml') { $ul = Ttml-Lrc "$($ud.lyrics)"; if (Has-Words $ul) { $rank = 1 } } elseif ("$($ud.format)" -eq 'lrc') { $ul = "$($ud.lyrics)"; if ("$($ud.syncType)" -eq 'richsync') { $rank = 3 } }; if ($ul.Length -ge 40) { [void]$candidates.Add(@{ rank = $rank; synced = $ul; plain = ''; src = 'Unison'; roman = $(if ("$($ud.format)" -eq 'ttml') { Ttml-Rom "$($ud.lyrics)" } else { '' }); credit = @{ videoId = $videoId; name = "$($ud.submitter.displayName)"; key = "$($ud.submitter.keyId)" } }) } } catch {} }
    foreach ($c in $candidates) { $c.key = $rankKey[[int]$c.rank] }
    Drop-Wrong @($candidates | Where-Object { -not $_.synced -or (Fits-Song $_.synced) })
  }
  # satu sumber dari simpanan Aeri menjadi LRC: s = berwaktu, r = huruf Latin, p = teks saja
  function Src-Lrc($chosen) {
    $rows = New-Object System.Collections.ArrayList; $rrows = New-Object System.Collections.ArrayList
    foreach ($line in $chosen.lines) {
      if ($line.instrumental -or -not "$($line.text)".Trim()) { continue }
      $cs = [int][Math]::Floor([double]$line.start / 10)
      $mm = [int][Math]::Floor($cs / 6000); $ss = [int][Math]::Floor(($cs % 6000) / 100); $cc = $cs % 100
      $lt = "$($line.text)".Trim(); $pt = @($line.parts | Where-Object { $_ -and -not $_.bg })
      if ($pt.Count -ge 2) {
        $wx = ''; $pe = 0.0
        foreach ($x in $pt) { $pb = [Math]::Max($pe, [double]$x.start / 1000); $wx += '<' + (Lrc-T $pb) + '>' + $x.text; $pe = $pb }
        $wx += '<' + (Lrc-T ([Math]::Max($pe, ([double]$pt[-1].start + [double]$pt[-1].dur) / 1000))) + '>'
        # dipakai hanya kalau teksnya sama dengan teks barisnya
        if ((Norm ([regex]::Replace($wx, '<[^>]*>', ''))) -eq (Norm $lt)) { $lt = $wx }
      }
      [void]$rows.Add(('[{0:00}:{1:00}.{2:00}] {3}' -f $mm, $ss, $cc, $lt))
      if ("$($line.romanization)".Trim()) {
        $rt = "$($line.romanization)".Trim(); $rp = @($line.timed_roman | Where-Object { $_ -and -not $_.bg })
        if ($rp.Count -ge 2) {
          $wx = ''; $pe = 0.0
          foreach ($x in $rp) { $pb = [Math]::Max($pe, [double]$x.start / 1000); $wx += '<' + (Lrc-T $pb) + '>' + $x.text; $pe = $pb }
          $rt = $wx + '<' + (Lrc-T ([Math]::Max($pe, ([double]$rp[-1].start + [double]$rp[-1].dur) / 1000))) + '>'
        }
        [void]$rrows.Add(('[{0:00}:{1:00}.{2:00}] {3}' -f $mm, $ss, $cc, $rt))
      }
    }
    $syn = $rows -join "`n"
    if ($chosen.sync -eq 'None') { return @{ s = ''; r = ''; p = (@($chosen.lines | Where-Object { -not $_.instrumental -and "$($_.text)".Trim() } | ForEach-Object { "$($_.text)".Trim() }) -join "`n") } }
    @{ s = $syn; r = ($rrows -join "`n"); p = '' }
  }
  function Aeri-Session([string]$stateText) {
    try { $m = [regex]::Match($stateText, '(?s)"session"\s*:\s*"((?:\\.|[^"\\])*)"'); if ($m.Success) { ConvertFrom-Json (ConvertFrom-Json ('"' + $m.Groups[1].Value + '"')) } } catch {}
  }
  # ID lagu dari antrean Aeri
  function Aeri-Id([string]$stateText) {
    try {
      $sessionMatch = [regex]::Match($stateText, '(?s)"session"\s*:\s*"((?:\\.|[^"\\])*)"')
      if (-not $sessionMatch.Success) { return '' }
      $sessionJson = ConvertFrom-Json (ConvertFrom-Json ('"' + $sessionMatch.Groups[1].Value + '"'))
      $wantTitle = Norm (Clean $title); $wantArtist = Norm $artist
      $matches = @($sessionJson.queue | Where-Object {
        $trackTitle = Norm (Clean $_.title)
        $trackArtist = Norm ((@($_.artists | ForEach-Object { $_.name }) -join ' '))
        $trackTitle -eq $wantTitle -and $trackArtist -and $wantArtist -and ($trackArtist.Contains($wantArtist) -or $wantArtist.Contains($trackArtist))
      })
      $same = @($matches | Where-Object { (Norm $_.title) -eq (Norm $title) }); if ($same.Count) { $matches = $same }
      if ($matches.Count -eq 1) { return "$($matches[0].id)" }
      if ($matches.Count -gt 1 -and [int]$sessionJson.index -ge 0 -and [int]$sessionJson.index -lt $sessionJson.queue.Count) {
        $active = $sessionJson.queue[[int]$sessionJson.index]
        if ($matches -contains $active) { return "$($active.id)" }
      }
      if ($matches.Count -gt 1) { return "$($matches[0].id)" }
    } catch {}
    ''
  }
  if ($mode -eq 'photos') {
    # foto artis dari TheAudioDB dan Deezer: hanya alamat fotonya yang dikembalikan, foto tidak disimpan ke disk
    $res = @{ a = "$artist"; net = $false; u = @() }
    $na = Norm $artist
    $list = New-Object System.Collections.ArrayList
    # Deezer: artis dicocokkan lewat judul lagu, jadi tidak tertukar dengan artis lain yang namanya sama
    $cc = ''; $dzPic = ''
    $dz = Web-Get ('https://api.deezer.com/search?limit=10&q=' + (E "$artist $(Clean $title)"))
    if ($dz) {
      $res.net = $true
      try {
        $nt = Norm (Clean $title)
        $hits = @((($dz | ConvertFrom-Json).data) | Where-Object { $_ -and (Norm $_.artist.name) -eq $na })
        $hit = @(@($hits | Where-Object { (Norm (Clean $_.title)) -eq $nt }) + $hits) | Select-Object -First 1
        if ($hit) {
          if ("$($hit.isrc)".Length -ge 2) { $cc = "$($hit.isrc)".Substring(0, 2).ToUpper() }
          $pu = "$($hit.artist.picture_xl)"
          if ($pu -and $pu -notmatch '/artist//|d41d8cd98f00b204e9800998ecf8427e') { $dzPic = $pu }
        }
      } catch {}
    }
    # TheAudioDB: dipakai kalau negara artisnya cocok dengan negara rekaman lagu (kode ISRC dari Deezer)
    $j = Web-Get ("https://www.theaudiodb.com/api/v1/json/123/search.php?s=" + (E $artist))
    if ($j) {
      $res.net = $true
      $ctry = @{ ID = 'indones'; MY = 'malaysia'; SG = 'singapore'; KR = 'korea'; JP = 'japan'; PH = 'philippin'; TH = 'thai'; NO = 'norw|norge'; SE = 'swed|sverige'; FR = 'fran'; DE = 'germ|deutsch'; BR = 'bra[sz]il'; GB = 'england|united kingdom|\buk\b|scotland|wales|ireland|britain|london|manchester|liverpool' }
      try {
        foreach ($x in @((($j | ConvertFrom-Json).artists) | Where-Object { $_ })) {
          if ((Norm $x.strArtist) -ne $na) { continue }
          if ($cc -and $ctry[$cc] -and "$($x.strCountry)" -notmatch $ctry[$cc]) { break }
          foreach ($u in @($x.strArtistFanart, $x.strArtistFanart2, $x.strArtistFanart3, $x.strArtistFanart4, $x.strArtistWideThumb, $x.strArtistThumb)) {
            if ($u -and -not @($list | Where-Object { $_.u -eq $u }).Count) { [void]$list.Add(@{ u = "$u"; s = 'TheAudioDB' }) }
          }
          break
        }
      } catch {}
    }
    if ($dzPic) { [void]$list.Add(@{ u = $dzPic; s = 'Deezer' }) }
    $res.u = @($list)
    return ($res | ConvertTo-Json -Compress -Depth 4)
  }
  if ($mode -eq 'art' -or $mode -eq 'bigart') {
    $file = Join-Path $ArtDir ((HashText "$artist|$title") + $(if ($mode -eq 'bigart') { '-1200' } else { '' }) + '.jpg')
    if (Test-Path $file) { return $file }
    $list = @()
    $cc = 'US'; try { $cc = [Globalization.RegionInfo]::CurrentRegion.TwoLetterISORegionName } catch {}
    foreach ($c in (@($cc, 'US') | Select-Object -Unique)) {
      $j = Web-Get ("https://itunes.apple.com/search?entity=song&limit=10&country=$c&term=" + (E "$artist $(Clean $title)"))
      if ($j) { $list = @((($j | ConvertFrom-Json).results) | ForEach-Object { $_ }) }
      if ($list.Count) { break }
    }
    $nt = Norm (Clean $title); $na = Norm $artist; $nal = Norm $album
    $best = $null; $bs = -1
    foreach ($x in $list) {
      $sc = 0
      if ((Norm (Clean $x.trackName)) -eq $nt) { $sc += 4 }
      $xa = Norm $x.artistName
      if ($na -and $xa -and ($xa.Contains($na) -or $na.Contains($xa))) { $sc += 3 }
      if ($nal -and (Norm $x.collectionName).StartsWith($nal)) { $sc += 2 }
      if ($sc -gt $bs) { $best = $x; $bs = $sc }
    }
    if ($best -and $bs -ge 3 -and $best.artworkUrl100) {
      $u = $best.artworkUrl100 -replace '\d+x\d+bb', $(if ($mode -eq 'bigart') { '1200x1200bb' } else { '600x600bb' })
    } else {
      # cadangan: Deezer (lebih lengkap untuk rilisan Indonesia dan indie), lalu foto artis dari Deezer
      $u = ''; $ap = ''
      $dz = Web-Get ("https://api.deezer.com/search?limit=15&q=" + (E "$artist $(Clean $title)"))
      $dl = @(); if ($dz) { try { $dl = @((($dz | ConvertFrom-Json).data) | ForEach-Object { $_ }) } catch {} }
      foreach ($x in $dl) {
        $xa = Norm $x.artist.name; $okA = $na -and $xa -and ($xa.Contains($na) -or $na.Contains($xa))
        if (-not $okA) { continue }
        $cv = $(if ($mode -eq 'bigart' -and $x.album.cover_xl) { "$($x.album.cover_xl)" } else { "$($x.album.cover_big)" })
        if (-not $u -and (Norm (Clean $x.title)) -eq $nt -and $cv -and $cv -notmatch '/cover//') { $u = $cv }
        if (-not $ap -and $x.artist.picture_big -and "$($x.artist.picture_big)" -notmatch '/artist//') { $ap = "$($x.artist.picture_big)" }
      }
      if (-not $u -and -not $ap -and $mode -eq 'art' -and $na) {
        # judul tidak dikenal: cari artisnya saja
        $dz = Web-Get ("https://api.deezer.com/search/artist?limit=5&q=" + (E "$artist"))
        if ($dz) { try { foreach ($x in @((($dz | ConvertFrom-Json).data) | ForEach-Object { $_ })) { $xa = Norm $x.name; if ($xa -and ($xa -eq $na -or $xa.Contains($na) -or $na.Contains($xa)) -and $x.picture_big -and "$($x.picture_big)" -notmatch '/artist//') { $ap = "$($x.picture_big)"; break } } } catch {} }
      }
      if (-not $u) {
        if ($mode -ne 'art' -or -not $ap) { return '' }
        $af = Join-Path $ArtDir ('artis-' + (HashText "$artist") + '.jpg')
        if (-not (Test-Path $af)) {
          $wc = New-Object System.Net.WebClient; $wc.Headers.Add('User-Agent', 'MiniLirik/1.0')
          try { [IO.File]::WriteAllBytes($af, $wc.DownloadData($ap)) } catch { return '' } finally { $wc.Dispose() }
        }
        return "artis|$af"
      }
    }
    $wc = New-Object System.Net.WebClient
    $wc.Headers.Add('User-Agent', 'MiniLirik/1.0')
    try { [IO.File]::WriteAllBytes($file, $wc.DownloadData($u)) } catch { return '' } finally { $wc.Dispose() }
    return $file
  }

  if ($mode -eq 'lyrlist') {
    # semua versi lirik yang mungkin untuk lagu ini (untuk "Pilih versi lirik lain..."), isi liriknya ikut dikirim
    $seen = @{}; $items = New-Object System.Collections.ArrayList
    $wt = Norm (Clean $title); $wa = Norm $artist
    $qs = @(
      ("track_name=" + (E (Clean $title)) + "&artist_name=" + (E $artist)),
      ("track_name=" + (E (Clean $title))),
      ("q=" + (E ((Clean $title) + ' ' + $artist))),
      ("track_name=" + (E (Clean $artist)) + "&artist_name=" + (E $title))
    )
    foreach ($q in $qs) {
      $j = Web-Get ("https://lrclib.net/api/search?" + $q)
      if (-not $j) { continue }
      $arr = @(); try { $arr = @(($j | ConvertFrom-Json) | ForEach-Object { $_ }) } catch { continue }
      foreach ($x in $arr) {
        if (-not $x -or (-not $x.syncedLyrics -and -not $x.plainLyrics) -or $seen.ContainsKey("$($x.id)")) { continue }
        $nt = Norm (Clean $x.trackName)
        # judulnya harus mirip; atau judul dan artis tertukar (judul video YouTube)
        $okT = $nt -and $wt -and ($nt.Contains($wt) -or $wt.Contains($nt))
        $okS = $nt -and $wa -and ($nt.Contains($wa) -or $wa.Contains($nt))
        if (-not ($okT -or $okS)) { continue }
        $seen["$($x.id)"] = 1
        # versi yang isinya persis sama (teks dan waktunya) cukup ditampilkan sekali
        $body = HashText $(if ($x.syncedLyrics) { "$($x.syncedLyrics)" } else { "$($x.plainLyrics)" })
        if ($seen.ContainsKey($body)) { continue }
        $seen[$body] = 1
        [void]$items.Add(@{ id = "$($x.id)"; ar = "$($x.artistName)"; ti = "$($x.trackName)"; al = "$($x.albumName)"; dur = [double]$x.duration; s = "$($x.syncedLyrics)"; p = "$($x.plainLyrics)"; src = 'LRCLIB' })
      }
    }
    # lrc.cx hanya kalau hasil teratasnya memang lagu ini
    $qt = Clean $title
    $j = Web-Get ("https://api.lrc.cx/jsonapi?title=" + (E $qt) + "&artist=" + (E $artist)) 8000
    $top = $null; if ($j) { try { $top = @(($j | ConvertFrom-Json) | ForEach-Object { $_ })[0] } catch {} }
    if ($top) {
      $nt = Norm (Clean $top.title); $xa = Norm $top.artist
      if ($nt -and $wt -and ($nt -eq $wt -or ($wt.Length -ge 4 -and $nt.Length -ge 4 -and ($nt.Contains($wt) -or $wt.Contains($nt)))) -and $xa -and $wa -and ($xa.Contains($wa) -or $wa.Contains($xa))) {
        $l = Web-Get ("https://api.lrc.cx/lyrics?title=" + (E $qt) + "&artist=" + (E $artist)) 8000
        if ($l) {
          $l = ($l -replace '\[!text\]', '').Trim()
          if (@([regex]::Matches($l, '(?m)^\[(\d+):(\d+(?:\.\d+)?)\]\s*\S')).Count -ge 5) { $ls = $l; $lp = '' }
          else { $ls = ''; $lp = (@($l -split "`n" | Where-Object { $_ -notmatch '^\s*\[[a-z]+:' }) -join "`n").Trim() }
          if ($ls -or $lp.Length -ge 40) { [void]$items.Add(@{ id = 'lrccx'; ar = "$($top.artist)"; ti = "$($top.title)"; al = "$($top.album)"; dur = 0.0; s = $ls; p = $lp; src = 'lrc.cx' }) }
        }
      }
    }
    # waktu baris pertama yang berisi teks, untuk membedakan versi yang mirip
    foreach ($it in $items) {
      $it.f = -1.0
      $m = [regex]::Match($it.s, '(?m)^\[(\d+):(\d+(?:\.\d+)?)\]\s*\S')
      if ($m.Success) { $it.f = [int]$m.Groups[1].Value * 60 + [double]::Parse($m.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture) }
    }
    $sorted = @($items | Sort-Object @{ e = { if ($_.dur -gt 0 -and $dur -gt 0) { [Math]::Abs($_.dur - $dur) } else { 9999 } } }, @{ e = { if ($_.s) { 0 } else { 1 } } } | Select-Object -First 12)
    # sumber lain untuk lagu yang sama persis (Better Lyrics, Unison, BiniLyrics, QQ Music, KuGou) ditaruh di atas
    $browser = $true; $raw = Aeri-Raw; $vid = Aeri-Id $raw
    if (-not $vid) {
      $body = @{ context = @{ client = @{ clientName = 'WEB_REMIX'; clientVersion = '1.20261201.01.00'; hl = 'en'; gl = 'ID' } }; query = ((Clean $title) + ' ' + $artist); params = 'EgWKAQIIAWoKEAoQCRADEAQQBQ==' } | ConvertTo-Json -Compress -Depth 5
      $vid = Find-Id (Web-PostJson 'https://music.youtube.com/youtubei/v1/search?prettyPrint=false' $body 12000)
    }
    $first = @(); if ($vid) {
      foreach ($c in @(Get-Cands $vid | Sort-Object { $_.rank })) {
        $h = HashText $(if ($c.synced) { "$($c.synced)" } else { "$($c.plain)" }); if ($seen.ContainsKey($h)) { continue }; $seen[$h] = 1
        $it = @{ id = $c.key; ar = "$artist"; ti = "$title"; al = ''; dur = 0.0; s = "$($c.synced)"; p = "$($c.plain)"; src = (Prov-Name $c.key); w = (Has-Words "$($c.synced)"); r = "$($c.roman)"; cr = $c.credit; f = -1.0 }
        $m = [regex]::Match($it.s, '(?m)^\[(\d+):(\d+(?:\.\d+)?)\]\s*\S'); if ($m.Success) { $it.f = [int]$m.Groups[1].Value * 60 + [double]::Parse($m.Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture) }
        $first += $it
      }
    }
    return (@{ items = @($first + $sorted) } | ConvertTo-Json -Compress -Depth 5)
  }

  # lyraeri = semua sumber; akhiran b = YouTube di browser (video boleh punya pembuka), y = judul/artis belum pasti
  $yt = $mode -eq 'lyryt' -or $mode -eq 'lyraeriby'
  $browser = $mode -like 'lyraerib*' -or $mode -eq 'lyryt'
  $aeri = $mode -like 'lyraeri*'
  $keep = $null; $ax = $false; $videoId = ''; $raw = ''; $neg = $false
  # lyraerin = menyiapkan lirik lagu berikutnya selagi lagu sekarang masih diputar. Durasinya harus diketahui, supaya
  # yang disimpan pasti untuk rekaman yang benar; simpanan yang sudah ada tidak pernah diganti dari sini.
  $ahead = $mode -eq 'lyraerin'
  if ($ahead) {
    $dur = 0.0
    if ($inAeri) {
      $raw = Aeri-Raw; $ss = Aeri-Session $raw; $ix = [int]$ss.index; $qq = @($ss.queue)
      if ($ix -lt 0 -or $ix + 1 -ge $qq.Count -or (Norm $qq[$ix].title) -ne (Norm $title)) { return 'antrean belum terbaca' }
      $nq = $qq[$ix + 1]; $title = "$($nq.title)"; $artist = (@($nq.artists | ForEach-Object { $_.name }) -join ', '); $album = "$($nq.album.name)"; $dur = [double]$nq.duration; $videoId = "$($nq.id)"
    }
    if (-not $title -or -not $artist) { return 'antrean belum terbaca' }
  } elseif ($inAeri) {
    # saat lagu berganti, Aeri masih melaporkan durasi lagu sebelumnya; durasi di antreannya selalu milik lagu ini
    $raw = Aeri-Raw; $videoId = Aeri-Id $raw
    if ($videoId) { $nq = @((Aeri-Session $raw).queue | Where-Object { "$($_.id)" -eq $videoId })[0]; if ([double]$nq.duration -gt 0 -and [Math]::Abs([double]$nq.duration - $dur) -gt 5) { $dur = [double]$nq.duration } }
  }
  $file = Join-Path $CacheDir ((HashText ("$artist|$title" + $(if ($aeri) { '|aeri-v7' } else { '' }))) + '.json')
  # versi yang dipilih sendiri di menu Sinkron didahulukan, sampai lirik dicari ulang
  $pin = Join-Path $CacheDir ((HashText "$artist|$title") + '.json')
  if ($aeri -and (Test-Path $pin)) {
    try { $pj = [IO.File]::ReadAllText($pin, [Text.Encoding]::UTF8); if ((ConvertFrom-Json $pj).manual) { if ($fresh) { Remove-Item $pin -ErrorAction SilentlyContinue } else { return $pj } } } catch {}
  }
  if ($fresh) { Remove-Item $file -ErrorAction SilentlyContinue }
  if (Test-Path $file) {
    # simpanan dari versi lain lagu ini (durasinya beda) tidak dipakai
    $old = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
    $ask = 0.0; try { $ask = [double](ConvertFrom-Json $old).ask } catch {}
    $nj = $null; try { $nj = ConvertFrom-Json $old } catch {}
    if ($nj -and $nj.nf) {
      # sudah dicari dan memang tidak ada di semua sumber: tidak dicari lagi selama sehari
      $neg = ([DateTime]::UtcNow - [DateTime]::new([long]$nj.nf, 'Utc')).TotalHours -lt 24 -and [Math]::Abs($ask - $dur) -le 2 -and "$($nj.pref)" -eq "$pref" -and ("$($nj.m)" -eq $mode -or ($ahead -and $nj.m -eq 'lyraeri'))
      if ($neg -and ($browser -or $ahead)) { return $old }
      $ask = -1.0
    } elseif ($ahead) { return 'sudah tersimpan' }
    if ($ask -ge 0 -and ($ask -eq 0 -or $dur -le 0 -or [Math]::Abs($ask - $dur) -le 5)) {
      # Aeri: simpanan yang dibuat sebelum Aeri punya liriknya dicocokkan dulu dengan simpanan Aeri
      # (akhiran k = lagu ini sudah disinkronkan sendiri, liriknya jangan diganti)
      $oj = $null; try { $oj = ConvertFrom-Json $old } catch {}
      if (-not $aeri -or -not $oj -or $mode -eq 'lyraerik') { return $old }
      # sumber lirik utama di Pengaturan sudah diganti: cari lagi
      $same = "$($oj.pref)" -eq "$pref"
      if ($same) { if ($browser) { return $old }; $keep = $oj }
    }
  }
  $res = $null
  if ($aeri) {
    # Reuse Aeri's own lyrics cache so both apps show the same provider result.
    if (-not $raw) { $raw = Aeri-Raw }
    if ($ahead -and $dur -le 0) {
      # Apple Music: antreannya tidak memuat durasi, jadi diambil dari iTunes (lagu dan albumnya harus sama)
      $cc = 'US'; try { $cc = [Globalization.RegionInfo]::CurrentRegion.TwoLetterISORegionName } catch {}
      $ij = Web-Get ("https://itunes.apple.com/search?entity=song&limit=25&country=$cc&term=" + (E "$artist $(Clean $title)")) 8000
      if ($ij) { try { foreach ($x in (ConvertFrom-Json $ij).results) { $xa = Norm $x.artistName; $wa = Norm $artist; if ((Norm $x.trackName) -eq (Norm $title) -and $xa -and ($xa.Contains($wa) -or $wa.Contains($xa)) -and (Norm $x.collectionName) -eq (Norm $album)) { $dur = [double]$x.trackTimeMillis / 1000; break } } } catch {} }
      if ($dur -le 0) { return 'durasinya tidak diketahui' }
    }
    if (-not $videoId -and -not $ahead) { $videoId = Aeri-Id $raw }
    if ($videoId -and -not $ahead) {
      $lyricCache = Join-Path $env:APPDATA 'ytm-rs\data\lyrics_cache'
      if (-not (Test-Path -LiteralPath $lyricCache)) { $lyricCache = Join-Path $env:APPDATA 'aeri\data\lyrics_cache' }
      $cacheFiles = @()
      for ($try = 0; $try -lt 7 -and -not $cacheFiles.Count; $try++) {
        if (Test-Path -LiteralPath $lyricCache) { $cacheFiles = @(Get-ChildItem -LiteralPath $lyricCache -Filter ($videoId + '-*.json.gz') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending) }
        if (-not $cacheFiles.Count) { if ($keep -or $neg -or -not $inAeri) { break }; if ($try -eq 0) { Pre-Main $videoId }; Start-Sleep -Milliseconds 500 }
      }
      $ax = $cacheFiles.Count -gt 0
      foreach ($cacheFile in $cacheFiles) {
        $fs = $null; $gz = $null; $sr = $null
        try {
          $fs = [IO.File]::OpenRead($cacheFile.FullName)
          $gz = New-Object IO.Compression.GzipStream($fs, [IO.Compression.CompressionMode]::Decompress)
          $sr = New-Object IO.StreamReader($gz, [Text.Encoding]::UTF8)
          $cacheData = ConvertFrom-Json $sr.ReadToEnd()
          $sources = @($cacheData.set.sources)
          if (-not $sources.Count) { break }
          $have = @{}; foreach ($s in $sources) { if ($s -and @($s.lines | Where-Object { -not $_.instrumental -and "$($_.text)".Trim() }).Count) { $have["$($provKey["$($s.provider)"])"] = $s } }
          $chosen = $null; $pin = Aeri-Pin $raw $videoId
          foreach ($k in (Src-Order $raw $videoId)) {
            if (-not $have.ContainsKey($k)) { continue }
            # sumber utama dari Pengaturan tetap diperiksa waktunya; tanpa itu hasilnya persis seperti di Aeri
            if ($pref -and $k -like "$pref-*" -and $k -ne $pin -and $k -notin 'bLyrics-richsynced', 'unison-richsynced', 'bLyrics-synced', 'lrclib-synced' -and $have.ContainsKey('lrclib-synced')) {
              $g = Lrc-Gap (Src-Lrc $have[$k]).s (Src-Lrc $have['lrclib-synced']).s; if ($null -ne $g -and $g -gt 1.5) { continue }
            }
            $chosen = $have[$k]; break
          }
          if (-not $chosen) { $chosen = $sources | Where-Object { $_.lines.Count -gt 0 } | Select-Object -First 1 }
          if (-not $chosen) { continue }
          $cv = Src-Lrc $chosen
          if ($cv.s.Length -ge 40 -or $cv.p.Length -ge 40) {
            $cr = $null; if ("$($chosen.provider)" -like 'Unison*') { $sb = @($chosen.unison.submitter); $cr = @{ videoId = $(if ($chosen.unison.video_id) { "$($chosen.unison.video_id)" } else { $videoId }); name = "$($sb[0])"; key = $(if ($sb.Count -gt 1) { "$($sb[1])" } else { '' }) } }
            $res = [pscustomobject]@{ roman = $cv.r; syncedLyrics = $cv.s; plainLyrics = $cv.p; instrumental = $false; duration = [double]$dur; artistName = $artist; trackName = $title; src = (Prov-Name $provKey["$($chosen.provider)"]); credit = $cr }
            break
          }
        } catch {} finally {
          if ($sr) { $sr.Dispose() } elseif ($gz) { $gz.Dispose() } elseif ($fs) { $fs.Dispose() }
        }
      }
    }
    # Aeri belum punya (atau hanya punya teks tanpa waktu): simpanan lama tetap dipakai
    if ($keep -and (-not $res -or ($keep.synced -and -not $res.syncedLyrics))) {
      $keep | Add-Member -NotePropertyName ax -NotePropertyValue $ax -Force
      $keep | Add-Member -NotePropertyName sig -NotePropertyValue ((Aeri-Pin $raw $videoId) + ';' + (Aeri-Order $raw)) -Force
      if ($videoId) { $keep | Add-Member -NotePropertyName vid -NotePropertyValue $videoId -Force }
      $out = $keep | ConvertTo-Json -Compress
      if ($ax) { [IO.File]::WriteAllText($file, $out, [Text.Encoding]::UTF8) }
      return $out
    }
    if ($neg -and -not $res) { return (@{ found = $false; vid = $videoId; ax = $ax; sig = ((Aeri-Pin $raw $videoId) + ';' + (Aeri-Order $raw)) } | ConvertTo-Json -Compress) }
    if (-not $res) { Pre-Main $videoId }
    if (-not $videoId) {
      $body = @{ context = @{ client = @{ clientName = 'WEB_REMIX'; clientVersion = '1.20261201.01.00'; hl = 'en'; gl = 'ID' } }; query = ((Clean $title) + ' ' + $artist); params = 'EgWKAQIIAWoKEAoQCRADEAQQBQ==' } | ConvertTo-Json -Compress -Depth 5
      $videoId = Find-Id (Web-PostJson 'https://music.youtube.com/youtubei/v1/search?prettyPrint=false' $body 12000)
    }
    if (-not $res -and $videoId) {
      $candidates = @(Get-Cands $videoId)
      if ($candidates.Count) { $pick = Pick-Cand $candidates; $res = [pscustomobject]@{ roman = "$($pick.roman)"; syncedLyrics = $pick.synced; plainLyrics = $pick.plain; instrumental = $false; duration = [double]$dur; artistName = $artist; trackName = $title; src = (Prov-Name $pick.key); credit = $pick.credit }
        $vx = Video-Lrc "$($pick.synced)"; if ($vx) { $res = [pscustomobject]@{ roman = ''; syncedLyrics = "$($vx.syncedLyrics)"; plainLyrics = ''; instrumental = $false; duration = [double]$vx.duration; artistName = $artist; trackName = $title; src = 'LRCLIB'; credit = $null } }
      }
    }
    if (-not $res -or -not $res.syncedLyrics) { Pre-More }
    if (-not $res -and $videoId -and "$(Web-Get (Url-Get))" -notmatch '"syncedLyrics"\s*:\s*"') {
      $ytPlain = Ytm-OwnLyrics $videoId
      if ($ytPlain -and $ytPlain.Length -ge 40) { $res = [pscustomobject]@{ syncedLyrics = ''; plainLyrics = $ytPlain; instrumental = $false; duration = [double]$dur; artistName = $artist; trackName = $title; src = 'YouTube Music' } }
    }
  }
  if (-not $aeri -or -not $res -or -not $res.syncedLyrics) {
  $j = Web-Get (Url-Get)
  if ($j) { $gx = $j | ConvertFrom-Json; if (-not $res -or $gx.syncedLyrics) { $res = $gx } }
  if (-not $res -or (-not $res.syncedLyrics -and -not $res.instrumental)) {
    # selisih durasi yang masih dianggap rekaman yang sama; video di browser boleh lebih panjang karena pembuka/penutup
    $over = $(if ($browser) { 30 } else { 5 }); $far = $null; $fs = 1e9
    foreach ($q in @(@($title, $artist), @((Clean $title), $artist), @((Clean $title), ''))) {
      $u = "https://lrclib.net/api/search?track_name=" + (E $q[0])
      if ($q[1]) { $u += "&artist_name=" + (E $q[1]) }
      $j = Web-Get $u
      if (-not $j) { continue }
      $best = $null; $bs = 1e9; $wt = Norm (Clean $title); $na = Norm $artist
      foreach ($x in (($j | ConvertFrom-Json) | ForEach-Object { $_ })) {
        if (-not $x.syncedLyrics -and -not $x.plainLyrics) { continue }
        $xa = Norm $x.artistName; $nt = Norm (Clean $x.trackName)
        if ($na -and -not ($xa -and ($xa.Contains($na) -or $na.Contains($xa)))) { continue }
        if ($wt -and -not ($nt -and ($nt.Contains($wt) -or $wt.Contains($nt)))) { continue }
        $df = $(if ($dur -gt 0 -and [double]$x.duration -gt 0) { $dur - [double]$x.duration } else { 0 })
        $sc = [Math]::Abs($df) + $(if ($nt -eq $wt) { 0 } else { 5 })
        if ($x.syncedLyrics -and $df -ge -5 -and $df -le $over) { if ($sc -lt $bs) { $best = $x; $bs = $sc } }
        elseif ([Math]::Abs($df) -le 45 -and $sc -lt $fs) { $far = $x; $fs = $sc }
      }
      if ($best) { $res = $best; break }
    }
    # hanya ada versi lain: kata-katanya tetap berguna, tapi waktunya tidak dipakai
    if (-not $res -and $far) {
      $pt = "$($far.plainLyrics)"; if (-not $pt.Trim()) { $pt = [regex]::Replace("$($far.syncedLyrics)", '(?m)^(\s*\[[^\]]*\])+[ \t]*', '') }
      $res = [pscustomobject]@{ syncedLyrics = ''; plainLyrics = $pt; instrumental = $false; duration = [double]$far.duration; artistName = "$($far.artistName)"; trackName = "$($far.trackName)"; src = 'LRCLIB' }
    }
  }
  if ($aeri -and $res -and $res.syncedLyrics -and -not $lib.all.Count) {
    $lib.all = @($res); $vx = Video-Lrc "$($res.syncedLyrics)"; if ($vx) { $res = $vx }
  }
  # YouTube: nama channel belum tentu nama artis, dan judul video kadang hanya judul lagu atau "Judul - Artis".
  # Dicoba judul dan artis ditukar, lalu judul saja yang durasinya cocok dengan durasi video.
  if ($yt -and (-not $res -or -not $res.syncedLyrics)) {
    function Pick-Lrc($items, $wt, $wa, [double]$under, [double]$over) {
      $w = Norm (Clean $wt); $best = $null; $bs = 1e9
      if (-not $w) { return $null }
      foreach ($x in $items) {
        if (-not $x -or (-not $x.syncedLyrics -and -not $x.plainLyrics)) { continue }
        $nt = Norm (Clean $x.trackName)
        # tanpa artis judulnya harus sama persis; dengan artis boleh sebagian (misalnya judul ganda "A/B")
        if (-not $nt -or -not ($nt -eq $w -or ($wa -and $w.Length -ge 4 -and $nt.Length -ge 4 -and ($nt.Contains($w) -or $w.Contains($nt))))) { continue }
        if ($wa) { $xa = Norm $x.artistName; $na = Norm $wa; if (-not ($xa -and $na -and ($xa.Contains($na) -or $na.Contains($xa)))) { continue } }
        # video boleh sedikit lebih panjang dari lagunya (pembuka, penutup), tidak boleh jauh lebih pendek
        $df = $(if ($dur -gt 0) { $dur - [double]$x.duration } else { 0 })
        if ($df -gt $over -or $df -lt -$under) { continue }
        $sc = [Math]::Abs($df) + $(if ($x.syncedLyrics) { 0 } else { 30 }) + $(if ($nt -eq $w) { 0 } else { 5 })
        if ($sc -lt $bs) { $best = $x; $bs = $sc }
      }
      $best
    }
    $cands = @()
    $j = Web-Get ("https://lrclib.net/api/search?track_name=" + (E (Clean $artist)) + "&artist_name=" + (E $title))
    if ($j) { try { $x = Pick-Lrc @(($j | ConvertFrom-Json) | ForEach-Object { $_ }) $artist $title 20 30; if ($x) { $cands += $x } } catch {} }
    if ($dur -gt 0) {
      $j = Web-Get ("https://lrclib.net/api/search?q=" + (E (Clean $title)))
      if ($j) { try { $x = Pick-Lrc @(($j | ConvertFrom-Json) | ForEach-Object { $_ }) $title '' 3 12; if ($x) { $cands += $x } } catch {} }
    }
    foreach ($x in $cands) { if (-not $res -or ($x.syncedLyrics -and -not $res.syncedLyrics)) { $res = $x } }
  }
  # sumber kedua: lrc.cx, untuk lagu yang tidak ada (atau tidak berwaktu) di LRCLIB.
  # lrc.cx selalu mengirim lirik lagu yang paling mirip, juga kalau lagunya tidak ada, jadi hasil teratasnya
  # dicek dulu: judul dan artisnya harus cocok dengan lagu yang diputar.
  if (-not $res -or (-not $res.syncedLyrics -and -not $res.instrumental)) {
    $pairs = @(, @($title, $artist))
    if ($yt) { $pairs += , @($artist, $title) }
    foreach ($q in $pairs) {
      $qt = Clean $q[0]; $qa = "$($q[1])"
      if (-not (Norm $qt) -or -not (Norm $qa)) { continue }
      $j = Web-Get ("https://api.lrc.cx/jsonapi?title=" + (E $qt) + "&artist=" + (E $qa)) 8000
      if (-not $j) { continue }
      try { $top = @(($j | ConvertFrom-Json) | ForEach-Object { $_ })[0] } catch { continue }
      if (-not $top) { continue }
      $wt = Norm $qt; $nt = Norm (Clean $top.title); $wa = Norm $qa; $xa = Norm $top.artist
      $okT = $nt -and ($nt -eq $wt -or ($wt.Length -ge 4 -and $nt.Length -ge 4 -and ($nt.Contains($wt) -or $wt.Contains($nt))))
      $okA = $xa -and ($xa.Contains($wa) -or $wa.Contains($xa))
      if (-not ($okT -and $okA)) { continue }
      $l = Web-Get ("https://api.lrc.cx/lyrics?title=" + (E $qt) + "&artist=" + (E $qa)) 8000
      if (-not $l) { continue }
      $l = ($l -replace '\[!text\]', '').Trim()
      $tl = @([regex]::Matches($l, '(?m)^\[(\d+):(\d+(?:\.\d+)?)\]\s*\S'))
      $syn = ''; $pl = ''
      if ($tl.Count -ge 5) {
        # lirik berwaktu yang jauh lebih panjang dari lagunya berarti versi lain
        $last = [double]$tl[$tl.Count - 1].Groups[1].Value * 60 + [double]::Parse($tl[$tl.Count - 1].Groups[2].Value, [Globalization.CultureInfo]::InvariantCulture)
        if ($dur -gt 0 -and $last -gt $dur + 3) { continue }
        $syn = $l
      } else {
        $pl = (@($l -split "`n" | Where-Object { $_ -notmatch '^\s*\[[a-z]+:' }) -join "`n").Trim()
        if ($pl.Length -lt 40) { continue }
      }
      if ($syn -or -not $res) {
        $res = [pscustomobject]@{ syncedLyrics = $syn; plainLyrics = $pl; instrumental = $false; duration = 0; artistName = "$($top.artist)"; trackName = "$($top.title)"; src = 'lrc.cx' }
      }
      break
    }
  }
  }
  if (-not $res -or (-not $res.syncedLyrics -and -not $res.plainLyrics -and -not $res.instrumental)) {
    # diingat hanya kalau semua layanan menjawab; internet putus atau server mati tidak dianggap "tidak ada"
    if ($aeri -and $dur -gt 0 -and -not $net.bad) {
      $nf = @{ found = $false; nf = [DateTime]::UtcNow.Ticks; ask = [double]$dur; pref = "$pref"; m = $(if ($ahead) { 'lyraeri' } else { "$mode" }); vid = $videoId; ax = $ax; sig = ((Aeri-Pin $raw $videoId) + ';' + (Aeri-Order $raw)) }
      [IO.File]::WriteAllText($file, ($nf | ConvertTo-Json -Compress), [Text.Encoding]::UTF8)
    }
    return (@{ found = $false; vid = $videoId; ax = $ax; sig = $(if ($aeri) { (Aeri-Pin $raw $videoId) + ';' + (Aeri-Order $raw) } else { '' }) } | ConvertTo-Json -Compress)
  }
  $out = @{ found = $true; vid = $videoId; ax = $ax; pref = "$pref"; sig = $(if ($aeri) { (Aeri-Pin $raw $videoId) + ';' + (Aeri-Order $raw) } else { '' }); roman = "$($res.roman)"; synced = "$($res.syncedLyrics)"; plain = "$($res.plainLyrics)"; instrumental = [bool]$res.instrumental; source = $(if ($res.src) { "$($res.src)" } else { 'LRCLIB' }); credit = $res.credit; dur = [double]$res.duration; ar = "$($res.artistName)"; ti = "$($res.trackName)"; ask = [double]$dur }
  $out = $out | ConvertTo-Json -Compress
  [IO.File]::WriteAllText($file, $out, [Text.Encoding]::UTF8)
  $out
}
$script:jobs = New-Object System.Collections.ArrayList
$script:lyrSeq = 0; $script:lyrRe = 0
# lagu ini sudah disinkronkan sendiri (geseran atau tanda baris)
function Self-Synced { foreach ($q in (Off-Key), (Off-SongKey), "$($script:player):$($script:key)", $script:key) { if ($Cfg.off.ContainsKey($q) -or $Cfg.anc.ContainsKey($q)) { return $true } }; $false }
# Aeri sering baru menyimpan liriknya sesudah lagu berjalan. Begitu ada, lirik di sini disamakan (sekali per lagu).
$script:axVid = ''; $script:axKey = ''
$script:axNow = ''; $script:axSig = ''; $script:axRon = $null
# pilihan sumber untuk lagu ini dan urutan sumber di Aeri (sama bentuknya dengan sig dari pekerja)
function Aeri-Sig([string]$raw, [string]$id) {
  $m = [regex]::Match($raw, '"lyric_pins"\s*:\s*"((?:\\.|[^"\\])*)"')
  [regex]::Match($m.Groups[1].Value, '\\"' + [regex]::Escape($id) + '\\"\s*:\s*\\"([\w-]+)\\"').Groups[1].Value + ';' + [regex]::Match($raw, '"lyric_providers"\s*:\s*"([^"]*)"').Groups[1].Value
}
function Watch-AeriLyr {
  if (-not $script:axNow) { return }
  if ($script:axKey -ne $script:key -or $script:player -ne 'yt' -or $script:ytProc -ne 'aeri') { $script:axVid = ''; $script:axNow = ''; return }
  if ($script:Ed -or $script:src -eq 'Lirik saya' -or (Self-Synced)) { return }
  foreach ($d in 'ytm-rs', 'aeri') {
    $p = Join-Path $env:APPDATA "$d\data"
    if (-not (Test-Path -LiteralPath $p)) { continue }
    if ($script:axVid -and (Test-Path -LiteralPath "$p\lyrics_cache") -and [IO.Directory]::GetFiles("$p\lyrics_cache", "$($script:axVid)-*.json.gz").Length) {
      $script:axVid = ''; Log "Lirik disamakan dengan simpanan Aeri: $($script:key)"; Start-Work 'lyr' $false; return
    }
    # sumber lirik diganti di Aeri (Aeri menulis pilihannya ke app.ron)
    $ron = "$p\app.ron"; if (-not (Test-Path -LiteralPath $ron)) { continue }
    $w = [IO.File]::GetLastWriteTimeUtc($ron).Ticks
    if ($script:axRon -ne $w) {
      try { $g = Aeri-Sig ([IO.File]::ReadAllText($ron, [Text.Encoding]::UTF8)) $script:axNow } catch { return }
      $script:axRon = $w
      if ($g -ne ';' -and $g -ne $script:axSig) { $script:axSig = $g; Log "Sumber lirik di Aeri berubah, lirik diambil ulang: $($script:key)"; Start-Work 'lyr' $false }
    }
    return
  }
}
function Start-Work($mode, [bool]$fresh, $trk = $null, $tag = $null) {
  $c = $(if ($trk) { $trk } else { $script:cur })
  $ps = [PowerShell]::Create()
  $wm = $mode
  if ($mode -eq 'lyr') {
    $script:lyrSeq++
    $wm = 'lyraeri'
    if (-not $trk -and $script:player -eq 'yt' -and $script:ytProc -ne 'aeri') { $wm += $(if ($c.sure) { 'b' } else { 'by' }) }
    elseif (Self-Synced) { $wm += 'k' }
  }
  [void]$ps.AddScript($Worker.ToString()).AddArgument($wm).AddArgument($c.title).AddArgument($c.artist).AddArgument($c.album).AddArgument([double]$script:dur).AddArgument($fresh).AddArgument($CacheDir).AddArgument($ArtDir).AddArgument("$($Cfg.lyrSrc)").AddArgument([bool]($script:player -eq 'yt' -and $script:ytProc -eq 'aeri'))
  [void]$script:jobs.Add(@{ ps = $ps; h = $ps.BeginInvoke(); mode = $(if ($tag) { $tag } else { $mode }); key = $script:key; seq = $script:lyrSeq; at = $SW.ElapsedMilliseconds })
}

# pekerja latar: huruf Latin (romanisasi) untuk baris yang sumbernya tidak punya.
# Korea diubah di PC (ejaan Revised Romanization), lainnya lewat Google Translate; kalau Google
# tidak bisa dipakai, diubah di PC juga (kanji dibiarkan karena bacaannya tidak bisa ditebak).
# Masukan dan keluaran: larik JSON, urutannya sama; '' = tidak ada.
$RomWorker = {
  param([string]$json, $CacheDir)
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $src = @(ConvertFrom-Json $json | ForEach-Object { $_ }); $out = New-Object 'string[]' $src.Count
  $md5 = New-Object Security.Cryptography.MD5CryptoServiceProvider
  $file = Join-Path $CacheDir ('latin-' + [BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($json))).Replace('-', '') + '.json')
  if (Test-Path $file) { return [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8) }
  $kana = '[\u3040-\u30FF\u31F0-\u31FF\uFF66-\uFF9F]'; $han = '[\u3400-\u4DBF\u4E00-\u9FFF\uF900-\uFAFF]'; $hangul = '[\uAC00-\uD7A3]'
  $non = '[\p{L}-[\u0000-\u02FF\u1E00-\u1EFF\u2C60-\u2C7F\uA720-\uA7FF\uFF21-\uFF5A]]'
  # --- Korea ---
  $kL = 'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', 'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h'
  $kV = 'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', 'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i'
  $kT = '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', 'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', ''
  # akhiran yang pindah ke suku kata berikutnya (kalau diawali vokal): sisa|pindah
  $kM = '|', '|g', '|kk', 'k|s', '|n', 'n|j', '|n', '|d', '|r', 'l|g', 'l|m', 'l|b', 'l|s', 'l|t', 'l|p', '|r', '|m', '|b', 'p|s', '|s', '|ss', 'ng|', '|j', '|ch', '|k', '|t', '|p', '|'
  function Rom-Ko([string]$s) {
    $sb = New-Object System.Text.StringBuilder; $on = $null
    for ($i = 0; $i -lt $s.Length; $i++) {
      $n = [int]$s[$i] - 0xAC00
      if ($n -lt 0 -or $n -gt 11171) { [void]$sb.Append($s[$i]); $on = $null; continue }
      $v = [int][Math]::Floor(($n % 588) / 28); $e = $n % 28
      $o = $(if ($null -ne $on) { $on } else { $kL[[int][Math]::Floor($n / 588)] }); $on = $null
      $m = $(if ($i + 1 -lt $s.Length) { [int]$s[$i + 1] - 0xAC00 } else { -1 }); $c = $kT[$e]
      if ($e -and $m -ge 0 -and $m -le 11171) {
        $nl = [int][Math]::Floor($m / 588); $nv = [int][Math]::Floor(($m % 588) / 28)
        if ($nl -eq 11) {
          $q = $kM[$e].Split('|'); $c = $q[0]; $on = $q[1]
          if ($nv -eq 20) { if ($e -eq 7) { $on = 'j' } elseif ($e -eq 25 -or $e -eq 13) { $on = 'ch' } }
        }
        elseif ($e -in 6, 15, 27 -and $nl -in 0, 3, 12) { $on = @{ 0 = 'k'; 3 = 't'; 12 = 'ch' }[$nl] }
        elseif ($e -eq 27 -and $nl -eq 2) { $c = 'n' }
        elseif ($nl -eq 18 -and $c -in 'k', 't', 'p') { if ($e -in 22, 23) { $on = 'ch' } else { $on = $c }; $c = '' }
        elseif ($nl -in 2, 6 -and $c -in 'k', 't', 'p') { $c = @{ k = 'ng'; t = 'n'; p = 'm' }[$c] }
        elseif ($nl -eq 5 -and $c -in 'n', 'l') { $c = 'l'; $on = 'l' }
        elseif ($nl -eq 2 -and $c -eq 'l') { $on = 'l' }
        elseif ($nl -eq 5 -and $c) { if ($c -in 'k', 't', 'p') { $c = @{ k = 'ng'; t = 'n'; p = 'm' }[$c] }; $on = 'n' }
      }
      [void]$sb.Append($o).Append($kV[$v]).Append($c)
    }
    $sb.ToString()
  }
  # --- Google ---
  function Rom-Lang($ls) {
    $tb = @(@('ja', $kana), @('zh', $han), @('ru', '[\u0400-\u052F]'), @('hi', '[\u0900-\u097F]'), @('ar', '[\u0600-\u06FF\u0750-\u077F]'), @('th', '[\u0E00-\u0E7F]'), @('el', '[\u0370-\u03FF]'), @('he', '[\u0590-\u05FF]'), @('bn', '[\u0980-\u09FF]'), @('ta', '[\u0B80-\u0BFF]'), @('te', '[\u0C00-\u0C7F]'), @('ml', '[\u0D00-\u0D7F]'), @('kn', '[\u0C80-\u0CFF]'), @('gu', '[\u0A80-\u0AFF]'), @('pa', '[\u0A00-\u0A7F]'), @('si', '[\u0D80-\u0DFF]'), @('my', '[\u1000-\u109F]'), @('ka', '[\u10A0-\u10FF]'), @('km', '[\u1780-\u17FF]'), @('lo', '[\u0E80-\u0EFF]'))
    $n = @{}; foreach ($x in $ls) { foreach ($q in $tb) { if ($x -match $q[1]) { $n[$q[0]]++; break } } }
    if ($n.ja) { return 'ja' }   # baris kanji saja di lagu Jepang tetap dibaca Jepang
    if ($n.Count) { return ($n.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1).Key }
    ''
  }
  function Rom-Google([string]$lang, [string[]]$ls) {
    $sep = '0000'; while (@($ls | Where-Object { $_.Contains($sep) }).Count) { $sep += '0' }
    $body = [Text.Encoding]::UTF8.GetBytes('q=' + (($ls | ForEach-Object { [Uri]::EscapeDataString($_) }) -join "%20$sep%20"))
    foreach ($ep in 'https://translate.googleapis.com/translate_a/single?client=gtx', 'https://clients5.google.com/translate_a/single?client=dict-chrome-ex') {
      try {
        $rq = [Net.HttpWebRequest]::Create("$ep&sl=$lang&tl=$lang-Latn&dt=t&dt=rm"); $rq.Method = 'POST'; $rq.UserAgent = 'Mozilla/5.0'; $rq.Timeout = 12000; $rq.ReadWriteTimeout = 12000
        $rq.ContentType = 'application/x-www-form-urlencoded;charset=UTF-8'; $rq.ContentLength = $body.Length
        $st = $rq.GetRequestStream(); $st.Write($body, 0, $body.Length); $st.Close(); $rs = $rq.GetResponse()
        try { $js = (New-Object IO.StreamReader($rs.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() } finally { $rs.Close() }
        $v = ConvertFrom-Json $js; $full = ''
        foreach ($p in $v[0]) { if ($p.Count -gt 3 -and $p[3]) { $full += $p[3] } elseif ($p.Count -gt 2 -and $p[2]) { $full += $p[2] } }
        $r = @([regex]::Split($full, '\s*' + $sep + '\s*') | ForEach-Object { $_.Trim() })
        if ($r.Count -eq $ls.Count) { return $r }
      } catch {}
    }
    @()
  }
  # --- cadangan di PC ---
  function Rom-Pc([string]$s, [bool]$ja) {
    if ($s -match $han -and $ja) { return '' }
    if ($s -match '[\u0400-\u04FF]') {
      $cy = 'a b v g d e zh z i y k l m n o p r s t u f kh ts ch sh shch - y - e yu ya'.Split(' ')
      $sb = New-Object System.Text.StringBuilder
      foreach ($ch in $s.ToCharArray()) {
        $lo = [int][char]::ToLowerInvariant($ch); $x = $null
        if ($lo -ge 0x430 -and $lo -le 0x44F) { $x = $cy[$lo - 0x430].Replace('-', '') } elseif ($lo -eq 0x451) { $x = 'yo' } elseif ($lo -eq 0x456) { $x = 'i' } elseif ($lo -eq 0x457) { $x = 'yi' } elseif ($lo -eq 0x454) { $x = 'ye' } elseif ($lo -eq 0x491) { $x = 'g' }
        if ($null -eq $x) { [void]$sb.Append($ch) } elseif ($x -and [int]$ch -ne $lo) { [void]$sb.Append($x.Substring(0, 1).ToUpperInvariant() + $x.Substring(1)) } else { [void]$sb.Append($x) }
      }
      return $sb.ToString()
    }
    try {
      if (-not ('MlIcu' -as [type])) {
        Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class MlIcu {
          [DllImport("icu.dll", CharSet = CharSet.Unicode)] static extern IntPtr utrans_openU(string id, int n, int dir, IntPtr rules, int rn, IntPtr pe, out int err);
          [DllImport("icu.dll", CharSet = CharSet.Unicode)] static extern void utrans_transUChars(IntPtr t, [In, Out] char[] text, ref int len, int cap, int start, ref int limit, out int err);
          [DllImport("icu.dll")] static extern void utrans_close(IntPtr t);
          public static string Latin(string s) { int e = 0; IntPtr t = utrans_openU("Any-Latin", -1, 0, IntPtr.Zero, 0, IntPtr.Zero, out e); if (e > 0 || t == IntPtr.Zero) return "";
            try { char[] b = new char[s.Length * 8 + 64]; s.CopyTo(0, b, 0, s.Length); int n = s.Length, l = s.Length; e = 0; utrans_transUChars(t, b, ref n, b.Length, 0, ref l, out e); return e > 0 ? "" : new string(b, 0, n); } finally { utrans_close(t); } } }'
      }
      [MlIcu]::Latin($s)
    } catch { '' }
  }
  $need = @(); $full = $true
  for ($i = 0; $i -lt $src.Count; $i++) {
    $x = "$($src[$i])"
    if ($x -match $hangul) { $x = Rom-Ko $x; if ($x -notmatch $non) { $out[$i] = $x; continue } }
    $need += $i
  }
  if ($need.Count) {
    $lang = Rom-Lang @($need | ForEach-Object { $src[$_] }); $k = 0
    while ($k -lt $need.Count) {
      # potongan kecil supaya tidak melewati batas panjang
      $part = @(); $len = 0
      while ($k -lt $need.Count -and ($part.Count -eq 0 -or $len + $src[$need[$k]].Length -lt 1500)) { $part += $need[$k]; $len += $src[$need[$k]].Length + 6; $k++ }
      $r = @(if ($lang) { Rom-Google $lang @($part | ForEach-Object { "$($src[$_])" }) })
      if ($r.Count -ne $part.Count) { $full = $false }
      for ($q = 0; $q -lt $part.Count; $q++) {
        $y = $(if ($r.Count -eq $part.Count) { "$($r[$q])" } else { '' })
        if (-not $y -or $y -match $non) { $y = Rom-Pc $(if ($src[$part[$q]] -match $hangul) { Rom-Ko $src[$part[$q]] } else { "$($src[$part[$q]])" }) ($lang -eq 'ja') }
        $out[$part[$q]] = $y
      }
    }
  }
  $res = ConvertTo-Json @($out | ForEach-Object { "$_" }) -Compress
  # hasil cadangan tidak disimpan, supaya lain kali Google dicoba lagi
  if ($full) { try { [IO.File]::WriteAllText($file, $res, [Text.Encoding]::UTF8) } catch {} }
  $res
}
# pekerja latar: posisi ikon-ikon taskbar (UI Automation) untuk mencari ruang kosong
# Hasilnya: taskbar utama dulu, lalu (kalau $two) taskbar monitor kedua; dipisah tanda #
$GapWorker = {
  param($two)
  Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
  $A = [Windows.Automation.AutomationElement]
  $bc = New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
  $out = @()
  foreach ($cls in @('Shell_TrayWnd') + $(if ($two) { 'Shell_SecondaryTrayWnd' } else { @() })) {
    $bars = @($A::RootElement.FindAll([Windows.Automation.TreeScope]::Children, (New-Object Windows.Automation.PropertyCondition($A::ClassNameProperty, $cls))) | Sort-Object { $_.Current.BoundingRectangle.Left })
    if (-not $bars.Count) { if ($cls -eq 'Shell_TrayWnd') { return '' } else { continue } }
    $tb = $bars[0]
    $r = $tb.Current.BoundingRectangle
    $occ = New-Object System.Collections.Generic.List[string]
    foreach ($e in $tb.FindAll([Windows.Automation.TreeScope]::Descendants, $bc)) {
      $b = $e.Current.BoundingRectangle
      if ($b.Width -gt 0 -and $b.Width -lt ($r.Width / 2)) { $occ.Add(('{0},{1}' -f [int]$b.Left, [int]$b.Right)) }
    }
    $tn = $tb.FindFirst([Windows.Automation.TreeScope]::Descendants, (New-Object Windows.Automation.PropertyCondition($A::ClassNameProperty, 'TrayNotifyWnd')))
    if ($tn) { $b = $tn.Current.BoundingRectangle; if ($b.Width -gt 0) { $occ.Add(('{0},{1}' -f [int]$b.Left, [int]$b.Right)) } }
    $out += ('{0},{1},{2},{3}|{4}' -f [int]$r.Left, [int]$r.Top, [int]$r.Right, [int]$r.Bottom, ($occ -join ';'))
  }
  $out -join '#'
}
$GapRs = [runspacefactory]::CreateRunspace(); $GapRs.Open()

# lagu berikutnya: dibaca dari panel antrean Apple Music (tab Playing Next) lewat UI Automation.
# Panel antrean dibuka sebentar kalau tertutup lalu dikembalikan seperti semula.
$NextWorker = {
  param($auto, $aeri, $currentTitle, $currentArtist)
  Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
  $A = [Windows.Automation.AutomationElement]; $T = [Windows.Automation.TreeScope]
  $TP = [Windows.Automation.TogglePattern]::Pattern
  function Get-Tog($el) { try { "$($el.GetCurrentPattern($TP).Current.ToggleState)" } catch { '' } }
  function Switch-Tog($el) { try { $el.GetCurrentPattern($TP).Toggle(); $true } catch { $false } }
  function Find-Id($root, $id) { $root.FindFirst($T::Descendants, (New-Object Windows.Automation.PropertyCondition($A::AutomationIdProperty, $id))) }
  if ($aeri) {
    function Queue-Norm([string]$v) { ("$v".ToLowerInvariant() -replace '[^\p{L}\p{N}]', '') }
    foreach ($proc in @(Get-Process -Name 'ytm-rs','aeri' -ErrorAction SilentlyContinue)) {
      try { $w = $A::RootElement.FindFirst($T::Children, (New-Object Windows.Automation.PropertyCondition($A::ProcessIdProperty, $proc.Id))) } catch { $w = $null }
      if (-not $w) { continue }
      try { $head = $w.FindFirst($T::Descendants, (New-Object Windows.Automation.PropertyCondition($A::NameProperty, 'Up next'))) } catch { $head = $null }
      if (-not $head) { continue }
      $pane = [Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($head)
      while ($pane -and $pane.Current.ControlType -ne [Windows.Automation.ControlType]::Pane) { $pane = [Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($pane) }
      if (-not $pane) { continue }
      try { $buttons = $pane.FindAll($T::Descendants, (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::Button))) } catch { continue }
      $row = New-Object System.Collections.ArrayList
      foreach ($b in $buttons) {
        try { $nm = "$($b.Current.Name)".Trim() } catch { continue }
        if ($nm -eq 'Like song' -or $nm -eq 'Song options') {
          if ($row.Count) {
            $title = "$($row[0])"; $artists = @($row | Select-Object -Skip 1); $titleKey = Queue-Norm $title; $currentKey = Queue-Norm $currentTitle
            $sameTitle = $currentKey -and ($titleKey -eq $currentKey -or ($titleKey.Length -ge 4 -and $currentKey.Length -ge 4 -and ($titleKey.Contains($currentKey) -or $currentKey.Contains($titleKey))))
            $artistText = $artists -join ' '; $artistKey = Queue-Norm $artistText; $currentArtistKey = Queue-Norm $currentArtist
            $sameArtist = -not $currentArtistKey -or -not $artistKey -or $artistKey.Contains($currentArtistKey) -or $currentArtistKey.Contains($artistKey)
            if (-not ($sameTitle -and $sameArtist)) { return (@{ title = $title; artist = $artistText; album = '' } | ConvertTo-Json -Compress) }
            $row.Clear()
          }
          continue
        }
        if ($nm -and $nm -notin @('Close queue','Clear queue','Save queue to a playlist','Select')) { [void]$row.Add($nm) }
      }
    }
    return 'none'
  }
  function Read-Queue($w, [bool]$switchTab) {
    foreach ($p in $w.FindAll($T::Descendants, (New-Object Windows.Automation.PropertyCondition($A::AutomationIdProperty, 'PaneRoot')))) {
      $btn = $null
      foreach ($nm in 'Playing Next', 'Berikutnya', 'Diputar Berikutnya') {
        $btn = $p.FindFirst($T::Children, (New-Object Windows.Automation.PropertyCondition($A::NameProperty, $nm))); if ($btn) { break }
      }
      if (-not $btn) { continue }
      $back = $null
      if ((Get-Tog $btn) -eq 'Off') {
        if (-not $switchTab) { return 'none' }
        # tab lain (Riwayat) yang sedang aktif dicatat supaya bisa dikembalikan
        foreach ($c in $p.FindAll($T::Children, [Windows.Automation.Condition]::TrueCondition)) { if ((Get-Tog $c) -eq 'On') { $back = $c; break } }
        if (-not (Switch-Tog $btn)) { return 'none' }
        Start-Sleep -Milliseconds 400
      }
      try {
        $it = $null
        for ($k = 0; $k -lt 8 -and -not $it; $k++) {
          $it = $p.FindFirst($T::Descendants, (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::ListItem)))
          if (-not $it) { Start-Sleep -Milliseconds 150 }
        }
        if (-not $it) { return 'none' }
        $tx = @($it.FindAll($T::Descendants, (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::Text))) | ForEach-Object { $_.Current.Name })
        if ($tx.Count -lt 2 -or -not $tx[0]) { return 'none' }
        $sub = "$($tx[1])"; $d = ' ' + [char]0x2014 + ' '; $i = $sub.IndexOf($d)
        $artist = $sub; $album = ''
        if ($i -gt 0) { $artist = $sub.Substring(0, $i); $album = $sub.Substring($i + $d.Length) }
        return (@{ title = "$($tx[0])"; artist = $artist; album = $album } | ConvertTo-Json -Compress)
      } finally { if ($back) { [void](Switch-Tog $back) } }
    }
    $null
  }
  foreach ($am in @(Get-Process -Name AppleMusic -ErrorAction SilentlyContinue)) {
    $w = $A::RootElement.FindFirst($T::Children, (New-Object Windows.Automation.PropertyCondition($A::ProcessIdProperty, $am.Id)))
    if (-not $w) { continue }
    $qb = $null; $lyrOn = $false; $opened = $false
    if ($auto) {
      $qb = Find-Id $w 'PlayQueueToggleButton'
      $lb = Find-Id $w 'LyricsToggleButton'
      if ($lb) { $lyrOn = (Get-Tog $lb) -eq 'On' }
      if ($qb -and (Get-Tog $qb) -eq 'Off') { $opened = Switch-Tog $qb }
    }
    try {
      $r = $null
      for ($k = 0; $k -lt $(if ($opened) { 10 } else { 1 }); $k++) {
        $r = Read-Queue $w ([bool]$auto)
        if ($r) { break }
        Start-Sleep -Milliseconds 150
      }
      if ($r) { return $r }
    } finally {
      # kembalikan tampilan Apple Music: tutup panel antrean, nyalakan lagi panel lirik kalau tadi terbuka
      if ($opened) {
        $qb = Find-Id $w 'PlayQueueToggleButton'
        if ($qb -and (Get-Tog $qb) -eq 'On') { [void](Switch-Tog $qb) }
        if ($lyrOn) { $lb = Find-Id $w 'LyricsToggleButton'; if ($lb -and (Get-Tog $lb) -eq 'Off') { [void](Switch-Tog $lb) } }
      }
    }
  }
  'none'
}
$script:NextRs = [runspacefactory]::CreateRunspace(); $script:NextRs.Open()
$script:nextJob = $null
function Start-Next {
  if ($script:nextJob) {
    # pembacaan sebelumnya macet (misalnya Apple Music ditutup saat membaca): buang dan mulai runspace baru
    if ($SW.ElapsedMilliseconds - $script:nextJob.at -lt 8000) { return }
    Log 'Antrean: pembacaan sebelumnya macet, diulang'
    try { $script:nextJob.ps.Stop() } catch {}
    try { $script:nextJob.ps.Dispose() } catch {}
    $script:nextJob = $null
    try { $script:NextRs.Dispose() } catch {}
    $script:NextRs = [runspacefactory]::CreateRunspace(); $script:NextRs.Open()
  }
  $ps = [PowerShell]::Create(); $ps.Runspace = $script:NextRs
  $aeri = $script:player -eq 'yt' -and $script:ytProc -eq 'aeri'
  [void]$ps.AddScript($NextWorker.ToString()).AddArgument($true).AddArgument($aeri).AddArgument("$($script:cur.title)").AddArgument("$($script:cur.artist)")
  $script:nextJob = @{ ps = $ps; h = $ps.BeginInvoke(); key = $script:key; at = $SW.ElapsedMilliseconds }
}
$script:gapJob = $null
function Start-Gap {
  if ($script:gapJob) { return }
  $ps = [PowerShell]::Create(); $ps.Runspace = $GapRs
  [void]$ps.AddScript($GapWorker.ToString()).AddArgument([bool]((Task-Mon) -ne 'p'))
  $script:gapJob = @{ ps = $ps; h = $ps.BeginInvoke() }
}

# Saat video baru dimulai, browser sering memberi logonya sendiri dulu (Chrome: PNG persegi, sudutnya
# tembus pandang), lalu menggantinya dengan gambar video. Logo dilewati dan gambar diminta lagi.
$script:thumbWait = $false; $script:thumbN = 0; $script:thumbAt = 0
function Is-AppLogo([byte[]]$by) {
  try {
    $im = New-Object IO.MemoryStream (,$by)
    $fr = [System.Windows.Media.Imaging.BitmapFrame]::Create($im, 'None', 'OnLoad')
    if ($fr.PixelWidth -ne $fr.PixelHeight) { return $false }
    $cv = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap $fr, ([System.Windows.Media.PixelFormats]::Bgra32), $null, 0
    $px = New-Object byte[] 4; $w1 = $fr.PixelWidth - 1
    foreach ($c in @(@(0, 0), @($w1, 0), @(0, $w1), @($w1, $w1))) {
      $cv.CopyPixels((New-Object System.Windows.Int32Rect $c[0], $c[1], 1, 1), $px, 4, 0)
      if ($px[3] -gt 10) { return $false }
    }
    $true
  } catch { $false }
}
function Set-YtThumb {
  $ok = $false; $logo = $false; $script:thumbAt = $SW.ElapsedMilliseconds
  try {
    $null = [Windows.Storage.Streams.IRandomAccessStreamWithContentType, Windows.Storage.Streams, ContentType = WindowsRuntime]
    $rs = Await ($script:ytThumb.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
    if ($rs) {
      # objek WinRT ini tidak bisa diberikan langsung dari PowerShell: AsStreamForRead dipanggil lewat refleksi
      $mr = [System.IO.WindowsRuntimeStreamExtensions].GetMethod('AsStreamForRead', [Type[]]@([Windows.Storage.Streams.IInputStream]))
      $ns = $mr.Invoke($null, @($rs)); $ms = New-Object IO.MemoryStream
      try { $ns.CopyTo($ms) } finally { $ns.Dispose() }
      $logo = Is-AppLogo $ms.ToArray()
      if ($ms.Length -gt 500 -and -not $logo) {
        $md5 = [Security.Cryptography.MD5]::Create()
        $h = -join ($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes("pl|$($script:key)")) | ForEach-Object { $_.ToString('x2') })
        $file = Join-Path $ArtDir "pl-$h.img"
        [IO.File]::WriteAllBytes($file, $ms.ToArray())
        Set-Art $file; $ok = $true
      }
    }
  } catch { Log "Gambar dari pemutar: $_" }
  if ($logo) {
    if ($script:thumbN -eq 0) { Log "Sampul: pemutar baru memberi logo aplikasi, menunggu gambar video: $($script:key)" }
    $script:thumbN++; $script:thumbWait = $script:thumbN -lt 15
    if ($script:thumbN -gt 1) { return }
  } else { $script:thumbWait = $false }
  if (-not $ok -and $script:artFallback) { Log "Sampul: foto artis dipakai: $($script:key)"; Set-Art $script:artFallback }
}
function YT-Onset {
  $o = $script:ytOn
  if (-not $o -or $o.done -or $script:player -ne 'yt' -or $o.key -ne $script:key -or -not $script:playing) { return }
  # Mulai catat posisi video saat playback dimulai, meski pencarian lirik belum selesai.
  # Lirik provider (termasuk Aeri) memakai garis waktu lagu; video browser bisa punya intro.
  $p = Now-Pos
  if ($o.from -lt 0) { if ($p -lt 1.5) { $o.from = $p } else { $o.done = $true; Log "YouTube: video tidak diputar dari awal, pembuka tidak diukur: $($script:key)"; return } }
  if ($script:lyrPending -or -not $script:lyr) { return }
  if ($p -gt 20) { $o.done = $true; return }
  $lv = 0.0; try { $lv = [AmVol]::Peak() } catch { $o.done = $true; return }
  if ($lv -lt 0.03) { return }
  $o.done = $true
  $sh = $p - 0.15
  if ($sh -lt 0.8) { Log ("YouTube: lagu langsung mulai ({0:0.0} d), lirik tidak digeser: {1}" -f [Math]::Max(0, $sh), $script:key); return }
  $lim = $(if ($script:lyrDur -gt 0 -and $script:dur -gt 0) { $script:dur - $script:lyrDur + 1.5 } else { 8.0 })
  if ($sh -gt $lim) { Log ("YouTube: suara mulai {0:0.0} d, lebih dari selisih durasi, tidak digeser" -f $sh); return }
  $script:autoOff = $sh; $script:ytOnMem[$script:key] = $sh
  Log ("YouTube: lagu mulai {0:0.0} d setelah video, lirik digeser: {1}" -f $sh, $script:key)
  Sync $true
}
# pudar di akhir lagu: volume pemutar turun perlahan sejak fadeOut detik sebelum habis, lalu naik lagi selama fadeIn detik saat lagu berikutnya mulai.
# Volume asli dicatat di pengaturan (fadeRest) supaya tetap bisa dikembalikan kalau Mini Lirik tertutup di tengah jalan.
$script:fade = $null; $script:fadeDone = ''
function Fade-Vol([double]$v, [string]$pl) {
  try {
    $k0 = [AmVol]::Kind
    if ($pl -and $pl -ne $k0) { [AmVol]::Kind = $pl }
    $ok = [AmVol]::Set([single][Math]::Max(0.0, [Math]::Min(1.0, $v)))
    if ($pl -and $pl -ne $k0) { [AmVol]::Kind = $k0 }
    return $ok
  } catch { return $false }
}
function Fade-Out { [Math]::Max(0.0, [Math]::Min(30.0, [double]$Cfg.fadeOut)) }
function Fade-Restore {
  $f = $script:fade; $script:fade = $null
  if ($f) {
    $ok = Fade-Vol $f.base $f.pl
    Log ("Pudar akhir lagu: volume {0} kembali ke {1}%" -f $f.pl, [int]($f.base * 100))
    # pemutar sudah tertutup: volume dikembalikan nanti lewat fadeRest
    if (-not $ok) { return }
  }
  if ("$($Cfg.fadeRest)") { $Cfg.fadeRest = ''; $script:dirty = $true }
}
function Update-FadeEnd {
  if ($script:n % 3) { return }
  $f = $script:fade; $now = $SW.ElapsedMilliseconds
  if (-not $f) {
    if ("$($Cfg.fadeRest)" -and $script:n % 75 -eq 0 -and "$($Cfg.fadeRest)" -match '^(am|sp|yt)\|([\d.]+)$') {
      if (Fade-Vol ([double]::Parse($Matches[2], $Inv)) $Matches[1]) { Log "Volume $($Matches[1]) dikembalikan setelah pudar"; $Cfg.fadeRest = ''; $script:dirty = $true }
    }
    if (-not $Cfg.fadeEnd -or -not $script:playing -or -not $script:cur -or $script:dur -lt 30 -or $script:fadeDone -eq $script:key) { return }
    $p = Now-Pos; $left = $script:dur - $p
    $fo = Fade-Out
    if ($fo -lt 1 -or $left -gt $fo -or $left -lt 0.3 -or $p -lt 5 -or $script:dur -lt $fo + 15) { return }
    $script:fadeDone = $script:key
    $b = -1.0; try { $b = [double][AmVol]::Get() } catch {}
    if ($b -le 0.02) { return }
    $script:fade = @{ key = $script:key; base = $b; pl = $script:player; st = 'out'; idle = 0; t0 = 0 }
    $Cfg.fadeRest = "$($script:player)|" + $b.ToString('0.###', $Inv); $script:dirty = $true
    Log ("Pudar akhir lagu: volume {0} {1}% diturunkan perlahan" -f $script:player, [int]($b * 100))
    return
  }
  if (-not $Cfg.fadeEnd) { Fade-Restore; return }
  if ($f.st -eq 'out') {
    if ($script:cur -and $script:key -ne $f.key) { $f.st = 'in'; $f.t0 = $now }
    elseif (-not $script:playing) { if (-not $f.idle) { $f.idle = $now } elseif ($now - $f.idle -gt 2000) { Fade-Restore }; return }
    else {
      $f.idle = 0
      $left = $script:dur - (Now-Pos)
      $fo = Fade-Out
      if ($left -gt $fo + 0.6) { Fade-Restore; return }
      [void](Fade-Vol ($f.base * [Math]::Max(0.0, $left / $fo)) $f.pl)
      return
    }
  }
  $fi = [Math]::Max(0.0, [double]$Cfg.fadeIn)
  $k = $(if ($fi -le 0) { 1.0 } else { ($now - $f.t0) / ($fi * 1000.0) })
  if ($k -ge 1) { Fade-Restore } else { [void](Fade-Vol ($f.base * (0.05 + 0.95 * $k)) $f.pl) }
}
function Check-Work {
  for ($i = $script:jobs.Count - 1; $i -ge 0; $i--) {
    $j = $script:jobs[$i]
    if (-not $j.h.IsCompleted) { continue }
    $script:jobs.RemoveAt($i)
    $out = $null
    try { $r = $j.ps.EndInvoke($j.h); if ($r.Count) { $out = "$($r[$r.Count - 1])" } } catch { Log "Pekerja $($j.mode): $_" }
    $j.ps.Dispose()
    if ($j.mode -eq 'photos') { Set-FsPhotos $out; continue }
    if ($j.mode -eq 'pre') {
      if ($out -and $out.StartsWith('{')) { try { $pj = ConvertFrom-Json $out; Log "Lirik lagu berikutnya disiapkan ($([int]($SW.ElapsedMilliseconds - $j.at)) ms): $(if ($pj.found) { "$($pj.ar) - $($pj.ti), $($pj.source)" } else { 'tidak ditemukan' })" } catch {} }
      continue
    }
    # pencarian lirik yang sudah diganti pencarian baru (durasinya dibetulkan) tidak dipakai lagi
    if ($j.mode -eq 'lyr' -and $j.seq -ne $script:lyrSeq) { continue }
    if ($j.key -ne $script:key) { continue }
    if ($j.mode -eq 'art') {
      if ($out -and -not $out.StartsWith('artis|')) { Set-Art $out }
      else {
        # urutan cadangan: gambar dari pemutar (thumbnail video / sampul dari Apple Music, Spotify), lalu foto artis
        $script:artFallback = $(if ($out) { $out.Substring(6) } else { '' })
        if ($script:ytThumb) { Set-YtThumb } elseif ($script:artFallback) { Log "Sampul: foto artis dipakai: $($script:key)"; Set-Art $script:artFallback }
      }
    }
    elseif ($j.mode -eq 'nextart') { if ($out) { Set-NextArt ($out -replace '^artis\|', '') } }
    elseif ($j.mode -eq 'bigart') { if ($out) { Set-FsBigArt $out } }
    elseif ($j.mode -eq 'lyrlist') { Show-LyrList $out }
    elseif ($j.mode -eq 'latin') { Rom-Done $j $out }
    else { Apply-LyricsJson $out }
  }
  if ($script:nextJob -and $script:nextJob.h.IsCompleted) {
    $g = $script:nextJob; $script:nextJob = $null; $out = ''
    try { $r = $g.ps.EndInvoke($g.h); if ($r.Count) { $out = "$($r[$r.Count - 1])" } } catch { Log "Antrean: $_" }
    $g.ps.Dispose()
    if ($g.key -eq $script:key) {
      $script:next = $null
      if ($out -and $out -ne 'none') { try { $script:next = $out | ConvertFrom-Json } catch {} }
      Log "Antrean ($([int]($SW.ElapsedMilliseconds - $g.at)) ms): $(if ($script:next) { "$($script:next.title) - $($script:next.artist)" } else { 'tidak terbaca' })"
      if ($script:next) { Start-Work 'art' $false @{ title = "$($script:next.title)"; artist = "$($script:next.artist)"; album = "$($script:next.album)" } 'nextart' }
      if ($script:next) { Start-Work 'lyraerin' $false @{ title = "$($script:next.title)"; artist = "$($script:next.artist)"; album = "$($script:next.album)" } 'pre' }
      Fill-Card
    }
  }
  if ($script:gapJob -and $script:gapJob.h.IsCompleted) {
    $g = $script:gapJob; $script:gapJob = $null
    try { $r = $g.ps.EndInvoke($g.h); if ($r.Count) { Place-Task "$($r[$r.Count - 1])" } } catch { Log "Taskbar: $_" }
    $g.ps.Dispose()
  }
}

# ---------- jendela utama (Jendela / Minimal) ----------
$G_PLAY  = 'M7 4.6v14.8L19.5 12z'
$G_PAUSE = 'M6.5 4.5h3.8v15H6.5zM13.7 4.5h3.8v15h-3.8z'
[xml]$Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik" Width="440" Height="200" MinWidth="300" MinHeight="100"
        WindowStyle="None" ResizeMode="CanResize" ShowInTaskbar="False" ShowActivated="False"
        Background="#7A1015" Foreground="White" UseLayoutRounding="True"
        FontFamily="Segoe UI Variable Text, Segoe UI">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="0" ResizeBorderThickness="5" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <SolidColorBrush x:Key="Fg" Color="White"/>
    <Style x:Key="IB" TargetType="Button">
      <Setter Property="Width" Value="40"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="9" Opacity="0.85">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="1"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.55"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid x:Name="Root" ClipToBounds="True">
    <Image x:Name="BgImg" Stretch="UniformToFill" Opacity="0.3" Margin="-80">
      <Image.Effect><BlurEffect Radius="70" KernelType="Gaussian"/></Image.Effect>
    </Image>
    <Border x:Name="Shade">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
          <GradientStop Color="#0DFFFFFF" Offset="0"/><GradientStop Color="#38000000" Offset="1"/>
        </LinearGradientBrush>
      </Border.Background>
    </Border>
    <Canvas x:Name="Amb" IsHitTestVisible="False" ClipToBounds="True"/>
    <Canvas x:Name="SpecC" IsHitTestVisible="False" ClipToBounds="True"/>
    <Grid x:Name="EdgeArt" HorizontalAlignment="Left" Width="132" Visibility="Collapsed">
      <Border x:Name="EdgeImg" Background="#1F000000"/>
      <Border x:Name="EdgeShine" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Grid x:Name="EdgeVinyl" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Border x:Name="EdgeHover" Background="#73000000" Opacity="0" Visibility="Collapsed">
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
          <Button x:Name="BPrevE" Style="{StaticResource IB}" Width="32" Height="32" ToolTip="Sebelumnya">
            <Path Fill="#FFFFFFFF" Width="16" Height="10" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/>
          </Button>
          <Button x:Name="BPlayE" Style="{StaticResource IB}" Width="46" Height="46" ToolTip="Putar / jeda">
            <Path x:Name="PIconE" Fill="#FFFFFFFF" Width="22" Height="22" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/>
          </Button>
          <Button x:Name="BNextE" Style="{StaticResource IB}" Width="32" Height="32" ToolTip="Berikutnya">
            <Path Fill="#FFFFFFFF" Width="16" Height="10" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/>
          </Button>
        </StackPanel>
      </Border>
    </Grid>
    <Grid x:Name="Content" Margin="16,14,16,4">
      <Grid.RowDefinitions>
        <RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>
      <Grid x:Name="Top">
        <Grid.ColumnDefinitions>
          <ColumnDefinition x:Name="ArtCol" Width="72"/><ColumnDefinition x:Name="GapCol" Width="14"/><ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <Grid.RowDefinitions>
          <RowDefinition Height="Auto"/><RowDefinition Height="*"/>
        </Grid.RowDefinitions>
        <Grid x:Name="ArtWrap" Width="72" Height="72" VerticalAlignment="Top" Grid.RowSpan="2">
          <Border x:Name="ArtBox" CornerRadius="6" BorderBrush="#59FFFFFF" BorderThickness="1" Background="#1F000000"/>
          <Border x:Name="ArtShine" CornerRadius="6" IsHitTestVisible="False" Visibility="Collapsed"/>
          <Grid x:Name="ArtVinyl" IsHitTestVisible="False" Visibility="Collapsed"/>          <Border x:Name="ArtHover" CornerRadius="6" Background="#73000000" Opacity="0" Visibility="Collapsed">
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
              <Button x:Name="BPrevH" Style="{StaticResource IB}" Width="30" Height="30" ToolTip="Sebelumnya">
                <Path Fill="#FFFFFFFF" Width="15" Height="10" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/>
              </Button>
              <Button x:Name="BPlay2" Style="{StaticResource IB}" Width="42" Height="42" ToolTip="Putar / jeda">
                <Path x:Name="PIcon2" Fill="#FFFFFFFF" Width="20" Height="20" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/>
              </Button>
              <Button x:Name="BNextH" Style="{StaticResource IB}" Width="30" Height="30" ToolTip="Berikutnya">
                <Path Fill="#FFFFFFFF" Width="15" Height="10" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/>
              </Button>
            </StackPanel>
          </Border>
        </Grid>
        <StackPanel x:Name="MinNav" Orientation="Horizontal" Grid.RowSpan="2" VerticalAlignment="Top" HorizontalAlignment="Center"
                    Margin="0,76,0,0" Opacity="0" Visibility="Collapsed">
          <Button x:Name="BPrev2" Style="{StaticResource IB}" Width="34" Height="30" ToolTip="Sebelumnya">
            <Path Fill="{DynamicResource Fg}" Width="15" Height="10" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/>
          </Button>
          <Button x:Name="BNext2" Style="{StaticResource IB}" Width="34" Height="30" ToolTip="Berikutnya">
            <Path Fill="{DynamicResource Fg}" Width="15" Height="10" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/>
          </Button>
        </StackPanel>
        <StackPanel x:Name="Meta" Grid.Column="2" Grid.RowSpan="2" VerticalAlignment="Center">
          <TextBlock x:Name="TTitle" FontWeight="Bold" FontSize="15" TextTrimming="CharacterEllipsis" HorizontalAlignment="Center"/>
          <TextBlock x:Name="TSub" FontSize="14" Opacity="0.72" TextTrimming="CharacterEllipsis" HorizontalAlignment="Center"/>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,2,0,0">
            <Border x:Name="MetaSrc" Width="13" Height="13" CornerRadius="6.5" Margin="0,0,6,0" VerticalAlignment="Center" Visibility="Collapsed"/>
            <TextBlock x:Name="TBadge" FontSize="12" FontWeight="SemiBold" Opacity="0.6" VerticalAlignment="Center"/>
          </StackPanel>
        </StackPanel>
        <DockPanel x:Name="LyrPanel" Grid.Column="2" Grid.RowSpan="2">
          <DockPanel DockPanel.Dock="Top" Height="17" Margin="0,0,0,6">
            <Border x:Name="MiniSrc" DockPanel.Dock="Left" Width="13" Height="13" CornerRadius="6.5" Margin="0,0,6,1" VerticalAlignment="Center" Visibility="Collapsed"/>
            <TextBlock x:Name="TMini" FontSize="11.5" Opacity="0.62" FontWeight="Medium" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
          </DockPanel>
          <Grid>
          <Canvas x:Name="Strip" ClipToBounds="True" Background="Transparent">
            <Canvas.OpacityMask>
              <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                <GradientStop Color="Black" Offset="0"/><GradientStop Color="Black" Offset="0.62"/><GradientStop Color="Transparent" Offset="1"/>
              </LinearGradientBrush>
            </Canvas.OpacityMask>
            <StackPanel x:Name="Lines">
              <StackPanel.RenderTransform><TranslateTransform x:Name="LT"/></StackPanel.RenderTransform>
            </StackPanel>
          </Canvas>
          <Grid x:Name="OneBox" ClipToBounds="True" Visibility="Collapsed" VerticalAlignment="Center">
            <TextBlock x:Name="OneTB" HorizontalAlignment="Left" TextTrimming="CharacterEllipsis">
              <TextBlock.RenderTransform><TranslateTransform x:Name="OneT"/></TextBlock.RenderTransform>
            </TextBlock>
          </Grid>
          <StackPanel x:Name="Intro" VerticalAlignment="Top" Opacity="0" IsHitTestVisible="False" Margin="0,2,0,0">
            <StackPanel.RenderTransform><TranslateTransform x:Name="IT"/></StackPanel.RenderTransform>
            <TextBlock x:Name="ITitle" FontWeight="Bold" TextWrapping="Wrap"/>
            <TextBlock x:Name="IArtist" FontSize="13" Opacity="0.72" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
          </StackPanel>
          </Grid>
        </DockPanel>
      </Grid>
      <Grid x:Name="ProgGrid" Grid.Row="1" Margin="0,8,0,0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="40"/><ColumnDefinition Width="*"/><ColumnDefinition Width="44"/>
        </Grid.ColumnDefinitions>
        <TextBlock x:Name="TCur" FontSize="12" Opacity="0.72" VerticalAlignment="Center" Typography.NumeralAlignment="Tabular" Text="0:00"/>
        <Grid x:Name="Bar" Grid.Column="1" Height="18" Background="Transparent" Cursor="Hand" Margin="6,0">
          <Border x:Name="BarBg" Height="4" CornerRadius="3" Background="#40FFFFFF" VerticalAlignment="Center"/>
          <Border x:Name="BarFill" Height="4" CornerRadius="3" Background="#E6FFFFFF" HorizontalAlignment="Left" VerticalAlignment="Center" Width="0"/>
        </Grid>
        <TextBlock x:Name="TRem" Grid.Column="2" FontSize="12" Opacity="0.72" VerticalAlignment="Center" HorizontalAlignment="Right" Typography.NumeralAlignment="Tabular" Text="-0:00"/>
      </Grid>
      <UniformGrid x:Name="CtlGrid" Grid.Row="2" Columns="6" Margin="-8,2,-8,0">
        <Button x:Name="BMore" Style="{StaticResource IB}" ToolTip="Menu">
          <StackPanel Orientation="Horizontal">
            <Ellipse Width="3.6" Height="3.6" Fill="{DynamicResource Fg}" Margin="2"/><Ellipse Width="3.6" Height="3.6" Fill="{DynamicResource Fg}" Margin="2"/><Ellipse Width="3.6" Height="3.6" Fill="{DynamicResource Fg}" Margin="2"/>
          </StackPanel>
        </Button>
        <Button x:Name="BPrev" Style="{StaticResource IB}" ToolTip="Sebelumnya">
          <Path Fill="{DynamicResource Fg}" Width="19" Height="12" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/>
        </Button>
        <Button x:Name="BPlay" Style="{StaticResource IB}" ToolTip="Putar / jeda">
          <Path x:Name="PIcon" Fill="{DynamicResource Fg}" Width="22" Height="22" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/>
        </Button>
        <Button x:Name="BNext" Style="{StaticResource IB}" ToolTip="Berikutnya">
          <Path Fill="{DynamicResource Fg}" Width="19" Height="12" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/>
        </Button>
        <Button x:Name="BLyr" Style="{StaticResource IB}" ToolTip="Lirik (L)">
          <Grid Width="20" Height="20">
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeLineJoin="Round" Data="M2.5 2.5h15v11H8l-4.5 4v-4h-1z"/>
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M7 6.3c-.9.3-1.3 1-1.3 2M11 6.3c-.9.3-1.3 1-1.3 2"/>
          </Grid>
        </Button>
        <Button x:Name="BYt" Style="{StaticResource IB}" Visibility="Collapsed" ToolTip="Lirik besar di video YouTube (Y)">
          <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="19" Height="16" Stretch="Uniform" Data="M2.5 3.5h15v11h-15z M5.5 11.2h5 M12.5 11.2h2"/>
        </Button>
        <Button x:Name="BFs" Style="{StaticResource IB}" ToolTip="Layar penuh (F11)">
          <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="16" Height="16" Stretch="Uniform" Data="M3 8V3h5M16 3h5v5M21 16v5h-5M8 21H3v-5"/>
        </Button>
      </UniformGrid>
    </Grid>
    <Border x:Name="MinInfo" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,8,12" Padding="8,0,2,0"
            CornerRadius="8" Background="#40000000" Opacity="0" Visibility="Collapsed">
      <StackPanel Orientation="Horizontal">
        <TextBlock x:Name="TTime2" FontSize="11" Opacity="0.8" VerticalAlignment="Center" Margin="0,0,2,0" Typography.NumeralAlignment="Tabular"/>
        <Button x:Name="BLyr2" Style="{StaticResource IB}" Width="30" Height="28" ToolTip="Lirik (L)">
          <Viewbox Width="15" Height="15"><Grid Width="20" Height="20">
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.8" StrokeLineJoin="Round" Data="M2.5 2.5h15v11H8l-4.5 4v-4h-1z"/>
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M7 6.3c-.9.3-1.3 1-1.3 2M11 6.3c-.9.3-1.3 1-1.3 2"/>
          </Grid></Viewbox>
        </Button>
        <Button x:Name="BYt2" Style="{StaticResource IB}" Width="30" Height="28" Visibility="Collapsed" ToolTip="Lirik besar di video YouTube (Y)">
          <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="15" Height="13" Stretch="Uniform" Data="M2.5 3.5h15v11h-15z M5.5 11.2h5 M12.5 11.2h2"/>
        </Button>
        <Button x:Name="BFs2" Style="{StaticResource IB}" Width="30" Height="28" ToolTip="Layar penuh (F11)">
          <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="13" Height="13" Stretch="Uniform" Data="M3 8V3h5M16 3h5v5M21 16v5h-5M8 21H3v-5"/>
        </Button>
        <Button x:Name="BMore2" Style="{StaticResource IB}" Width="30" Height="28" ToolTip="Menu">
          <StackPanel Orientation="Horizontal">
            <Ellipse Width="3" Height="3" Fill="{DynamicResource Fg}" Margin="1.5"/><Ellipse Width="3" Height="3" Fill="{DynamicResource Fg}" Margin="1.5"/><Ellipse Width="3" Height="3" Fill="{DynamicResource Fg}" Margin="1.5"/>
          </StackPanel>
        </Button>
      </StackPanel>
    </Border>
    <Grid x:Name="ThinBar" VerticalAlignment="Bottom" Height="12" Background="Transparent" Cursor="Hand" Visibility="Collapsed">
      <Border x:Name="ThinBg" Height="3" VerticalAlignment="Bottom" Background="#33FFFFFF"/>
      <Border x:Name="ThinFill" Height="3" VerticalAlignment="Bottom" HorizontalAlignment="Left" Width="0" Background="#D9FFFFFF"/>
    </Grid>
    <Border x:Name="NextCard" VerticalAlignment="Bottom" Margin="10" Padding="9,7" CornerRadius="10" Background="#59000000"
            BorderBrush="#29FFFFFF" BorderThickness="1" Opacity="0" Visibility="Collapsed" IsHitTestVisible="False">
      <Border.RenderTransform><TranslateTransform x:Name="NCT" Y="40"/></Border.RenderTransform>
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Border x:Name="NArt" Width="38" Height="38" CornerRadius="5" Background="#33FFFFFF" Margin="0,0,10,0"/>
        <StackPanel Grid.Column="1" VerticalAlignment="Center">
          <TextBlock x:Name="NKick" FontSize="10" FontWeight="SemiBold" Opacity="0.72" Text="BERIKUTNYA"/>
          <TextBlock x:Name="NTitle" FontSize="13" FontWeight="Bold" TextTrimming="CharacterEllipsis"/>
          <TextBlock x:Name="NSub" FontSize="11.5" Opacity="0.72" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
        <Grid Grid.Column="2" Width="28" Height="28" Margin="8,0,0,0" VerticalAlignment="Center">
          <Ellipse Stroke="{DynamicResource Fg}" Opacity="0.25" StrokeThickness="2.5"/>
          <Ellipse x:Name="NRing" Stroke="{DynamicResource Fg}" StrokeThickness="2.5" StrokeDashArray="32.04 100" StrokeDashCap="Round" RenderTransformOrigin="0.5,0.5">
            <Ellipse.RenderTransform><RotateTransform Angle="-90"/></Ellipse.RenderTransform>
          </Ellipse>
          <TextBlock x:Name="NCount" FontSize="11" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Grid>
      </Grid>
    </Border>
    <StackPanel x:Name="WinCtl" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,6,6,0" Opacity="0" Visibility="Collapsed">
      <StackPanel.Resources>
        <Style TargetType="Button">
          <Setter Property="Width" Value="22"/><Setter Property="Height" Value="22"/><Setter Property="Margin" Value="4,0,0,0"/>
          <Setter Property="Cursor" Value="Hand"/><Setter Property="Focusable" Value="False"/>
          <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="#59000000" CornerRadius="11"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
            <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#99000000"/></Trigger></ControlTemplate.Triggers>
          </ControlTemplate></Setter.Value></Setter>
        </Style>
      </StackPanel.Resources>
      <Button x:Name="BMinW" ToolTip="Kecilkan ke taskbar di monitor ini"><Rectangle Fill="#FFFFFFFF" Width="9" Height="1.6"/></Button>
      <Button x:Name="BClsW" ToolTip="Tutup di monitor ini (tampilkan lagi lewat ikon tray)"><Path Stroke="#FFFFFFFF" StrokeThickness="1.5" Width="8" Height="8" Stretch="Fill" Data="M0,0 L8,8 M8,0 L0,8"/></Button>
    </StackPanel>
  </Grid>
</Window>
'@
$Win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $Xaml))
foreach ($n in 'Intro','IT','ITitle','IArtist','NextCard','NCT','NArt','NKick','NTitle','NSub','NRing','NCount','Shade','EdgeArt','EdgeImg','EdgeHover','BPrevE','BPlayE','PIconE','BNextE','BPrevH','BNextH','GapCol','Root','BgImg','Content','Top','ArtCol','ArtWrap','ArtBox','ArtHover','BPlay2','PIcon2','MinNav','BPrev2','BNext2','Meta','TTitle','TSub','TBadge','LyrPanel','TMini','Strip','Lines','LT','ProgGrid','TCur','Bar','BarBg','BarFill','TRem','CtlGrid','BMore','BPrev','BPlay','PIcon','BNext','BLyr','MinInfo','TTime2','BLyr2','BMore2','ThinBar','ThinBg','ThinFill','WinCtl','BMinW','BClsW') {
  Set-Variable -Name $n -Value $Win.FindName($n) -Scope Script
}
$MetaSrc = $Win.FindName('MetaSrc'); $MiniSrc = $Win.FindName('MiniSrc'); $BYt = $Win.FindName('BYt'); $BYt2 = $Win.FindName('BYt2')
$wa = [System.Windows.SystemParameters]::WorkArea
$Win.Width = [double]$Cfg.jW; $Win.Height = [double]$Cfg.jH
if ($null -ne $Cfg.Left -and [double]$Cfg.Left -gt -10000) { $Win.Left = [double]$Cfg.Left; $Win.Top = [double]$Cfg.Top }
else { $Win.Left = $wa.Right - $Win.Width - 24; $Win.Top = $wa.Bottom - $Win.Height - 24 }
$Win.Topmost = [bool]$Cfg.onTop
$Win.Add_SourceInitialized({
  $h = (New-Object System.Windows.Interop.WindowInteropHelper($Win)).Handle
  $v = 2; [void][MiniWin]::DwmSetWindowAttribute($h, 33, [ref]$v, 4)   # sudut membulat (Windows 11)
  $script:hwnd = $h
  Apply-Theme
})

# ---------- jendela taskbar ----------
[xml]$TXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik Taskbar" Width="600" Height="48" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" ShowActivated="False" Topmost="True" ResizeMode="NoResize" UseLayoutRounding="True"
        FontFamily="Segoe UI Variable Text, Segoe UI">
  <Window.Resources>
    <SolidColorBrush x:Key="Fg" Color="White"/>
    <SolidColorBrush x:Key="HoverBg" Color="#1FFFFFFF"/>
    <SolidColorBrush x:Key="BtnBg" Color="#26FFFFFF"/>
    <SolidColorBrush x:Key="TrackBg" Color="#40FFFFFF"/>
    <Style x:Key="TB" TargetType="Button">
      <Setter Property="Width" Value="32"/>
      <Setter Property="Height" Value="32"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" CornerRadius="6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource HoverBg}"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.6"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Border x:Name="TBox" CornerRadius="6" Background="#01000000" Margin="0,3">
    <Grid Margin="6,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/>
        <ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/>
      </Grid.ColumnDefinitions>
      <Grid VerticalAlignment="Center">
        <Border x:Name="TArt" Width="32" Height="32" CornerRadius="4" Background="#33FFFFFF"/>
        <Border x:Name="TSrc" Width="15" Height="15" CornerRadius="7.5" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,-5,-5"
                BorderBrush="#E61C1C1E" BorderThickness="1.5" Visibility="Collapsed"/>
      </Grid>
      <StackPanel x:Name="TTitleCol" Grid.Column="1" Width="150" Margin="10,0,4,0" VerticalAlignment="Center">
        <TextBlock x:Name="TTit" FontSize="12.5" FontWeight="SemiBold" Foreground="{DynamicResource Fg}" TextTrimming="CharacterEllipsis"/>
        <TextBlock x:Name="TArtist" FontSize="11.5" Opacity="0.62" Foreground="{DynamicResource Fg}" TextTrimming="CharacterEllipsis"/>
      </StackPanel>
      <Grid x:Name="TLyrCol" Grid.Column="2" Margin="10,0,8,0" VerticalAlignment="Center" ClipToBounds="True">
        <Border x:Name="TAccent" Width="3" Height="17" CornerRadius="1.5" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="0,2,0,0" Background="#FA2D48"/>
        <StackPanel x:Name="TLyrSP" Margin="10,0,0,0">
          <TextBlock x:Name="TL1" FontSize="14" FontWeight="Bold" Foreground="{DynamicResource Fg}" TextTrimming="CharacterEllipsis">
            <TextBlock.RenderTransform><TranslateTransform x:Name="TL1T"/></TextBlock.RenderTransform>
          </TextBlock>
          <TextBlock x:Name="TL2" FontSize="12" Opacity="0.55" Foreground="{DynamicResource Fg}" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
      </Grid>
      <Border x:Name="TCtlSlot" Grid.Column="3" Width="30"/>
      <StackPanel x:Name="TCtl" Grid.Column="2" Grid.ColumnSpan="2" Orientation="Horizontal" VerticalAlignment="Center" HorizontalAlignment="Right">
        <Button x:Name="TBPrev" Style="{StaticResource TB}" Width="28" Height="28" Opacity="0" Visibility="Collapsed" ToolTip="Sebelumnya">
          <Path Fill="{DynamicResource Fg}" Width="10" Height="10" Stretch="Uniform" Data="M6 5h2.2v14H6zM19 5v14L9 12z"/>
        </Button>
        <Button x:Name="TBNext" Style="{StaticResource TB}" Width="28" Height="28" Opacity="0" Visibility="Collapsed" ToolTip="Berikutnya">
          <Path Fill="{DynamicResource Fg}" Width="10" Height="10" Stretch="Uniform" Data="M15.8 5H18v14h-2.2zM5 5v14l10-7z"/>
        </Button>
        <Button x:Name="TBPlay" Style="{StaticResource TB}" Width="30" Height="30" ToolTip="Putar / jeda">
          <Border Width="26" Height="26" CornerRadius="13" Background="{DynamicResource BtnBg}">
            <Path x:Name="TPIcon" Fill="{DynamicResource Fg}" Width="10" Height="11" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/>
          </Border>
        </Button>
      </StackPanel>
      <StackPanel x:Name="TProgCol" Grid.Column="4" Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0,0,0">
        <TextBlock x:Name="TCurT" FontSize="11" Opacity="0.6" Foreground="{DynamicResource Fg}" Width="32" TextAlignment="Right" VerticalAlignment="Center" Typography.NumeralAlignment="Tabular"/>
        <Grid x:Name="TBar" Width="130" Height="18" Margin="8,0" Background="Transparent" Cursor="Hand" VerticalAlignment="Center">
          <Border x:Name="TBarBg" Height="3" CornerRadius="1.5" Background="{DynamicResource TrackBg}" VerticalAlignment="Center"/>
          <Border x:Name="TBarFill" Height="3" CornerRadius="1.5" Background="#FA2D48" HorizontalAlignment="Left" VerticalAlignment="Center" Width="0"/>
          <Ellipse x:Name="TThumb" Width="10" Height="10" Fill="White" HorizontalAlignment="Left" VerticalAlignment="Center"/>
        </Grid>
        <TextBlock x:Name="TDurT" FontSize="11" Opacity="0.6" Foreground="{DynamicResource Fg}" Width="32" VerticalAlignment="Center" Typography.NumeralAlignment="Tabular"/>
      </StackPanel>
      <StackPanel x:Name="TBtns" Grid.Column="5" Orientation="Horizontal" VerticalAlignment="Center" Margin="6,0,0,0">
        <Button x:Name="TBLyr" Style="{StaticResource TB}" ToolTip="Buka jendela lirik">
          <Viewbox Width="16" Height="16"><Grid Width="20" Height="20">
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeLineJoin="Round" Data="M2.5 2.5h15v11H8l-4.5 4v-4h-1z"/>
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M7 6.3c-.9.3-1.3 1-1.3 2M11 6.3c-.9.3-1.3 1-1.3 2"/>
          </Grid></Viewbox>
        </Button>
        <Button x:Name="TBYt" Style="{StaticResource TB}" Visibility="Collapsed" ToolTip="Lirik besar di video YouTube">
          <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="17" Height="14" Stretch="Uniform" Data="M2.5 3.5h15v11h-15z M5.5 11.2h5 M12.5 11.2h2"/>
        </Button>
        <Button x:Name="TBList" Style="{StaticResource TB}" ToolTip="Buka pemutar musik">
          <Viewbox Width="16" Height="16"><Grid Width="20" Height="20">
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M7 5h11M7 10h11M7 15h11"/>
            <Path Fill="{DynamicResource Fg}" Data="M2 5a1.2 1.2 0 1 0 2.4 0a1.2 1.2 0 1 0 -2.4 0M2 10a1.2 1.2 0 1 0 2.4 0a1.2 1.2 0 1 0 -2.4 0M2 15a1.2 1.2 0 1 0 2.4 0a1.2 1.2 0 1 0 -2.4 0"/>
          </Grid></Viewbox>
        </Button>
        <Button x:Name="TBVol" Style="{StaticResource TB}" ToolTip="Volume pemutar musik (gulir untuk mengubah)">
          <Viewbox Width="17" Height="17"><Grid Width="22" Height="20">
            <Path Fill="{DynamicResource Fg}" Data="M2 7h3.2L10 3v14l-4.8-4H2z"/>
            <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Data="M13.5 7.2a3.8 3.8 0 0 1 0 5.6M16 4.6a7.5 7.5 0 0 1 0 10.8"/>
          </Grid></Viewbox>
        </Button>
      </StackPanel>
      <Popup x:Name="VolPop" Placement="Top" StaysOpen="False" AllowsTransparency="True" VerticalOffset="-6">
        <Border Background="#F22B2B2E" CornerRadius="8" Padding="12,8">
          <StackPanel Orientation="Horizontal">
            <Slider x:Name="VolSl" Width="150" Minimum="0" Maximum="100" VerticalAlignment="Center" IsMoveToPointEnabled="True"/>
            <TextBlock x:Name="VolV" Foreground="White" Width="40" Margin="8,0,0,0" VerticalAlignment="Center" FontSize="12"/>
          </StackPanel>
        </Border>
      </Popup>
    </Grid>
  </Border>
</Window>
'@
$TaskWin = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $TXaml))
foreach ($n in 'TBox','TBYt','TArt','TSrc','TTitleCol','TTit','TArtist','TLyrCol','TLyrSP','TAccent','TL1','TL1T','TL2','TCtl','TBPrev','TBPlay','TPIcon','TBNext','TProgCol','TCurT','TBar','TBarBg','TBarFill','TThumb','TDurT','TBtns','TBLyr','TBList','TBVol','VolPop','VolSl','VolV') {
  Set-Variable -Name $n -Value $TaskWin.FindName($n) -Scope Script
}
$script:taskHwnd = [IntPtr]::Zero
$TaskWin.Add_SourceInitialized({ $script:taskHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($TaskWin)).Handle })
function Brush([string]$hex) { New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($hex)) }
try {
  $light = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name SystemUsesLightTheme -ErrorAction Stop).SystemUsesLightTheme -eq 1
  if ($light) {
    $TaskWin.Resources['Fg'] = (Brush '#FF1B1B1B').PSObject.BaseObject; $TaskWin.Resources['HoverBg'] = (Brush '#14000000').PSObject.BaseObject
    $TaskWin.Resources['BtnBg'] = (Brush '#14000000').PSObject.BaseObject; $TaskWin.Resources['TrackBg'] = (Brush '#33000000').PSObject.BaseObject
    $TThumb.Fill = Brush '#FF1B1B1B'
  }
} catch {}

# ---------- jendela notch ----------
[xml]$NXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik Notch" Width="480" Height="140" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" ShowActivated="False" Topmost="True" ResizeMode="NoResize" UseLayoutRounding="True"
        FontFamily="Segoe UI Variable Text, Segoe UI">
  <Window.Resources>
    <Style x:Key="NB" TargetType="Button">
      <Setter Property="Width" Value="30"/>
      <Setter Property="Height" Value="30"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" CornerRadius="16">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#26FFFFFF"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.6"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Border x:Name="NcBox" VerticalAlignment="Top" HorizontalAlignment="Center" Width="250" Height="34" CornerRadius="0,0,16,16" Background="#FF000000">
    <Grid ClipToBounds="True">
      <Grid.RowDefinitions><RowDefinition Height="34"/><RowDefinition Height="*"/></Grid.RowDefinitions>
      <Grid x:Name="NcRow" Margin="9,0,12,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Border x:Name="NcLogo" Width="18" Height="18" CornerRadius="5" Background="#FA2D48" VerticalAlignment="Center">
          <TextBlock x:Name="NcGlyph" Text="&#xE8D6;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <TextBlock x:Name="NcText" Grid.Column="1" Margin="9,0,8,0" FontSize="13" FontWeight="SemiBold" Foreground="White" TextTrimming="CharacterEllipsis" VerticalAlignment="Center">
          <TextBlock.RenderTransform><TranslateTransform x:Name="NcTT"/></TextBlock.RenderTransform>
        </TextBlock>
        <TextBlock x:Name="NcCnt" Grid.Column="2" FontSize="12" FontWeight="Bold" Foreground="White" Margin="0,0,9,0" VerticalAlignment="Center" Visibility="Collapsed"/>
        <StackPanel x:Name="NcSpec" Grid.Column="3" Orientation="Horizontal" Height="16" VerticalAlignment="Center"/>
      </Grid>
      <Grid x:Name="NcMore" Grid.Row="1" Margin="14,4,14,0" Opacity="0" VerticalAlignment="Top">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <Border x:Name="NcArt" Width="44" Height="44" CornerRadius="7" Background="#33FFFFFF"/>
          <StackPanel Grid.Column="1" Margin="10,0,6,0" VerticalAlignment="Center">
            <TextBlock x:Name="NcTitle" FontSize="13" FontWeight="SemiBold" Foreground="White" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="NcArtist" FontSize="12" Foreground="#A6FFFFFF" TextTrimming="CharacterEllipsis" Margin="0,1,0,0"/>
          </StackPanel>
          <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
            <Button x:Name="NcPrev" Style="{StaticResource NB}" ToolTip="Sebelumnya"><Path Fill="White" Width="11" Height="11" Stretch="Uniform" Data="M6 5h2.2v14H6zM19 5v14L9 12z"/></Button>
            <Button x:Name="NcPlay" Style="{StaticResource NB}" Width="34" Height="34" ToolTip="Putar / jeda"><Path x:Name="NcPIcon" Fill="White" Width="13" Height="14" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/></Button>
            <Button x:Name="NcNext" Style="{StaticResource NB}" ToolTip="Berikutnya"><Path Fill="White" Width="11" Height="11" Stretch="Uniform" Data="M15.8 5H18v14h-2.2zM5 5v14l10-7z"/></Button>
          </StackPanel>
        </Grid>
        <Grid Grid.Row="1" Margin="0,8,0,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="34"/><ColumnDefinition Width="*"/><ColumnDefinition Width="34"/></Grid.ColumnDefinitions>
          <TextBlock x:Name="NcCur" FontSize="11" Foreground="#99FFFFFF" VerticalAlignment="Center"/>
          <Grid x:Name="NcBar" Grid.Column="1" Height="14" Background="Transparent" Cursor="Hand" Margin="6,0">
            <Border x:Name="NcBarBg" Height="3" CornerRadius="1.5" Background="#40FFFFFF" VerticalAlignment="Center"/>
            <Border x:Name="NcBarFill" Height="3" CornerRadius="1.5" Background="White" HorizontalAlignment="Left" VerticalAlignment="Center" Width="0"/>
          </Grid>
          <TextBlock x:Name="NcDur" Grid.Column="2" FontSize="11" Foreground="#99FFFFFF" TextAlignment="Right" VerticalAlignment="Center"/>
        </Grid>
      </Grid>
    </Grid>
  </Border>
</Window>
"@
$NotchWin = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $NXaml))
foreach ($n in 'NcBox','NcRow','NcLogo','NcGlyph','NcText','NcTT','NcCnt','NcSpec','NcMore','NcArt','NcTitle','NcArtist','NcPrev','NcPlay','NcPIcon','NcNext','NcCur','NcBar','NcBarBg','NcBarFill','NcDur') {
  Set-Variable -Name $n -Value $NotchWin.FindName($n) -Scope Script
}
$script:notchHwnd = [IntPtr]::Zero
$NotchWin.Add_SourceInitialized({ $script:notchHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($NotchWin)).Handle })
$script:ncBars = @()
for ($i = 0; $i -lt 7; $i++) {
  $rc = New-Object System.Windows.Shapes.Rectangle
  $rc.Width = 3; $rc.Height = 3; $rc.RadiusX = 1.5; $rc.RadiusY = 1.5; $rc.Fill = Brush '#FA2D48'; $rc.VerticalAlignment = 'Bottom'; $rc.Margin = '1,0,1,0'
  [void]$NcSpec.Children.Add($rc); $script:ncBars += $rc
}
$script:logoAM = $null; $script:logoSP = $null; $script:logoAMTry = 0
# logo: ikon aplikasi Apple Music yang terpasang; kalau tidak ketemu, kotak merah dengan nada.
# Folder aplikasinya dicari dari registry dan dari proses Apple Music yang berjalan; Get-AppxPackage
# tidak selalu bisa dipakai di dalam MiniLirik.exe, jadi hanya cadangan terakhir.
function Load-AmLogo {
  if ($script:logoAM) { return $true }
  $dirs = @()
  try {
    $rk = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages'
    $dirs += @(Get-ChildItem $rk -ErrorAction Stop | Where-Object { $_.PSChildName -like 'AppleInc.AppleMusicWin_*' } | Sort-Object PSChildName -Descending | ForEach-Object { "$((Get-ItemProperty $_.PSPath).PackageRootFolder)" })
  } catch {}
  try { $ap = Get-Process AppleMusic -ErrorAction Stop | Select-Object -First 1; if ($ap.Path) { $dirs += Split-Path $ap.Path } } catch {}
  if (-not $dirs.Count) { try { $dirs += (Get-AppxPackage -Name 'AppleInc.AppleMusicWin' -ErrorAction Stop | Select-Object -First 1).InstallLocation } catch {} }
  foreach ($d in $dirs) {
    if (-not $d) { continue }
    $logoPng = Join-Path $d 'Images\Square44x44Logo.scale-200.png'
    if (-not (Test-Path -LiteralPath $logoPng)) { continue }
    try {
      $lb = New-Object System.Windows.Media.Imaging.BitmapImage
      $lb.BeginInit(); $lb.CacheOption = 'OnLoad'; $lb.UriSource = New-Object Uri $logoPng; $lb.DecodePixelWidth = 40; $lb.EndInit(); $lb.Freeze()
      $lib = New-Object System.Windows.Media.ImageBrush $lb; $lib.Stretch = 'Uniform'; $lib.Freeze()
      $script:logoAM = $lib
      return $true
    } catch { Log "Logo Apple Music: $_" }
  }
  $false
}
if (Load-AmLogo) { $NcLogo.Background = $script:logoAM; $NcGlyph.Visibility = 'Collapsed' }

# ---------- dua monitor: notch kedua dan jendela melayang kedua (salinan yang mengikuti tampilan utama) ----------
$NotchWin2 = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $NXaml))
$NotchWin2.Title = 'Mini Lirik Notch (monitor kedua)'
$script:N2 = @{}
foreach ($n in 'NcBox','NcRow','NcLogo','NcGlyph','NcText','NcTT','NcCnt','NcSpec','NcMore','NcArt','NcTitle','NcArtist','NcPrev','NcPlay','NcPIcon','NcNext','NcCur','NcBar','NcBarBg','NcBarFill','NcDur') { $script:N2[$n] = $NotchWin2.FindName($n) }
$script:notch2Hwnd = [IntPtr]::Zero
$NotchWin2.Add_SourceInitialized({ $script:notch2Hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($NotchWin2)).Handle })
$script:nc2Bars = @()
for ($i = 0; $i -lt 7; $i++) {
  $rc = New-Object System.Windows.Shapes.Rectangle
  $rc.Width = 3; $rc.Height = 3; $rc.RadiusX = 1.5; $rc.RadiusY = 1.5; $rc.Fill = $script:ncBars[$i].Fill; $rc.VerticalAlignment = 'Bottom'; $rc.Margin = '1,0,1,0'
  [void]$script:N2.NcSpec.Children.Add($rc); $script:nc2Bars += $rc
}

[xml]$W2Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik (monitor kedua)" Width="440" Height="200" MinWidth="280" MinHeight="96"
        WindowStyle="None" ResizeMode="CanResize" ShowInTaskbar="False" ShowActivated="False"
        Background="#7A1015" Foreground="White" UseLayoutRounding="True"
        FontFamily="Segoe UI Variable Text, Segoe UI">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="0" ResizeBorderThickness="5" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <SolidColorBrush x:Key="Fg" Color="White"/>
    <Style x:Key="IB" TargetType="Button">
      <Setter Property="Width" Value="40"/>
      <Setter Property="Height" Value="40"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="9" Opacity="0.85">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="1"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.55"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid x:Name="Root2" ClipToBounds="True">
    <Image x:Name="BgImg2" Stretch="UniformToFill" Opacity="0.3" Margin="-80">
      <Image.Effect><BlurEffect Radius="70" KernelType="Gaussian"/></Image.Effect>
    </Image>
    <Border x:Name="Shade2">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
          <GradientStop Color="#0DFFFFFF" Offset="0"/><GradientStop Color="#38000000" Offset="1"/>
        </LinearGradientBrush>
      </Border.Background>
    </Border>
    <Canvas x:Name="Amb2" IsHitTestVisible="False" ClipToBounds="True"/>
    <Canvas x:Name="SpecC2" IsHitTestVisible="False" ClipToBounds="True"/>
    <Grid x:Name="Edge2" HorizontalAlignment="Left" Width="132">
      <Border x:Name="EdgeImg2" Background="#1F000000"/>
      <Border x:Name="EdgeShine2" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Grid x:Name="EdgeVinyl2" IsHitTestVisible="False" Visibility="Collapsed"/>
      <Border x:Name="EdgeHov2" Background="#73000000" Opacity="0" IsHitTestVisible="False">
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
          <Button x:Name="W2PrevE" Style="{StaticResource IB}" Width="32" Height="32" ToolTip="Sebelumnya"><Path Fill="#FFFFFFFF" Width="16" Height="10" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/></Button>
          <Button x:Name="W2PlayE" Style="{StaticResource IB}" Width="46" Height="46" ToolTip="Putar / jeda"><Path x:Name="W2PIconE" Fill="#FFFFFFFF" Width="22" Height="22" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/></Button>
          <Button x:Name="W2NextE" Style="{StaticResource IB}" Width="32" Height="32" ToolTip="Berikutnya"><Path Fill="#FFFFFFFF" Width="16" Height="10" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/></Button>
        </StackPanel>
      </Border>
    </Grid>
    <Grid x:Name="Content2" Margin="16,14,16,4">
      <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition x:Name="ArtCol2" Width="72"/><ColumnDefinition x:Name="GapCol2" Width="14"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Grid x:Name="ArtWrap2" Width="72" Height="72" VerticalAlignment="Top">
          <Border x:Name="ArtBox2" CornerRadius="6" BorderBrush="#59FFFFFF" BorderThickness="1" Background="#1F000000"/>
          <Border x:Name="ArtShine2" CornerRadius="6" IsHitTestVisible="False" Visibility="Collapsed"/>
          <Grid x:Name="ArtVinyl2" IsHitTestVisible="False" Visibility="Collapsed"/>
          <Border x:Name="ArtHov2" CornerRadius="6" Background="#73000000" Opacity="0" IsHitTestVisible="False">
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
              <Button x:Name="W2PrevH" Style="{StaticResource IB}" Width="28" Height="30" ToolTip="Sebelumnya"><Path Fill="#FFFFFFFF" Width="14" Height="9" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/></Button>
              <Button x:Name="W2PlayH" Style="{StaticResource IB}" Width="38" Height="38" ToolTip="Putar / jeda"><Path x:Name="W2PIconH" Fill="#FFFFFFFF" Width="18" Height="18" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/></Button>
              <Button x:Name="W2NextH" Style="{StaticResource IB}" Width="28" Height="30" ToolTip="Berikutnya"><Path Fill="#FFFFFFFF" Width="14" Height="9" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/></Button>
            </StackPanel>
          </Border>
        </Grid>
        <StackPanel x:Name="Meta2" Grid.Column="2" VerticalAlignment="Center" Visibility="Collapsed">
          <TextBlock x:Name="TTitle2" FontWeight="Bold" FontSize="15" TextTrimming="CharacterEllipsis" HorizontalAlignment="Center"/>
          <TextBlock x:Name="TSub2" FontSize="14" Opacity="0.72" TextTrimming="CharacterEllipsis" HorizontalAlignment="Center"/>
        </StackPanel>
        <DockPanel x:Name="LyrPanel2" Grid.Column="2">
          <DockPanel DockPanel.Dock="Top" Height="17" Margin="0,0,0,6">
            <Border x:Name="MiniSrc2" DockPanel.Dock="Left" Width="13" Height="13" CornerRadius="6.5" Margin="0,0,6,1" VerticalAlignment="Center" Visibility="Collapsed"/>
            <TextBlock x:Name="TMini2" FontSize="11.5" Opacity="0.62" FontWeight="Medium" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
          </DockPanel>
          <Canvas x:Name="Strip2" ClipToBounds="True" Background="Transparent">
            <Canvas.OpacityMask>
              <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                <GradientStop Color="Black" Offset="0"/><GradientStop Color="Black" Offset="0.62"/><GradientStop Color="Transparent" Offset="1"/>
              </LinearGradientBrush>
            </Canvas.OpacityMask>
            <StackPanel x:Name="Lines2">
              <StackPanel.RenderTransform><TranslateTransform x:Name="LT2"/></StackPanel.RenderTransform>
            </StackPanel>
          </Canvas>
        </DockPanel>
      </Grid>
      <Grid x:Name="Prog2" Grid.Row="1" Margin="0,8,0,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="40"/><ColumnDefinition Width="*"/><ColumnDefinition Width="44"/></Grid.ColumnDefinitions>
        <TextBlock x:Name="TCur2" FontSize="12" Opacity="0.72" VerticalAlignment="Center" Typography.NumeralAlignment="Tabular" Text="0:00"/>
        <Grid x:Name="Bar2" Grid.Column="1" Height="18" Background="Transparent" Cursor="Hand" Margin="6,0">
          <Border x:Name="BarBg2" Height="4" CornerRadius="3" Background="#40FFFFFF" VerticalAlignment="Center"/>
          <Border x:Name="BarFill2" Height="4" CornerRadius="3" Background="#E6FFFFFF" HorizontalAlignment="Left" VerticalAlignment="Center" Width="0"/>
        </Grid>
        <TextBlock x:Name="TRem2" Grid.Column="2" FontSize="12" Opacity="0.72" VerticalAlignment="Center" HorizontalAlignment="Right" Typography.NumeralAlignment="Tabular" Text="-0:00"/>
      </Grid>
      <UniformGrid x:Name="Ctl2" Grid.Row="2" Columns="5" Margin="-8,2,-8,0">
        <Button x:Name="W2More" Style="{StaticResource IB}" ToolTip="Menu">
          <StackPanel Orientation="Horizontal">
            <Ellipse Width="3.6" Height="3.6" Fill="{DynamicResource Fg}" Margin="2"/><Ellipse Width="3.6" Height="3.6" Fill="{DynamicResource Fg}" Margin="2"/><Ellipse Width="3.6" Height="3.6" Fill="{DynamicResource Fg}" Margin="2"/>
          </StackPanel>
        </Button>
        <Button x:Name="W2Prev" Style="{StaticResource IB}" ToolTip="Sebelumnya"><Path Fill="{DynamicResource Fg}" Width="19" Height="12" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/></Button>
        <Button x:Name="W2Play" Style="{StaticResource IB}" ToolTip="Putar / jeda"><Path x:Name="W2PIcon" Fill="{DynamicResource Fg}" Width="22" Height="22" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/></Button>
        <Button x:Name="W2Next" Style="{StaticResource IB}" ToolTip="Berikutnya"><Path Fill="{DynamicResource Fg}" Width="19" Height="12" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/></Button>
        <Button x:Name="W2Fs" Style="{StaticResource IB}" ToolTip="Layar penuh (F11)">
          <Path Stroke="{DynamicResource Fg}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="16" Height="16" Stretch="Uniform" Data="M3 8V3h5M16 3h5v5M21 16v5h-5M8 21H3v-5"/>
        </Button>
      </UniformGrid>
    </Grid>
    <Grid x:Name="Thin2" VerticalAlignment="Bottom" Height="12" Background="Transparent" Cursor="Hand" Visibility="Collapsed">
      <Border x:Name="ThinBg2" Height="3" VerticalAlignment="Bottom" Background="#33FFFFFF"/>
      <Border x:Name="ThinFill2" Height="3" VerticalAlignment="Bottom" HorizontalAlignment="Left" Width="0" Background="#D9FFFFFF"/>
    </Grid>
    <StackPanel x:Name="WinCtl2" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,6,6,0" Opacity="0" Visibility="Collapsed">
      <StackPanel.Resources>
        <Style TargetType="Button">
          <Setter Property="Width" Value="22"/><Setter Property="Height" Value="22"/><Setter Property="Margin" Value="4,0,0,0"/>
          <Setter Property="Cursor" Value="Hand"/><Setter Property="Focusable" Value="False"/>
          <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="#59000000" CornerRadius="11"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
            <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#99000000"/></Trigger></ControlTemplate.Triggers>
          </ControlTemplate></Setter.Value></Setter>
        </Style>
      </StackPanel.Resources>
      <Button x:Name="BMinW2" ToolTip="Kecilkan ke taskbar di monitor ini"><Rectangle Fill="#FFFFFFFF" Width="9" Height="1.6"/></Button>
      <Button x:Name="BClsW2" ToolTip="Tutup di monitor ini (tampilkan lagi lewat ikon tray)"><Path Stroke="#FFFFFFFF" StrokeThickness="1.5" Width="8" Height="8" Stretch="Fill" Data="M0,0 L8,8 M8,0 L0,8"/></Button>
    </StackPanel>
  </Grid>
</Window>
'@
$Win2 = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $W2Xaml))
$script:W2 = @{}
foreach ($n in 'Root2','BgImg2','Shade2','Edge2','EdgeImg2','EdgeHov2','W2PrevE','W2PlayE','W2PIconE','W2NextE','Content2','ArtCol2','GapCol2','ArtWrap2','ArtBox2','ArtHov2','W2PrevH','W2PlayH','W2PIconH','W2NextH','Meta2','TTitle2','TSub2','LyrPanel2','MiniSrc2','TMini2','Strip2','Lines2','LT2','Prog2','TCur2','Bar2','BarBg2','BarFill2','TRem2','Ctl2','W2More','W2Prev','W2Play','W2PIcon','W2Next','W2Fs','Thin2','ThinBg2','ThinFill2','WinCtl2','BMinW2','BClsW2','Amb2','SpecC2','ArtShine2','EdgeShine2','ArtVinyl2','EdgeVinyl2') { $script:W2[$n] = $Win2.FindName($n) }
# pudar di bawah lirik jendela kedua: diukur dari tinggi kotak lirik, sama seperti jendela utama
# (dengan ukuran relatif, baris aktif ikut memudar makin jauh lagu berjalan)
$script:strip2Mask = New-Object System.Windows.Media.LinearGradientBrush; $script:strip2Mask.MappingMode = 'Absolute'
foreach ($gs in @(@('Black', 0.0), @('Black', 0.62), @('Transparent', 1.0))) { [void]$script:strip2Mask.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Colors]::($gs[0])), $gs[1])) }
$script:W2.Strip2.OpacityMask = $script:strip2Mask
$script:W2.Strip2.Add_SizeChanged({ $hh = [Math]::Max(1.0, $script:W2.Strip2.ActualHeight); $script:strip2Mask.StartPoint = New-Object System.Windows.Point 0, 0; $script:strip2Mask.EndPoint = New-Object System.Windows.Point 0, $hh })
$script:win2Hwnd = [IntPtr]::Zero

# ---------- status ----------
$SW = [Diagnostics.Stopwatch]::StartNew()
$script:cur = $null; $script:key = ''; $script:dur = 0.0; $script:playing = $false
$script:base = 0.0; $script:t0 = 0.0; $script:hold = 0; $script:propAt = -99999
$script:lyr = $null; $script:src = ''; $script:lyrCredit = $null; $script:li = -2; $script:off = 0.0
$script:lyrOn = [bool]$Cfg.lyr; $script:tall = $false; $script:fs = 16.0
$script:dragBar = $null; $script:dirty = $false; $script:amSeen = $false; $script:amRunning = $false; $script:n = 0
$script:sess = $null; $script:hover = $false; $script:userHidden = $false; $script:companion = $false
$script:taskPlaced = $false; $script:taskSup = $false; $script:applying = $false; $script:iconP = $null
$script:lyrFamily = New-Object System.Windows.Media.FontFamily 'Segoe UI'; $script:lyrWeight = [System.Windows.FontWeights]::Bold; $script:dimOp = 0.36
$script:accent = Brush '#FA2D48'
$Dash = ' ' + [char]0x2014 + ' '
$script:hwnd = [IntPtr]::Zero; $script:hue = @(357, 78, 38); $script:onBrush = Brush '#33FFFFFF'
$script:ncSup = $false; $script:ncBig = $false; $script:ncKey = ''; $script:ncIntro = 0; $script:ncW = 250.0; $script:ncLvl = 0.0; $script:ncMax = 0.1; $script:ncMin = 1.0; $script:amScreen = ''; $script:amScrAt = 0
$script:player = 'am'; $script:lastPlayer = 'am'; $script:playStart = @{ am = 0.0; sp = 0.0; yt = 0.0 }; $script:prevStat = @{}
$script:lyrAtDur = 0.0; $script:lyrChk = $true; $script:myPemb = $false
$script:plainAnc = $null; $script:autoOff = 0.0; $script:lyrDur = 0.0; $script:ytOn = $null; $script:ytOnMem = @{}; $script:ytLostAt = 0
$script:ytSkip = @{}; $script:ytProbeAt = -99999; $script:ytProbeK = ''; $script:ytLive = $false; $script:ytProc = ''; $script:ytThumb = $null; $script:ytDiagAt = -99999
$script:dragRatio = 0.0; $script:cardOn = $false; $script:next = $null; $script:nextKey = ''; $script:introUntil = 0; $script:artWait = 0
$Dot  = ' ' + [char]0x00B7 + ' '
$Dots = ([string][char]0x2022 + '  ') * 2 + [char]0x2022
$Inv  = [Globalization.CultureInfo]::InvariantCulture
$Scr  = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds

function Now-Pos { if ($script:playing) { $script:base + $SW.Elapsed.TotalSeconds - $script:t0 } else { $script:base } }
# geser waktu lirik: pengaturan untuk semua lagu + geseran khusus lagu ini
# Aeri menampilkan lirik tepat di suaranya. Supaya sama, "tampil lebih awal" tidak dipakai untuk Aeri:
# -0,15 meniadakan majunya pencarian baris, -0,06 jeda keluaran suara yang juga dihitung Aeri.
# Lirik saya dan editor tetap memakai Cfg.lead karena waktunya dibuat dengan geseran itu.
function Aeri-Exact { $script:player -eq 'yt' -and $script:ytProc -eq 'aeri' -and $script:lyr -and $script:lyr.synced -and $script:src -ne 'Lirik saya' -and -not $script:Ed }
function Lead-Now { if (Aeri-Exact) { -0.21 } else { [double]$Cfg.lead } }
function Lyr-Off { (Lead-Now) + $script:off - $script:autoOff }
function Lead-Text([double]$v) {
  if ([Math]::Abs($v) -lt 0.001) { return 'tepat' }
  ('{0:0.00} d ' -f [Math]::Abs($v)).Replace('.', ',') + $(if ($v -gt 0) { 'lebih awal' } else { 'lebih lambat' })
}
function Set-Clock([double]$p) { $script:base = $p; $script:t0 = $SW.Elapsed.TotalSeconds }
function Fmt([double]$s) { if ($s -lt 0 -or [double]::IsNaN($s)) { $s = 0 }; $s = [Math]::Floor($s); '{0}:{1:00}' -f [int][Math]::Floor($s / 60), [int]($s % 60) }
function Clamp([double]$v, [double]$a, [double]$b) { [Math]::Max($a, [Math]::Min($b, $v)) }
function Show-If($el, [bool]$on) { $el.Visibility = $(if ($on) { 'Visible' } else { 'Collapsed' }) }

# Apple Music melaporkan posisi dalam detik bulat (dibulatkan ke bawah) kira-kira tiap 1 detik.
# Waktu mulai lagu T0 ada di antara (diperbarui - posisi - 1) dan (diperbarui - posisi);
# setiap laporan baru mempersempit rentang itu. Posisi sebenarnya = sekarang - T0.
$script:segKey = ''; $script:lo = $null; $script:hi = $null; $script:lastUpd = 0
function Estimate-Pos($tl, $status, $k) {
  $raw = $tl.Position.TotalSeconds
  if ($script:player -ne 'am') {
    # pemutar lain melaporkan posisi tepat pada LastUpdatedTime; tinggal tambahkan waktu sejak itu
    if ($status -ne 'Playing') { return $raw }
    return $raw + ([DateTimeOffset]::Now - $tl.LastUpdatedTime).TotalSeconds
  }
  if ($status -ne 'Playing') { $script:segKey = ''; return $raw }
  $upd  = $tl.LastUpdatedTime.ToUnixTimeMilliseconds() / 1000.0
  $nowU = [DateTimeOffset]::Now.ToUnixTimeMilliseconds() / 1000.0
  if ($k -ne $script:segKey) { $script:segKey = $k; $script:lo = $null; $script:hi = $null; $script:lastUpd = 0 }
  if ($upd -ne $script:lastUpd) {
    $script:lastUpd = $upd
    $d = $upd - $raw
    if ($null -eq $script:lo) { $script:lo = $d - 1; $script:hi = $d }
    else {
      $nl = [Math]::Max($script:lo, $d - 1); $nh = [Math]::Min($script:hi, $d)
      if ($nl -gt $nh + 0.08) { $script:lo = $d - 1; $script:hi = $d }
      else { $script:lo = $nl; $script:hi = [Math]::Max($nh, $nl) }
    }
  }
  $nowU - (($script:lo + $script:hi) / 2)
}

# ---------- font ----------
function Get-GFont([string]$name) {
  $dir = Join-Path $FontDir ($name -replace '\s', '')
  if ((Test-Path $dir) -and (Get-ChildItem $dir -Filter *.ttf -ErrorAction SilentlyContinue)) { return $dir }
  New-Item -ItemType Directory -Force $dir | Out-Null
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $wc = New-Object System.Net.WebClient
  $wc.Headers.Add('User-Agent', 'MiniLirik/1.0')
  try {
    $css = $wc.DownloadString('https://fonts.googleapis.com/css2?family=' + $name.Replace(' ', '+') + ':wght@400;700')
    $i = 0
    foreach ($m in [regex]::Matches($css, 'url\((https://[^)]+\.ttf)\)')) { $wc.DownloadFile($m.Groups[1].Value, (Join-Path $dir "$i.ttf")); $i++ }
    if ($i -eq 0) { throw 'tidak ada file font' }
  } catch { Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue; throw } finally { $wc.Dispose() }
  $dir
}
function Resolve-Font {
  try {
    if ($Cfg.fontSrc -eq 'google') {
      $dir = Get-GFont $Cfg.font
      return New-Object System.Windows.Media.FontFamily((New-Object Uri ($dir.TrimEnd('\') + '\')), "./#$($Cfg.font)")
    }
    return New-Object System.Windows.Media.FontFamily ([string]$Cfg.font)
  } catch { Log "Font: $_"; return New-Object System.Windows.Media.FontFamily 'Segoe UI' }
}
function Apply-Font {
  $script:lyrFamily = Resolve-Font
  $script:lyrWeight = $(if ($Cfg.bold) { [System.Windows.FontWeights]::Bold } else { [System.Windows.FontWeights]::Normal })
  $script:dimOp = $(if ($Cfg.dim) { 0.36 } else { 0.62 })
  for ($i = 0; $i -lt $Lines.Children.Count; $i++) {
    $tb = $Lines.Children[$i]
    if ($null -eq $tb.Tag) { continue }
    $tb.FontFamily = $script:lyrFamily; $tb.FontWeight = $script:lyrWeight
    $tb.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
    $tb.Opacity = $(if ($i -eq $script:li) { 1.0 } else { $script:dimOp })
  }
  $TL1.FontFamily = $script:lyrFamily; $TL1.FontWeight = $script:lyrWeight
  $TL2.FontFamily = $script:lyrFamily
  Apply-Layout
  Update-SettingsPreview
}

# ---------- lirik ----------
function Parse-Lyrics([string]$txt) {
  if (-not $txt) { return $null }
  $txt = $txt.TrimStart([char]0xFEFF)
  if ($txt -match '\[\d{1,3}:\d{1,2}') {
    $off = 0.0
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($raw in ($txt -split "`r?`n")) {
      if ($raw -match '^\s*\[offset:\s*([+-]?\d+)\s*\]') { $off = [double]$Matches[1] / 1000; continue }
      $ms = [regex]::Matches($raw, '\[(\d{1,3}):(\d{1,2}(?:[.:,]\d{1,3})?)\]')
      if ($ms.Count -eq 0) { continue }
      $lm = $ms[$ms.Count - 1]
      $rest = $raw.Substring($lm.Index + $lm.Length); $wd = $null
      $wm = [regex]::Matches($rest, '<(\d+):(\d+(?:[.:]\d+)?)>')
      if ($wm.Count -ge 2 -and $ms.Count -eq 1) {
        $sb = New-Object System.Text.StringBuilder; $at = 0; $tp = 0.0; $wd = New-Object System.Collections.Generic.List[object]
        for ($k = 0; $k -le $wm.Count; $k++) {
          $to = $(if ($k -lt $wm.Count) { $wm[$k].Index } else { $rest.Length })
          $seg = $rest.Substring($at, $to - $at)
          if ($sb.Length -eq 0 -or $sb[$sb.Length - 1] -eq ' ') { $seg = $seg.TrimStart() }
          [void]$sb.Append($seg)
          if ($k -lt $wm.Count) {
            $tp = [Math]::Max($tp, [int]$wm[$k].Groups[1].Value * 60 + [double]::Parse($wm[$k].Groups[2].Value.Replace(':', '.'), $Inv) - $off)
            $wd.Add([pscustomobject]@{ t = $tp; p = $sb.Length }); $at = $to + $wm[$k].Length
          }
        }
        $text = $sb.ToString().TrimEnd()
        foreach ($x in $wd) { $x.p = [Math]::Min($x.p, $text.Length) }
      } else { $text = ([regex]::Replace($rest, '<\d+:\d+(?:[.:]\d+)?>', '')).Trim() }
      foreach ($m in $ms) {
        $t = [int]$m.Groups[1].Value * 60 + [double]::Parse($m.Groups[2].Value.Replace(':', '.').Replace(',', '.'), $Inv)
        $list.Add([pscustomobject]@{ t = [Math]::Max(0, $t - $off); text = $text; w = $wd; wf = $null; wk = ''; rl = $null })
      }
    }
    $sorted = @($list | Sort-Object t)
    # baris kosong di akhir hanya penanda lagu selesai; dibuang supaya baris terakhir tetap terang sampai habis
    $last = $sorted.Count - 1
    while ($last -ge 0 -and -not $sorted[$last].text) { $last-- }
    if ($last -ge 0) { return @{ synced = $true; lines = @($sorted[0..$last]) } }
  }
  $lines = New-Object System.Collections.Generic.List[object]; $gap = $false
  foreach ($raw in ($txt -split "`r?`n")) {
    $x = $raw.Trim()
    if (-not $x) { if ($lines.Count) { $gap = $true }; continue }
    $lines.Add([pscustomobject]@{ t = 0.0; text = $x; gap = $gap; rl = $null }); $gap = $false
  }
  if ($lines.Count) { $arr = $lines.ToArray(); return @{ synced = $false; lines = $arr; est = '' } }
  $null
}
function Line-Time([int]$i) {
  if (-not $script:lyr.synced) { Est-Plain }
  $script:lyr.lines[$i].t
}
# geseran dan patokan lirik disimpan per pemutar ("yt:Artis|Judul"), karena video YouTube sering beda
# waktunya dengan versi Apple Music/Spotify. Catatan lama tanpa awalan pemutar tetap dipakai kalau belum ada yang baru.
function Song-Key { if ($script:player -and $script:key) { "$($script:player):$($script:key)" } else { "$($script:key)" } }
# Geseran dicatat per file untuk Lirik saya, dan per versi (durasi) untuk video YouTube, supaya versi studio dan live
# yang artis|judulnya sama tidak saling menimpa. Catatan lama (tanpa durasi) tetap dibaca sebagai cadangan.
$script:lyrFile = ''
function Off-SongKey {
  $pk = Song-Key
  if ($script:player -ne 'yt' -or -not $script:key -or $script:dur -le 0) { return $pk }
  $d = [int][Math]::Round([double]$script:dur)
  foreach ($x in 0, -1, 1, -2, 2) { if ($Cfg.off.ContainsKey("$pk@$($d + $x)")) { return "$pk@$($d + $x)" } }
  "$pk@$d"
}
function Off-Key { if ($script:lyrFile -and ('Lirik saya', 'pratinjau editor') -contains "$($script:src)") { "lrc:$($script:lyrFile)" } else { Off-SongKey } }
# $txt = isi file Lirik saya. Tanda [mlgeser:0] = geseran sudah termasuk di waktu barisnya, jadi catatan lama lagu itu tidak dipakai.
function Load-Off([string]$txt) {
  $ok = Off-Key; $v = 0.0
  if ($Cfg.off.ContainsKey($ok)) { $v = [double]$Cfg.off[$ok] }
  elseif (-not ($txt -and $txt -match '(?im)^\s*\[mlgeser:')) {
    foreach ($q in (Off-SongKey), (Song-Key), "$($script:key)") { if ($q -and $Cfg.off.ContainsKey($q)) { $v = [double]$Cfg.off[$q]; break } }
  }
  $script:off = $v
}
function Anc-Str {
  $pk = Song-Key
  if ($pk -and $Cfg.anc.ContainsKey($pk)) { return "$($Cfg.anc[$pk])" }
  if ($script:key -and $Cfg.anc.ContainsKey($script:key)) { return "$($Cfg.anc[$script:key])" }
  ''
}
function Clear-Anc {
  foreach ($k in @((Song-Key), $script:key)) { if ($k -and $Cfg.anc.ContainsKey($k)) { $Cfg.anc.Remove($k); $script:dirty = $true } }
  if ($script:lyr -and -not $script:lyr.synced) { $script:lyr.est = '' }
}
function Get-Anc {
  $list = @()
  $s = Anc-Str
  if ($s) {
    foreach ($p in ($s -split ';')) {
      $q = $p -split ':'
      if ($q.Count -eq 2) { $list += [pscustomobject]@{ i = [int]$q[0]; t = [double]::Parse($q[1], $Inv) } }
    }
  }
  @($list | Sort-Object i)
}
# klik baris pada lirik tanpa waktu: baris itu sedang dinyanyikan sekarang. Patokan yang bertentangan dibuang.
function Add-Anc([int]$i, [double]$tt) {
  if (-not $script:key) { return }
  $keep = @(Get-Anc | Where-Object { $_.i -ne $i -and -not ($_.i -lt $i -and $_.t -ge $tt) -and -not ($_.i -gt $i -and $_.t -le $tt) })
  $keep += [pscustomobject]@{ i = $i; t = $tt }
  $Cfg.anc[(Song-Key)] = (@($keep | Sort-Object i | ForEach-Object { "$($_.i):" + $_.t.ToString('0.00', $Inv) }) -join ';')
  $script:dirty = $true
  Log ("Patokan lirik: baris {0} pada {1:0.0} d ({2} patokan) - {3}" -f ($i + 1), $tt, $keep.Count, $script:key)
  Sync $true
}
function Est-Plain {
  $L = $script:lyr
  if (-not $L -or $L.synced -or $script:dur -le 0) { return }
  $ancS = Anc-Str
  $sig = "$([int]$script:dur)|$ancS"
  if ($L.est -eq $sig) { return }
  $L.est = $sig
  $d = $script:dur
  $s0 = Clamp ($d * 0.09) 6 20; $s1 = $d - (Clamp ($d * 0.1) 8 25)
  if ($s1 -le $s0 + 10) { $s0 = 0; $s1 = $d }
  $n = $L.lines.Count; $w = New-Object double[] $n; $ln = New-Object double[] $n; $tot = 0.0
  for ($i = 0; $i -lt $n; $i++) {
    $w[$i] = $(if ($L.lines[$i].gap) { 22.0 } else { 0.0 }); $ln[$i] = [Math]::Max(10.0, [double]$L.lines[$i].text.Length)
    $tot += $w[$i] + $ln[$i]
  }
  $acc = 0.0; $est = New-Object double[] $n
  for ($i = 0; $i -lt $n; $i++) { $acc += $w[$i]; $est[$i] = $s0 + ($s1 - $s0) * $acc / $tot; $acc += $ln[$i] }
  $A = @(Get-Anc | Where-Object { $_.i -ge 0 -and $_.i -lt $n })
  $out = New-Object double[] $n
  for ($j = 0; $j -lt $n; $j++) {
    $pa = $null; $nb = $null
    foreach ($a in $A) { if ($a.i -le $j) { $pa = $a }; if ($a.i -ge $j -and -not $nb) { $nb = $a } }
    if ($pa -and $nb) {
      $out[$j] = $(if ($pa.i -eq $nb.i) { $pa.t } else { $pa.t + ($est[$j] - $est[$pa.i]) * ($nb.t - $pa.t) / [Math]::Max(0.01, $est[$nb.i] - $est[$pa.i]) })
    } elseif ($pa) {
      $ei = $est[$pa.i]
      $out[$j] = $(if ($s1 - $ei -gt 5 -and $s1 - $pa.t -gt 5) { $pa.t + ($est[$j] - $ei) * ($s1 - $pa.t) / ($s1 - $ei) } else { $est[$j] + $pa.t - $ei })
    } elseif ($nb) {
      $ei = $est[$nb.i]
      $out[$j] = $(if ($ei - $s0 -gt 1 -and $nb.t - $s0 -gt 1) { $s0 + ($est[$j] - $s0) * ($nb.t - $s0) / ($ei - $s0) } else { $est[$j] + $nb.t - $ei })
    } else { $out[$j] = $est[$j] }
  }
  for ($i = 0; $i -lt $n; $i++) { $L.lines[$i].t = [Math]::Max(0.0, $out[$i]) }
}
function Idx-At([double]$t) {
  $L = $script:lyr.lines; $lo = 0; $hi = $L.Count - 1; $r = -1
  while ($lo -le $hi) { $m = [int][Math]::Floor(($lo + $hi) / 2); if ($L[$m].t -le $t) { $r = $m; $lo = $m + 1 } else { $hi = $m - 1 } }
  $r
}
# ---------- huruf Latin (romanisasi) ----------
# line.rl = baris Latin (t, text, w untuk waktu per kata). Dipakai hanya kalau Cfg.rom nyala.
$RomNon = '[\p{L}-[\u0000-\u02FF\u1E00-\u1EFF\u2C60-\u2C7F\uA720-\uA7FF\uFF21-\uFF5A]]'
# baris yang sedang ditampilkan di tampilan satu baris: Latin kalau ada, kalau tidak aslinya
function Act-Line([int]$i) { $x = $script:lyr.lines[$i]; if ($Cfg.rom -and $x.rl) { $x.rl } else { $x } }
function Line-Text([int]$i) {
  if (-not $script:lyr -or $i -lt 0 -or $i -ge $script:lyr.lines.Count) { return '' }
  $t = (Act-Line $i).text
  if ($t) { $t } else { $Dots }
}
function Set-Rom($ln, [string]$s, $w) {
  $s = $s.Trim()
  if (-not $s -or $s -match $RomNon -or $s -eq $ln.text) { return }
  if (-not $w -and $ln.w -and $ln.text.Length) {
    # sumbernya hanya punya waktu untuk huruf asli: dibagi menurut panjangnya (perkiraan)
    $w = New-Object System.Collections.Generic.List[object]
    foreach ($x in $ln.w) { $w.Add([pscustomobject]@{ t = $x.t; p = [int][Math]::Round($s.Length * $x.p / $ln.text.Length) }) }
  }
  $ln.rl = [pscustomobject]@{ t = $ln.t; text = $s; w = $w; wf = $null; wk = '' }
}
# huruf Latin dari sumber lirik, dicocokkan lewat waktu barisnya
function Rom-Attach($L, [string]$lrc) {
  $R = Parse-Lyrics $lrc
  if (-not $R -or -not $R.synced -or -not $L.synced) { return }
  $at = @{}; foreach ($x in $R.lines) { $at[[int][Math]::Round($x.t * 100)] = $x }
  foreach ($x in $L.lines) { if ($x.text -match $RomNon) { $k = [int][Math]::Round($x.t * 100); foreach ($d in 0, -1, 1) { if ($at.ContainsKey($k + $d)) { Set-Rom $x $at[$k + $d].text $at[$k + $d].w; break } } } }
}
# baris yang belum punya huruf Latin dikerjakan di latar, sekali untuk tiap lirik
function Rom-Check {
  $L = $script:lyr
  if (-not $Cfg.rom -or -not $L -or $L.romAsk) { return }
  $L.romAsk = $true
  $u = @($L.lines | Where-Object { -not $_.rl -and $_.text -match $RomNon } | ForEach-Object { $_.text } | Select-Object -Unique)
  if (-not $u.Count) { return }
  $ps = [PowerShell]::Create()
  [void]$ps.AddScript($RomWorker.ToString()).AddArgument((ConvertTo-Json $u -Compress)).AddArgument($CacheDir)
  [void]$script:jobs.Add(@{ ps = $ps; h = $ps.BeginInvoke(); mode = 'latin'; key = $script:key; lyr = $L; src = $u })
}
function Rom-Done($job, $out) {
  if (-not $out -or -not [object]::ReferenceEquals($job.lyr, $script:lyr)) { return }
  $r = @(ConvertFrom-Json $out | ForEach-Object { $_ })
  if ($r.Count -ne $job.src.Count) { Log 'Huruf Latin: hasil tidak cocok, dilewati'; return }
  $map = New-Object 'System.Collections.Generic.Dictionary[string,string]'
  for ($i = 0; $i -lt $r.Count; $i++) { $map[$job.src[$i]] = "$($r[$i])" }
  $n = 0
  foreach ($x in $script:lyr.lines) { if (-not $x.rl -and $x.text -and $map.ContainsKey($x.text)) { Set-Rom $x $map[$x.text] $null; if ($x.rl) { $n++ } } }
  Log "Huruf Latin: $n baris diubah: $($script:key)"
  if ($n) { Rom-Refresh }
}
# susun ulang semua tampilan lirik
function Rom-Refresh {
  if (-not $script:lyr) { return }
  Render-Lyrics
  $script:fsLyr = 0
}
# daftar lirik (Jendela, Minimal, Layar penuh): huruf asli dengan huruf Latin kecil di bawahnya
function Rom-Under($tb, [int]$i) {
  if (-not $Cfg.rom -or $Cfg.romOnly -or -not $script:lyr -or $i -lt 0 -or $i -ge $script:lyr.lines.Count) { return }
  $x = $script:lyr.lines[$i]
  if (-not $x.rl) { return }
  $tb.Inlines.Clear()
  $tb.Inlines.Add((New-Object System.Windows.Documents.Run($x.text)))
  $tb.Inlines.Add((New-Object System.Windows.Documents.LineBreak))
  $r = New-Object System.Windows.Documents.Run($x.rl.text); $r.Tag = 'latin'; $r.FontWeight = 'Normal'
  $tb.Inlines.Add($r); Rom-Size $tb
}
function Rom-Size($tb) { foreach ($r in $tb.Inlines) { if ("$($r.Tag)" -eq 'latin') { $r.FontSize = [Math]::Max(10.0, $tb.FontSize * 0.66) } } }
# klik di tulisannya mengenai Run di dalam baris, bukan barisnya
function Rom-Hit($src) { if ($src -is [System.Windows.Documents.Run] -and $src.Parent -is [System.Windows.Controls.TextBlock]) { $src.Parent } else { $src } }
function New-Line([string]$text, $tag, [double]$op) {
  $tb = New-Object System.Windows.Controls.TextBlock
  $tb.Text = $text; $tb.TextWrapping = 'Wrap'
  $tb.FontFamily = $script:lyrFamily; $tb.FontWeight = $script:lyrWeight
  $tb.FontSize = $script:fs; $tb.Opacity = $op; $tb.Tag = $tag
  $tb.Margin = $(if ($script:tall) { '0,5,0,5' } else { '0,3,0,3' })
  if ($null -ne $tag) { $tb.Cursor = 'Hand' }
  $tb
}
function Set-TaskLines([string]$a, [string]$b, [bool]$anim) {
  if ($TL1.Text -eq $a -and $TL2.Text -eq $b) { return }
  $TL1.Text = $a; $TL2.Text = $b
  if ($anim -and $TaskWin.IsVisible) {
    $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(260)
    $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'
    $ay = New-Object System.Windows.Media.Animation.DoubleAnimation(8.0, 0.0, $d); $ay.EasingFunction = $e
    $TL1T.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
    $TL1.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, $d)))
  }
}
function Set-Message([string]$m) {
  $script:lyr = $null; $script:lyrCredit = $null; $script:li = -2; $script:lyrGen++
  $LT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null); $LT.Y = 0
  $Lines.Children.Clear()
  $tb = New-Line $m $null 0.65
  $tb.FontWeight = 'Medium'; $tb.FontFamily = 'Segoe UI Variable Text, Segoe UI'; $tb.FontSize = [Math]::Max(13, $script:fs * 0.8); $tb.Margin = '0,6,0,0'
  [void]$Lines.Children.Add($tb)
  Set-TaskLines $m '' $false
  Update-Mini
  Apply-One
}
function Render-Lyrics {
  $script:li = -2; $script:lyrGen++
  $LT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null); $LT.Y = 0
  $Lines.Children.Clear()
  for ($i = 0; $i -lt $script:lyr.lines.Count; $i++) { $tb = New-Line (Line-Text $i) $i $script:dimOp; Rom-Under $tb $i; [void]$Lines.Children.Add($tb) }
  if ($script:lyrCredit) {
    $cb = New-Object System.Windows.Controls.TextBlock; $cb.HorizontalAlignment = 'Center'; $cb.TextAlignment = 'Center'; $cb.TextWrapping = 'Wrap'; $cb.FontSize = [Math]::Max(10, $script:fs * 0.42); $cb.Opacity = 0.68; $cb.Margin = '0,9,0,2'
    $lh = New-Object System.Windows.Documents.Hyperlink; $lh.Inlines.Add((New-Object System.Windows.Documents.Run('Lyrics from Unison'))); $lh.NavigateUri = [Uri]('https://unison.betterlyrics.org/song/' + $script:lyrCredit.videoId)
    $lh.Add_RequestNavigate({ param($s, $e) try { Start-Process $e.Uri.AbsoluteUri } catch {}; $e.Handled = $true })
    [void]$cb.Inlines.Add($lh)
    if ($script:lyrCredit.name) {
      [void]$cb.Inlines.Add((New-Object System.Windows.Documents.Run(' - submitted by ')))
      $sh = New-Object System.Windows.Documents.Hyperlink; $sh.Inlines.Add((New-Object System.Windows.Documents.Run("$($script:lyrCredit.name)")))
      if ($script:lyrCredit.key) { $sh.NavigateUri = [Uri]('https://unison.betterlyrics.org/curator/' + $script:lyrCredit.key); $sh.Add_RequestNavigate({ param($s, $e) try { Start-Process $e.Uri.AbsoluteUri } catch {}; $e.Handled = $true }) }
      [void]$cb.Inlines.Add($sh)
    }
    [void]$Lines.Children.Add($cb)
  }
  Update-Mini
  $Lines.UpdateLayout()
  Apply-One
  Sync $true
  Rom-Check
}
function Update-Mini {
  if (-not $script:cur) { $TMini.Text = ''; return }
  $s = $script:cur.title + $(if ($script:cur.artist) { $Dot + $script:cur.artist } else { '' })
  if ($script:lyr -and -not $script:lyr.synced) { $s += $Dot + 'lirik perkiraan, klik baris' }
  $TMini.Text = $s
}
function Fade($el, [double]$to, [int]$ms = 320) {
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation($to, [System.Windows.Duration][TimeSpan]::FromMilliseconds($ms))
  $el.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $a)
}
function Sync([bool]$force) {
  if (-not $script:lyr) { return }
  $t = (Now-Pos) + (Lyr-Off)
  if ($script:lyr.synced) { $idx = Idx-At ($t + 0.15) }
  else { if ($script:dur -le 0) { return }; Est-Plain; $idx = Idx-At $t }
  if ($idx -eq $script:li -and -not $force) { return }
  $changed = $idx -ne $script:li
  $kids = $Lines.Children
  if ($script:li -ge 0 -and $script:li -lt $kids.Count) { Fade $kids[$script:li] $script:dimOp }
  $script:li = $idx
  if ($idx -ge 0 -and $idx -lt $kids.Count) { Fade $kids[$idx] 1.0 }
  if (-not $script:cardOn) {
    if ($idx -lt 0) { Set-TaskLines $Dots (Line-Text 0) $changed } else { Set-TaskLines (Line-Text $idx) (Line-Text ($idx + 1)) $changed }
  }
  if (($changed -or $force) -and $script:OneBox -and $script:OneBox.Visibility -eq 'Visible') { Set-One }
  if (-not $Win.IsVisible) { return }
  $target = if ($idx -gt 0 -and $Strip.ActualHeight -gt 100) { $idx - 1 } else { $idx }
  $y = 0
  if ($target -ge 0 -and $target -lt $kids.Count) { $y = $kids[$target].TranslatePoint((New-Object System.Windows.Point 0, 0), $Lines).Y }
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation((-$y), [System.Windows.Duration][TimeSpan]::FromMilliseconds($(if ($force) { 1 } else { 380 })))
  $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'; $a.EasingFunction = $e
  $LT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
}
function Norm-Name($s) { ("$s".ToLowerInvariant() -replace '[^\p{L}\p{N}]', '') }
function YT-Fix([string]$a, [string]$ti) {
  Log "YouTube: lagu dikenali dari judul dan durasi: $a - $ti ($($script:key))"
  $script:cur.artist = $a; if ($ti) { $script:cur.title = $ti }
  $TTitle.Text = $script:cur.title; $TSub.Text = $a; $TTit.Text = $script:cur.title; $TArtist.Text = $a
  $NcTitle.Text = $script:cur.title; $NcArtist.Text = $a; $script:fsKey = ''
  Start-Art
}
function Apply-LyricsJson($json) {
  if (-not $json) { if (My-NearApply) { return }; Set-Message 'Gagal mengambil lirik. Cek internet, lalu pilih "Cari ulang lirik" di menu.'; return }
  $j = $json | ConvertFrom-Json
  $script:axVid = $(if ($j.vid -and -not $j.ax) { "$($j.vid)" } else { '' }); $script:axKey = $script:key; $script:axNow = "$($j.vid)"; $script:axSig = "$($j.sig)"; $script:axRon = $null
  $script:lyrDur = $(if ($j.dur) { [double]$j.dur } else { 0.0 })
  if ($j.found -and ($j.synced -or $j.plain)) {
    $L = Parse-Lyrics $(if ($j.synced) { $j.synced } else { $j.plain })
    if ($L) {
      if ($j.roman) { Rom-Attach $L "$($j.roman)" }
      if ($script:player -eq 'yt' -and $j.ar -and $script:cur -and -not $script:cur.sure -and (Norm-Name $j.ar) -ne (Norm-Name $script:cur.artist)) { YT-Fix "$($j.ar)" "$($j.ti)" }
    $script:lyr = $L; $script:src = $j.source; $script:lyrCredit = $j.credit
    if ($script:lyrFile) { $script:lyrFile = ''; Load-Off '' }
    Render-Lyrics; return
    }
  }
  if ($j.found -and $j.instrumental) { Set-Message 'Instrumental, tanpa lirik'; return }
  if (My-NearApply) { return }
  if ($script:player -eq 'yt' -and $script:cur -and $script:cur.music) {
    Log "YouTube: lirik tidak ditemukan, lagu tetap diikuti: $($script:key)"
    Set-Message 'Lirik lagu ini belum ditemukan. Buat sendiri lewat menu "Buat / perbaiki lirik...".'; return
  }
  if ($script:player -eq 'yt') {
    $script:ytSkip[$script:key] = $true; $script:ytProbeAt = -99999; $script:propAt = -99999
    Log "YouTube: bukan lagu atau lirik tidak ada, tidak diikuti: $($script:key)"
    return
  }
  Set-Message 'Lirik lagu ini belum ditemukan. Buat sendiri lewat menu "Buat / perbaiki lirik...".'
}

# ---------- sampul & warna ----------
function HslToRgb([double]$h, [double]$s, [double]$l) {
  $s /= 100; $l /= 100
  $c = (1 - [Math]::Abs(2 * $l - 1)) * $s; $hp = (($h % 360) + 360) % 360 / 60; $x = $c * (1 - [Math]::Abs($hp % 2 - 1))
  $r, $g, $b = switch ([int][Math]::Floor($hp)) { 0 { $c, $x, 0 } 1 { $x, $c, 0 } 2 { 0, $c, $x } 3 { 0, $x, $c } 4 { $x, 0, $c } default { $c, 0, $x } }
  $m = $l - $c / 2
  [System.Windows.Media.Color]::FromRgb([byte](($r + $m) * 255), [byte](($g + $m) * 255), [byte](($b + $m) * 255))
}
function Set-Hue([double]$h, [double]$s, [double]$l) {
  $script:hue = @($h, $s, $l)
  $c1 = HslToRgb $h $s $l; $c2 = HslToRgb ($h + 10) $s ([Math]::Max(12, $l - 13))
  if ("$($Cfg.theme)" -ne 'gelap' -and "$($Cfg.theme)" -ne 'terang') {
    $rb = $Root.Background; $wb = $Win.Background
    if ($rb -is [System.Windows.Media.LinearGradientBrush] -and -not $rb.IsFrozen -and $rb.GradientStops.Count -eq 2 -and $wb -is [System.Windows.Media.SolidColorBrush] -and -not $wb.IsFrozen) {
      $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(800)
      $rb.GradientStops[0].BeginAnimation([System.Windows.Media.GradientStop]::ColorProperty, (New-Object System.Windows.Media.Animation.ColorAnimation($c1, $d)))
      $rb.GradientStops[1].BeginAnimation([System.Windows.Media.GradientStop]::ColorProperty, (New-Object System.Windows.Media.Animation.ColorAnimation($c2, $d)))
      $wb.BeginAnimation([System.Windows.Media.SolidColorBrush]::ColorProperty, (New-Object System.Windows.Media.Animation.ColorAnimation($c2, $d)))
    } else {
      $Root.Background = New-Object System.Windows.Media.LinearGradientBrush($c1, $c2, (New-Object System.Windows.Point 0, 0), (New-Object System.Windows.Point 1, 1))
      $Win.Background = New-Object System.Windows.Media.SolidColorBrush($c2)
    }
  }
  $script:accent = New-Object System.Windows.Media.SolidColorBrush (HslToRgb $h ([Math]::Max($s, 70)) 60)
  $TAccent.Background = $script:accent; $TBarFill.Background = $script:accent
}
function Glass-K([bool]$dark) { $k = [int]$Cfg.glassK; if ($k -lt 0) { $k = $(if ($dark) { 25 } else { 35 }) }; [Math]::Max(0, [Math]::Min(95, $k)) }
function Apply-Theme {
  # warna = latar dari warna sampul; gelap/terang = kaca buram bawaan Windows 11
  $th = "$($Cfg.theme)"; if ($th -ne 'gelap' -and $th -ne 'terang') { $th = 'warna' }
  $glass = $th -ne 'warna'; $dark = $th -ne 'terang'
  $fg = $(if ($dark) { 'FFFFFF' } else { '16181D' })
  $Win.Resources['Fg'] = (Brush "#FF$fg").PSObject.BaseObject; $Win.Foreground = Brush "#FF$fg"
  $BarBg.Background = Brush "#40$fg"; $BarFill.Background = Brush "#E6$fg"
  $ThinBg.Background = Brush "#33$fg"; $ThinFill.Background = Brush "#D9$fg"
  $script:onBrush = Brush $(if ($dark) { '#33FFFFFF' } else { '#1F000000' })
  $MinInfo.Background = Brush $(if ($dark) { '#40000000' } else { '#73FFFFFF' })
  $ArtBox.BorderBrush = Brush $(if ($dark) { '#59FFFFFF' } else { '#26000000' })
  $NextCard.Background = Brush $(if ($dark) { '#59000000' } else { '#C7FFFFFF' })
  $NextCard.BorderBrush = Brush $(if ($dark) { '#29FFFFFF' } else { '#1F000000' })
  Show-If $BgImg (-not $glass); Show-If $Shade ($th -ne 'terang')
  $wc = [System.Windows.Shell.WindowChrome]::GetWindowChrome($Win)
  if ($wc) { $wc.GlassFrameThickness = New-Object System.Windows.Thickness $(if ($glass) { -1 } else { 0 }) }
  if ($glass) {
    $Win.Background = [System.Windows.Media.Brushes]::Transparent
    # kepekatan kaca dari Pengaturan (-1 = bawaan: gelap 25%, terang 35%)
    $gk = Glass-K $dark
    $Root.Background = Brush ('#{0:X2}{1}' -f [int][Math]::Round($gk * 2.55), $(if ($dark) { '0E1016' } else { 'FFFFFF' }))
  } else { Set-Hue $script:hue[0] $script:hue[1] $script:hue[2] }
  # kaca yang sangat tipis: lirik dan judul diberi bayangan halus supaya tetap terbaca
  $LyrPanel.Effect = $null; $Meta.Effect = $null
  if ($glass -and (Glass-K $dark) -lt 20) {
    $fx = New-Object System.Windows.Media.Effects.DropShadowEffect; $fx.ShadowDepth = 0; $fx.BlurRadius = 6; $fx.Opacity = 0.75
    $fx.Color = $(if ($dark) { [System.Windows.Media.Colors]::Black } else { [System.Windows.Media.Colors]::White }); $fx.Freeze()
    $LyrPanel.Effect = $fx; $Meta.Effect = $fx
  }
  Apply-Fx
  if ($script:hwnd -ne [IntPtr]::Zero) {
    $src = [System.Windows.Interop.HwndSource]::FromHwnd($script:hwnd)
    if ($src) { $src.CompositionTarget.BackgroundColor = $(if ($glass) { [System.Windows.Media.Colors]::Transparent } else { [System.Windows.Media.Colors]::Black }) }
    [MiniWin]::Backdrop($script:hwnd, $glass, $dark)
  }
  Apply-Layout
}
function Set-Tint($bmp) {
  # warna rata-rata sampul (piksel berwarna lebih berbobot) untuk tema, dan tiga warna per bagian kiri/tengah/kanan untuk ambient
  try {
    $fc = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap($bmp, [System.Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $tb = New-Object System.Windows.Media.Imaging.TransformedBitmap($fc, (New-Object System.Windows.Media.ScaleTransform (24.0 / $fc.PixelWidth), (24.0 / $fc.PixelHeight)))
    $pw = $tb.PixelWidth; $ph = $tb.PixelHeight
    $px = New-Object byte[] ($pw * $ph * 4); $tb.CopyPixels($px, $pw * 4, 0)
    $all = @(0.0, 0.0, 0.0, 0.0)
    $band = @(@(0.0, 0.0, 0.0, 0.0), @(0.0, 0.0, 0.0, 0.0), @(0.0, 0.0, 0.0, 0.0))
    for ($yy = 0; $yy -lt $ph; $yy++) {
      for ($xx = 0; $xx -lt $pw; $xx++) {
        $o = ($yy * $pw + $xx) * 4
        $cb = [double]$px[$o]; $cg = [double]$px[$o + 1]; $cr = [double]$px[$o + 2]
        $wt = ([Math]::Max($cr, [Math]::Max($cg, $cb)) - [Math]::Min($cr, [Math]::Min($cg, $cb))) / 255.0 + 0.04
        $all[0] += $cr * $wt; $all[1] += $cg * $wt; $all[2] += $cb * $wt; $all[3] += $wt
        $bd = $band[[Math]::Min(2, [int][Math]::Floor($xx * 3 / $pw))]
        $bd[0] += $cr * $wt; $bd[1] += $cg * $wt; $bd[2] += $cb * $wt; $bd[3] += $wt
      }
    }
    $vr = $all[0] / $all[3] / 255; $vg = $all[1] / $all[3] / 255; $vb = $all[2] / $all[3] / 255
    $mx = [Math]::Max($vr, [Math]::Max($vg, $vb)); $mn = [Math]::Min($vr, [Math]::Min($vg, $vb)); $dd = $mx - $mn
    $hue = 357; $sat = 0
    if ($dd -gt 0) {
      $sat = $dd / (1 - [Math]::Abs($mx + $mn - 1)) * 100
      $hue = if ($mx -eq $vr) { 60 * ((($vg - $vb) / $dd) % 6) } elseif ($mx -eq $vg) { 60 * (($vb - $vr) / $dd + 2) } else { 60 * (($vr - $vg) / $dd + 4) }
      if ($hue -lt 0) { $hue += 360 }
    }
    Set-Hue $hue (Clamp $sat 58 85) 36
    $cols = foreach ($bd in $band) {
      $r = $bd[0] / $bd[3]; $g = $bd[1] / $bd[3]; $b = $bd[2] / $bd[3]
      # lebih jenuh dan cukup terang supaya terlihat sebagai cahaya, bukan abu-abu
      $gy = ($r + $g + $b) / 3; $r = $gy + ($r - $gy) * 1.5; $g = $gy + ($g - $gy) * 1.5; $b = $gy + ($b - $gy) * 1.5
      $top = [Math]::Max(1.0, [Math]::Max($r, [Math]::Max($g, $b))); $k = $(if ($top -lt 215) { 215 / $top } else { 1.0 })
      [System.Windows.Media.Color]::FromRgb([byte](Clamp ($r * $k) 0 255), [byte](Clamp ($g * $k) 0 255), [byte](Clamp ($b * $k) 0 255))
    }
    Set-AmbColors @($cols)
  } catch { Set-Hue 357 78 38 }
}
function Set-Art($path) {
  if (-not $path -or -not (Test-Path $path)) { return }
  try {
    $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
    $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.CreateOptions = 'IgnoreImageCache'; $bmp.UriSource = New-Object Uri $path; $bmp.EndInit(); $bmp.Freeze()
    $ib = New-Object System.Windows.Media.ImageBrush $bmp; $ib.Stretch = 'UniformToFill'
    # sampul di jendela utama memakai salinan brush sendiri supaya efek zoom tidak ikut ke taskbar dan notch
    $ib2 = $ib.Clone(); $script:artBrush = $ib2
    $ArtBox.Background = $ib2; $TArt.Background = $ib; $EdgeImg.Background = $ib2; $BgImg.Source = $bmp; $NcArt.Background = $ib
    $script:artWait = 0; Fade $ArtBox 1.0 450; Fade $EdgeImg 1.0 450
    Set-Tint $bmp
    Apply-ArtBrushFx
  } catch { Log "Sampul: $_" }
}
function Set-NextArt($path) {
  if (-not $path -or -not (Test-Path $path)) { return }
  try {
    $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
    $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.UriSource = New-Object Uri $path; $bmp.DecodePixelWidth = 96; $bmp.EndInit(); $bmp.Freeze()
    $ib = New-Object System.Windows.Media.ImageBrush $bmp; $ib.Stretch = 'UniformToFill'
    $NArt.Background = $ib
  } catch {}
}
function Fill-Card {
  $n = $script:next
  if ($n -and $n.title) {
    $NKick.Text = 'BERIKUTNYA'; $NKick.FontSize = 10; $NTitle.Text = "$($n.title)"; $NSub.Text = "$($n.artist)"
    Show-If $NArt $true; Show-If $NTitle $true; Show-If $NSub ([bool]$n.artist)
  } else {
    $NKick.Text = 'LAGU SEGERA BERGANTI'; $NKick.FontSize = 12; $NTitle.Text = ''; $NSub.Text = ''
    Show-If $NArt $false; Show-If $NTitle $false; Show-If $NSub $false
  }
}
function Show-Card([double]$left) {
  $script:cardOn = $true
  Fill-Card
  $NextCard.Visibility = 'Visible'
  $e = New-Object System.Windows.Media.Animation.BackEase; $e.EasingMode = 'EaseOut'; $e.Amplitude = 0.3
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation(40.0, 0.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(480)); $a.EasingFunction = $e
  $NCT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
  Fade $NextCard 1.0 300
  $NRing.BeginAnimation([System.Windows.Shapes.Shape]::StrokeDashOffsetProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 32.04, [System.Windows.Duration][TimeSpan]::FromSeconds([Math]::Max(0.2, $left)))))
}
function Hide-Card {
  if (-not $script:cardOn) { return }
  $script:cardOn = $false
  $NCT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(30.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(260))))
  Fade $NextCard 0.0 240
  if ($script:lyr) { $i = [Math]::Max(0, $script:li); Set-TaskLines (Line-Text $i) (Line-Text ($i + 1)) $false }
}
function Start-Intro($t) {
  $ITitle.Text = "$($t.title)"; $IArtist.Text = "$($t.artist)"
  $ITitle.FontFamily = $script:lyrFamily; $ITitle.FontSize = [Math]::Round($script:fs * 1.2)
  Fade $Strip 0.0 200; if ($script:OneBox) { Fade $script:OneBox 0.0 200 }
  $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation(12.0, 0.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(450)); $a.EasingFunction = $e
  $IT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
  Fade $Intro 1.0 400
  $script:introUntil = $SW.ElapsedMilliseconds + 2400
}
function Clear-Art {
  $ArtBox.Background = Brush '#1F000000'; $TArt.Background = Brush '#33FFFFFF'; $NcArt.Background = Brush '#33FFFFFF'; $EdgeImg.Background = Brush '#1F000000'; $BgImg.Source = $null
  Set-Hue 357 78 38; $script:accent = Brush '#FA2D48'; $TAccent.Background = $script:accent; $TBarFill.Background = $script:accent
  $script:artBrush = $null; Apply-ArtBrushFx
}

# ---------- tata letak jendela utama ----------
function Set-Cell($el, $row, $col, $rowSpan, $colSpan) {
  [System.Windows.Controls.Grid]::SetRow($el, $row); [System.Windows.Controls.Grid]::SetColumn($el, $col)
  [System.Windows.Controls.Grid]::SetRowSpan($el, $rowSpan); [System.Windows.Controls.Grid]::SetColumnSpan($el, $colSpan)
}
function Is-Minimal { $Cfg.floatStyle -eq 'minimal' }
function Apply-Style {
  # Jendela: tombol & progres di bawah. Minimal: tombol muncul di sampul saat diarahkan mouse.
  $script:applying = $true
  $min = Is-Minimal
  $bottom = $Win.Top + $Win.Height
  Show-If $ProgGrid (-not $min); Show-If $CtlGrid (-not $min)
  Show-If $ThinBar $min; Show-If $MinInfo $min
  # di Minimal garis progres ada di tepi bawah: tepi bawah tidak dipakai untuk mengubah ukuran supaya garisnya bisa diklik
  $wcr = [System.Windows.Shell.WindowChrome]::GetWindowChrome($Win)
  if ($wcr) { $wcr.ResizeBorderThickness = $(if ($min) { New-Object System.Windows.Thickness 5, 5, 5, 0 } else { New-Object System.Windows.Thickness 5 }) }
  $Win.MinHeight = $(if ($min) { 100 } else { 168 })
  $Win.Width  = [double]$(if ($min) { $Cfg.mW } else { $Cfg.jW })
  $Win.Height = [double]$(if ($min) { $Cfg.mH } else { $Cfg.jH })
  if ($script:styled) { $Win.Top = $bottom - $Win.Height }; $script:styled = $true
  $script:applying = $false
  Apply-Layout
  Update-Hover
}
function Apply-Layout {
  $w = $Win.ActualWidth; $h = $Win.ActualHeight
  if ($w -le 0) { $w = $Win.Width; $h = $Win.Height }
  $min = Is-Minimal
  $script:tall = $h -ge 290
  $base = [double]$Cfg.size
  $edge = (-not $script:tall) -and "$($Cfg.cover)" -ne 'A'
  $pad = $(if ($min) { 14 } else { 16 })
  $es = 0
  if ($edge) { $es = [Math]::Floor([Math]::Min($h, $w * 0.45)); $EdgeArt.Width = $es }
  Show-If $EdgeArt $edge
  $Content.Margin = New-Object System.Windows.Thickness (($es + $pad), $(if ($min) { 12 } else { 14 }), $pad, $(if ($min) { 12 } else { 4 }))
  $ThinBar.Margin = New-Object System.Windows.Thickness $es, 0, 0, 0
  $GapCol.Width = New-Object System.Windows.GridLength $(if ($edge) { 0 } else { 14 })
  Show-If $ArtWrap (-not $edge)
  if ($script:tall) {
    $as = Clamp ($w * 0.15) 56 84
    $ArtWrap.Width = $as; $ArtWrap.Height = $as; $ArtCol.Width = New-Object System.Windows.GridLength $as
    Set-Cell $ArtWrap 0 0 1 1; Set-Cell $Meta 0 2 1 1; Set-Cell $LyrPanel 1 0 1 3
    Set-Cell $MinNav 0 2 1 1; $MinNav.HorizontalAlignment = 'Right'; $MinNav.VerticalAlignment = 'Center'; $MinNav.Margin = '0'
    $LyrPanel.Margin = '0,14,0,0'
    foreach ($t in $TTitle, $TSub, $TBadge) { $t.HorizontalAlignment = 'Left' }
    $TTitle.FontSize = Clamp ($w * 0.04) 15 22; $TSub.FontSize = Clamp ($w * 0.034) 13 18
    Show-If $Meta $true; Show-If $TMini $false
    $script:fs = ($base / 16) * (Clamp ([Math]::Min($w * 0.062, $h * 0.068)) 20 48)
  } else {
    if ($edge) { $as = 0 }
    else {
      # sampul A: sebesar ruang yang tersedia di area atas
      $avail = $(if ($min) { $h - 24 } else { $h - 18 - 26 - 42 })
      $as = [Math]::Floor((Clamp ([Math]::Min($avail, $w * 0.3)) 56 150))
    }
    $ArtWrap.Width = $as; $ArtWrap.Height = $as; $ArtCol.Width = New-Object System.Windows.GridLength $as
    Set-Cell $ArtWrap 0 0 2 1; Set-Cell $Meta 0 2 2 1; Set-Cell $LyrPanel 0 2 2 1
    Show-If $MinNav $false
    $LyrPanel.Margin = '0'
    foreach ($t in $TTitle, $TSub, $TBadge) { $t.HorizontalAlignment = 'Center' }
    $TTitle.FontSize = 15; $TSub.FontSize = 14
    Show-If $Meta (-not $script:lyrOn); Show-If $TMini $true
    $script:fs = $base * $(if ($min) { 1.08 } else { 1.0 }) * (Clamp ($w / 440) 0.9 1.5)
  }
  if ($min -and $script:tall) { Show-If $MinNav $true }
  if (-not $min) { Show-If $MinNav $false }
  Show-If $ArtHover ($min -and -not $edge); Show-If $EdgeHover ($min -and $edge)
  Show-If $BPrevH (-not $script:tall); Show-If $BNextH (-not $script:tall)
  Show-If $LyrPanel $script:lyrOn
  $BLyr.Background = $(if ($script:lyrOn) { $script:onBrush } else { [System.Windows.Media.Brushes]::Transparent })
  $BLyr2.Background = $BLyr.Background
  foreach ($tb in $Lines.Children) {
    if ($null -ne $tb.Tag) { $tb.FontSize = $script:fs; Rom-Size $tb; $tb.Margin = $(if ($script:tall) { '0,5,0,5' } else { '0,3,0,3' }) }
    else { $tb.FontSize = [Math]::Max(13, $script:fs * 0.8) }
  }
  $cl = $(if ($script:tall) { $pad } elseif ($edge) { $es + $pad } else { $pad + $ArtWrap.Width + 14 })
  $NextCard.Margin = New-Object System.Windows.Thickness ([Math]::Max(6, $cl - 6)), 0, 8, $(if ($min) { 10 } else { 76 })
  if ($script:OneTB) { $script:OneTB.FontSize = $script:fs * 1.05; $script:OneTB.FontFamily = $script:lyrFamily; $script:OneTB.FontWeight = $script:lyrWeight }
  $Lines.Width = [Math]::Max(10, $Strip.ActualWidth)
  $Lines.UpdateLayout()
  Sync $true
}
function Update-Hover {
  if (-not (Is-Minimal)) { return }
  $hv = $script:hover
  $show = $hv -or -not $script:playing
  foreach ($ov in $ArtHover, $EdgeHover) { Fade $ov $(if ($show) { 1.0 } else { 0.0 }) 180; $ov.IsHitTestVisible = $show }
  Fade $MinInfo $(if ($hv) { 1.0 } else { 0.0 }) 180
  $MinNav.Opacity = 1; $MinNav.IsHitTestVisible = $true; $MinInfo.IsHitTestVisible = $hv
  $ThinBg.Height = $(if ($hv) { 5 } else { 3 }); $ThinFill.Height = $ThinBg.Height
}
$Win.Add_SizeChanged({
  if (-not $script:applying) {
    if (Is-Minimal) { $Cfg.mW = $Win.Width; $Cfg.mH = $Win.Height } else { $Cfg.jW = $Win.Width; $Cfg.jH = $Win.Height }
    $script:dirty = $true
  }
  Apply-Layout
})
$Win.Add_LocationChanged({ $script:dirty = $true })
$Win.Add_MouseEnter({ $script:hover = $true; Update-Hover; $WinCtl.Visibility = 'Visible'; Fade $WinCtl 1.0 160 })
$Win.Add_MouseLeave({ $script:hover = $false; Update-Hover; Fade $WinCtl 0.0 220 })
$BMinW.Add_Click({ Win-Ctl (Win-Which) (Min-To) })
$BClsW.Add_Click({ Win-Ctl (Win-Which) 'off' })
$Strip.Add_SizeChanged({ $Lines.Width = [Math]::Max(10, $Strip.ActualWidth); $Lines.UpdateLayout(); Sync $true })

# ---------- tata letak taskbar ----------
# tombol sebelumnya/berikutnya di taskbar muncul saat mouse diarahkan, menumpuk di ujung kanan lirik (lirik tidak bergeser);
# ujung lirik di bawah tombol dipudarkan
function Set-TaskHover($m, [bool]$on) {
  $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(160)
  foreach ($b in $m.TBPrev, $m.TBNext) {
    if ($on) { $b.Visibility = 'Visible' }
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation($(if ($on) { 1.0 } else { 0.0 }), $d)
    if (-not $on) { $bb = $b; $a.Add_Completed({ if ($bb.Opacity -lt 0.05) { $bb.Visibility = 'Collapsed' } }.GetNewClosure()) }
    $b.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $a)
  }
  $sp = $m.TLyrSP; $w = $sp.ActualWidth
  if ($on -and $w -gt 120) {
    $k0 = [Math]::Max(0.0, ($w - 100) / $w); $k1 = [Math]::Max($k0, ($w - 64) / $w)
    $g = New-Object System.Windows.Media.LinearGradientBrush; $g.StartPoint = '0,0'; $g.EndPoint = '1,0'
    $cb = [System.Windows.Media.Colors]::Black; $ct = [System.Windows.Media.Colors]::Transparent
    foreach ($s in @(@(0.0, $cb), @($k0, $cb), @($k1, $ct), @(1.0, $ct))) { [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop($s[1], [double]$s[0]))) }
    $sp.OpacityMask = $g
  } else { $sp.OpacityMask = $null }
}
$script:T1 = @{ TBPrev = $TBPrev; TBNext = $TBNext; TLyrSP = $TLyrSP }
$TBox.Add_MouseEnter({ Set-TaskHover $script:T1 $true })
$TBox.Add_MouseLeave({ Set-TaskHover $script:T1 $false })
function Apply-TaskLayout([double]$w) {
  $volOk = $true
  Show-If $TBList ($w -ge 820); Show-If $TBVol ($w -ge 820 -and $volOk)
  Show-If $TProgCol ($w -ge 700)
  Show-If $TTitleCol ($w -ge 560)
  $small = $TaskWin.Height -lt 44
  $TL1.FontSize = $(if ($small) { 13 } else { 14 }); $TL2.FontSize = $(if ($small) { 11 } else { 12 })
}
# ruang kosong terlebar di satu taskbar; hasilnya posisi jendela (satuan WPF) dan kotak taskbar (piksel)
function Gap-Rect([string]$bar) {
  $parts = $bar.Split('|')
  $tb = @($parts[0].Split(',') | ForEach-Object { [int]$_ })
  if ($tb.Count -lt 4 -or ($tb[3] - $tb[1]) -gt ($tb[2] - $tb[0])) { return $null }   # taskbar vertikal: tidak didukung
  $occ = @()
  if ($parts.Count -gt 1 -and $parts[1]) { $occ = @($parts[1].Split(';') | ForEach-Object { $p = $_.Split(','); , @([int]$p[0], [int]$p[1]) } | Sort-Object { $_[0] }) }
  $pad = 8; $gaps = @(); $x = $tb[0]
  foreach ($o in $occ) { if ($o[0] - $pad -gt $x) { $gaps += , @($x, ($o[0] - $pad)) }; $x = [Math]::Max($x, $o[1] + $pad) }
  if ($tb[2] -gt $x) { $gaps += , @($x, $tb[2]) }
  $best = $null; foreach ($g in $gaps) { if (-not $best -or ($g[1] - $g[0]) -gt ($best[1] - $best[0])) { $best = $g } }
  $scale = $Scr.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
  if (-not $best -or ($best[1] - $best[0]) -lt 260 * $scale) { return $null }
  $wpx = [Math]::Min($best[1] - $best[0] - 8 * $scale, 980 * $scale)
  $xpx = $best[0] + ($best[1] - $best[0] - $wpx) / 2
  @{ L = $xpx / $scale; T = $tb[1] / $scale; W = $wpx / $scale; H = ($tb[3] - $tb[1]) / $scale; tb = $tb }
}
function Set-TaskRect($w, $r, [bool]$two) {
  if ([double]::IsNaN($w.Left) -or [double]::IsNaN($w.Top) -or [Math]::Abs($w.Left - $r.L) -gt 1 -or [Math]::Abs($w.Width - $r.W) -gt 1 -or [Math]::Abs($w.Top - $r.T) -gt 1 -or [Math]::Abs($w.Height - $r.H) -gt 1) {
    $w.Left = $r.L; $w.Top = $r.T; $w.Width = $r.W; $w.Height = $r.H
    if ($two) { Apply-TaskLayout2 $r.W } else { Apply-TaskLayout $r.W }
  }
}
function Place-Task([string]$res) {
  if (-not $res) { return }
  $bars = @($res.Split('#') | Where-Object { $_ })
  $sec = $(if ($bars.Count -gt 1) { $bars[1] } else { '' })
  $m = Task-Mon
  $r1 = Gap-Rect $(if ($m -eq 's' -and $sec) { $sec } else { $bars[0] })
  $script:taskPlaced = [bool]$r1
  if ($r1) { Set-TaskRect $TaskWin $r1 $false; $script:taskB1 = $r1.tb }
  $r2 = $(if ($m -eq 'b' -and $sec) { Gap-Rect $sec } else { $null })
  $script:taskPlaced2 = [bool]$r2
  if ($r2) { Set-TaskRect $TaskWin2 $r2 $true; $script:taskB2 = $r2.tb }
  Update-Visibility
}
# ---------- pemutar yang diikuti ----------
function Get-SpotifyLogo {
  try {
    $exe = $null
    $p = Get-Process -Name Spotify -ErrorAction SilentlyContinue | Where-Object { $_.Path } | Select-Object -First 1
    if ($p) { $exe = $p.Path } elseif (Test-Path "$env:APPDATA\Spotify\Spotify.exe") { $exe = "$env:APPDATA\Spotify\Spotify.exe" }
    if ($exe) {
      $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($exe)
      $bs = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ico.Handle, [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
      $bs.Freeze()
      $ib = New-Object System.Windows.Media.ImageBrush $bs; $ib.Stretch = 'Uniform'
      return $ib
    }
  } catch {}
  $null
}
function Set-NotchLogo([string]$k) {
  if ($k -eq 'sp') {
    if (-not $script:logoSP) { $script:logoSP = Get-SpotifyLogo }
    $NcLogo.CornerRadius = New-Object System.Windows.CornerRadius 9
    if ($script:logoSP) { $NcLogo.Background = $script:logoSP; $NcGlyph.Visibility = 'Collapsed' } else { $NcLogo.Background = Brush '#1DB954'; $NcGlyph.Visibility = 'Visible' }
    $acc = '#1DB954'
  } elseif ($k -eq 'yt') {
    $NcLogo.CornerRadius = New-Object System.Windows.CornerRadius 5
    $NcLogo.Background = Brush '#FF0033'; $NcGlyph.Visibility = 'Visible'
    $acc = '#FF0033'
  } else {
    $NcLogo.CornerRadius = New-Object System.Windows.CornerRadius 5
    if (-not $script:logoAM -and $script:logoAMTry -lt 5) { $script:logoAMTry++; [void](Load-AmLogo) }
    if ($script:logoAM) { $NcLogo.Background = $script:logoAM; $NcGlyph.Visibility = 'Collapsed' } else { $NcLogo.Background = Brush '#FA2D48'; $NcGlyph.Visibility = 'Visible' }
    $acc = '#FA2D48'
  }
  foreach ($b in $script:ncBars) { $b.Fill = Brush $acc }
  # YouTube: tombol putar putih; Apple Music dan Spotify cadangan: nada musik
  $NcGlyph.Text = $(if ($k -eq 'yt') { [string][char]0xE768 } else { [string][char]0xE8D6 })
  Apply-SrcLogo
}
# logo pemutar kecil di pojok sampul (Jendela, Minimal, Taskbar) supaya kelihatan lagu diputar dari mana.
# Apple Music dan Spotify memakai ikon aplikasinya yang terpasang; YouTube digambar sendiri.
$script:logoYT = $null
function Src-Brush([string]$k) {
  if ($k -eq 'sp') {
    if (-not $script:logoSP) { $script:logoSP = Get-SpotifyLogo }
    if ($script:logoSP) { return $script:logoSP }
    return (Brush '#1DB954')
  }
  if ($k -eq 'yt') {
    if (-not $script:logoYT) {
      $g = New-Object System.Windows.Media.DrawingGroup
      [void]$g.Children.Add((New-Object System.Windows.Media.GeometryDrawing((Brush '#FF0033'), $null, [System.Windows.Media.Geometry]::Parse('M0,0 H20 V20 H0 Z'))))
      [void]$g.Children.Add((New-Object System.Windows.Media.GeometryDrawing([System.Windows.Media.Brushes]::White, $null, [System.Windows.Media.Geometry]::Parse('M7.8,6.2 L14.6,10 L7.8,13.8 Z'))))
      $g.Freeze()
      $script:logoYT = New-Object System.Windows.Media.DrawingBrush $g
      $script:logoYT.Freeze()
    }
    return $script:logoYT
  }
  if (-not $script:logoAM -and $script:logoAMTry -lt 5) { $script:logoAMTry++; [void](Load-AmLogo) }
  if ($script:logoAM) { return $script:logoAM }
  Brush '#FA2D48'
}
function Player-Label { switch ($script:player) { 'sp' { 'Spotify' } 'yt' { 'YouTube ' + [char]0xB7 + ' ' + (Browser-Label) } default { 'Apple Music' } } }
# tombol "lirik besar di video YouTube": hanya muncul saat lagu diputar dari YouTube
function Update-YtBtn {
  $yt = $script:player -eq 'yt'
  $bg = $(if ($Cfg.ytOv -and $script:onBrush) { $script:onBrush } else { [System.Windows.Media.Brushes]::Transparent })
  $tip = $(if ($Cfg.ytOv) { 'Matikan lirik besar di video YouTube (Y)' } else { 'Lirik besar di video YouTube (Y)' })
  foreach ($b in @($BYt, $BYt2, $TBYt, $(if ($script:T2) { $script:T2.TBYt }))) {
    if (-not $b) { continue }
    Show-If $b $yt; $b.Background = $bg; $b.ToolTip = $tip
  }
  $cols = $(if ($yt) { 7 } else { 6 })
  if ($CtlGrid.Columns -ne $cols) { $CtlGrid.Columns = $cols }
}
function Apply-SrcLogo {
  Update-YtBtn
  $on = [bool]$Cfg.srcLogo -and [bool]$script:player
  $b = $(if ($on) { Src-Brush $script:player } else { $null })
  $tip = "Diputar dari $(Player-Label)"
  foreach ($e in @($MetaSrc, $MiniSrc, $TSrc, $script:T2.TSrc)) {
    if (-not $e) { continue }
    if ($on) { $e.Background = $b; $e.ToolTip = $tip; $e.Visibility = 'Visible' } else { $e.Visibility = 'Collapsed' }
  }
  if ($script:cur) { $TBadge.Text = Player-Label }
}
function Set-Player([string]$k) {
  if ($script:player -eq $k) { return }
  $script:player = $k; $script:lastPlayer = $k
  try { [AmVol]::Kind = $k } catch {}
  Set-NotchLogo $k
  $script:amScrAt = 0
  Log "Mengikuti $(Player-Name)"
  Update-SrcNow
}
function Update-SrcNow {
  if (-not $script:SetWin -or -not $script:TSrcNow) { return }
  $script:TSrcNow.Text = $(if ($script:cur) { "Sedang mengikuti: $(Player-Name)" } else { 'Sedang mengikuti: belum ada lagu yang diputar' })
}
function Set-Source([string]$s) {
  if ("$($Cfg.source)" -eq $s) { return }
  $Cfg.source = $s; $script:dirty = $true
  $script:amRunning = $null; $script:propAt = -99999; $script:key = ''
  Watch-AM
}

# ---------- notch ----------
function Get-NotchScreen {
  # dua monitor: notch ikut monitor yang memilih tampilan notch
  if (Dual) { if ((Mode-P) -eq 'notch') { return [System.Windows.Forms.Screen]::PrimaryScreen } else { return $script:mon2 } }
  $want = "$($Cfg.notchMon)"
  if ($want -eq 'a') {
    if ($SW.ElapsedMilliseconds -ge $script:amScrAt) {
      $script:amScrAt = $SW.ElapsedMilliseconds + 1000
      $am = Get-Process -Name (Player-Proc) -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
      # jendela yang diminimize tetap dihitung di monitor tempat ia terakhir terbuka
      if ($am) { $script:amScreen = [System.Windows.Forms.Screen]::FromHandle($am.MainWindowHandle).DeviceName }
    }
    $want = $script:amScreen
  }
  foreach ($s in [System.Windows.Forms.Screen]::AllScreens) { if ($want -and $s.DeviceName -eq $want) { return $s } }
  [System.Windows.Forms.Screen]::PrimaryScreen
}
function Place-Notch {
  $b = (Get-NotchScreen).Bounds
  $scale = $Scr.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
  $W = $NotchWin.Width; $p = "$($Cfg.notchPos)"
  $L = $(if ($p -eq 'l') { $b.Left / $scale + 10 } elseif ($p -eq 'r') { $b.Right / $scale - $W - 10 } else { ($b.Left + $b.Width / 2) / $scale - $W / 2 })
  $T = $b.Top / $scale
  $NcBox.HorizontalAlignment = $(if ($p -eq 'l') { 'Left' } elseif ($p -eq 'r') { 'Right' } else { 'Center' })
  if ([Math]::Abs($NotchWin.Left - $L) -gt 0.5 -or [Math]::Abs($NotchWin.Top - $T) -gt 0.5) { $NotchWin.Left = $L; $NotchWin.Top = $T }
  $b
}
function Apply-NotchBg {
  $a = [double]$Cfg.notchBg / 100
  if ($script:ncBig) { $a = [Math]::Max($a, 0.88) }
  # alfa minimal 1/255 supaya notch tetap bisa disentuh mouse walau latarnya 0%
  $NcBox.Background = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb([byte][Math]::Max(1, [Math]::Round($a * 255)), 0, 0, 0))
  if ($a -lt 0.35) {
    if (-not $NcRow.Effect) {
      $fx = New-Object System.Windows.Media.Effects.DropShadowEffect
      $fx.ShadowDepth = 1; $fx.BlurRadius = 5; $fx.Opacity = 0.85; $fx.Color = [System.Windows.Media.Colors]::Black
      $NcRow.Effect = $fx
    }
  } else { $NcRow.Effect = $null }
}
function Size-Notch {
  $w = $(if ($script:ncBig) { [Math]::Max($script:ncW, 330) } else { $script:ncW })
  $h = $(if ($script:ncBig) { 118.0 } else { 34.0 })
  $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(300)
  $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'
  $aw = New-Object System.Windows.Media.Animation.DoubleAnimation([double]$w, $d); $aw.EasingFunction = $e
  $ah = New-Object System.Windows.Media.Animation.DoubleAnimation([double]$h, $d); $ah.EasingFunction = $e
  $NcBox.BeginAnimation([System.Windows.FrameworkElement]::WidthProperty, $aw)
  $NcBox.BeginAnimation([System.Windows.FrameworkElement]::HeightProperty, $ah)
}
function Set-NotchBig([bool]$on) {
  if ($script:ncBig -eq $on) { return }
  $script:ncBig = $on
  Size-Notch; Apply-NotchBg
  Fade $NcMore $(if ($on) { 1.0 } else { 0.0 }) $(if ($on) { 380 } else { 150 })
}
$NcBox.Add_MouseEnter({ Set-NotchBig $true })
$NcBox.Add_MouseLeave({ if (-not $Menu.IsOpen -and $script:dragBar -ne $NcBar) { Set-NotchBig $false } })
# baris yang tampil di notch: lirik, atau kosong (= tampilkan judul) di intro / jeda musik / lirik tanpa waktu
function Notch-Line {
  if (-not $script:lyr -or -not $script:lyr.synced) { return '' }
  $i = $script:li; $L = $script:lyr.lines
  if ($i -lt 0 -or $i -ge $L.Count) { return '' }
  $tx = "$($L[$i].text)"; if (-not $tx.Trim()) { return '' }
  $tp = (Now-Pos) + (Lyr-Off)
  $nt = $(if ($i + 1 -lt $L.Count) { $L[$i + 1].t } else { $script:dur })
  if (($tp - $L[$i].t) -gt 10 -and ($nt - $tp) -gt 3) { return '' }
  $tx
}
function New-Run([string]$s, [string]$fg, $weight) {
  $rn = New-Object System.Windows.Documents.Run $s
  if ($fg) { $rn.Foreground = Brush $fg }
  if ($weight) { $rn.FontWeight = $weight }
  $rn
}
function Update-Notch {
  if (-not $NotchWin.IsVisible -and -not $NotchWin2.IsVisible) { return }
  $now = $SW.ElapsedMilliseconds
  $cnt = ''
  if (-not $script:cur) { $m = 'msg'; $a = "$($TTitle.Text)"; $b = '' }
  elseif ($script:cardOn) {
    $cnt = "$($NCount.Text)"
    if ($script:next) { $m = 'next'; $a = "$($script:next.title)"; $b = '' } else { $m = 'msg'; $a = 'Lagu segera berganti'; $b = '' }
  } else {
    $ln = $(if ($now -lt $script:ncIntro) { '' } else { Notch-Line })
    if ($ln) { $m = 'lyr'; $a = $ln; $b = '' } else { $m = 'title'; $a = "$($script:cur.title)"; $b = "$($script:cur.artist)" }
  }
  Set-Text $NcCnt $cnt; Show-If $NcCnt ([bool]$cnt)
  $k = "$m|$a|$b"
  if ($k -ne $script:ncKey) {
    $script:ncKey = $k
    $NcText.Inlines.Clear()
    $NcText.FontFamily = $(if ($m -eq 'lyr') { $script:lyrFamily } else { New-Object System.Windows.Media.FontFamily 'Segoe UI Variable Text, Segoe UI' })
    $nw = [System.Windows.FontWeights]::Normal
    switch ($m) {
      'lyr'   { [void]$NcText.Inlines.Add((New-Run $a $null $null)) }
      'title' { [void]$NcText.Inlines.Add((New-Run $a $null $null)); if ($b) { [void]$NcText.Inlines.Add((New-Run ($Dot + $b) '#A6FFFFFF' $nw)) } }
      'next'  { [void]$NcText.Inlines.Add((New-Run 'Berikutnya' '#A6FFFFFF' $nw)); [void]$NcText.Inlines.Add((New-Run ($Dot + $a) $null $null)) }
      default { [void]$NcText.Inlines.Add((New-Run $a '#D9FFFFFF' $nw)) }
    }
    $dd = [System.Windows.Duration][TimeSpan]::FromMilliseconds(260)
    $ce = New-Object System.Windows.Media.Animation.CubicEase; $ce.EasingMode = 'EaseOut'
    $ay = New-Object System.Windows.Media.Animation.DoubleAnimation(8.0, 0.0, $dd); $ay.EasingFunction = $ce
    $NcTT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
    $NcText.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, $dd)))
    $NcText.Measure((New-Object System.Windows.Size ([double]::PositiveInfinity), ([double]::PositiveInfinity)))
    $extra = $(if ($script:cardOn) { 24 } else { 0 })
    $script:ncW = Clamp (9 + 18 + $NcText.DesiredSize.Width + $extra + 35 + 14 + 10) 200 460
    Size-Notch
  }
  # spektrum: mengikuti level suara Apple Music; tanpa pembacaan level, gerak tiruan saat lagu diputar
  $pk = 0.0
  if ($script:playing) {
    $pk = -1.0; try { $pk = [double][AmVol]::Peak() } catch {}
    if ($pk -lt 0) { $pk = 0.35 + 0.25 * [Math]::Abs([Math]::Sin($now / 330.0)) }
  }
  # rentang level menyesuaikan diri (lagu keras/pelan, volume) supaya batang naik-turun mengikuti ketukan
  $lv = 0.0
  if ($pk -gt 0) {
    $script:ncMax = [Math]::Max($pk, $script:ncMax * 0.995)
    $script:ncMin = [Math]::Min($pk, $script:ncMin + 0.004)
    $lv = 0.3 + 0.7 * (($pk - $script:ncMin) / [Math]::Max(0.08, $script:ncMax - $script:ncMin))
  }
  $script:ncLvl = [Math]::Max($lv, $script:ncLvl * 0.8)
  $tt = $now / 1000.0
  for ($i = 0; $i -lt 7; $i++) {
    $v = $script:ncLvl * (0.45 + 0.55 * [Math]::Abs([Math]::Sin($tt * (2.3 + $i * 0.71) + $i * 1.9)))
    $script:ncBars[$i].Height = 3 + 13 * [Math]::Min(1.0, $v)
  }
}
function Watch-Notch {
  # sembunyi saat ada aplikasi layar penuh di monitor notch; ikuti perubahan monitor / Apple Music
  if (-not (Has-Mode 'notch') -or -not $script:amSeen) { return }
  $b = (Get-NotchScreen).Bounds
  $sup = [MiniWin]::FullscreenOn($b.Left, $b.Top, $b.Right, $b.Bottom)
  if ($sup -ne $script:ncSup) { $script:ncSup = $sup; Update-Visibility }
  if ($NotchWin.IsVisible) { [void](Place-Notch); if ($script:notchHwnd -ne [IntPtr]::Zero) { [MiniWin]::KeepTop($script:notchHwnd) } }
  if (Notch2-On) {
    $b2 = $script:mon2.Bounds
    $sup2 = [MiniWin]::FullscreenOn($b2.Left, $b2.Top, $b2.Right, $b2.Bottom)
    if ($sup2 -ne $script:nc2Sup) { $script:nc2Sup = $sup2; Update-Visibility }
    if ($NotchWin2.IsVisible) { Place-Notch2; if ($script:notch2Hwnd -ne [IntPtr]::Zero) { [MiniWin]::KeepTop($script:notch2Hwnd) } }
  }
}

# ---------- dua monitor: tampilan berbeda di monitor utama dan monitor kedua ----------
# nilai tampilan per monitor: taskbar, notch, jendela, minimal, off (kosong)
$script:mon2 = $null; $script:monKey = ''
function Find-Mon2 { @([System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Sort-Object { $_.Bounds.X }) | Select-Object -First 1 }
$script:mon2 = Find-Mon2
function Dual { [bool]($Cfg.dual -and $script:mon2) }
# ovrP/ovrS: tampilan monitor itu sementara dikecilkan ('taskbar') atau ditutup ('off') lewat tombol - dan x
$script:ovrP = ''; $script:ovrS = ''; $script:ovrPos = $null
function Mode-P { if ($script:ovrP) { return $script:ovrP }; if (Dual) { "$($Cfg.dualP)" } else { "$($Cfg.mode)" } }
function Mode-S { if (-not (Dual)) { return 'off' }; if ($script:ovrS) { return $script:ovrS }; "$($Cfg.dualS)" }
function Has-Mode([string]$m) { ((Mode-P) -eq $m) -or ((Mode-S) -eq $m) }
function Is-Float([string]$m) { $m -eq 'jendela' -or $m -eq 'minimal' }
# gaya jendela utama yang melayang (jendela/minimal), kosong kalau tidak ada tampilan melayang
function Float-Mode { $p = Mode-P; if (Is-Float $p) { return $p }; $s = Mode-S; if (Is-Float $s) { return $s }; '' }
# jendela melayang kedua hanya dipakai kalau kedua monitor sama-sama memilih jendela/minimal
function Win2-Mode { if ((Dual) -and (Is-Float (Mode-P)) -and (Is-Float (Mode-S))) { Mode-S } else { '' } }
function Notch2-On { (Dual) -and (Mode-P) -eq 'notch' -and (Mode-S) -eq 'notch' }
function Task-Mon {
  if (-not (Dual)) { return "$($Cfg.taskMon)" }
  $p = (Mode-P) -eq 'taskbar'; $s = (Mode-S) -eq 'taskbar'
  if ($p -and $s) { 'b' } elseif ($s) { 's' } else { 'p' }
}
function Mode-Name([string]$m) { switch ($m) { 'taskbar' { 'Taskbar' } 'notch' { 'Notch' } 'jendela' { 'Jendela' } 'minimal' { 'Minimal' } default { 'Kosong' } } }
# monitor yang ditampilkan jendela utama ($Win): 'p' (utama) atau 's' (kedua)
function Win-Which { if ((Dual) -and -not (Is-Float (Mode-P)) -and (Is-Float (Mode-S))) { 's' } else { 'p' } }
# tombol - (kecilkan ke taskbar) dan x (tutup) di jendela melayang: hanya monitor itu yang berubah
function Win-Ctl([string]$which, [string]$to) {
  if (($which -eq 'p' -and -not (Is-Float (Mode-P))) -or ($which -eq 's' -and -not (Is-Float (Mode-S)))) {
    # jendela pendamping mode taskbar: cukup disembunyikan
    $script:companion = $false; Update-Visibility; return
  }
  $both = (Win2-Mode) -ne ''
  if ($which -eq 'p') {
    # jendela utama akan dipakai monitor kedua: posisinya diingat untuk dikembalikan, lalu ambil posisi jendela kedua
    $script:ovrPos = @{ L = $Win.Left; T = $Win.Top; W = $Win.Width; H = $Win.Height }
    $script:ovrP = $to
  } else { $script:ovrS = $to }
  Log ("Monitor {0}: {1}" -f $(if ($which -eq 'p') { 'utama' } else { 'kedua' }), $(if ($to -eq 'taskbar') { 'dikecilkan ke taskbar' } else { 'disembunyikan' }))
  $l2 = $Win2.Left; $t2 = $Win2.Top; $w2 = $Win2.Width; $h2 = $Win2.Height
  Apply-Dual
  if ($which -eq 'p' -and $both) { $script:applying = $true; $Win.Left = $l2; $Win.Top = $t2; $Win.Width = $w2; $Win.Height = $h2; $script:applying = $false; Apply-Layout }
}
# kembalikan tampilan yang dikecilkan/ditutup ($which kosong = semua)
function Win-Restore([string]$which) {
  $p = ($which -ne 's') -and $script:ovrP; $s = ($which -ne 'p') -and $script:ovrS
  if (-not $p -and -not $s) { return $false }
  if ($s) { $script:ovrS = '' }
  if ($p) { $script:ovrP = '' }
  Apply-Dual
  if ($p -and $script:ovrPos) {
    $o = $script:ovrPos; $script:ovrPos = $null
    $script:applying = $true; $Win.Left = $o.L; $Win.Top = $o.T; $Win.Width = $o.W; $Win.Height = $o.H; $script:applying = $false; Apply-Layout
    if ((Win2-Mode) -and -not $Win2.IsVisible) { Show-W2 }
  }
  Log 'Tampilan dikembalikan'
  $true
}
# monitor tempat menu klik kanan / tombol titik tiga dibuka ('' kalau tidak jelas)
function Menu-Which {
  $pt = $Menu.PlacementTarget; if (-not $pt) { return '' }
  $w = [System.Windows.Window]::GetWindow($pt)
  if ($w -eq $Win2 -or $w -eq $NotchWin2 -or $w -eq $TaskWin2) { return 's' }
  if ($w -eq $Win) { return (Win-Which) }
  if ($w -eq $NotchWin) { return $(if ((Mode-P) -eq 'notch') { 'p' } else { 's' }) }
  if ($w -eq $TaskWin) { return $(if ((Task-Mon) -eq 's') { 's' } else { 'p' }) }
  ''
}
function Dip-Scale { [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth }
function On-Screen($w, $mon) {
  if (-not $mon -or [double]::IsNaN($w.Left) -or [double]::IsNaN($w.Top)) { return $false }
  $sc = Dip-Scale; $ww = $(if ($w.ActualWidth -gt 0) { $w.ActualWidth } else { $w.Width })
  $mon.Bounds.Contains([int](($w.Left + $ww / 2) * $sc), [int](($w.Top + 20) * $sc))
}
function Put-OnScreen($w, $mon) {
  $sc = Dip-Scale; $wa = $mon.WorkingArea
  $ww = $(if ($w.ActualWidth -gt 0) { $w.ActualWidth } else { $w.Width }); $wh = $(if ($w.ActualHeight -gt 0) { $w.ActualHeight } else { $w.Height })
  $w.Left = $wa.Right / $sc - $ww - 24; $w.Top = $wa.Bottom / $sc - $wh - 24
}
# jendela utama pindah ke monitor yang memilih tampilan melayang (kalau belum di sana)
function Place-WinMon {
  if (-not (Dual) -or -not (Float-Mode)) { return }
  $mon = $(if (Is-Float (Mode-P)) { [System.Windows.Forms.Screen]::PrimaryScreen } else { $script:mon2 })
  if (-not (On-Screen $Win $mon)) { Put-OnScreen $Win $mon; $script:dirty = $true }
}
function Apply-Dual {
  $fm = Float-Mode
  if ($fm -and $Cfg.floatStyle -ne $fm) { $Cfg.floatStyle = $fm; Apply-Style }
  if (Has-Mode 'taskbar') { $script:taskPlaced = $false; $script:taskPlaced2 = $false; Start-Gap }
  $script:ncSup = $false; $script:nc2Sup = $false; $script:ncKey = ''; $script:nc2Key = ''
  if ($fm) { $script:companion = $false }
  Place-WinMon
  Update-Visibility
  Style-W2
  if ($script:SetWin -and $script:SetWin.IsVisible) { Update-SettingsForm }
}
function Set-Dual([bool]$on) {
  $script:ovrP = ''; $script:ovrS = ''; $script:ovrPos = $null
  if ($on -and -not $script:mon2) { return }
  if ([bool]$Cfg.dual -ne $on) { $Cfg.dual = $on; $script:dirty = $true; Log "Dua monitor: $(if ($on) { "nyala ($(Mode-Name $Cfg.dualP) + $(Mode-Name $Cfg.dualS))" } else { 'mati' })" }
  if (-not $on -and (Is-Float "$($Cfg.mode)") -and $Cfg.floatStyle -ne $Cfg.mode) { $Cfg.floatStyle = $Cfg.mode; Apply-Style }
  $script:userHidden = $false
  Apply-Dual
}
function Set-DualMode([string]$which, [string]$m) {
  $script:ovrP = ''; $script:ovrS = ''; $script:ovrPos = $null
  if ($which -eq 'p') { if ($Cfg.dualP -eq $m) { return }; $Cfg.dualP = $m } else { if ($Cfg.dualS -eq $m) { return }; $Cfg.dualS = $m }
  $script:dirty = $true; $script:userHidden = $false
  Log "Dua monitor: utama $(Mode-Name $Cfg.dualP), kedua $(Mode-Name $Cfg.dualS)"
  Apply-Dual
}
# monitor dicabut/dipasang: tampilan menyesuaikan sendiri
function Watch-Mon {
  $m2 = Find-Mon2
  $k = "$(if ($m2) { $m2.DeviceName + $m2.Bounds })"
  if ($k -eq $script:monKey) { return }
  $script:monKey = $k; $script:mon2 = $m2
  if ($Cfg.dual) { Log "Monitor berubah: $(if ($m2) { 'monitor kedua tersambung' } else { 'hanya satu monitor' })"; Apply-Dual }
}

# ---------- tampil / sembunyi ----------
function Show-Main { if (-not $Win.IsVisible) { $Win.Show(); Apply-Layout } }
function Hide-Second { $Win2.Hide(); $NotchWin2.Hide() }
function Update-Visibility {
  if (-not $script:amSeen) { $Win.Hide(); $TaskWin.Hide(); $TaskWin2.Hide(); $NotchWin.Hide(); $OvWin.Hide(); Hide-Second; return }
  if ($script:ovOn) {
    # lirik besar di atas video YouTube menggantikan tampilan biasa
    $Win.Hide(); $TaskWin.Hide(); $TaskWin2.Hide(); $NotchWin.Hide(); Hide-Second
    if (-not $OvWin.IsVisible) { $script:ovStyleKey = ''; $script:ovA = $null; $OvWin.Show(); Update-Ov }
    return
  }
  $OvWin.Hide()
  # taskbar (monitor utama, kedua, atau keduanya)
  if (Has-Mode 'taskbar') {
    if ($script:taskPlaced -and -not $script:taskSup) { if (-not $TaskWin.IsVisible) { $TaskWin.Show(); Sync $true } } else { $TaskWin.Hide() }
    if ((Task-Mon) -eq 'b' -and $script:taskPlaced2 -and -not $script:taskSup2) { if (-not $TaskWin2.IsVisible) { $TaskWin2.Show() } } else { $TaskWin2.Hide() }
  } else { $TaskWin.Hide(); $TaskWin2.Hide() }
  # notch (dan notch kedua kalau kedua monitor memilih notch)
  if ((Has-Mode 'notch') -and -not $script:userHidden -and -not $script:ncSup) {
    if (-not $NotchWin.IsVisible) { [void](Place-Notch); Apply-NotchBg; $script:ncKey = ''; $NotchWin.Show() }
  } else { $NotchWin.Hide() }
  if ((Notch2-On) -and -not $script:userHidden -and -not $script:nc2Sup) {
    if (-not $NotchWin2.IsVisible) { Place-Notch2; $script:nc2Key = ''; $NotchWin2.Show() }
  } else { $NotchWin2.Hide() }
  # jendela melayang (Jendela/Minimal); tanpa tampilan melayang, jendela utama hanya muncul sebagai pendamping
  if (Float-Mode) {
    if ($script:userHidden) { $Win.Hide() } else { Show-Main }
    if ((Win2-Mode) -and -not $script:userHidden) { Show-W2 } else { $Win2.Hide() }
  } else {
    $Win2.Hide()
    if ($script:companion) { Show-Main } else { $Win.Hide() }
  }
}
function Set-Mode([string]$m) {
  # memilih satu tampilan dari menu/Pengaturan mematikan mode dua monitor
  if ($Cfg.dual) { $Cfg.dual = $false; $script:dirty = $true; Log 'Dua monitor: mati (memilih satu tampilan)'; $Cfg.mode = ''; Hide-Second }
  $hadOvr = [bool]($script:ovrP -or $script:ovrS); $script:ovrP = ''; $script:ovrS = ''; $script:ovrPos = $null
  if ($m -eq $Cfg.mode -and -not $hadOvr) { return }
  $Cfg.mode = $m
  $script:companion = $false
  if ($m -eq 'jendela' -or $m -eq 'minimal') { $Cfg.floatStyle = $m; Apply-Style }
  elseif ($m -eq 'taskbar') { $script:taskPlaced = $false; Start-Gap }
  else { $script:ncSup = $false }
  $script:userHidden = $false
  Update-Visibility
  $script:dirty = $true
  Update-SettingsForm
}
# lirik besar di video YouTube nyala/mati dari mana saja (menu tray, menu klik kanan, Pengaturan)
function Set-YtOv([bool]$v) {
  $script:ovTryUntil = 0
  if ([bool]$Cfg.ytOv -ne $v) { $Cfg.ytOv = $v; $script:dirty = $true; Log "Lirik besar di video YouTube: $(if ($v) { 'nyala' } else { 'mati' })" }
  Update-YtBtn
  Update-Ov
  if ($script:SetWin -and $script:SetWin.IsVisible) { Update-SettingsForm }
}
function Show-Win {
  # lirik besar menyembunyikan jendela dan tidak bisa diklik: "Tampilkan Mini Lirik" sekaligus mematikannya
  if ($script:ovOn) { Set-YtOv $false }
  $script:amSeen = $true; $script:userHidden = $false
  if (Win-Restore '') { return }
  if (-not (Float-Mode) -and ((Has-Mode 'taskbar') -or ((Mode-P) -eq 'off' -and (Mode-S) -eq 'off'))) { $script:companion = $true }
  Update-Visibility
}

# ---------- membaca Apple Music ----------
function Set-PlayIcon([bool]$p) {
  if ($script:iconP -eq $p) { return }
  $script:iconP = $p
  $g = [System.Windows.Media.Geometry]::Parse($(if ($p) { $G_PAUSE } else { $G_PLAY }))
  $PIcon.Data = $g; $PIcon2.Data = $g; $PIconE.Data = $g; $TPIcon.Data = $g; $NcPIcon.Data = $g
  if ($script:FPIcon) { $script:FPIcon.Data = $g }
  Update-Hover
}
function Set-Idle([string]$t, [string]$s) {
  if (-not $script:cur -and $TTitle.Text -eq $t) { return }
  $script:cur = $null; $script:key = ''; $script:playing = $false; $script:dur = 0; Set-Clock 0
  $TTitle.Text = $t; $TSub.Text = $s; $TBadge.Text = ''
  $TTit.Text = 'Mini Lirik'; $TArtist.Text = $t
  $NcTitle.Text = $t; $NcArtist.Text = ''; $NcBarFill.Width = 0; $NcCur.Text = ''; $NcDur.Text = ''
  $BarFill.Width = 0; $ThinFill.Width = 0; $TBarFill.Width = 0; $TThumb.Margin = '0'
  $TCur.Text = '0:00'; $TRem.Text = '-0:00'; $TCurT.Text = ''; $TDurT.Text = ''; $TTime2.Text = ''
  Clear-Art; Set-Message $t; Set-PlayIcon $false
  Update-SrcNow
}
function New-Track($t, $k) {
  $prev = $script:cur
  $script:key = $k; $script:cur = $t; $script:segKey = ''
  $script:lyrFile = ''; Load-Off ''
  # video YouTube sering punya pembuka sebelum lagunya mulai: diukur dari suara browser saat video diputar dari awal
  $script:autoOff = 0.0; $script:lyrDur = 0.0; $script:ytOn = $null; $script:myPemb = $false
  if ($script:player -eq 'yt') {
    if ($script:ytOnMem.ContainsKey($k)) { $script:autoOff = [double]$script:ytOnMem[$k] }
    else { $script:ytOn = @{ key = $k; from = -1.0; done = $false } }
  }
  $TTitle.Text = $t.title
  $TSub.Text = (@($t.artist, $t.album) | Where-Object { $_ }) -join $Dash
  $TBadge.Text = Player-Label
  Apply-SrcLogo
  $TTit.Text = $t.title; $TArtist.Text = $t.artist
  $NcTitle.Text = $t.title; $NcArtist.Text = $t.artist; $script:ncIntro = $SW.ElapsedMilliseconds + 3000
  Hide-Card; $script:next = $null; $NArt.Background = Brush '#33FFFFFF'
  if ($Cfg.trans -and $prev -and $Win.IsVisible) {
    # sampul lama memudar, sampul baru muncul saat siap; warna latar berpindah halus di Set-Hue
    Fade $ArtBox 0.0 220; Fade $EdgeImg 0.0 220
    $TArt.Background = Brush '#33FFFFFF'
    $script:artWait = $SW.ElapsedMilliseconds + 2500
    Start-Intro $t
  } else {
    Clear-Art
    $script:artWait = 0; Fade $ArtBox 1.0 1; Fade $EdgeImg 1.0 1
  }
  Set-Message 'Mencari lirik...'
  Start-Art
  $script:lyrPending = $true; $script:changeAt = [DateTimeOffset]::Now; $script:changeMs = $SW.ElapsedMilliseconds; $script:healed = $false; $script:lyrRe = 0
  Update-SrcNow
}
function Poll {
  $s = Get-AM
  if ($script:player -eq 'yt' -and $SW.ElapsedMilliseconds - $script:ytDiagAt -ge 5000) {
    $script:ytDiagAt = $SW.ElapsedMilliseconds; $diag = New-Object System.Collections.ArrayList
    foreach ($ys in $Mgr.GetSessions()) {
      if ((Player-Of $ys) -ne 'yt') { continue }
      try {
        $yp = Await ($ys.TryGetMediaPropertiesAsync()) $TProp; $ytl = $ys.GetTimelineProperties(); $yst = "$($ys.GetPlaybackInfo().PlaybackStatus)"
        $mark = $(if ($s -and $ys.SourceAppUserModelId -eq $s.SourceAppUserModelId) { '*' } else { '' })
        [void]$diag.Add("$mark$($ys.SourceAppUserModelId) [$yst] $($yp.Title) - $($yp.Artist), $([Math]::Round($ytl.Position.TotalSeconds,1))/$([Math]::Round(($ytl.EndTime-$ytl.StartTime).TotalSeconds,1)) d")
      } catch {}
    }
    if ($diag.Count) { Log ("Diagnostik sesi YouTube: " + ($diag -join ' || ')) }
  }
  if ($s -is [string]) {
    # sedang menahan lagu YouTube (iklan/pergantian video): hentikan jam lirik sementara
    if ($script:playing) { $p = Now-Pos; $script:playing = $false; Set-Clock $p; Set-PlayIcon $false }
    return
  }
  $script:sess = $s
  if (-not $s) { Set-Idle "$(Src-Name) belum memutar lagu" "Putar lagu di $(Src-Name)"; return }
  $ms = $SW.ElapsedMilliseconds
  if ($ms - $script:propAt -ge 600) {
    $script:propAt = $ms
    $p = Await ($s.TryGetMediaPropertiesAsync()) $TProp
    if (-not $p -or -not $p.Title) { Set-Idle "$(Src-Name) belum memutar lagu" "Putar lagu di $(Src-Name)"; return }
    if ($script:player -eq 'yt') {
      $y = YT-Track $p; $artist = $y.artist; $album = $y.album; $title = $y.title; $sure = $y.sure; $music = $y.music
    } else {
      $sure = $true; $music = $true
      $artist = "$($p.Artist)"; $album = "$($p.AlbumTitle)"; $title = "$($p.Title)"
      $i = $artist.IndexOf($Dash)
      if ($i -gt 0) { if (-not $album) { $album = $artist.Substring($i + $Dash.Length) }; $artist = $artist.Substring(0, $i) }
    }
    $k = "$artist|$title"
    $tl0 = $s.GetTimelineProperties(); $newDur = ($tl0.EndTime - $tl0.StartTime).TotalSeconds
    $trackChanged = $k -ne $script:key
    if ($script:player -eq 'yt' -and $script:cur) {
      # Dua video YouTube bisa dirapikan menjadi artis|judul yang sama (mis. versi Live
      # Session dan Official Lyric Video). Judul mentah atau durasi yang berubah berarti
      # sesi video baru: muat ulang lirik/cover dan reset jam dari posisi sesi baru.
      if ($script:cur.raw -ne $p.Title -or ($newDur -gt 0 -and $script:dur -gt 0 -and [Math]::Abs($newDur - $script:dur) -gt 1.5)) { $trackChanged = $true }
    }
    if ($trackChanged) {
      $script:dur = $newDur
      $script:ytThumb = $p.Thumbnail; $script:artFallback = ''; $script:thumbWait = $false; $script:thumbN = 0
      New-Track @{ title = $title; artist = $artist; album = $album; sure = [bool]$sure; music = [bool]$music; raw = "$($p.Title)" } $k
    } elseif ($p.Thumbnail) {
      $script:ytThumb = $p.Thumbnail
      if ($script:thumbWait -and $ms - $script:thumbAt -ge 1100) { Set-YtThumb }
    }
  }
  if (-not $script:cur) { return }
  $tl = $s.GetTimelineProperties()
  $status = "$($s.GetPlaybackInfo().PlaybackStatus)"
  $script:dur = ($tl.EndTime - $tl.StartTime).TotalSeconds
  if ($script:lyrPending) {
    # saat lagu berganti, Apple Music kadang masih melaporkan durasi lagu sebelumnya
    if ($tl.LastUpdatedTime -gt $script:changeAt.AddMilliseconds(-300) -or $SW.ElapsedMilliseconds - $script:changeMs -gt 3000) {
      $script:lyrPending = $false; Start-Lyr $false
    }
  } elseif (-not $script:lyrChk -and -not $script:Ed -and $script:dur -gt 0 -and $SW.ElapsedMilliseconds - $script:changeMs -gt 2500 -and [Math]::Abs($script:dur - $script:lyrAtDur) -gt 1.5) {
    # durasi saat lirik dipilih bisa masih milik lagu/video sebelumnya (Chrome kadang baru melaporkan yang benar
    # sekitar 10 detik kemudian): begitu ternyata beda, lirik dipilih ulang. Paling banyak 3 kali per lagu (siaran langsung).
    $script:lyrRe++
    if ($script:lyrRe -gt 3) { $script:lyrChk = $true }
    else { Log ("Durasi lagu berubah ({0:0} d -> {1:0} d), lirik dipilih ulang: {2}" -f $script:lyrAtDur, $script:dur, $script:key); Start-Lyr $false }
  } elseif (-not $script:healed -and $script:lyr -and $script:lyr.synced -and $script:dur -gt 0 -and $SW.ElapsedMilliseconds - $script:changeMs -gt 4000) {
    # lirik yang jauh lebih panjang dari lagunya berarti versi lagu yang salah: cari ulang sekali
    $script:healed = $true
    $last = $script:lyr.lines[$script:lyr.lines.Count - 1].t
    if ($last -gt $script:dur + 20) { Log "Lirik tidak cocok ($([int]$last) d > $([int]$script:dur) d), cari ulang: $($script:key)"; Start-Lyr $true }
  }
  $pos = Estimate-Pos $tl $status $script:key
  if ($script:dur -gt 0 -and $pos -gt $script:dur) { $pos = $script:dur }
  if ($pos -lt 0) { $pos = 0 }
  if ($SW.ElapsedMilliseconds -lt $script:hold) { return }
  $was = $script:playing
  $script:playing = ($status -eq 'Playing')
  if ($was -ne $script:playing -or -not $script:playing -or [Math]::Abs((Now-Pos) - $pos) -gt 0.25) { Set-Clock $pos }
  Set-PlayIcon $script:playing
}
function Set-Text($tb, [string]$v) { if ($tb.Text -ne $v) { $tb.Text = $v } }
function Render-Frame {
  if (-not $script:cur) { return }
  $c = Now-Pos
  if ($script:dur -gt 0 -and $c -gt $script:dur) { $c = $script:dur }
  $r = if ($script:dur -gt 0) { $c / $script:dur } else { 0 }
  $now = $SW.ElapsedMilliseconds
  if ($script:introUntil -and $now -gt $script:introUntil) { $script:introUntil = 0; Fade $Intro 0.0 300; Fade $Strip 1.0 450; if ($script:OneBox) { Fade $script:OneBox 1.0 450 } }
  if ($script:artWait -and $now -gt $script:artWait) { $script:artWait = 0; Clear-Art; Fade $ArtBox 1.0 400; Fade $EdgeImg 1.0 400 }
  if ($Cfg.upNext -and $script:dur -gt 15 -and $script:player -ne 'yt') {
    $left = $script:dur - $c
    if ($script:playing -and $left -le 15 -and $script:nextKey -ne $script:key) { $script:nextKey = $script:key; $script:next = $null; if ($script:player -eq 'am' -or ($script:player -eq 'yt' -and $script:ytProc -eq 'aeri')) { Start-Next } }
    if ($script:playing -and $left -le 15.0 -and $left -gt 0.05 -and $c -gt 5) {
      if (-not $script:cardOn) { Show-Card $left }
      $nn = [string][int][Math]::Ceiling($left)
      Set-Text $NCount $nn
      if ($TaskWin.IsVisible) {
        $nx = $script:next
        Set-TaskLines $(if ($nx) { "$($nx.title)" } else { 'Lagu segera berganti' }) ('Berikutnya ' + $nn + $(if ($nx -and $nx.artist) { $Dot + $nx.artist } else { '' })) $false
      }
    } elseif ($script:cardOn -and ($left -gt 15.5 -or -not $script:playing)) { Hide-Card }
  } elseif ($script:cardOn) { Hide-Card }
  if ($Win.IsVisible) {
    if ($script:dragBar -ne $Bar) {
      $BarFill.Width = [Math]::Max(0, $r * $BarBg.ActualWidth)
      Set-Text $TCur (Fmt $c); Set-Text $TRem ('-' + (Fmt ($script:dur - $c)))
    }
    if ($script:dragBar -ne $ThinBar) { $ThinFill.Width = [Math]::Max(0, $r * $ThinBg.ActualWidth) }
    if ($script:hover) { Set-Text $TTime2 ((Fmt $c) + ' / ' + (Fmt $script:dur)) }
  }
  if ($TaskWin.IsVisible -and $script:dragBar -ne $TBar) {
    $bw = $TBarBg.ActualWidth
    $TBarFill.Width = [Math]::Max(0, $r * $bw); $TThumb.Margin = New-Object System.Windows.Thickness ([Math]::Max(0, $r * $bw - 5)), 0, 0, 0
    Set-Text $TCurT (Fmt $c); Set-Text $TDurT (Fmt $script:dur)
  }
  if ($NotchWin.IsVisible -and $script:ncBig -and $script:dragBar -ne $NcBar) {
    $NcBarFill.Width = [Math]::Max(0, $r * $NcBarBg.ActualWidth); Set-Text $NcCur (Fmt $c); Set-Text $NcDur (Fmt $script:dur)
  }
  Sync $false
}

# ---------- kendali ----------
# Apple Music kadang menolak perintah posisi/Previous dari kontrol media Windows (misalnya saat AutoPlay).
# Saat itu, slider posisi milik Apple Music sendiri yang digeser lewat UI Automation.
function Get-AMTransport {
  $A = [Windows.Automation.AutomationElement]
  foreach ($am in @(Get-Process -Name AppleMusic -ErrorAction SilentlyContinue)) {
    foreach ($w in $A::RootElement.FindAll([Windows.Automation.TreeScope]::Children, (New-Object Windows.Automation.PropertyCondition($A::ProcessIdProperty, $am.Id)))) {
      $tb = $w.FindFirst([Windows.Automation.TreeScope]::Descendants, (New-Object Windows.Automation.PropertyCondition($A::AutomationIdProperty, 'TransportBar')))
      if ($tb) { return $tb }
    }
  }
  $null
}
function AM-Seek([double]$t) {
  try {
    $tb = Get-AMTransport; if (-not $tb) { return $false }
    $sl = $tb.FindFirst([Windows.Automation.TreeScope]::Descendants, (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::AutomationIdProperty, 'LCDScrubber')))
    if (-not $sl) { return $false }
    $rv = $sl.GetCurrentPattern([Windows.Automation.RangeValuePattern]::Pattern)
    $rv.SetValue([Math]::Max($rv.Current.Minimum, [Math]::Min($rv.Current.Maximum - 0.5, $t)))
    return $true
  } catch { Log "Geser posisi: $_"; return $false }
}
function Seek-To([double]$t) {
  if (-not $script:sess -or -not $script:cur) { return }
  $allowed = $true
  try { $allowed = $script:sess.GetPlaybackInfo().Controls.IsPlaybackPositionEnabled } catch {}
  if ($allowed) { try { [void]$script:sess.TryChangePlaybackPositionAsync([long]($t * 10000000)) } catch {} }
  elseif ($script:player -ne 'am' -or -not (AM-Seek $t)) { return }
  Set-Clock $t; $script:hold = $SW.ElapsedMilliseconds + 1500; $script:segKey = ''
  Sync $true
}
function Toggle-Play {
  if (-not $script:sess -or -not $script:cur) { return }
  try { [void]$script:sess.TryTogglePlayPauseAsync() } catch {}
  $p = Now-Pos; $script:playing = -not $script:playing; Set-Clock $p; Set-PlayIcon $script:playing
  $script:hold = $SW.ElapsedMilliseconds + 1000
}
function Skip([int]$d) {
  if (-not $script:sess) { return }
  try {
    if ($d -gt 0) { [void]$script:sess.TrySkipNextAsync(); return }
    # Previous: kalau Apple Music tidak mengizinkan kembali ke lagu sebelumnya, ulang lagu ini dari awal
    if ($script:sess.GetPlaybackInfo().Controls.IsPreviousEnabled) { [void]$script:sess.TrySkipPreviousAsync() } else { Seek-To 0 }
  } catch {}
}
foreach ($b in $BPlay, $BPlay2, $BPlayE, $TBPlay, $NcPlay) { $b.Add_Click({ Toggle-Play }) }
foreach ($b in $BNext, $BNext2, $BNextH, $BNextE, $TBNext, $NcNext) { $b.Add_Click({ Skip 1 }) }
foreach ($b in $BPrev, $BPrev2, $BPrevH, $BPrevE, $TBPrev, $NcPrev) { $b.Add_Click({ Skip -1 }) }
function Set-LyrOn([bool]$on) { $script:lyrOn = $on; $Cfg.lyr = $on; $script:dirty = $true; Apply-Layout }
$BLyr.Add_Click({ Set-LyrOn (-not $script:lyrOn) })
foreach ($b in $BYt, $BYt2, $TBYt) { $b.Add_Click({ Set-YtOv (-not [bool]$Cfg.ytOv) }) }
$BLyr2.Add_Click({ Set-LyrOn (-not $script:lyrOn) })
$TBLyr.Add_Click({ if (Win-Restore $(if ((Dual) -and (Task-Mon) -eq 's') { 's' } elseif (Dual) { 'p' } else { '' })) { return }; $script:companion = -not $script:companion; Update-Visibility })
$TBList.Add_Click({
  $am = Get-Process -Name (Player-Proc) -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
  if ($am) { [MiniWin]::Focus($am.MainWindowHandle) }
  elseif ($script:player -eq 'sp') { try { Start-Process 'spotify:' } catch {} }
  elseif ($script:player -eq 'yt') { }
  else { Start-Process 'shell:AppsFolder\AppleInc.AppleMusicWin_nzyj5cx40ttqa!App' }
})
$script:volBusy = $false
$TBVol.Add_Click({
  $v = -1; try { $v = [AmVol]::Get() } catch {}
  if ($v -lt 0) { $VolV.Text = 'n/a'; $VolSl.IsEnabled = $false }
  else { $script:volBusy = $true; $VolSl.IsEnabled = $true; $VolSl.Value = [Math]::Round($v * 100); $VolV.Text = "$([int]$VolSl.Value)%"; $script:volBusy = $false }
  $VolPop.PlacementTarget = $TBVol; $VolPop.IsOpen = $true
})
$VolSl.Add_ValueChanged({ if ($script:volBusy) { return }; $VolV.Text = "$([int]$VolSl.Value)%"; try { [void][AmVol]::Set([single]($VolSl.Value / 100)) } catch {} })
$TBVol.Add_MouseWheel({ param($s, $e)
  try { $v = [AmVol]::Get(); if ($v -ge 0) { [void][AmVol]::Set([single](Clamp ($v + [Math]::Sign($e.Delta) * 0.05) 0 1)) } } catch {}
  $e.Handled = $true })

# bilah progres (tiga jenis) - klik atau seret untuk lompat
$script:bars = @{}
$script:bars[$Bar]     = @{ bg = $BarBg;  fill = $BarFill;  thumb = $null;   n = 4; hv = 7 }
$script:bars[$ThinBar] = @{ bg = $ThinBg; fill = $ThinFill; thumb = $null;   n = 3; hv = 5 }
$script:bars[$TBar]    = @{ bg = $TBarBg; fill = $TBarFill; thumb = $TThumb; n = 3; hv = 4 }
$script:bars[$NcBar]   = @{ bg = $NcBarBg; fill = $NcBarFill; thumb = $null; n = 3; hv = 5 }
$script:bars[$script:N2.NcBar] = @{ bg = $script:N2.NcBarBg; fill = $script:N2.NcBarFill; thumb = $null; n = 3; hv = 5 }
$script:bars[$script:W2.Bar2]  = @{ bg = $script:W2.BarBg2; fill = $script:W2.BarFill2; thumb = $null; n = 4; hv = 7 }
$script:bars[$script:W2.Thin2] = @{ bg = $script:W2.ThinBg2; fill = $script:W2.ThinFill2; thumb = $null; n = 3; hv = 5 }
function Bar-Ratio($b, $e) { Clamp ($e.GetPosition($b.bg).X / [Math]::Max(1, $b.bg.ActualWidth)) 0 1 }
function Preview-Seek($b, [double]$r) {
  $b.fill.Width = $r * $b.bg.ActualWidth
  if ($b.thumb) { $b.thumb.Margin = New-Object System.Windows.Thickness ([Math]::Max(0, $r * $b.bg.ActualWidth - 5)), 0, 0, 0 }
  if ($b.bg -eq $BarBg) { $TCur.Text = Fmt ($r * $script:dur); $TRem.Text = '-' + (Fmt ($script:dur * (1 - $r))) }
}
foreach ($g in @($Bar, $ThinBar, $TBar, $NcBar, $script:N2.NcBar, $script:W2.Bar2, $script:W2.Thin2)) {
  $g.Add_MouseLeftButtonDown({ param($s, $e)
    $e.Handled = $true
    if ($script:dur -le 0) { return }
    $script:dragBar = $s; [void]$s.CaptureMouse()
    $script:dragRatio = Bar-Ratio $script:bars[$s] $e; Preview-Seek $script:bars[$s] $script:dragRatio })
  $g.Add_MouseMove({ param($s, $e) if ($script:dragBar -eq $s) { $script:dragRatio = Bar-Ratio $script:bars[$s] $e; Preview-Seek $script:bars[$s] $script:dragRatio } })
  $g.Add_MouseLeftButtonUp({ param($s, $e)
    if ($script:dragBar -ne $s) { return }
    $script:dragBar = $null; $s.ReleaseMouseCapture(); $e.Handled = $true
    # posisi diambil dari saat menekan/menggeser, bukan dari letak kursor saat event ini diproses
    Seek-To ($script:dragRatio * $script:dur) })
  $g.Add_MouseEnter({ param($s, $e) $b = $script:bars[$s]; $b.bg.Height = $b.hv; $b.fill.Height = $b.hv })
  $g.Add_MouseLeave({ param($s, $e) if ($script:dragBar -ne $s) { $b = $script:bars[$s]; $b.bg.Height = $b.n; $b.fill.Height = $b.n } })
}

# geser jendela dengan menarik di mana saja; klik tanpa geser pada baris lirik = lompat ke baris itu
$Win.Add_MouseLeftButtonDown({ param($s, $e)
  $src = Rom-Hit $e.OriginalSource
  $l0 = $Win.Left; $t0 = $Win.Top
  try { $Win.DragMove() } catch {}
  if ([Math]::Abs($Win.Left - $l0) -lt 2 -and [Math]::Abs($Win.Top - $t0) -lt 2) {
    if ($src -is [System.Windows.Controls.TextBlock] -and $src.Tag -is [int] -and $script:lyr) {
      if ($script:lyr.synced) { Seek-To ([Math]::Max(0, (Line-Time $src.Tag) - (Lyr-Off) + 0.01)) }
      else { Add-Anc ([int]$src.Tag) ((Now-Pos) + (Lyr-Off)) }
    }
  }
})
$Win.Add_KeyDown({ param($s, $e)
  switch ($e.Key) {
    'Space' { Toggle-Play }
    'L'     { Set-LyrOn (-not $script:lyrOn) }
    'F11'   { Toggle-Fs }
    'Right' { Seek-To ([Math]::Min($script:dur, (Now-Pos) + 5)) }
    'Left'  { Seek-To ([Math]::Max(0, (Now-Pos) - 5)) }
    'OemOpenBrackets'  { Shift-Off -0.25 }
    'OemCloseBrackets' { Shift-Off 0.25 }
    'Return' { Sync-Now }
    'S'      { Open-Sync }
    'E'      { Open-Editor }
    'Y'      { if ($script:player -eq 'yt') { Set-YtOv (-not [bool]$Cfg.ytOv) } }
  }
})

# ---------- menu ----------
function New-MenuEntry($header, $action, [bool]$stay = $false) {
  $m = New-Object System.Windows.Controls.MenuItem
  $m.Header = $header; $m.StaysOpenOnClick = $stay
  if ($action) { $m.Add_Click($action) }
  $m
}
function Off-Text { 'Geser lirik: ' + ('{0}{1:0.00} d' -f $(if ($script:off -gt 0) { '+' } else { '' }), $script:off).Replace('.', ',') }
function Set-Off([double]$v) {
  $script:off = [Math]::Round($v, 2)
  if ($script:key) {
    $pk = Off-Key
    # nol disimpan juga kalau masih ada catatan lama, supaya catatan lama tidak terpakai lagi
    $old = @((Off-SongKey), (Song-Key), "$($script:key)") | Where-Object { $_ -ne $pk -and $Cfg.off.ContainsKey($_) }
    if ([Math]::Abs($script:off) -lt 0.001 -and -not $old) { [void]$Cfg.off.Remove($pk) } else { $Cfg.off[$pk] = $script:off }
    $script:dirty = $true
  }
  $MOff.Header = Off-Text; Sync $true; Update-SyncBar
}
function Shift-Off([double]$d) { Set-Off ($script:off + $d) }
$Menu  = New-Object System.Windows.Controls.ContextMenu
$MOff  = New-MenuEntry (Off-Text) $null; $MOff.IsEnabled = $false
$MView = New-MenuEntry 'Tampilan' $null
$MViewJ = New-MenuEntry 'Jendela' { Set-Mode 'jendela' }; $MViewM = New-MenuEntry 'Minimal' { Set-Mode 'minimal' }; $MViewT = New-MenuEntry 'Taskbar' { Set-Mode 'taskbar' }
$MViewN = New-MenuEntry 'Notch' { Set-Mode 'notch' }
foreach ($it in $MViewJ, $MViewM, $MViewT, $MViewN) { $it.IsCheckable = $true; [void]$MView.Items.Add($it) }
$MViewD = New-MenuEntry 'Dua monitor' { Set-Dual ([bool]$MViewD.IsChecked) }; $MViewD.IsCheckable = $true
$MViewD.ToolTip = 'Tampilan berbeda di monitor utama dan monitor kedua (pilih tampilannya di Pengaturan)'
[void]$MView.Items.Add($MViewD)
[void]$MView.Items.Add((New-Object System.Windows.Controls.Separator))
$MViewV = New-MenuEntry 'Lirik besar di video YouTube' { Set-YtOv ([bool]$MViewV.IsChecked) }
$MViewV.IsCheckable = $true; [void]$MView.Items.Add($MViewV)
$MYt = New-MenuEntry 'Lirik besar di video YouTube (Y)' { Set-YtOv ([bool]$MYt.IsChecked) }; $MYt.IsCheckable = $true
foreach ($it in @(
  $MView,
  (New-MenuEntry 'Layar penuh (F11)' { Toggle-Fs }),
  (New-MenuEntry 'Pengaturan...' { Open-Settings }),
  (New-Object System.Windows.Controls.Separator),
  $MOff,
  $MYt,
  (New-MenuEntry 'Sinkronkan lirik... (S)' { Open-Sync }),
  (New-MenuEntry 'Lirik lebih cepat  (+0,25 d)' { Shift-Off 0.25 } $true),
  (New-MenuEntry 'Lirik lebih lambat (-0,25 d)' { Shift-Off -0.25 } $true),
  (New-MenuEntry 'Kembalikan geser lirik' { Shift-Off (-$script:off) } $true),
  (New-Object System.Windows.Controls.Separator),
  (New-MenuEntry 'Cari ulang lirik' { if ($script:cur) { Clear-Anc; Set-Message 'Mencari lirik...'; Start-Lyr $true } }),
  (New-MenuEntry 'Buat / perbaiki lirik... (E)' { Open-Editor }),
  (New-MenuEntry 'Impor file .lrc ke Lirik saya...' { Load-Lrc }),
  (New-MenuEntry 'Buka folder Lirik saya' { Open-MyDir }),
  (New-MenuEntry 'Pilih sampul...' { Pick-Cover }),
  (New-Object System.Windows.Controls.Separator),
  (New-MenuEntry 'Sembunyikan' { if ((Dual) -and (Menu-Which)) { Win-Ctl (Menu-Which) 'off'; return }; if ((Has-Mode 'taskbar') -and -not (Float-Mode) -and $Win.IsVisible) { $script:companion = $false } else { $script:userHidden = $true; if (Has-Mode 'taskbar') { $script:taskSup = $true } }; Update-Visibility }),
  (New-MenuEntry 'Tutup (muncul lagi saat musik dibuka)' { Close-Mini })
)) { [void]$Menu.Items.Add($it) }
$Menu.Add_Opened({ $MOff.Header = Off-Text; $MViewV.IsChecked = [bool]$Cfg.ytOv; $MYt.IsChecked = [bool]$Cfg.ytOv; Show-If $MYt ($script:player -eq 'yt'); $sm = $(if ($Cfg.dual) { '' } else { $Cfg.mode }); $MViewJ.IsChecked = $sm -eq 'jendela'; $MViewM.IsChecked = $sm -eq 'minimal'; $MViewT.IsChecked = $sm -eq 'taskbar'; $MViewN.IsChecked = $sm -eq 'notch'; $MViewD.IsChecked = [bool]$Cfg.dual; $MViewD.IsEnabled = [bool]$script:mon2 })
$Win.ContextMenu = $Menu
$TaskWin.ContextMenu = $Menu
$NotchWin.ContextMenu = $Menu
$Menu.Add_Closed({ if ($NotchWin.IsVisible -and -not $NcBox.IsMouseOver) { Set-NotchBig $false } })
foreach ($b in $BMore, $BMore2) { $b.Add_Click({ param($s, $e) $Menu.PlacementTarget = $s; $Menu.Placement = 'Top'; $Menu.IsOpen = $true }) }

# file .lrc/.txt dari komputer langsung masuk Lirik saya (tersimpan untuk lagu ini, termasuk lagu YouTube)
function Load-Lrc {
  $s = Song-Now
  if (-not $s) { return }
  $dlg = New-Object Microsoft.Win32.OpenFileDialog
  $dlg.Filter = 'Lirik (*.lrc;*.txt)|*.lrc;*.txt|Semua file|*.*'
  if (-not $dlg.ShowDialog()) { return }
  $text = [IO.File]::ReadAllText($dlg.FileName, [Text.Encoding]::UTF8)
  $L = Parse-Lyrics $text
  if (-not $L) { return }
  if (-not $L.synced) { $script:lyr = $L; $script:src = 'file kamu'; Render-Lyrics; Open-Editor; return }
  $f0 = ''; try { $f0 = My-Save $s $text } catch { Log "Lirik saya: $_" }
  $script:lyrDur = 0.0; $script:lyr = $L; $script:src = 'Lirik saya'; $script:lyrFile = "$f0"; Load-Off $text; Render-Lyrics
}
# ---------- Lirik saya: lirik buatan sendiri, disimpan di %APPDATA%\Mini Lirik\Lirik saya ----------
# didahulukan dari lirik online, tidak tertimpa "Cari ulang lirik", tetap ada saat Mini Lirik diperbarui atau dihapus
$MyDir = Join-Path $env:APPDATA 'Mini Lirik\Lirik saya'
function Song-Now { if (-not $script:cur) { return $null }; @{ key = "$($script:key)"; artist = "$($script:cur.artist)"; title = "$($script:cur.title)"; album = "$($script:cur.album)"; dur = [double]$script:dur } }
function My-Keys($s) { @(@($s.key.ToLowerInvariant(), "$($s.artist)|$($s.title)".ToLowerInvariant()) | Where-Object { $_ -and $_ -ne '|' } | Select-Object -Unique) }
function My-Index {
  $h = @{}; $p = Join-Path $MyDir 'indeks.json'
  if (Test-Path $p) { try { $o = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8) | ConvertFrom-Json; foreach ($pr in $o.PSObject.Properties) { $h[$pr.Name] = "$($pr.Value)" } } catch { Log "Lirik saya, indeks: $_" } }
  $h
}
# file yang ditempel sendiri ke folder Lirik saya: dikenali dari nama file "Artis - Judul.lrc/.txt"
# atau dari tanda [ar:...] dan [ti:...] di dalamnya. Folder dibaca ulang hanya kalau isinya berubah.
$script:myScan = @{ stamp = $null; map = @{}; len = @{} }
# versi lagu: tiap file mencatat panjang lagunya ([length:]); versi dipilih dari durasi yang paling dekat
$MyTol = 6.0
function Len-Of([string]$txt) {
  $m = [regex]::Match($txt, '(?im)^\s*\[length:\s*(\d+):(\d+(?:[.,]\d+)?)\s*\]')
  $(if ($m.Success) { [double]$m.Groups[1].Value * 60 + [double]($m.Groups[2].Value -replace ',', '.') } else { -1.0 })
}
function My-Norm([string]$a, [string]$ti) {
  $k = @((Norm-Name $a) + '|' + (Norm-Name $ti))
  $t2 = ($ti -replace '\s*[\(\[][^\)\]]*[\)\]]', '' -replace '\s+-\s+(single|ep|remaster.*)$', '').Trim()
  if ($t2 -and $t2 -ne $ti) { $k += (Norm-Name $a) + '|' + (Norm-Name $t2) }
  $k
}
function My-Scan {
  if (-not (Test-Path -LiteralPath $MyDir)) { return @{} }
  $files = @(Get-ChildItem -LiteralPath $MyDir -File -ErrorAction SilentlyContinue | Where-Object { ($_.Extension -eq '.lrc' -or $_.Extension -eq '.txt') -and -not $_.Name.StartsWith('_') })
  $stamp = (@($files | ForEach-Object { "$($_.Name)|$($_.LastWriteTimeUtc.Ticks)" }) -join ';')
  if ($stamp -eq $script:myScan.stamp) { return $script:myScan.map }
  $map = @{}; $len = @{}
  # .txt dulu lalu .lrc, supaya .lrc (yang punya waktu) menang kalau namanya sama
  foreach ($fi in @($files | Sort-Object @{ e = { if ($_.Extension -eq '.lrc') { 1 } else { 0 } } }, Name)) {
    $keys = @()
    $parts = [IO.Path]::GetFileNameWithoutExtension($fi.Name) -split '\s+[-\u2013]\s+', 2
    if ($parts.Count -eq 2) { $keys += My-Norm $parts[0] $parts[1] }
    try {
      $txt = [IO.File]::ReadAllText($fi.FullName, [Text.Encoding]::UTF8)
      $len[$fi.FullName] = Len-Of $txt
      $ar = [regex]::Match($txt, '(?im)^\s*\[ar:\s*([^\]]*)\]'); $ti = [regex]::Match($txt, '(?im)^\s*\[ti:\s*([^\]]*)\]')
      if ($ar.Success -and $ti.Success) { $keys += My-Norm $ar.Groups[1].Value.Trim() $ti.Groups[1].Value.Trim() }
    } catch {}
    foreach ($k in $keys) { if ($k -and $k -notmatch '^\||\|$') { if (-not $map.ContainsKey($k)) { $map[$k] = New-Object System.Collections.ArrayList }; if (-not $map[$k].Contains($fi.FullName)) { [void]$map[$k].Add($fi.FullName) } } }
  }
  $script:myScan = @{ stamp = $stamp; map = $map; len = $len }
  Log "Lirik saya: $($files.Count) file di folder"
  $map
}
# semua file Lirik saya untuk lagu ini (semua versi)
function My-Cands($s) {
  $out = New-Object System.Collections.ArrayList
  if (-not $s) { return ,$out }
  $map = My-Scan; $ix = My-Index
  foreach ($k in (My-Keys $s)) {
    if ($ix.ContainsKey($k)) { foreach ($fn in ("$($ix[$k])" -split '\|')) { if ($fn) { $p = Join-Path $MyDir $fn; if ((Test-Path -LiteralPath $p) -and -not $out.Contains($p)) { [void]$out.Add($p) } } } }
  }
  $cand = @(My-Norm $s.artist $s.title)
  $kp = "$($s.key)".Split('|', 2); if ($kp.Count -eq 2) { $cand += My-Norm $kp[0] $kp[1] }
  foreach ($k in $cand) { if ($map.ContainsKey($k)) { foreach ($p in $map[$k]) { if (-not $out.Contains($p)) { [void]$out.Add($p) } } } }
  ,$out
}
function My-Len([string]$p) {
  if ($script:myScan.len.ContainsKey($p)) { return [double]$script:myScan.len[$p] }
  try { Len-Of ([IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)) } catch { -1.0 }
}
# versi yang cocok dengan durasi lagu yang sedang diputar (selisih paling banyak $MyTol detik);
# file tanpa catatan durasi cocok untuk semua versi. -Near: kalau tidak ada yang cocok, versi terdekat.
function My-Find($s, [switch]$Near) {
  if (-not $s) { return $null }
  $c = My-Cands $s
  if (-not $c.Count) { return $null }
  $d = [double]$s.dur; $best = $null; $bd = 1e9; $legacy = $null; $nr = $null; $nd = 1e9
  foreach ($p in $c) {
    $L = My-Len $p
    if ($L -le 0) { if (-not $legacy -or ($legacy -like '*.txt' -and $p -like '*.lrc')) { $legacy = $p }; continue }
    if ($d -le 0) { if (-not $best) { $best = $p }; continue }
    $df = [Math]::Abs($L - $d)
    if ($df -le $MyTol -and $df -lt $bd) { $best = $p; $bd = $df }
    if ($df -lt $nd) { $nr = $p; $nd = $df }
  }
  if ($best) { return $best }
  if ($legacy) { return $legacy }
  if ($Near) { return $nr }
  $null
}
# jenis versi dari judul: live, akustik, cover, remix, dan sejenisnya
function My-Kind([string]$t) {
  $k = @(foreach ($r in @(@('live', '\b(live|session|sessions|concert|konser|unplugged)\b'), @('akustik', '\b(acoustic|akustik)\b'), @('cover', '\bcovers?\b'), @('remix', '\bremix\b'), @('tempo', '\b(sped up|speed up|slowed|reverb|nightcore)\b'), @('karaoke', '\b(karaoke|instrumental)\b'), @('demo', '\bdemo\b'))) { if ($t -match $r[1]) { $r[0] } })
  $k -join ','
}
# file yang ditampilkan untuk lagu ini: durasi yang cocok dulu; kalau tidak ada, judul yang menentukan.
# Yang dilewati hanya jenis versi lain (live/cover/...) dan lirik yang jelas lebih panjang dari lagunya.
function My-Title($s) {
  $p = My-Find $s; if ($p -or -not $s) { return $p }
  $d = [double]$s.dur; $want = My-Kind "$($s.title) $($s.album) $($script:cur.raw)"; $best = $null; $bd = 1e9
  foreach ($f in (My-Cands $s)) {
    $L = My-Len $f; $tx = ''; try { $tx = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) } catch { continue }
    $tag = (@([regex]::Matches($tx, '(?im)^\s*\[(?:ti|al):([^\]]*)\]') | ForEach-Object { $_.Groups[1].Value }) -join ' ')
    if ((My-Kind "$([IO.Path]::GetFileNameWithoutExtension($f)) $tag") -ne $want) { continue }
    if ($L - $d -gt 20) { continue }
    if ([Math]::Abs($L - $d) -lt $bd) { $best = $f; $bd = [Math]::Abs($L - $d) }
  }
  if ($best) { Log "Lirik saya: dipakai karena judulnya sama ($(Split-Path $best -Leaf), $([int](My-Len $best)) d, lagu $([int]$d) d)" }
  $best
}
# lirik online tidak ada: pakai versi lain dari Lirik saya (durasinya beda, mungkin perlu disinkronkan ulang)
function My-NearApply {
  $s = Song-Now
  $np = My-Find $s -Near
  if (-not $np) { return $false }
  # Jangan menerapkan lirik versi lain yang durasinya jauh berbeda (mis. live 4:22
  # ke official video 3:24). Fallback ini hanya untuk variasi durasi kecil.
  $sd = [double]$s.dur; $nd = My-Len $np
  if ($sd -gt 0 -and $nd -gt 0) {
    $lim = [Math]::Max([double]$MyTol, [Math]::Min(12.0, $sd * 0.05))
    if ([Math]::Abs($nd - $sd) -gt $lim) { Log ("Lirik saya: versi terdekat dilewati (selisih {0} d; melebihi batas {1} d): {2}" -f [int][Math]::Abs($nd - $sd), [int]$lim, (Split-Path $np -Leaf)); return $false }
  }
  try {
    $L = Parse-Lyrics ([IO.File]::ReadAllText($np, [Text.Encoding]::UTF8))
    if (-not $L) { return $false }
    Log "Lirik saya: versi lain dipakai ($(Split-Path $np -Leaf), $([int](My-Len $np)) d, lagu $([int]$s.dur) d)"
    $script:lyrDur = 0.0; $script:lyr = $L; $script:src = 'Lirik saya, versi lain'; Render-Lyrics
    return $true
  } catch { Log "Lirik saya: $_"; return $false }
}
# shortcut ke folder; dibuat kalau belum ada, lengkap dengan catatan cara pakai
function Open-MyDir {
  try {
    [void](New-Item -ItemType Directory -Force -Path $MyDir)
    $rd = Join-Path $MyDir '_Cara pakai.txt'
    if (-not (Test-Path -LiteralPath $rd)) {
      $msg = @(
        'Folder Lirik saya - Mini Lirik',
        '',
        'Taruh lirik di sini supaya dipakai Mini Lirik (didahulukan dari lirik online).',
        '',
        '1. Beri nama file:  Artis - Judul.lrc   (dengan waktu)  atau  Artis - Judul.txt  (tanpa waktu)',
        '   Contoh: Jo Soegono - Sio Nona.lrc',
        '   Artis dan judul harus sama dengan yang tampil di Mini Lirik (lihat bagian atas editor lirik, tombol E).',
        '   Huruf besar/kecil, spasi, dan tanda baca tidak berpengaruh.',
        '2. Atau nama file bebas, asal di dalam file ada baris  [ar:Artis]  dan  [ti:Judul].',
        '3. Lirik tanpa waktu tampil sebagai lirik perkiraan; sinkronkan lewat editor (tombol E), lalu Simpan.',
        '4. Sampul sendiri: gambar  Artis - Judul.jpg  atau  .png  (atau menu ... > Pilih sampul).',
        '',
        'Simpan file sebagai UTF-8 (bawaan Notepad).'
      ) -join "`r`n"
      [IO.File]::WriteAllText($rd, $msg, (New-Object Text.UTF8Encoding $true))
    }
    Start-Process explorer.exe "`"$MyDir`""
  } catch { Log "Buka folder Lirik saya: $_" }
}
function My-Save($s, [string]$lrc) {
  [void](New-Item -ItemType Directory -Force -Path $MyDir)
  $name = ("$($s.artist) - $($s.title)" -replace '[\\/:*?"<>|\x00-\x1F]', '').Trim(' ', '.', '-')
  if (-not $name) { $name = Hash-Key $s.key }
  if ($name.Length -gt 120) { $name = $name.Substring(0, 120).Trim() }
  $file = "$name.lrc"
  # catatan panjang lagu selalu milik lagu yang sedang diputar; bawaan file impor bisa milik versi lain
  if ([double]$s.dur -gt 0) { $lrc = [regex]::Replace($lrc, '(?im)^\s*\[length:[^\]]*\][ \t]*\r?\n?', ''); $lrc = "[length:$(Fmt $s.dur)]`r`n" + $lrc }
  $ex = My-Find $s
  if ($ex) { $file = [IO.Path]::GetFileNameWithoutExtension($ex) + '.lrc' }
  elseif ((My-Cands $s).Count) {
    $live = $script:player -eq 'yt' -and "$($script:cur.raw)" -match '(?i)\blive\b'
    $n = $(if ($live) { 1 } else { 2 })
    do {
      $file = $(if ($live) { if ($n -eq 1) { "$name (Live).lrc" } else { "$name (Live $n).lrc" } } else { "$name (versi $n).lrc" }); $n++
    } while (Test-Path -LiteralPath (Join-Path $MyDir $file))
    Log "Lirik saya: versi baru ($([int]$s.dur) d), versi lain tidak ditimpa"
  }
  [IO.File]::WriteAllText((Join-Path $MyDir $file), $lrc, (New-Object Text.UTF8Encoding $false))
  $ix = My-Index
  foreach ($k in (My-Keys $s)) { $fl = @("$($ix[$k])" -split '\|' | Where-Object { $_ -and $_ -ne $file -and (Test-Path -LiteralPath (Join-Path $MyDir $_)) }); $ix[$k] = ((@($file) + $fl) -join '|') }
  [IO.File]::WriteAllText((Join-Path $MyDir 'indeks.json'), ($ix | ConvertTo-Json -Depth 2), (New-Object Text.UTF8Encoding $false))
  Log "Lirik saya disimpan: $file"
  $file
}
function My-Delete($s) {
  $p = My-Find $s
  if (-not $p) { return }
  $file = Split-Path $p -Leaf
  Remove-Item -LiteralPath $p -ErrorAction SilentlyContinue
  if ($Cfg.off.ContainsKey("lrc:$file")) { $Cfg.off.Remove("lrc:$file"); $script:dirty = $true }
  $ix = My-Index; $h = @{}
  foreach ($k in $ix.Keys) { $fl = @("$($ix[$k])" -split '\|' | Where-Object { $_ -and $_ -ne $file }); if ($fl.Count) { $h[$k] = $fl -join '|' } }
  [IO.File]::WriteAllText((Join-Path $MyDir 'indeks.json'), ($h | ConvertTo-Json -Depth 2), (New-Object Text.UTF8Encoding $false))
  Log "Lirik saya dihapus: $file"
}
# sampul pilihan sendiri: gambar "Artis - Judul.jpg/.png" di folder Lirik saya, didahulukan dari sampul online
$MyImgExt = @('.jpg', '.jpeg', '.png', '.bmp')
function My-Cover($s) {
  if (-not $s -or -not (Test-Path -LiteralPath $MyDir)) { return $null }
  $cand = @(My-Norm $s.artist $s.title)
  $kp = "$($s.key)".Split('|', 2); if ($kp.Count -eq 2) { $cand += My-Norm $kp[0] $kp[1] }
  foreach ($fi in @(Get-ChildItem -LiteralPath $MyDir -File -ErrorAction SilentlyContinue | Where-Object { $MyImgExt -contains $_.Extension.ToLowerInvariant() })) {
    $parts = [IO.Path]::GetFileNameWithoutExtension($fi.Name) -split '\s+[-\u2013]\s+', 2
    if ($parts.Count -ne 2) { continue }
    foreach ($k in (My-Norm $parts[0] $parts[1])) { if ($cand -contains $k) { return $fi.FullName } }
  }
  $null
}
function Start-Art {
  $c = My-Cover (Song-Now)
  if ($c) { $script:artFallback = ''; Set-Art $c; return }
  Start-Work 'art' $false
}
function Pick-Cover {
  $s = Song-Now
  if (-not $s) { return }
  $dlg = New-Object Microsoft.Win32.OpenFileDialog
  $dlg.Filter = 'Gambar (*.jpg;*.jpeg;*.png;*.bmp)|*.jpg;*.jpeg;*.png;*.bmp'
  if (-not $dlg.ShowDialog()) { return }
  try {
    [void](New-Item -ItemType Directory -Force -Path $MyDir)
    $name = ("$($s.artist) - $($s.title)" -replace '[\\/:*?"<>|\x00-\x1F]', '').Trim(' ', '.', '-')
    if (-not $name) { return }
    # sampul lama lagu ini dengan ekstensi lain diganti
    foreach ($e in $MyImgExt) { $o = Join-Path $MyDir "$name$e"; if ((Test-Path -LiteralPath $o) -and $o -ne $dlg.FileName) { Remove-Item -LiteralPath $o -Force } }
    $dst = Join-Path $MyDir ($name + [IO.Path]::GetExtension($dlg.FileName).ToLowerInvariant())
    if ($dst -ne $dlg.FileName) { Copy-Item -LiteralPath $dlg.FileName -Destination $dst -Force }
    Log "Sampul pilihan disimpan: $(Split-Path $dst -Leaf)"
    $script:thumbWait = $false
    Set-Art $dst
    if ($script:fsWin -and $script:fsWin.IsVisible) { Set-FsBigArt $dst }
  } catch { Log "Pilih sampul: $_" }
}
# lirik untuk lagu yang sedang diputar: Lirik saya dulu, kalau tidak ada baru dicari online
# Aeri: lirik lagu berikutnya disiapkan sesudah lagu berjalan 10 detik, lalu sekali lagi menjelang habis (antreannya bisa berubah)
$script:preKey = ''; $script:preEnd = ''
function Pre-Next {
  if ($script:player -ne 'yt' -or $script:ytProc -ne 'aeri' -or -not $script:playing -or -not $script:cur -or $script:lyrPending) { return }
  $p = Now-Pos; $left = $script:dur - $p
  if ($p -ge 10 -and $script:preKey -ne $script:key) { $script:preKey = $script:key }
  elseif ($p -ge 30 -and $left -le 25 -and $script:preEnd -ne $script:key) { $script:preEnd = $script:key }
  else { return }
  Start-Work 'lyraerin' $false $null 'pre'
}
function Start-Lyr([bool]$fresh) {
  $script:lyrAtDur = [double]$script:dur; $script:lyrChk = $false
  $script:lyrFile = ''; Load-Off ''
  # geseran pembuka dari Lirik saya sebelumnya dilepas dulu (versi lain lagu yang sama bisa beda pembukanya)
  if ($script:myPemb) { $script:myPemb = $false; $script:autoOff = $(if ($script:ytOnMem.ContainsKey($script:key)) { [double]$script:ytOnMem[$script:key] } else { 0.0 }) }
  $p = My-Title (Song-Now)
  if ($p) {
    try {
      $txt = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)
      $L = Parse-Lyrics $txt
      if ($L) {
        $pm = [regex]::Match($txt, '(?im)^\s*\[mlpembuka:\s*(-?\d+(?:\.\d+)?)\s*\]')
        if ($pm.Success -and $script:player -eq 'yt') {
          $script:autoOff = [double]::Parse($pm.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture)
          $script:ytOn = $null; $script:myPemb = $true
          Log ("Lirik saya: geseran pembuka {0:0.0} d sesuai saat disinkronkan: {1}" -f $script:autoOff, $script:key)
        }
        $script:lyrDur = 0.0; $script:lyr = $L; $script:src = 'Lirik saya'; $script:lyrFile = (Split-Path $p -Leaf); Load-Off $txt; Render-Lyrics; return
      }
    } catch { Log "Lirik saya: $_" }
  }
  Start-Work 'lyr' $fresh
}

# ---------- editor lirik ----------
$EdXamlText = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Buat / perbaiki lirik - Mini Lirik" Width="700" Height="660" MinWidth="520" MinHeight="460" Topmost="True"
        WindowStartupLocation="CenterScreen" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" Background="%BG%" Foreground="%FG%">
  <Window.Resources>
    <Style x:Key="EB" TargetType="Button">
      <Setter Property="Foreground" Value="%FG%"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,6,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="%CARD%" CornerRadius="7" BorderBrush="%BOR%" BorderThickness="1" Padding="12,6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="%HOV%"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="EBA" TargetType="Button" BasedOn="{StaticResource EB}">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="#FFFA2D48" CornerRadius="7" Padding="14,6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#FFE0233D"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Tab" TargetType="RadioButton">
      <Setter Property="Foreground" Value="%FG%"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="edtab"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="6" Padding="14,5" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="%SEG%"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ListBoxItem">
      <Setter Property="Foreground" Value="%FG%"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" Padding="10,5" CornerRadius="5" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="%HOV%"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#40FA2D48"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="18,14,18,12">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <Grid>
      <StackPanel Margin="0,0,110,0">
        <TextBlock x:Name="EdSong" FontSize="16" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
        <TextBlock x:Name="EdInfo" Foreground="%SUB%" FontSize="12" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
      </StackPanel>
      <TextBlock x:Name="EdPos" HorizontalAlignment="Right" VerticalAlignment="Top" FontFamily="Consolas" FontSize="20" Foreground="%FG%"/>
    </Grid>
    <Border Grid.Row="1" Background="%SEGBOX%" CornerRadius="8" Padding="2" HorizontalAlignment="Left" Margin="0,12,0,10">
      <StackPanel Orientation="Horizontal">
        <RadioButton x:Name="EdTabT" Style="{StaticResource Tab}" Content="1. Teks lirik"/>
        <RadioButton x:Name="EdTabS" Style="{StaticResource Tab}" Content="2. Sinkron waktu"/>
      </StackPanel>
    </Border>
    <Grid Grid.Row="2">
      <TextBox x:Name="EdText" AcceptsReturn="True" AcceptsTab="False" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"
               FontSize="14" Padding="10,8" Background="%CARD%" Foreground="%FG%" CaretBrush="%FG%" BorderBrush="%BOR%" BorderThickness="1"/>
      <ListBox x:Name="EdList" Visibility="Collapsed" Background="%CARD%" BorderBrush="%BOR%" BorderThickness="1" Padding="4"
               ScrollViewer.HorizontalScrollBarVisibility="Disabled" FontSize="14"/>
    </Grid>
    <StackPanel Grid.Row="3" Margin="0,8,0,8">
      <TextBlock x:Name="EdWarn" Foreground="#FFFF6B6B" FontWeight="SemiBold" TextWrapping="Wrap" Visibility="Collapsed" Margin="0,0,0,4"
                 Text="Lagu yang diputar sudah berganti. Putar lagi lagu di atas supaya waktunya pas."/>
      <TextBlock x:Name="EdHelp" Foreground="%SUB%" FontSize="12" TextWrapping="Wrap"/>
    </StackPanel>
    <Grid Grid.Row="4">
      <WrapPanel x:Name="EdBtnT">
        <Button x:Name="EdTake" Style="{StaticResource EB}" Content="Ambil lirik yang tampil"/>
        <Button x:Name="EdImport" Style="{StaticResource EB}" Content="Impor .lrc / .txt..."/>
        <Button x:Name="EdNext" Style="{StaticResource EBA}" Content="Lanjut ke sinkron"/>
      </WrapPanel>
      <WrapPanel x:Name="EdBtnS" Visibility="Collapsed">
        <Button x:Name="EdBack5" Style="{StaticResource EB}" Content="Mundur 5 d" ToolTip="Putar ulang 5 detik ke belakang"/>
        <Button x:Name="EdPlay" Style="{StaticResource EB}" Content="Putar / jeda"/>
        <Button x:Name="EdTap" Style="{StaticResource EB}" Content="Tandai (Spasi)"/>
        <Button x:Name="EdUndo" Style="{StaticResource EB}" Content="Urungkan (Ctrl+Z)"/>
        <Button x:Name="EdReset" Style="{StaticResource EB}" Content="Reset waktu" ToolTip="Hapus semua waktu dan putar lagu dari awal"/>
        <Button x:Name="EdPrev" Style="{StaticResource EB}" Content="Pratinjau di Mini Lirik"/>
        <Button x:Name="EdExport" Style="{StaticResource EB}" Content="Ekspor .lrc..."/>
        <Button x:Name="EdDel" Style="{StaticResource EB}" Content="Hapus dari Lirik saya"/>
        <Button x:Name="EdSave" Style="{StaticResource EBA}" Content="Simpan ke Lirik saya"/>
      </WrapPanel>
    </Grid>
  </Grid>
</Window>
'@
function Ed-T([double]$t) {
  if ($t -lt 0) { return '--:--.--' }
  [string]::Format($Inv, '{0:00}:{1:00.00}', [int][Math]::Floor($t / 60), [Math]::Floor(($t % 60) * 100) / 100)
}
function Ed-FromText([string]$txt) {
  $rows = New-Object System.Collections.ArrayList
  foreach ($raw in ("$txt".TrimStart([char]0xFEFF) -split "`r?`n")) {
    $x = $raw.Trim()
    if ($x -match '^\[[A-Za-z#]+:[^\]]*\]$') { continue }
    $t = -1.0
    $m = [regex]::Match($x, '^((?:\[\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?\])+)\s*(.*)$')
    if ($m.Success) {
      $g = [regex]::Match($m.Groups[1].Value, '\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]')
      $t = [int]$g.Groups[1].Value * 60 + [double]::Parse($g.Groups[2].Value.Replace(':', '.'), $Inv); $x = $m.Groups[2].Value.Trim()
    }
    $x = ([regex]::Replace($x, '<\d+:\d+(?:[.:]\d+)?>', '')).Trim()
    if (-not $x -and $t -lt 0) { continue }
    if ($x -eq '...' -or $x -eq "$Dots") { $x = '' }
    [void]$rows.Add(@{ t = $t; text = $x; tb = $null })
  }
  , $rows
}
function Ed-ToText {
  $out = foreach ($r in $script:Ed.rows) {
    $x = $(if ($r.text) { $r.text } else { '...' })
    if ($r.t -ge 0) { '[' + (Ed-T $r.t) + '] ' + $x } else { $x }
  }
  ($out -join "`r`n")
}
# lagu di editor masih yang diputar? Judul mentah ikut dicek: studio dan live bisa punya artis|judul yang sama
function Ed-Live { $script:Ed -and $script:cur -and $script:key -eq $script:Ed.song.key -and "$($script:cur.raw)" -eq "$($script:Ed.raw)" }
# geseran dan pembuka yang berlaku untuk waktu di editor; nilai terakhir diingat kalau lagunya sudah berganti
function Ed-Off {
  $E = $script:Ed
  if (Ed-Live) { $E.off = [double]$script:off; $E.pemb = $(if ($script:player -eq 'yt') { [double]$script:autoOff } else { $null }) }
  [double]$E.off
}
# Waktu di editor diukur dengan geseran lagu yang sedang aktif. File harus benar juga di PC lain dan di TV, jadi geserannya
# dimasukkan ke waktu baris dan ditandai [mlgeser:0]. -Raw = apa adanya, untuk pratinjau (geserannya masih aktif).
function Ed-Lrc([switch]$Raw) {
  $s = $script:Ed.song; $sh = Ed-Off; if ($Raw) { $sh = 0.0 }
  # durasi diambil saat menyimpan (saat editor dibuka, browser kadang masih melaporkan durasi video sebelumnya)
  if ((Ed-Live) -and $script:dur -gt 0) { $s.dur = [double]$script:dur }
  $sb = New-Object System.Text.StringBuilder
  if ($s.artist) { [void]$sb.Append("[ar:$($s.artist)]`r`n") }
  [void]$sb.Append("[ti:$($s.title)]`r`n")
  if ($s.album) { [void]$sb.Append("[al:$($s.album)]`r`n") }
  if ($s.dur -gt 0) { [void]$sb.Append("[length:$(Fmt $s.dur)]`r`n") }
  [void]$sb.Append("[re:Mini Lirik]`r`n")
  # lirik yang disinkronkan di video YouTube: geseran pembuka saat itu ikut dicatat, supaya saat diputar lagi waktunya sama persis
  if ($null -ne $script:Ed.pemb) { [void]$sb.Append(('[mlpembuka:{0}]' -f ([double]$script:Ed.pemb).ToString('0.00', [Globalization.CultureInfo]::InvariantCulture)) + "`r`n") }
  if (-not $Raw) { [void]$sb.Append("[mlgeser:0]`r`n") }
  foreach ($r in @($script:Ed.rows | Where-Object { $_.t -ge 0 } | Sort-Object { $_.t })) { [void]$sb.Append('[' + (Ed-T ([Math]::Max(0.0, [Math]::Round($r.t - $sh, 2)))) + ']' + $r.text + "`r`n") }
  $sb.ToString()
}
function Ed-Rebuild {
  $E = $script:Ed; $lb = $E.c.EdList
  $lb.Items.Clear(); $E.play = -1
  foreach ($r in $E.rows) {
    $g = New-Object System.Windows.Controls.Grid
    $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength 86
    [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))
    $tt = New-Object System.Windows.Controls.TextBlock; $tt.FontFamily = 'Consolas'; $tt.VerticalAlignment = 'Center'; $tt.Foreground = $E.fg
    $tx = New-Object System.Windows.Controls.TextBlock; $tx.TextTrimming = 'CharacterEllipsis'; $tx.VerticalAlignment = 'Center'; $tx.Foreground = $E.fg
    $tx.Text = $(if ($r.text) { $r.text } else { '(jeda musik)' }); if (-not $r.text) { $tx.Opacity = 0.55; $tx.FontStyle = 'Italic' }
    [System.Windows.Controls.Grid]::SetColumn($tx, 1)
    [void]$g.Children.Add($tt); [void]$g.Children.Add($tx)
    $r.tb = $tt; Ed-RowT $r
    [void]$lb.Items.Add($g)
  }
  Ed-Select $E.sel
}
function Ed-RowT($r) { $r.tb.Text = Ed-T $r.t; $r.tb.Opacity = $(if ($r.t -ge 0) { 0.9 } else { 0.35 }) }
function Ed-Select([int]$i) {
  $E = $script:Ed; $n = $E.rows.Count
  if (-not $n) { return }
  $i = [Math]::Max(0, [Math]::Min($n - 1, $i)); $E.sel = $i
  $lb = $E.c.EdList; $E.selBusy = $true; $lb.SelectedIndex = $i; $E.selBusy = $false
  $j = [Math]::Min($n - 1, $i + 3); $lb.ScrollIntoView($lb.Items[$j]); $lb.ScrollIntoView($lb.Items[$i])
}
function Ed-SetT([int]$i, [double]$t) {
  $E = $script:Ed
  if ($i -lt 0 -or $i -ge $E.rows.Count) { return }
  $r = $E.rows[$i]
  [void]$E.undo.Add(@{ i = $i; t = $r.t; sel = $E.sel }); $E.dirty = $true
  $r.t = $(if ($t -lt 0) { -1.0 } else { [Math]::Round($t, 2) }); Ed-RowT $r
}
# baris yang sedang dinyanyikan menurut waktunya (baris terakhir yang waktunya sudah lewat)
function Ed-Play {
  $E = $script:Ed; $now = (Now-Pos) + (Lyr-Off); $p = -1
  for ($i = 0; $i -lt $E.rows.Count; $i++) { $x = $E.rows[$i].t; if ($x -ge 0 -and $x -le $now + 0.05) { $p = $i } }
  $p
}
# waktu baris yang sedang dinyanyikan ditulis merah tebal, supaya terlihat walau sedang memilih baris lain
function Ed-MarkPlay([int]$p) {
  $E = $script:Ed
  if ($E.play -ge 0 -and $E.play -lt $E.rows.Count) { $r = $E.rows[$E.play]; $r.tb.Foreground = $E.fg; $r.tb.FontWeight = 'Normal'; Ed-RowT $r }
  $E.play = $p
  if ($p -ge 0 -and $p -lt $E.rows.Count) { $r = $E.rows[$p]; $r.tb.Foreground = $E.acc; $r.tb.FontWeight = 'Bold'; $r.tb.Opacity = 1 }
}
# setelah klik/panah/geser: sorotan berhenti mengikuti lagu selama 5 detik supaya baris pilihanmu tidak lari
function Ed-Hold { $script:Ed.hold = $SW.ElapsedMilliseconds + 5000 }
function Ed-Manual { $SW.ElapsedMilliseconds -lt [double]$script:Ed.hold }
# sorotan merah = baris berikutnya yang akan ditandai (ikut lagu); waktu merah tebal = baris yang sedang dinyanyikan
function Ed-Follow {
  $E = $script:Ed
  if (-not $E -or $E.page -ne 'S' -or -not $E.rows.Count) { return }
  $p = Ed-Play
  if ($p -ne $E.play) { Ed-MarkPlay $p }
  if (Ed-Manual) { return }
  $q = [Math]::Min($E.rows.Count - 1, $p + 1)
  if ($q -ne $E.sel -or $E.c.EdList.SelectedIndex -ne $q) { Ed-Select $q }
}
# Spasi = "baris ini mulai sekarang". Baris yang diberi waktu:
# - baris pilihanmu, kalau baru saja memilih sendiri (klik/panah)
# - selain itu baris yang disorot merah (berikutnya); atau baris yang sedang dinyanyikan kalau waktunya lebih dekat (baris itu muncul terlalu cepat)
function Ed-Tap {
  $E = $script:Ed; $n = $E.rows.Count
  if (-not $n) { return }
  # dikurangi 0,2 detik: jeda refleks antara mendengar dan menekan Spasi
  $now = [Math]::Max(0.0, (Now-Pos) + (Lyr-Off) - 0.2)
  if ((Ed-Manual) -and $E.c.EdList.SelectedIndex -ge 0) { $i = $E.sel }
  else {
    $p = Ed-Play; $i = [Math]::Min($n - 1, $p + 1)
    $justTapped = $E.lastTap -eq $p -and $SW.ElapsedMilliseconds - [double]$E.lastTapMs -lt 2000
    if ($p -ge 0 -and $i -ne $p -and -not $justTapped) {
      $tn = $E.rows[$i].t
      if ($tn -ge 0 -and [Math]::Abs($E.rows[$p].t - $now) -lt [Math]::Abs($tn - $now)) { $i = $p }
    }
  }
  Ed-SetT $i $now
  $E.lastTap = $i; $E.lastTapMs = $SW.ElapsedMilliseconds; $E.hold = 0
  Ed-MarkPlay $i; Ed-Select ([Math]::Min($n - 1, $i + 1))
}
function Ed-Undo {
  $E = $script:Ed
  if (-not $E.undo.Count) { return }
  $u = $E.undo[$E.undo.Count - 1]; $E.undo.RemoveAt($E.undo.Count - 1)
  if ($u.ContainsKey('all')) { for ($i = 0; $i -lt $E.rows.Count -and $i -lt $u.all.Count; $i++) { $E.rows[$i].t = [double]$u.all[$i]; Ed-RowT $E.rows[$i] } }
  else { $r = $E.rows[$u.i]; $r.t = $u.t; Ed-RowT $r }
  Ed-MarkPlay -1; Ed-Hold; Ed-Select $u.sel
}
# semua waktu dihapus dan lagu diputar ulang dari awal (bisa diurungkan)
function Ed-Reset {
  $E = $script:Ed
  if (-not $E.rows.Count) { return }
  if ([System.Windows.MessageBox]::Show($E.win, 'Hapus semua waktu lalu putar lagu dari awal? Bisa dikembalikan dengan Urungkan (Ctrl+Z).', 'Editor lirik', 'YesNo', 'Question') -ne 'Yes') { return }
  [void]$E.undo.Add(@{ all = @($E.rows | ForEach-Object { [double]$_.t }); sel = $E.sel })
  foreach ($r in $E.rows) { $r.t = -1.0; Ed-RowT $r }
  $E.dirty = $true; $E.hold = 0; $E.lastTap = -1
  Ed-MarkPlay -1; Seek-To 0
  if (-not $script:playing) { Toggle-Play }
  [void]$E.c.EdList.Focus()
}
function Ed-Page([string]$p) {
  $E = $script:Ed; $c = $E.c; $old = $E.page; $E.page = $p
  if ($p -eq 'S') {
    if ($old -ne 'S') { $E.rows = Ed-FromText $c.EdText.Text; $E.undo.Clear() }
    $E.sel = 0; for ($i = 0; $i -lt $E.rows.Count; $i++) { if ($E.rows[$i].t -lt 0) { $E.sel = $i; break } }
    Ed-Rebuild
    $c.EdText.Visibility = 'Collapsed'; $c.EdList.Visibility = 'Visible'; $c.EdBtnT.Visibility = 'Collapsed'; $c.EdBtnS.Visibility = 'Visible'
    $c.EdHelp.Text = 'Sorotan merah: baris berikutnya. Tekan Spasi tepat saat baris itu mulai dinyanyikan, sorotan lalu turun. Waktu merah tebal: baris yang sedang dinyanyikan (ikut lagu). Baris yang muncul terlalu cepat: tekan Spasi saat ia benar-benar mulai, Mini Lirik memperbaikinya. Mau pilih sendiri: klik baris atau panah atas/bawah, lalu Spasi. Panah kiri/kanan: geser 0,1 d. Delete: hapus waktu. Klik dua kali/Enter: putar dari baris itu. Ctrl+S: simpan.'
    $c.EdDel.Visibility = $(if (My-Find $E.song) { 'Visible' } else { 'Collapsed' })
    $c.EdTabS.IsChecked = $true; [void]$c.EdList.Focus()
  } else {
    if ($old -eq 'S') { $c.EdText.Text = Ed-ToText }
    $c.EdText.Visibility = 'Visible'; $c.EdList.Visibility = 'Collapsed'; $c.EdBtnT.Visibility = 'Visible'; $c.EdBtnS.Visibility = 'Collapsed'
    $c.EdHelp.Text = 'Tempel atau ketik lirik, satu baris lirik per baris. Baris kosong diabaikan; tulis ... untuk jeda musik. Baris yang sudah punya waktu [mm:dd.xx] tetap dipakai.'
    $c.EdTabT.IsChecked = $true; [void]$c.EdText.Focus()
  }
}
function Ed-Apply([string]$lrc, [string]$src) {
  if (-not (Ed-Live)) { return }
  $L = Parse-Lyrics $lrc
  if ($L) { $script:lyrDur = 0.0; $script:lyr = $L; $script:src = $src; $script:lyrCredit = $null; Render-Lyrics }
}
function Ed-Save {
  $E = $script:Ed; $w = $E.win
  $done = @($E.rows | Where-Object { $_.t -ge 0 }).Count
  $miss = @($E.rows | Where-Object { $_.t -lt 0 -and $_.text }).Count
  if (-not $done) { [void][System.Windows.MessageBox]::Show($w, 'Belum ada baris yang diberi waktu. Putar lagunya dan tekan Spasi di tiap baris dulu.', 'Lirik saya', 'OK', 'Information'); return }
  if ($miss -and [System.Windows.MessageBox]::Show($w, "$miss baris belum diberi waktu dan tidak ikut disimpan. Tetap simpan?", 'Lirik saya', 'YesNo', 'Question') -ne 'Yes') { return }
  $lrc = Ed-Lrc
  try { $file = My-Save $E.song $lrc } catch { [void][System.Windows.MessageBox]::Show($w, "Gagal menyimpan: $_", 'Lirik saya', 'OK', 'Error'); return }
  $sh = [double]$E.off
  if ([Math]::Abs($sh) -ge 0.001) {
    # waktu di file sudah termasuk geseran: waktu di editor disamakan, lalu geserannya dinolkan untuk file ini
    foreach ($r in $E.rows) { if ($r.t -ge 0) { $r.t = [Math]::Max(0.0, [Math]::Round($r.t - $sh, 2)); if ($r.tb) { Ed-RowT $r } } }
    foreach ($u in $E.undo) {
      if ($u.ContainsKey('all')) { $u.all = @($u.all | ForEach-Object { if ($_ -ge 0) { [Math]::Max(0.0, $_ - $sh) } else { $_ } }) }
      elseif ($u.t -ge 0) { $u.t = [Math]::Max(0.0, $u.t - $sh) }
    }
    Log ("Lirik saya: geseran {0:0.00} d dimasukkan ke waktu baris: {1}" -f $sh, $file)
  }
  $E.off = 0.0
  $E.dirty = $false; Ed-Apply $lrc 'Lirik saya'
  if (Ed-Live) { $script:lyrFile = "$file"; Set-Off 0 }
  $E.c.EdDel.Visibility = 'Visible'
  $E.c.EdInfo.Text = "Tersimpan di Lirik saya: $file"
}
function Open-Editor {
  if ($script:Ed -and $script:Ed.win -and $script:Ed.win.IsVisible) { [void]$script:Ed.win.Activate(); return }
  $s = Song-Now
  if (-not $s) { return }
  $dark = Win-Dark
  $pal = $(if ($dark) { @{ BG = '#FF202020'; FG = '#FFF2F2F2'; CARD = '#FF2B2B2B'; BOR = '#33FFFFFF'; HOV = '#FF3A3A3A'; SUB = '#FFA1A1A6'; SEG = '#FF3A3A3A'; SEGBOX = '#FF1A1A1A' } }
          else { @{ BG = '#FFF6F6F7'; FG = '#FF1D1D1F'; CARD = '#FFFFFFFF'; BOR = '#26000000'; HOV = '#FFF2F2F4'; SUB = '#FF6E6E73'; SEG = '#FFFFFFFF'; SEGBOX = '#FFE9E9EB' } })
  $x = $EdXamlText; foreach ($k in $pal.Keys) { $x = $x.Replace("%$k%", $pal[$k]) }
  if ($dark) { $x = $x.Replace("  <Window.Resources>`n", "  <Window.Resources>`n" + $DarkSetStyles + "`n") }
  $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$x)))
  if (Test-Path $IcoPath) { try { $w.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $IcoPath)) } catch {} }
  $c = @{}
  foreach ($n in 'EdSong','EdInfo','EdPos','EdTabT','EdTabS','EdText','EdList','EdWarn','EdHelp','EdBtnT','EdBtnS','EdTake','EdImport','EdNext','EdBack5','EdPlay','EdTap','EdUndo','EdReset','EdPrev','EdExport','EdDel','EdSave') { $c[$n] = $w.FindName($n) }
  $script:Ed = @{ acc = (Brush '#FFFF5A70'); play = -1; hold = 0; lastTap = -1; lastTapMs = 0; fg = (Brush $pal.FG); win = $w; c = $c; song = $s; raw = "$($script:cur.raw)"; off = [double]$script:off; pemb = $null; rows = (New-Object System.Collections.ArrayList); undo = (New-Object System.Collections.ArrayList); sel = 0; page = ''; dirty = $false; selBusy = $false; dark = $dark }
  $c.EdSong.Text = $(if ($s.artist) { "$($s.artist) - $($s.title)" } else { $s.title })
  $mine = My-Find $s
  $c.EdInfo.Text = $(if ($mine) { "Dari Lirik saya: $(Split-Path $mine -Leaf)" } elseif ($script:lyr) { "Lirik sekarang dari $($script:src). Hasil editan disimpan di Lirik saya." } else { 'Lirik belum ada. Tempel liriknya, lalu sinkronkan.' })
  $w.Add_SourceInitialized({ param($s0, $e0) $h = (New-Object System.Windows.Interop.WindowInteropHelper($s0)).Handle; $v = $(if ($script:Ed.dark) { 1 } else { 0 }); [void][MiniWin]::DwmSetWindowAttribute($h, 20, [ref]$v, 4) })
  # isi awal: lirik yang sedang tampil (sinkron dengan waktunya, atau teks biasa)
  $txt = ''
  if ($mine) { $txt = [IO.File]::ReadAllText($mine, [Text.Encoding]::UTF8) }
  elseif ($script:lyr -and $script:key -eq $s.key) {
    $txt = (@(foreach ($ln in $script:lyr.lines) { $y = $(if ($ln.text) { $ln.text } else { '...' }); if ($script:lyr.synced) { '[' + (Ed-T $ln.t) + '] ' + $y } else { $y } }) -join "`r`n")
  }
  $c.EdText.Text = $txt
  $c.EdTabT.Add_Checked({ if ($script:Ed.page -ne 'T') { Ed-Page 'T' } })
  $c.EdTabS.Add_Checked({ if ($script:Ed.page -ne 'S') { Ed-Page 'S' } })
  $c.EdTake.Add_Click({
    if (-not $script:lyr -or $script:key -ne $script:Ed.song.key) { return }
    $script:Ed.c.EdText.Text = (@(foreach ($ln in $script:lyr.lines) { $y = $(if ($ln.text) { $ln.text } else { '...' }); if ($script:lyr.synced) { '[' + (Ed-T $ln.t) + '] ' + $y } else { $y } }) -join "`r`n")
  })
  $c.EdImport.Add_Click({
    $dlg = New-Object Microsoft.Win32.OpenFileDialog; $dlg.Filter = 'Lirik (*.lrc;*.txt)|*.lrc;*.txt|Semua file|*.*'
    if ($dlg.ShowDialog($script:Ed.win)) { $script:Ed.c.EdText.Text = [IO.File]::ReadAllText($dlg.FileName, [Text.Encoding]::UTF8) }
  })
  $c.EdNext.Add_Click({ Ed-Page 'S' })
  $c.EdBack5.Add_Click({ Seek-To ([Math]::Max(0.0, (Now-Pos) - 5)) })
  $c.EdPlay.Add_Click({ Toggle-Play })
  $c.EdTap.Add_Click({ Ed-Tap; [void]$script:Ed.c.EdList.Focus() })
  $c.EdUndo.Add_Click({ Ed-Undo })
  $c.EdReset.Add_Click({ Ed-Reset })
  $c.EdPrev.Add_Click({ Ed-Apply (Ed-Lrc -Raw) 'pratinjau editor' })
  $c.EdSave.Add_Click({ Ed-Save })
  $c.EdExport.Add_Click({
    $s0 = $script:Ed.song
    $dlg = New-Object Microsoft.Win32.SaveFileDialog; $dlg.Filter = 'Lirik LRC (*.lrc)|*.lrc'
    $dlg.FileName = ("$($s0.artist) - $($s0.title)" -replace '[\\/:*?"<>|]', '').Trim(' ', '-') + '.lrc'
    if ($dlg.ShowDialog($script:Ed.win)) { [IO.File]::WriteAllText($dlg.FileName, (Ed-Lrc), (New-Object Text.UTF8Encoding $false)) }
  })
  $c.EdDel.Add_Click({
    $w0 = $script:Ed.win
    if ([System.Windows.MessageBox]::Show($w0, 'Hapus lirik lagu ini dari Lirik saya? Mini Lirik akan kembali memakai lirik online.', 'Lirik saya', 'YesNo', 'Question') -ne 'Yes') { return }
    My-Delete $script:Ed.song; $script:Ed.c.EdDel.Visibility = 'Collapsed'; $script:Ed.c.EdInfo.Text = 'Dihapus dari Lirik saya.'
    if ($script:key -eq $script:Ed.song.key) { Set-Message 'Mencari lirik...'; Start-Work 'lyr' $false }
  })
  $c.EdList.Add_SelectionChanged({ if (-not $script:Ed.selBusy -and $script:Ed.c.EdList.SelectedIndex -ge 0) { $script:Ed.sel = $script:Ed.c.EdList.SelectedIndex; Ed-Hold } })
  $c.EdList.Add_MouseDoubleClick({ $r = $script:Ed.rows[$script:Ed.sel]; $script:Ed.hold = 0; if ($r -and $r.t -ge 0) { Seek-To ([Math]::Max(0.0, $r.t - (Lyr-Off) - 1)) } })
  $w.Add_PreviewKeyDown({
    param($s0, $e)
    $ed = $script:Ed; $ctrl = [System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control
    if ($ctrl -and $e.Key -eq 'S') { if ($ed.page -eq 'T') { Ed-Page 'S' }; Ed-Save; $e.Handled = $true; return }
    if ($ed.page -ne 'S') { return }
    $r = $(if ($ed.rows.Count -and $ed.sel -ge 0 -and $ed.sel -lt $ed.rows.Count) { $ed.rows[$ed.sel] } else { $null })
    switch ("$($e.Key)") {
      'Space' { Ed-Tap; $e.Handled = $true }
      'Up' { Ed-Hold; Ed-Select ($ed.sel - 1); $e.Handled = $true }
      'Down' { Ed-Hold; Ed-Select ($ed.sel + 1); $e.Handled = $true }
      'Left' { Ed-Hold; if ($r -and $r.t -ge 0) { Ed-SetT $ed.sel ([Math]::Max(0.0, $r.t - 0.1)) }; $e.Handled = $true }
      'Right' { Ed-Hold; if ($r -and $r.t -ge 0) { Ed-SetT $ed.sel ($r.t + 0.1) }; $e.Handled = $true }
      'Delete' { Ed-Hold; if ($r) { Ed-SetT $ed.sel -1 }; $e.Handled = $true }
      'Back' { Ed-Hold; if ($r) { Ed-SetT $ed.sel -1 }; $e.Handled = $true }
      'Return' { $ed.hold = 0; if ($r -and $r.t -ge 0) { Seek-To ([Math]::Max(0.0, $r.t - (Lyr-Off) - 1)) }; $e.Handled = $true }
      'Z' { if ($ctrl) { Ed-Undo; $e.Handled = $true } }
    }
  })
  $tm = New-Object System.Windows.Threading.DispatcherTimer; $tm.Interval = [TimeSpan]::FromMilliseconds(100)
  $tm.Add_Tick({ $ed = $script:Ed; if (-not $ed) { return }; $ed.c.EdPos.Text = Ed-T ([Math]::Max(0.0, (Now-Pos) + (Lyr-Off))); $ed.c.EdWarn.Visibility = $(if (-not (Ed-Live)) { 'Visible' } else { 'Collapsed' }); [void](Ed-Off); Ed-Follow })
  $script:Ed.tm = $tm; $tm.Start()
  $w.Add_Closing({
    param($s0, $e)
    $ed = $script:Ed
    if ($ed.dirty -and [System.Windows.MessageBox]::Show($ed.win, 'Perubahan waktu belum disimpan ke Lirik saya. Tutup saja?', 'Lirik saya', 'YesNo', 'Question') -ne 'Yes') { $e.Cancel = $true }
  })
  $w.Add_Closed({ if ($script:Ed) { $script:Ed.tm.Stop(); $script:Ed = $null } })
  Ed-Page $(if ($txt) { 'S' } else { 'T' })
  $w.Show(); [void]$w.Activate()
}

# ---------- taskbar kedua (pilihan "Keduanya"): salinan taskbar utama untuk monitor kedua ----------
$TaskWin2 = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $TXaml))
$script:T2 = @{}
foreach ($nm in 'TBox','TLyrCol','TLyrSP','TBYt','TArt','TSrc','TTitleCol','TTit','TArtist','TAccent','TL1','TL1T','TL2','TBPrev','TBPlay','TPIcon','TBNext','TProgCol','TCurT','TBar','TBarBg','TBarFill','TThumb','TDurT','TBLyr','TBList','TBVol') { $script:T2[$nm] = $TaskWin2.FindName($nm) }
foreach ($k in 'Fg', 'HoverBg', 'BtnBg', 'TrackBg') { if ($TaskWin.Resources.Contains($k)) { $TaskWin2.Resources[$k] = $TaskWin.Resources[$k] } }
$script:T2.TThumb.Fill = $TThumb.Fill
$script:T2.TBVol.Visibility = 'Collapsed'; $script:T2.TBar.Cursor = [System.Windows.Input.Cursors]::Arrow
$script:T2.TBox.Add_MouseEnter({ Set-TaskHover $script:T2 $true }); $script:T2.TBox.Add_MouseLeave({ Set-TaskHover $script:T2 $false })
$script:T2.TBPlay.Add_Click({ Toggle-Play }); $script:T2.TBNext.Add_Click({ Skip 1 }); $script:T2.TBPrev.Add_Click({ Skip -1 })
$script:T2.TBLyr.Add_Click({ if (Win-Restore 's') { return }; $script:companion = -not $script:companion; Update-Visibility })
$script:T2.TBYt.Add_Click({ Set-YtOv (-not [bool]$Cfg.ytOv) })
$script:T2.TBList.Add_Click({ $TBList.RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) })
$TaskWin2.ContextMenu = $Menu
$script:task2Hwnd = [IntPtr]::Zero; $script:taskPlaced2 = $false; $script:taskSup2 = $false; $script:taskB1 = $null; $script:taskB2 = $null
$TaskWin2.Add_SourceInitialized({ $script:task2Hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($TaskWin2)).Handle })
function Apply-TaskLayout2([double]$w) {
  $m = $script:T2
  Show-If $m.TBList ($w -ge 820); Show-If $m.TProgCol ($w -ge 700); Show-If $m.TTitleCol ($w -ge 560)
  $small = $TaskWin2.Height -lt 44
  $m.TL1.FontSize = $(if ($small) { 13 } else { 14 }); $m.TL2.FontSize = $(if ($small) { 11 } else { 12 })
}
# isi taskbar kedua mengikuti taskbar utama (sampul, judul, lirik, tombol, progres)
function Mirror-Task {
  if (-not $TaskWin2.IsVisible) { return }
  $m = $script:T2
  if (-not [object]::ReferenceEquals($m.TArt.Background, $TArt.Background)) { $m.TArt.Background = $TArt.Background }
  if (-not [object]::ReferenceEquals($m.TAccent.Background, $TAccent.Background)) { $m.TAccent.Background = $TAccent.Background; $m.TBarFill.Background = $TBarFill.Background }
  if (-not [object]::ReferenceEquals($m.TPIcon.Data, $TPIcon.Data)) { $m.TPIcon.Data = $TPIcon.Data }
  if (-not [object]::ReferenceEquals($m.TL1.FontFamily, $TL1.FontFamily)) { $m.TL1.FontFamily = $TL1.FontFamily; $m.TL1.FontWeight = $TL1.FontWeight; $m.TL2.FontFamily = $TL2.FontFamily }
  Set-Text $m.TTit $TTit.Text; Set-Text $m.TArtist $TArtist.Text
  if ($m.TL1.Text -ne $TL1.Text -or $m.TL2.Text -ne $TL2.Text) {
    $m.TL1.Text = $TL1.Text; $m.TL2.Text = $TL2.Text
    $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(260)
    $ez = New-Object System.Windows.Media.Animation.CubicEase; $ez.EasingMode = 'EaseOut'
    $ay = New-Object System.Windows.Media.Animation.DoubleAnimation(8.0, 0.0, $d); $ay.EasingFunction = $ez
    $m.TL1T.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
    $m.TL1.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, $d)))
  }
  if ($script:cur -and $script:dur -gt 0) {
    $c = [Math]::Min($script:dur, (Now-Pos)); $r = Clamp ($c / $script:dur) 0 1; $bw = $m.TBarBg.ActualWidth
    $m.TBarFill.Width = [Math]::Max(0, $r * $bw); $m.TThumb.Margin = New-Object System.Windows.Thickness ([Math]::Max(0, $r * $bw - 5)), 0, 0, 0
    Set-Text $m.TCurT (Fmt $c); Set-Text $m.TDurT (Fmt $script:dur)
  } else { $m.TBarFill.Width = 0; Set-Text $m.TCurT ''; Set-Text $m.TDurT '' }
}

# ---------- dua monitor: notch kedua ----------
$script:nc2Big = $false; $script:nc2Sup = $false; $script:nc2Key = ''; $script:nc2W = 0; $script:nc2Bg = ''
function Place-Notch2 {
  if (-not $script:mon2) { return }
  $b = $script:mon2.Bounds; $sc = Dip-Scale
  $W = $NotchWin2.Width; $p = "$($Cfg.notchPos)"
  $L = $(if ($p -eq 'l') { $b.Left / $sc + 10 } elseif ($p -eq 'r') { $b.Right / $sc - $W - 10 } else { ($b.Left + $b.Width / 2) / $sc - $W / 2 })
  $T = $b.Top / $sc
  $script:N2.NcBox.HorizontalAlignment = $(if ($p -eq 'l') { 'Left' } elseif ($p -eq 'r') { 'Right' } else { 'Center' })
  if ([double]::IsNaN($NotchWin2.Left) -or [Math]::Abs($NotchWin2.Left - $L) -gt 0.5 -or [Math]::Abs($NotchWin2.Top - $T) -gt 0.5) { $NotchWin2.Left = $L; $NotchWin2.Top = $T }
}
function Apply-Notch2Bg {
  $m = $script:N2
  $a = [double]$Cfg.notchBg / 100
  if ($script:nc2Big) { $a = [Math]::Max($a, 0.88) }
  $m.NcBox.Background = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromArgb([byte][Math]::Max(1, [Math]::Round($a * 255)), 0, 0, 0))
  if ($a -lt 0.35) { if (-not $m.NcRow.Effect) { $fx = New-Object System.Windows.Media.Effects.DropShadowEffect; $fx.ShadowDepth = 1; $fx.BlurRadius = 5; $fx.Opacity = 0.85; $fx.Color = [System.Windows.Media.Colors]::Black; $m.NcRow.Effect = $fx } } else { $m.NcRow.Effect = $null }
}
function Size-Notch2 {
  $m = $script:N2
  $w = $(if ($script:nc2Big) { [Math]::Max($script:ncW, 330) } else { $script:ncW })
  $h = $(if ($script:nc2Big) { 118.0 } else { 34.0 })
  $script:nc2W = $script:ncW
  $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(300)
  $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'
  $aw = New-Object System.Windows.Media.Animation.DoubleAnimation([double]$w, $d); $aw.EasingFunction = $e
  $ah = New-Object System.Windows.Media.Animation.DoubleAnimation([double]$h, $d); $ah.EasingFunction = $e
  $m.NcBox.BeginAnimation([System.Windows.FrameworkElement]::WidthProperty, $aw)
  $m.NcBox.BeginAnimation([System.Windows.FrameworkElement]::HeightProperty, $ah)
}
function Set-Notch2Big([bool]$on) {
  if ($script:nc2Big -eq $on) { return }
  $script:nc2Big = $on
  Size-Notch2; Apply-Notch2Bg
  Fade $script:N2.NcMore $(if ($on) { 1.0 } else { 0.0 }) $(if ($on) { 380 } else { 150 })
}
$script:N2.NcBox.Add_MouseEnter({ Set-Notch2Big $true })
$script:N2.NcBox.Add_MouseLeave({ if (-not $Menu.IsOpen -and $script:dragBar -ne $script:N2.NcBar) { Set-Notch2Big $false } })
$script:N2.NcPlay.Add_Click({ Toggle-Play }); $script:N2.NcNext.Add_Click({ Skip 1 }); $script:N2.NcPrev.Add_Click({ Skip -1 })
$NotchWin2.ContextMenu = $Menu
# isi notch kedua mengikuti notch utama
function Mirror-Notch2 {
  if (-not $NotchWin2.IsVisible) { return }
  $m = $script:N2
  if ($script:nc2Key -ne $script:ncKey) {
    $script:nc2Key = $script:ncKey
    $m.NcText.Inlines.Clear(); $m.NcText.FontFamily = $NcText.FontFamily
    foreach ($rn in @($NcText.Inlines)) {
      $c = New-Object System.Windows.Documents.Run $rn.Text
      if ($rn.ReadLocalValue([System.Windows.Documents.TextElement]::ForegroundProperty) -ne [System.Windows.DependencyProperty]::UnsetValue) { $c.Foreground = $rn.Foreground }
      if ($rn.ReadLocalValue([System.Windows.Documents.TextElement]::FontWeightProperty) -ne [System.Windows.DependencyProperty]::UnsetValue) { $c.FontWeight = $rn.FontWeight }
      [void]$m.NcText.Inlines.Add($c)
    }
    $dd = [System.Windows.Duration][TimeSpan]::FromMilliseconds(260)
    $ce = New-Object System.Windows.Media.Animation.CubicEase; $ce.EasingMode = 'EaseOut'
    $ay = New-Object System.Windows.Media.Animation.DoubleAnimation(8.0, 0.0, $dd); $ay.EasingFunction = $ce
    $m.NcTT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
    $m.NcText.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, $dd)))
  }
  if ($script:nc2W -ne $script:ncW) { Size-Notch2 }
  if ($script:nc2Bg -ne "$($Cfg.notchBg)") { $script:nc2Bg = "$($Cfg.notchBg)"; Apply-Notch2Bg }
  Set-Text $m.NcCnt $NcCnt.Text; $m.NcCnt.Visibility = $NcCnt.Visibility
  for ($i = 0; $i -lt 7; $i++) { $script:nc2Bars[$i].Height = $script:ncBars[$i].Height; if (-not [object]::ReferenceEquals($script:nc2Bars[$i].Fill, $script:ncBars[$i].Fill)) { $script:nc2Bars[$i].Fill = $script:ncBars[$i].Fill } }
  if (-not [object]::ReferenceEquals($m.NcLogo.Background, $NcLogo.Background)) { $m.NcLogo.Background = $NcLogo.Background; $m.NcLogo.CornerRadius = $NcLogo.CornerRadius }
  $m.NcGlyph.Visibility = $NcGlyph.Visibility; Set-Text $m.NcGlyph $NcGlyph.Text
  if (-not [object]::ReferenceEquals($m.NcArt.Background, $NcArt.Background)) { $m.NcArt.Background = $NcArt.Background }
  if (-not [object]::ReferenceEquals($m.NcPIcon.Data, $NcPIcon.Data)) { $m.NcPIcon.Data = $NcPIcon.Data }
  Set-Text $m.NcTitle $NcTitle.Text; Set-Text $m.NcArtist $NcArtist.Text
  if ($script:nc2Big -and $script:dragBar -ne $m.NcBar) {
    if ($script:cur -and $script:dur -gt 0) {
      $c = [Math]::Min($script:dur, (Now-Pos)); $m.NcBarFill.Width = [Math]::Max(0, ($c / $script:dur) * $m.NcBarBg.ActualWidth)
      Set-Text $m.NcCur (Fmt $c); Set-Text $m.NcDur (Fmt $script:dur)
    } else { $m.NcBarFill.Width = 0; Set-Text $m.NcCur ''; Set-Text $m.NcDur '' }
  }
}

# ---------- dua monitor: jendela melayang kedua ----------
$script:w2Hover = $false; $script:w2Gen = -1; $script:w2Li = -9; $script:w2Style = ''; $script:w2Applying = $false; $script:w2Theme = ''; $script:w2Font = ''; $script:w2Lay = ''
$script:lyrGen = 0
function W2-Min { (Win2-Mode) -eq 'minimal' }
function Style-W2 {
  $W = $script:W2
  $st = Win2-Mode
  if (-not $st) { return }
  $min = $st -eq 'minimal'
  if ($script:w2Style -ne $st) {
    $script:w2Style = $st; $script:w2Applying = $true
    $Win2.MinHeight = $(if ($min) { 96 } else { 168 })
    $Win2.Width = [double]$(if ($min) { $Cfg.w2mW } else { $Cfg.w2jW })
    $Win2.Height = [double]$(if ($min) { $Cfg.w2mH } else { $Cfg.w2jH })
    $wcr = [System.Windows.Shell.WindowChrome]::GetWindowChrome($Win2)
    if ($wcr) { $wcr.ResizeBorderThickness = $(if ($min) { New-Object System.Windows.Thickness 5, 5, 5, 0 } else { New-Object System.Windows.Thickness 5 }) }
    $script:w2Applying = $false
  }
  # tema mengikuti jendela utama
  $th = "$($Cfg.theme)"; if ($th -ne 'gelap' -and $th -ne 'terang') { $th = 'warna' }
  $glass = $th -ne 'warna'; $dark = $th -ne 'terang'
  $script:w2Theme = $th
  $Win2.Resources['Fg'] = $Win.Resources['Fg']; $Win2.Foreground = $Win.Foreground
  $W.BarBg2.Background = $BarBg.Background; $W.BarFill2.Background = $BarFill.Background
  $W.ThinBg2.Background = $ThinBg.Background; $W.ThinFill2.Background = $ThinFill.Background
  $W.ArtBox2.BorderBrush = $ArtBox.BorderBrush
  Show-If $W.BgImg2 (-not $glass); Show-If $W.Shade2 ($th -ne 'terang')
  $wc = [System.Windows.Shell.WindowChrome]::GetWindowChrome($Win2)
  if ($wc) { $wc.GlassFrameThickness = New-Object System.Windows.Thickness $(if ($glass) { -1 } else { 0 }) }
  $Win2.Background = $Win.Background; $W.Root2.Background = $Root.Background
  $W.LyrPanel2.Effect = $LyrPanel.Effect; $W.Meta2.Effect = $Meta.Effect
  if ($script:win2Hwnd -ne [IntPtr]::Zero) {
    $src = [System.Windows.Interop.HwndSource]::FromHwnd($script:win2Hwnd)
    if ($src) { $src.CompositionTarget.BackgroundColor = $(if ($glass) { [System.Windows.Media.Colors]::Transparent } else { [System.Windows.Media.Colors]::Black }) }
    [MiniWin]::Backdrop($script:win2Hwnd, $glass, $dark)
  }
  $Win2.Topmost = [bool]$Cfg.onTop
  Layout-W2
}
function Layout-W2 {
  $Q = $script:W2
  $w = $Win2.ActualWidth; $h = $Win2.ActualHeight
  if ($w -le 0) { $w = $Win2.Width; $h = $Win2.Height }
  $min = W2-Min
  $tall = $h -ge 290
  $base = [double]$Cfg.size
  $edge = "$($Cfg.cover)" -ne 'A'
  $pad = $(if ($min) { 14 } else { 16 })
  $es = 0
  if ($edge) { $es = [Math]::Floor([Math]::Min($h, $w * 0.45)); $Q.Edge2.Width = $es }
  Show-If $Q.Edge2 $edge
  $Q.Content2.Margin = New-Object System.Windows.Thickness (($es + $pad), $(if ($min) { 12 } else { 14 }), $pad, $(if ($min) { 12 } else { 4 }))
  $Q.Thin2.Margin = New-Object System.Windows.Thickness $es, 0, 0, 0
  $Q.GapCol2.Width = New-Object System.Windows.GridLength $(if ($edge) { 0 } else { 14 })
  Show-If $Q.ArtWrap2 (-not $edge)
  $as = 0
  if (-not $edge) { $avail = $(if ($min) { $h - 24 } else { $h - 18 - 26 - 42 }); $as = [Math]::Floor((Clamp ([Math]::Min($avail, $w * 0.3)) 56 150)) }
  $Q.ArtWrap2.Width = $as; $Q.ArtWrap2.Height = $as; $Q.ArtCol2.Width = New-Object System.Windows.GridLength $as
  Show-If $Q.Prog2 (-not $min); Show-If $Q.Ctl2 (-not $min); Show-If $Q.Thin2 $min
  Show-If $Q.ArtHov2 ($min -and -not $edge); Show-If $Q.EdgeHov2 ($min -and $edge)
  Show-If $Q.LyrPanel2 $script:lyrOn; Show-If $Q.Meta2 (-not $script:lyrOn)
  $script:fs2 = $(if ($tall) { ($base / 16) * (Clamp ([Math]::Min($w * 0.062, $h * 0.068)) 20 48) } else { $base * $(if ($min) { 1.08 } else { 1.0 }) * (Clamp ($w / 440) 0.9 1.5) })
  foreach ($tb in $Q.Lines2.Children) {
    if ($null -ne $tb.Tag) { $tb.FontSize = $script:fs2; Rom-Size $tb; $tb.Margin = $(if ($tall) { '0,5,0,5' } else { '0,3,0,3' }) }
    else { $tb.FontSize = [Math]::Max(13, $script:fs2 * 0.8) }
  }
  $Q.Lines2.Width = [Math]::Max(10, $Q.Strip2.ActualWidth)
  $Q.Lines2.UpdateLayout()
  Update-W2Hover
  Sync-W2 $true
}
function Update-W2Hover {
  if (-not (W2-Min)) { return }
  $W = $script:W2
  $show = $script:w2Hover -or -not $script:playing
  foreach ($ov in $W.ArtHov2, $W.EdgeHov2) { Fade $ov $(if ($show) { 1.0 } else { 0.0 }) 180; $ov.IsHitTestVisible = $show }
  $W.ThinBg2.Height = $(if ($script:w2Hover) { 5 } else { 3 }); $W.ThinFill2.Height = $W.ThinBg2.Height
}
# baris lirik jendela kedua dibangun ulang dari baris jendela utama
function Rebuild-W2Lines {
  $W = $script:W2
  $script:w2Gen = $script:lyrGen; $script:w2Li = -9
  $script:w2Font = "$($script:lyrFamily)|$($script:lyrWeight)|$($script:dimOp)"
  $W.LT2.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null); $W.LT2.Y = 0
  $W.Lines2.Children.Clear()
  $tall = $Win2.ActualHeight -ge 290
  foreach ($src in @($Lines.Children)) {
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = $src.Text; $tb.TextWrapping = 'Wrap'; $tb.Tag = $src.Tag
    $tb.FontFamily = $src.FontFamily; $tb.FontWeight = $src.FontWeight
    if ($null -ne $src.Tag) { $tb.FontSize = $script:fs2; $tb.Opacity = $script:dimOp; $tb.Cursor = 'Hand'; $tb.Margin = $(if ($tall) { '0,5,0,5' } else { '0,3,0,3' }); Rom-Under $tb ([int]$src.Tag) }
    else { $tb.FontSize = [Math]::Max(13, $script:fs2 * 0.8); $tb.Opacity = 0.65; $tb.Margin = '0,6,0,0' }
    [void]$W.Lines2.Children.Add($tb)
  }
  $W.Lines2.UpdateLayout()
  Sync-W2 $true
}
function Sync-W2([bool]$force) {
  if (-not $Win2.IsVisible) { return }
  $W = $script:W2
  $idx = $(if ($script:lyr) { $script:li } else { -1 })
  if ($idx -eq $script:w2Li -and -not $force) { return }
  $kids = $W.Lines2.Children
  if ($script:lyr) {
    if ($script:w2Li -ge 0 -and $script:w2Li -lt $kids.Count -and $script:w2Li -ne $idx) { Fade $kids[$script:w2Li] $script:dimOp }
    if ($idx -ge 0 -and $idx -lt $kids.Count) { Fade $kids[$idx] 1.0 }
  }
  $script:w2Li = $idx
  $target = if ($idx -gt 0 -and $W.Strip2.ActualHeight -gt 100) { $idx - 1 } else { $idx }
  $y = 0
  if ($target -ge 0 -and $target -lt $kids.Count) { $y = $kids[$target].TranslatePoint((New-Object System.Windows.Point 0, 0), $W.Lines2).Y }
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation((-$y), [System.Windows.Duration][TimeSpan]::FromMilliseconds($(if ($force) { 1 } else { 380 })))
  $e = New-Object System.Windows.Media.Animation.CubicEase; $e.EasingMode = 'EaseOut'; $a.EasingFunction = $e
  $W.LT2.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
}
function Show-W2 {
  if ($Win2.IsVisible) { return }
  Style-W2
  if ($null -ne $Cfg.w2L -and $null -ne $Cfg.w2T) { $Win2.Left = [double]$Cfg.w2L; $Win2.Top = [double]$Cfg.w2T }
  if ($script:mon2 -and -not (On-Screen $Win2 $script:mon2)) { Put-OnScreen $Win2 $script:mon2 }
  $Win2.Show()
  Style-W2
  Rebuild-W2Lines
}
# isi jendela kedua mengikuti jendela utama (sampul, warna, judul, lirik, tombol, progres)
function Mirror-W2 {
  if (-not $Win2.IsVisible) { return }
  $W = $script:W2
  if ((Win2-Mode) -ne $script:w2Style) { Style-W2 }
  $th = "$($Cfg.theme)"; if ($th -ne 'gelap' -and $th -ne 'terang') { $th = 'warna' }
  if ($th -ne $script:w2Theme -or -not [object]::ReferenceEquals($Win2.Resources['Fg'], $Win.Resources['Fg'])) { Style-W2 }
  if (-not [object]::ReferenceEquals($Win2.Background, $Win.Background)) { $Win2.Background = $Win.Background }
  if (-not [object]::ReferenceEquals($W.Root2.Background, $Root.Background)) { $W.Root2.Background = $Root.Background }
  $art = $ArtBox.Background
  if (-not [object]::ReferenceEquals($W.ArtBox2.Background, $art)) { $W.ArtBox2.Background = $art; $W.EdgeImg2.Background = $art }
  if (-not [object]::ReferenceEquals($W.BgImg2.Source, $BgImg.Source)) { $W.BgImg2.Source = $BgImg.Source }
  if (-not [object]::ReferenceEquals($W.W2PIcon.Data, $PIcon.Data)) { $W.W2PIcon.Data = $PIcon.Data; $W.W2PIconH.Data = $PIcon.Data; $W.W2PIconE.Data = $PIcon.Data; Update-W2Hover }
  if ($W.MiniSrc2.Visibility -ne $MiniSrc.Visibility -or -not [object]::ReferenceEquals($W.MiniSrc2.Background, $MiniSrc.Background)) { $W.MiniSrc2.Background = $MiniSrc.Background; $W.MiniSrc2.Visibility = $MiniSrc.Visibility; $W.MiniSrc2.ToolTip = $MiniSrc.ToolTip }
  Set-Text $W.TMini2 $TMini.Text; Set-Text $W.TTitle2 $TTitle.Text; Set-Text $W.TSub2 $TSub.Text
  $lk = "$($Cfg.size)|$($Cfg.cover)|$($script:lyrOn)"
  if ($lk -ne $script:w2Lay) { $script:w2Lay = $lk; Layout-W2 }
  $fk = "$($script:lyrFamily)|$($script:lyrWeight)|$($script:dimOp)"
  if ($script:w2Gen -ne $script:lyrGen -or $script:w2Font -ne $fk -or $W.Lines2.Children.Count -ne $Lines.Children.Count) { Rebuild-W2Lines }
  elseif ($script:w2Li -ne $script:li) { Sync-W2 $false }
  if ($script:cur -and $script:dur -gt 0) {
    $c = [Math]::Min($script:dur, (Now-Pos)); $r = Clamp ($c / $script:dur) 0 1
    if ($script:dragBar -ne $W.Bar2) { $W.BarFill2.Width = [Math]::Max(0, $r * $W.BarBg2.ActualWidth); Set-Text $W.TCur2 (Fmt $c); Set-Text $W.TRem2 ('-' + (Fmt ($script:dur - $c))) }
    if ($script:dragBar -ne $W.Thin2) { $W.ThinFill2.Width = [Math]::Max(0, $r * $W.ThinBg2.ActualWidth) }
  } else { $W.BarFill2.Width = 0; $W.ThinFill2.Width = 0; Set-Text $W.TCur2 '0:00'; Set-Text $W.TRem2 '-0:00' }
}
function Mirror-Second { Mirror-Notch2; Mirror-W2 }
$Win2.Add_SourceInitialized({
  $script:win2Hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($Win2)).Handle
  $v = 2; [void][MiniWin]::DwmSetWindowAttribute($script:win2Hwnd, 33, [ref]$v, 4)
})
$Win2.ContextMenu = $Menu
$Win2.Add_SizeChanged({
  if (-not $script:w2Applying -and $Win2.IsVisible) {
    if (W2-Min) { $Cfg.w2mW = $Win2.Width; $Cfg.w2mH = $Win2.Height } else { $Cfg.w2jW = $Win2.Width; $Cfg.w2jH = $Win2.Height }
    $script:dirty = $true
  }
  Layout-W2
})
$Win2.Add_LocationChanged({ if ($Win2.IsVisible) { $Cfg.w2L = $Win2.Left; $Cfg.w2T = $Win2.Top; $script:dirty = $true } })
$Win2.Add_MouseEnter({ $script:w2Hover = $true; Update-W2Hover; $script:W2.WinCtl2.Visibility = 'Visible'; Fade $script:W2.WinCtl2 1.0 160 })
$Win2.Add_MouseLeave({ $script:w2Hover = $false; Update-W2Hover; Fade $script:W2.WinCtl2 0.0 220 })
$script:W2.BMinW2.Add_Click({ Win-Ctl 's' (Min-To) })
# tombol - : jadi lirik di taskbar, atau hanya disembunyikan kalau saklarnya dimatikan di Pengaturan
function Min-To { if ($Cfg.minTask -ne $false) { 'taskbar' } else { 'off' } }
function Update-MinTip {
  $tip = $(if ((Min-To) -eq 'taskbar') { 'Kecilkan ke taskbar di monitor ini' } else { 'Sembunyikan di monitor ini (buka lagi lewat ikon tray)' })
  $BMinW.ToolTip = $tip; $script:W2.BMinW2.ToolTip = $tip
}
Update-MinTip
$script:W2.BClsW2.Add_Click({ Win-Ctl 's' 'off' })
$script:W2.Strip2.Add_SizeChanged({ $script:W2.Lines2.Width = [Math]::Max(10, $script:W2.Strip2.ActualWidth); $script:W2.Lines2.UpdateLayout(); Sync-W2 $true })
$Win2.Add_MouseLeftButtonDown({ param($s, $e)
  $src = Rom-Hit $e.OriginalSource
  $l0 = $Win2.Left; $t0 = $Win2.Top
  try { $Win2.DragMove() } catch {}
  if ([Math]::Abs($Win2.Left - $l0) -lt 2 -and [Math]::Abs($Win2.Top - $t0) -lt 2) {
    if ($src -is [System.Windows.Controls.TextBlock] -and $src.Tag -is [int] -and $script:lyr) {
      if ($script:lyr.synced) { Seek-To ([Math]::Max(0, (Line-Time $src.Tag) - (Lyr-Off) + 0.01)) }
      else { Add-Anc ([int]$src.Tag) ((Now-Pos) + (Lyr-Off)) }
    }
  }
})
$Win2.Add_KeyDown({ param($s, $e)
  switch ($e.Key) {
    'Space' { Toggle-Play }
    'Right' { Seek-To ([Math]::Min($script:dur, (Now-Pos) + 5)) }
    'Left'  { Seek-To ([Math]::Max(0, (Now-Pos) - 5)) }
    'OemOpenBrackets'  { Shift-Off -0.25 }
    'OemCloseBrackets' { Shift-Off 0.25 }
    'Return' { Sync-Now }
    'S'      { Open-Sync }
    'E'      { Open-Editor }
    'L'      { Set-LyrOn (-not $script:lyrOn) }
    'F11'    { Toggle-Fs }
  }
})
foreach ($b in $script:W2.W2Play, $script:W2.W2PlayH, $script:W2.W2PlayE) { $b.Add_Click({ Toggle-Play }) }
foreach ($b in $script:W2.W2Next, $script:W2.W2NextH, $script:W2.W2NextE) { $b.Add_Click({ Skip 1 }) }
foreach ($b in $script:W2.W2Prev, $script:W2.W2PrevH, $script:W2.W2PrevE) { $b.Add_Click({ Skip -1 }) }
$script:W2.W2More.Add_Click({ param($s, $e) $Menu.PlacementTarget = $s; $Menu.Placement = 'Top'; $Menu.IsOpen = $true })
$script:W2.W2Fs.Add_Click({ Toggle-Fs })

# ---------- lirik besar di atas video YouTube ----------
[xml]$OvXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik - lirik video" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" ShowInTaskbar="False" ShowActivated="False" Topmost="True" Focusable="False" IsHitTestVisible="False"
        SizeToContent="Height" Width="1200" UseLayoutRounding="True">
  <Border x:Name="OvBox" HorizontalAlignment="Center" CornerRadius="14" Padding="30,10,30,12">
    <StackPanel x:Name="OvTexts">
      <TextBlock x:Name="OvCur" Foreground="White" TextAlignment="Center" TextWrapping="Wrap" FontWeight="Bold">
        <TextBlock.RenderTransform><TranslateTransform x:Name="OvCurT"/></TextBlock.RenderTransform>
      </TextBlock>
      <TextBlock x:Name="OvNext" Foreground="White" Opacity="0.62" TextAlignment="Center" TextWrapping="Wrap" Margin="0,4,0,0"/>
    </StackPanel>
  </Border>
</Window>
'@
$OvWin = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $OvXaml))
foreach ($nm in 'OvBox','OvTexts','OvCur','OvCurT','OvNext') { Set-Variable -Name $nm -Value $OvWin.FindName($nm) -Scope Script }
$script:ovHwnd = [IntPtr]::Zero
$OvWin.Add_SourceInitialized({ $script:ovHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($OvWin)).Handle; [MiniWin]::ClickThrough($script:ovHwnd) })
$script:ovOn = $false; $script:ovA = $null; $script:ovB = $null; $script:ovScr = ''; $script:ovScrAt = 0; $script:ovStyleKey = ''; $script:ovTryUntil = 0

# tombol "Tampilan biasa": lirik besar tembus klik, jadi tombol ini jendela kecil tersendiri yang muncul
# selama mouse berada di atas lirik besar, lalu hilang lagi kurang dari sedetik setelah mouse pergi
[xml]$OvBtnXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik - tombol lirik video" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" ShowInTaskbar="False" ShowActivated="False" Topmost="True" SizeToContent="WidthAndHeight">
  <StackPanel Orientation="Horizontal">
    <Border x:Name="OvBtn" Background="#E6202022" CornerRadius="17" Padding="14,7,16,8" Cursor="Hand" BorderBrush="#4DFFFFFF" BorderThickness="1"
            ToolTip="Matikan lirik besar dan kembali ke jendela Mini Lirik">
      <StackPanel Orientation="Horizontal">
        <Path Stroke="White" StrokeThickness="1.6" StrokeLineJoin="Round" Width="15" Height="13" Stretch="Uniform" VerticalAlignment="Center"
              Data="M2 3h16v10H2z M2 6h16"/>
        <TextBlock Text="Tampilan biasa" Foreground="White" FontSize="13" FontWeight="SemiBold" Margin="8,0,0,1" VerticalAlignment="Center"/>
      </StackPanel>
    </Border>
    <Border x:Name="OvSync" Background="#E6202022" CornerRadius="17" Padding="14,7,16,8" Margin="8,0,0,0" Cursor="Hand" BorderBrush="#4DFFFFFF" BorderThickness="1"
            ToolTip="Lirik tidak pas? Sinkronkan untuk lagu ini">
      <StackPanel Orientation="Horizontal">
        <Path Stroke="White" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Width="14" Height="14" Stretch="Uniform" VerticalAlignment="Center"
              Data="M16.5 7.5A7 7 0 0 0 4 6.2M3.5 12.5A7 7 0 0 0 16 13.8M16.8 3.2v4.4h-4.4M3.2 16.8v-4.4h4.4"/>
        <TextBlock Text="Sinkron" Foreground="White" FontSize="13" FontWeight="SemiBold" Margin="8,0,0,1" VerticalAlignment="Center"/>
      </StackPanel>
    </Border>
  </StackPanel>
</Window>
'@
$OvBtnWin = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $OvBtnXaml))
$OvBtn = $OvBtnWin.FindName('OvBtn'); $OvSync = $OvBtnWin.FindName('OvSync')
$OvSync.Add_MouseEnter({ $OvSync.Background = Brush '#F2353538' })
$OvSync.Add_MouseLeave({ $OvSync.Background = Brush '#E6202022' })
$OvSync.Add_MouseLeftButtonUp({ Open-Sync })
$script:ovBtnUntil = 0; $script:ovBtnHwnd = [IntPtr]::Zero
$OvBtnWin.Add_SourceInitialized({ $script:ovBtnHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($OvBtnWin)).Handle })
$OvBtn.Add_MouseEnter({ $OvBtn.Background = Brush '#F2353538' })
$OvBtn.Add_MouseLeave({ $OvBtn.Background = Brush '#E6202022' })
$OvBtn.Add_MouseLeftButtonUp({ $script:ovBtnUntil = 0; $OvBtnWin.Hide(); Set-YtOv $false; Show-Win })
function Update-OvBtn {
  if (-not $OvWin.IsVisible) { if ($OvBtnWin.IsVisible) { $OvBtnWin.Hide() }; return }
  $sc = $Scr.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
  $cp = [System.Windows.Forms.Cursor]::Position; $mx = $cp.X / $sc; $my = $cp.Y / $sc
  $ol = $OvWin.Left; $ot = $OvWin.Top; $ow = $OvWin.ActualWidth; $oh = $OvWin.ActualHeight
  # zona: lirik besar ditambah ruang tombol di atasnya
  $over = $mx -ge $ol -and $mx -le ($ol + $ow) -and $my -ge ($ot - 52) -and $my -le ($ot + $oh + 52)
  $now = $SW.ElapsedMilliseconds
  if ($over) { $script:ovBtnUntil = $now + 900 }
  if ($now -ge $script:ovBtnUntil) { if ($OvBtnWin.IsVisible) { $OvBtnWin.Hide() }; return }
  if (-not $OvBtnWin.IsVisible) { $OvBtnWin.Show(); $OvBtnWin.UpdateLayout(); if ($script:ovBtnHwnd -ne [IntPtr]::Zero) { [MiniWin]::KeepTop($script:ovBtnHwnd) } }
  $bw = $OvBtnWin.ActualWidth; $bh = $OvBtnWin.ActualHeight
  $nl = $ol + ($ow - $bw) / 2; $nt = $ot - $bh - 8
  $stop = (Ov-Screen).Bounds.Top / $sc
  if ($nt -lt $stop) { $nt = $ot + $oh + 8 }
  if ([double]::IsNaN($OvBtnWin.Left) -or [Math]::Abs($OvBtnWin.Left - $nl) -gt 0.5) { $OvBtnWin.Left = $nl }
  if ([double]::IsNaN($OvBtnWin.Top) -or [Math]::Abs($OvBtnWin.Top - $nt) -gt 0.5) { $OvBtnWin.Top = $nt }
}

# ---------- bilah Sinkron: atur waktu lirik lagu ini sendiri ----------
# "Tepat sekarang" ditekan saat penyanyi mulai menyanyikan baris yang ditampilkan; selisihnya dihitung sendiri.
# Lirik berwaktu: seluruh lirik digeser. Lirik perkiraan: baris itu jadi patokan. Semua tersimpan per lagu per pemutar.
[xml]$SyXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik - sinkronkan lirik" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" ShowInTaskbar="False" Topmost="True" Width="430" SizeToContent="Height"
        FontFamily="Segoe UI Variable Text, Segoe UI" UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="SB" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="#26FFFFFF"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Padding" Value="10,6"/>
      <Setter Property="Margin" Value="0,0,6,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.8"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.6"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Border x:Name="SyBox" Background="#F21E1E20" CornerRadius="14" BorderBrush="#33FFFFFF" BorderThickness="1" Padding="16,12,14,14">
    <StackPanel>
      <Grid>
        <StackPanel Margin="0,0,40,0">
          <TextBlock Text="Sinkronkan lirik" Foreground="White" FontSize="14.5" FontWeight="SemiBold"/>
          <TextBlock x:Name="SyState" Foreground="#B3FFFFFF" FontSize="12" Margin="0,2,0,0" TextWrapping="Wrap"/>
        </StackPanel>
        <Button x:Name="SyClose" Style="{StaticResource SB}" HorizontalAlignment="Right" VerticalAlignment="Top" Background="Transparent" Padding="8,5" Margin="0" ToolTip="Tutup (Esc)">
          <TextBlock Text="&#xE711;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11"/>
        </Button>
      </Grid>
      <TextBlock Text="Tekan Tepat sekarang tepat saat penyanyi mulai menyanyikan baris ini:" Foreground="#B3FFFFFF" FontSize="12" Margin="0,12,0,6" TextWrapping="Wrap"/>
      <Border Background="#1AFFFFFF" CornerRadius="10" Padding="4">
        <Grid>
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <Button x:Name="SyUp" Style="{StaticResource SB}" Background="Transparent" Margin="0" Padding="9,8" ToolTip="Baris sebelumnya (panah atas)">
            <TextBlock Text="&#xE76B;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12"/>
          </Button>
          <StackPanel Grid.Column="1" Margin="4,4" VerticalAlignment="Center">
            <TextBlock x:Name="SyLine" Foreground="White" FontSize="15.5" FontWeight="SemiBold" TextWrapping="Wrap" TextAlignment="Center"/>
            <TextBlock x:Name="SyLineN" Foreground="#80FFFFFF" FontSize="11" TextAlignment="Center" Margin="0,3,0,0"/>
          </StackPanel>
          <Button x:Name="SyDown" Grid.Column="2" Style="{StaticResource SB}" Background="Transparent" Margin="0" Padding="9,8" ToolTip="Baris berikutnya (panah bawah)">
            <TextBlock Text="&#xE76C;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12"/>
          </Button>
        </Grid>
      </Border>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,12,0,0">
        <Button x:Name="SyM1" Style="{StaticResource SB}" Content="-1 d" ToolTip="Lirik muncul 1 detik lebih lambat"/>
        <Button x:Name="SyM025" Style="{StaticResource SB}" Content="-0,25" ToolTip="Lirik muncul 0,25 detik lebih lambat ( [ )"/>
        <Button x:Name="SyNow" Style="{StaticResource SB}" Background="#F2FFFFFF" Foreground="#1C1C1E" FontWeight="SemiBold" Padding="16,6" Content="Tepat sekarang" ToolTip="Enter"/>
        <Button x:Name="SyP025" Style="{StaticResource SB}" Content="+0,25" ToolTip="Lirik muncul 0,25 detik lebih cepat ( ] )"/>
        <Button x:Name="SyP1" Style="{StaticResource SB}" Content="+1 d" Margin="0" ToolTip="Lirik muncul 1 detik lebih cepat"/>
      </StackPanel>
      <TextBlock Text="minus: lirik lebih lambat    plus: lirik lebih cepat" Foreground="#80FFFFFF" FontSize="11" HorizontalAlignment="Center" Margin="0,5,0,0"/>
      <Grid Margin="0,12,0,0">
        <Button x:Name="SyReset" Style="{StaticResource SB}" HorizontalAlignment="Left" Margin="0" Content="Reset lagu ini" ToolTip="Hapus geseran dan patokan untuk lagu ini"/>
        <Button x:Name="SyVer" Style="{StaticResource SB}" HorizontalAlignment="Right" Margin="0" Content="Pilih versi lirik lain..."/>
      </Grid>
      <StackPanel x:Name="SyVerBox" Visibility="Collapsed" Margin="0,10,0,0">
        <TextBlock x:Name="SyVerMsg" Foreground="#B3FFFFFF" FontSize="12" TextWrapping="Wrap" Margin="0,0,0,6"/>
        <ScrollViewer MaxHeight="240" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="SyVerList"/></ScrollViewer>
      </StackPanel>
      <TextBlock x:Name="SyFoot" Foreground="#80FFFFFF" FontSize="11" TextWrapping="Wrap" Margin="0,12,0,0"/>
    </StackPanel>
  </Border>
</Window>
'@
$SyncWin = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $SyXaml))
foreach ($nm in 'SyBox','SyState','SyClose','SyUp','SyLine','SyLineN','SyDown','SyM1','SyM025','SyNow','SyP025','SyP1','SyReset','SyVer','SyVerBox','SyVerMsg','SyVerList','SyFoot') { Set-Variable -Name $nm -Value $SyncWin.FindName($nm) -Scope Script }
$script:syT = 0; $script:syManualAt = -99999; $script:syMsg = ''; $script:syMsgUntil = 0; $script:syKey = ''
$md5Main = New-Object Security.Cryptography.MD5CryptoServiceProvider
function Hash-Key($s) { [BitConverter]::ToString($md5Main.ComputeHash([Text.Encoding]::UTF8.GetBytes("$s".ToLowerInvariant()))).Replace('-', '') }
function Sync-Msg([string]$m) { $script:syMsg = $m; $script:syMsgUntil = $SW.ElapsedMilliseconds + 3000 }
function Move-SyT([int]$d) {
  if (-not $script:lyr) { return }
  $script:syT = [int](Clamp ($script:syT + $d) 0 ($script:lyr.lines.Count - 1)); $script:syManualAt = $SW.ElapsedMilliseconds
  Update-SyncBar
}
function Update-SyncBar {
  if (-not $SyncWin -or -not $SyncWin.IsVisible) { return }
  if ($script:syKey -ne $script:key) {
    # lagu berganti: daftar versi lagu sebelumnya tidak berlaku lagi
    $script:syKey = $script:key; $script:syManualAt = -99999; $SyVerList.Children.Clear(); $SyVerBox.Visibility = 'Collapsed'
  }
  $L = $script:lyr
  $has = [bool]($L -and $L.lines.Count -and $script:cur)
  foreach ($b in $SyNow, $SyUp, $SyDown, $SyM1, $SyM025, $SyP025, $SyP1, $SyReset) { if ($b.IsEnabled -ne $has) { $b.IsEnabled = $has } }
  $SyVer.IsEnabled = [bool]$script:cur
  Set-Text $SyFoot $(if ($script:cur) { "Tersimpan otomatis untuk lagu ini di $(Player-Label). Pintasan di jendela Mini Lirik: [ dan ] geser, Enter tepat sekarang, S buka bilah ini." } else { '' })
  if (-not $has) {
    Set-Text $SyLine $(if ($script:cur) { 'Belum ada lirik untuk lagu ini' } else { 'Belum ada lagu yang diputar' })
    Set-Text $SyLineN $(if ($script:cur) { 'Coba "Pilih versi lirik lain..."' } else { '' })
    Set-Text $SyState $(if ($script:cur) { "$($script:cur.title)$Dot$($script:cur.artist)" } else { '' })
    return
  }
  $cnt = $L.lines.Count
  if ($SW.ElapsedMilliseconds - $script:syManualAt -gt 6000) { $script:syT = [Math]::Max(0, $script:li + 1) }
  $script:syT = [int](Clamp $script:syT 0 ($cnt - 1))
  Set-Text $SyLine (Line-Text $script:syT)
  Set-Text $SyLineN ("Baris {0} dari {1}" -f ($script:syT + 1), $cnt)
  $offT = ('{0}{1:0.00} d' -f $(if ($script:off -gt 0) { '+' } else { '' }), $script:off).Replace('.', ',')
  if ($SW.ElapsedMilliseconds -lt $script:syMsgUntil) { Set-Text $SyState $script:syMsg }
  elseif ($L.synced) { Set-Text $SyState ("Lirik berwaktu" + $Dot + "geser " + $offT + $Dot + $script:src) }
  else {
    $na = @(Get-Anc).Count
    Set-Text $SyState ("Lirik perkiraan" + $Dot + "$na patokan" + $(if ([Math]::Abs($script:off) -ge 0.01) { $Dot + "geser $offT" } else { '' }) + $Dot + $script:src)
  }
}
function Sync-Now {
  $L = $script:lyr
  if (-not $L -or -not $script:cur -or -not $L.lines.Count) { return }
  $i = $(if ($SyncWin.IsVisible) { $script:syT } else { [Math]::Max(0, $script:li + 1) })
  $i = [int](Clamp $i 0 ($L.lines.Count - 1))
  # tombol biasanya ditekan sedikit terlambat dari suara: 0,2 d dikurangi
  $pe = (Now-Pos) - 0.2
  if ($L.synced) {
    # baris i jadi aktif saat posisi lagu = $pe (ditambah "tampil lebih awal" dari Pengaturan)
    Set-Off ((Line-Time $i) - 0.15 - $pe + $script:autoOff - $(if (Aeri-Exact) { Lead-Now } else { 0.0 }))
  } else {
    Add-Anc $i ($pe - [double]$Cfg.lead + (Lyr-Off))
  }
  Log ("Sinkron: baris {0} mulai di {1} ({2})" -f ($i + 1), (Fmt $pe), (Song-Key))
  Sync-Msg ("Baris {0} disetel mulai di {1}. Tersimpan." -f ($i + 1), (Fmt $pe))
  $script:syT = [Math]::Min($L.lines.Count - 1, $i + 1); $script:syManualAt = $SW.ElapsedMilliseconds
  Update-SyncBar
}
function Reset-Sync {
  Clear-Anc; Set-Off 0
  Log "Sinkron: dikembalikan ($(Song-Key))"
  Sync-Msg 'Pengaturan waktu lagu ini dikembalikan.'
  Sync $true; Update-SyncBar
}
function Open-Sync {
  if (-not $SyncWin.IsVisible) { $script:syManualAt = -99999; $SyncWin.Show() }
  Update-SyncBar; $SyncWin.UpdateLayout()
  # dekat mouse, di layar tempat mouse berada
  $sc = $Scr.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
  $cp = [System.Windows.Forms.Cursor]::Position
  $wa = [System.Windows.Forms.Screen]::FromPoint($cp).WorkingArea
  $ww = $SyncWin.ActualWidth; $wh = $SyncWin.ActualHeight
  $x = $cp.X / $sc - $ww / 2; $y = $cp.Y / $sc - $wh - 18
  if ($y -lt $wa.Top / $sc) { $y = $cp.Y / $sc + 18 }
  $x = Clamp $x ($wa.Left / $sc + 8) ($wa.Right / $sc - $ww - 8)
  $y = Clamp $y ($wa.Top / $sc + 8) ($wa.Bottom / $sc - $wh - 8)
  $SyncWin.Left = $x; $SyncWin.Top = $y
  try { $SyncWin.Activate() | Out-Null } catch {}
}
# daftar versi lirik dari pekerja; isi liriknya ikut dikirim supaya memilihnya langsung jadi
function Show-LyrList([string]$json) {
  $SyVerList.Children.Clear()
  $items = @(); try { $items = @((($json | ConvertFrom-Json).items) | ForEach-Object { $_ } | Where-Object { $_ }) } catch {}
  if (-not $items.Count) { $SyVerMsg.Text = 'Tidak ada versi lirik lain yang ditemukan untuk lagu ini.'; return }
  $SyVerMsg.Text = "Ditemukan $($items.Count) versi. Kalau liriknya meleset, coba sumber lain. Untuk yang ada durasinya, pilih yang paling dekat dengan lagu yang diputar ($(Fmt $script:dur))."
  foreach ($it in $items) {
    $b = New-Object System.Windows.Controls.Button
    $b.Style = $SyncWin.Resources['SB']; $b.HorizontalContentAlignment = 'Left'; $b.Margin = '0,0,0,4'; $b.Padding = '10,6'
    $sp = New-Object System.Windows.Controls.StackPanel
    $t1 = New-Object System.Windows.Controls.TextBlock
    $t1.Text = "$($it.ar) - $($it.ti)"; $t1.FontWeight = 'SemiBold'; $t1.TextTrimming = 'CharacterEllipsis'; $t1.Foreground = [System.Windows.Media.Brushes]::White
    $parts = @()
    if ([double]$it.dur -gt 0) {
      $parts += Fmt ([double]$it.dur)
      if ($script:dur -gt 0) { $df = [int][Math]::Round([double]$it.dur - $script:dur); $parts += $(if ($df -eq 0) { 'durasi sama' } else { 'selisih {0}{1} d' -f $(if ($df -gt 0) { '+' } else { '' }), $df }) }
    }
    $parts += $(if ($it.s) { $(if ($it.w) { 'per kata' } else { 'per baris' }) + $(if ([double]$it.f -ge 0) { ", mulai $(Fmt ([double]$it.f))" } else { '' }) } else { 'tanpa waktu (perkiraan)' })
    if ($it.al) { $parts += "$($it.al)" }
    $parts += "$($it.src)"
    $t2 = New-Object System.Windows.Controls.TextBlock
    $t2.Text = ($parts -join $Dot); $t2.FontSize = 11; $t2.Opacity = 0.7; $t2.TextTrimming = 'CharacterEllipsis'; $t2.Foreground = [System.Windows.Media.Brushes]::White
    [void]$sp.Children.Add($t1); [void]$sp.Children.Add($t2)
    $b.Content = $sp; $b.Tag = $it
    $b.Add_Click({ param($s, $e) Use-LyrVersion $s.Tag })
    [void]$SyVerList.Children.Add($b)
  }
}
function Use-LyrVersion($it) {
  if (-not $script:cur -or -not $it) { return }
  $o = @{ found = $true; manual = $true; synced = "$($it.s)"; plain = "$($it.p)"; instrumental = $false; source = "$($it.src)"; dur = [double]$it.dur; ar = "$($it.ar)"; ti = "$($it.ti)"; roman = "$($it.r)"; credit = $it.cr } | ConvertTo-Json -Compress
  # nama file cache = kunci lagu saat mulai diputar (sama dengan yang dibaca pekerja lirik)
  try { [IO.File]::WriteAllText((Join-Path $CacheDir ((Hash-Key $script:key) + '.json')), $o, [Text.Encoding]::UTF8) } catch { Log "Simpan versi lirik: $_" }
  # patokan lirik perkiraan milik versi lama tidak cocok lagi dengan baris versi baru; geseran biasa tetap
  Clear-Anc
  $script:healed = $true
  Apply-LyricsJson $o
  Log "Versi lirik dipilih: $($it.ar) - $($it.ti) ($($it.src), $([int]$it.dur) d) untuk $(Song-Key)"
  $SyVerMsg.Text = "Dipakai: $($it.ar) - $($it.ti). Tersimpan untuk lagu ini."
  Sync-Msg 'Versi lirik diganti.'
  Update-SyncBar
}
$SyClose.Add_Click({ $SyncWin.Hide() })
$SyUp.Add_Click({ Move-SyT -1 }); $SyDown.Add_Click({ Move-SyT 1 })
$SyM1.Add_Click({ Shift-Off -1 }); $SyM025.Add_Click({ Shift-Off -0.25 }); $SyP025.Add_Click({ Shift-Off 0.25 }); $SyP1.Add_Click({ Shift-Off 1 })
$SyNow.Add_Click({ Sync-Now })
$SyReset.Add_Click({ Reset-Sync })
$SyVer.Add_Click({
  if (-not $script:cur) { return }
  $SyVerBox.Visibility = 'Visible'; $SyVerList.Children.Clear(); $SyVerMsg.Text = 'Mencari versi lirik...'
  Start-Work 'lyrlist' $false
})
$SyBox.Add_MouseLeftButtonDown({ try { $SyncWin.DragMove() } catch {} })
$SyncWin.Add_KeyDown({ param($s, $e)
  switch ($e.Key) {
    'Escape' { $SyncWin.Hide() }
    'Return' { Sync-Now; $e.Handled = $true }
    'OemOpenBrackets' { Shift-Off -0.25 }
    'OemCloseBrackets' { Shift-Off 0.25 }
    'Up' { Move-SyT -1; $e.Handled = $true }
    'Down' { Move-SyT 1; $e.Handled = $true }
  }
})
function Ov-Try { [bool]($script:ovTryUntil -and $SW.ElapsedMilliseconds -lt $script:ovTryUntil) }
function Ov-Want {
  if (Ov-Try) { return $true }
  [bool]($Cfg.ytOv -and $script:player -eq 'yt' -and $script:cur -and $script:amSeen -and -not $script:userHidden -and -not $script:fsOn)
}
# monitor tempat jendela browser YouTube berada
function Ov-Screen {
  if ($SW.ElapsedMilliseconds -ge $script:ovScrAt) {
    $script:ovScrAt = $SW.ElapsedMilliseconds + 1500
    $ps = @(Get-Process -Name (Player-Proc) -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero })
    $y = @(@($ps | Where-Object { $_.MainWindowTitle -like '*YouTube*' }) + $ps) | Select-Object -First 1
    if ($y) { $script:ovScr = [System.Windows.Forms.Screen]::FromHandle($y.MainWindowHandle).DeviceName }
  }
  foreach ($s in [System.Windows.Forms.Screen]::AllScreens) { if ($s.DeviceName -eq $script:ovScr) { return $s } }
  [System.Windows.Forms.Screen]::PrimaryScreen
}
function Style-Ov {
  $k = "$($Cfg.ovSize)|$($Cfg.ovBg)|$($script:lyrFamily.Source)"
  if ($k -eq $script:ovStyleKey) { return }
  $script:ovStyleKey = $k
  $OvCur.FontFamily = $script:lyrFamily; $OvNext.FontFamily = $script:lyrFamily
  switch ("$($Cfg.ovBg)") {
    'kotak' { $OvBox.Background = Brush '#B8000000'; $OvBox.HorizontalAlignment = 'Center'; $OvBox.CornerRadius = New-Object System.Windows.CornerRadius 14; $OvTexts.Effect = $null }
    'none'  {
      $OvBox.Background = [System.Windows.Media.Brushes]::Transparent; $OvBox.HorizontalAlignment = 'Center'
      $fx = New-Object System.Windows.Media.Effects.DropShadowEffect; $fx.BlurRadius = 14; $fx.ShadowDepth = 0; $fx.Opacity = 1; $fx.Color = [System.Windows.Media.Colors]::Black
      $OvTexts.Effect = $fx
    }
    default { $OvBox.Background = Brush '#8C000000'; $OvBox.HorizontalAlignment = 'Stretch'; $OvBox.CornerRadius = New-Object System.Windows.CornerRadius 10; $OvTexts.Effect = $null }
  }
}
function Place-Ov {
  $s = Ov-Screen; $sc = $Scr.Width / [System.Windows.SystemParameters]::PrimaryScreenWidth
  $b = $s.Bounds; $L = $b.Left / $sc; $T = $b.Top / $sc; $W = $b.Width / $sc; $H = $b.Height / $sc
  $fr = switch ("$($Cfg.ovSize)") { 'sedang' { 0.031 } 'sangat' { 0.054 } default { 0.042 } }
  $fs = [Math]::Round($H * $fr)
  if ($OvCur.FontSize -ne $fs) { $OvCur.FontSize = $fs; $OvNext.FontSize = [Math]::Round($fs * 0.58); $OvWin.UpdateLayout() }
  $ww = [Math]::Round($W * 0.84); if ($OvWin.Width -ne $ww) { $OvWin.Width = $ww; $OvWin.UpdateLayout() }
  $oh = $OvWin.ActualHeight; if ($oh -le 0) { $oh = $fs * 2.6 }
  $ol = $L + ($W - $ww) / 2
  $tp = $T + $H * ([double]$Cfg.ovPos / 100) - $oh / 2
  $tp = [Math]::Max($T, [Math]::Min($T + $H - $oh, $tp))
  if ([double]::IsNaN($OvWin.Left) -or [Math]::Abs($OvWin.Left - $ol) -gt 0.5) { $OvWin.Left = $ol }
  if ([double]::IsNaN($OvWin.Top) -or [Math]::Abs($OvWin.Top - $tp) -gt 0.5) { $OvWin.Top = $tp }
}
function Update-Ov {
  $want = Ov-Want
  if ($want -ne $script:ovOn) { $script:ovOn = $want; Update-Visibility }
  if (-not $OvWin.IsVisible) { if ($OvBtnWin.IsVisible) { $OvBtnWin.Hide() }; return }
  Update-OvBtn
  Style-Ov
  if ($script:player -eq 'yt' -and $script:lyr) { $i = $script:li; $a = $(if ($i -lt 0) { $Dots } else { Line-Text $i }); $b = Line-Text ($i + 1) }
  elseif (Ov-Try) { $a = 'Contoh lirik besar di atas video'; $b = 'Baris berikutnya tampil lebih kecil' }
  else { $a = ''; $b = '' }
  if ($a -ne $script:ovA -or $b -ne $script:ovB) {
    $script:ovA = $a; $script:ovB = $b
    $OvCur.Text = $a; $OvNext.Text = $b; Show-If $OvNext ([bool]$b)
    $OvBox.Visibility = $(if ($a) { 'Visible' } else { 'Hidden' })
    if ($a) {
      $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(280)
      $ez = New-Object System.Windows.Media.Animation.CubicEase; $ez.EasingMode = 'EaseOut'
      $ay = New-Object System.Windows.Media.Animation.DoubleAnimation(12.0, 0.0, $d); $ay.EasingFunction = $ez
      $OvCurT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $ay)
      $OvCur.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, $d)))
    }
    $OvWin.UpdateLayout(); Place-Ov
  } elseif ($script:n % 25 -eq 0) { Place-Ov }
  if ($script:n % 25 -eq 0 -and $script:ovHwnd -ne [IntPtr]::Zero) { [MiniWin]::KeepTop($script:ovHwnd) }
}

# ---------- jendela Pengaturan ----------
$SXamlText = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Pengaturan Mini Lirik" Width="680" Height="560" ResizeMode="NoResize" Topmost="True"
        WindowStartupLocation="CenterScreen" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" Background="#FFF6F6F7" Foreground="#FF1D1D1F">
  <Window.Resources>
    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="GroupName" Value="nav"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Foreground" Value="#FF3A3A3C"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="7" Padding="10,8" Margin="0,1" Background="Transparent">
              <ContentPresenter VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#0F000000"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="White"/>
                <Setter Property="Foreground" Value="#FF1D1D1F"/>
                <Setter Property="FontWeight" Value="SemiBold"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SegBox" TargetType="Border">
      <Setter Property="Background" Value="#FFE9E9EB"/>
      <Setter Property="CornerRadius" Value="8"/>
      <Setter Property="Padding" Value="2"/>
      <Setter Property="HorizontalAlignment" Value="Right"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="Seg" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="Foreground" Value="#FF3A3A3C"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="6" Padding="11,5" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#0A000000"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="White"/>
                <Setter Property="Foreground" Value="#FF1D1D1F"/>
                <Setter Property="FontWeight" Value="SemiBold"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Sw" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Background="Transparent">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <ContentPresenter VerticalAlignment="Center" Margin="0,0,14,0"/>
              <Border x:Name="tr" Grid.Column="1" Width="38" Height="22" CornerRadius="11" Background="#FFD1D1D6" VerticalAlignment="Center">
                <Ellipse x:Name="kn" Width="18" Height="18" Fill="White" HorizontalAlignment="Left" Margin="2,0"/>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="tr" Property="Background" Value="#FFFA2D48"/>
                <Setter TargetName="kn" Property="HorizontalAlignment" Value="Right"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Tile" TargetType="RadioButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="GroupName" Value="m"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" Background="White" CornerRadius="10" BorderBrush="#1A000000" BorderThickness="1.5" Padding="6,6,6,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#33000000"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="BorderBrush" Value="#FFFA2D48"/>
                <Setter Property="FontWeight" Value="SemiBold"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="White"/>
      <Setter Property="CornerRadius" Value="10"/>
      <Setter Property="BorderBrush" Value="#14000000"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Margin" Value="0,0,0,12"/>
    </Style>
    <Style x:Key="Row" TargetType="Border">
      <Setter Property="Padding" Value="14,11"/>
      <Setter Property="BorderBrush" Value="#12000000"/>
      <Setter Property="BorderThickness" Value="0,1,0,0"/>
    </Style>
    <Style x:Key="Desc" TargetType="TextBlock">
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Foreground" Value="#FF6E6E73"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="0,3,0,0"/>
    </Style>
    <Style x:Key="H" TargetType="TextBlock">
      <Setter Property="FontSize" Value="19"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="2,0,0,14"/>
    </Style>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="White" CornerRadius="7" BorderBrush="#26000000" BorderThickness="1" Padding="16,6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#FFF2F2F4"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Background" Value="#FFE6E6E9"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="176"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
    <Border Background="#FFEDEDEF" Padding="10,16,10,12">
      <StackPanel>
        <StackPanel Orientation="Horizontal" Margin="8,0,0,18">
          <Grid Width="24" Height="24">
            <Border CornerRadius="6" Background="#FF5B47F0">
              <TextBlock Text="&#x266B;" Foreground="White" FontSize="13" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,0,0,1"/>
            </Border>
            <Image x:Name="SLogo" Width="24" Height="24" RenderOptions.BitmapScalingMode="HighQuality"/>
          </Grid>
          <TextBlock Text="Mini Lirik" FontSize="14" FontWeight="SemiBold" VerticalAlignment="Center" Margin="9,0,0,0"/>
        </StackPanel>
        <RadioButton x:Name="NavT" Style="{StaticResource Nav}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE7F4;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Width="26" VerticalAlignment="Center"/><TextBlock Text="Tampilan"/></StackPanel></RadioButton>
        <RadioButton x:Name="NavM" Style="{StaticResource Nav}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE8D6;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Width="26" VerticalAlignment="Center"/><TextBlock Text="Sumber musik"/></StackPanel></RadioButton>
        <RadioButton x:Name="NavL" Style="{StaticResource Nav}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE8D2;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Width="26" VerticalAlignment="Center"/><TextBlock Text="Lirik"/></StackPanel></RadioButton>
        <RadioButton x:Name="NavA" Style="{StaticResource Nav}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE706;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Width="26" VerticalAlignment="Center"/><TextBlock Text="Efek dan transisi"/></StackPanel></RadioButton>
        <RadioButton x:Name="NavO" Style="{StaticResource Nav}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE713;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Width="26" VerticalAlignment="Center"/><TextBlock Text="Lainnya"/></StackPanel></RadioButton>
      </StackPanel>
    </Border>
    <Grid Grid.Column="1">
      <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <ScrollViewer VerticalScrollBarVisibility="Auto" Padding="22,18,22,6">
        <Grid>
          <StackPanel x:Name="PgT">
            <TextBlock Text="Tampilan" Style="{StaticResource H}"/>
            <UniformGrid Columns="4" Margin="0,0,-8,0">
              <RadioButton x:Name="RJ" Style="{StaticResource Tile}">
                <StackPanel>
                  <Border Height="46" CornerRadius="6" Background="#FF2A2A30"><Border Margin="10,8" CornerRadius="4" Background="#FF5A5A62"/></Border>
                  <TextBlock Text="Jendela" HorizontalAlignment="Center" Margin="0,5,0,0"/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="RM" Style="{StaticResource Tile}">
                <StackPanel>
                  <Border Height="46" CornerRadius="6" Background="#FF2A2A30"><Border Margin="8,14" CornerRadius="4" Background="#FF5A5A62"/></Border>
                  <TextBlock Text="Minimal" HorizontalAlignment="Center" Margin="0,5,0,0"/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="RT" Style="{StaticResource Tile}">
                <StackPanel>
                  <Border Height="46" CornerRadius="6" Background="#FF2A2A30" ClipToBounds="True">
                    <Grid><Border Height="10" VerticalAlignment="Bottom" Background="#FF45454B" CornerRadius="0,0,6,6"/><Border Height="5" Width="34" VerticalAlignment="Bottom" Margin="0,0,0,2.5" CornerRadius="2" Background="#FF8A8A92"/></Grid>
                  </Border>
                  <TextBlock Text="Taskbar" HorizontalAlignment="Center" Margin="0,5,0,0"/>
                </StackPanel>
              </RadioButton>
              <RadioButton x:Name="RN" Style="{StaticResource Tile}">
                <StackPanel>
                  <Border Height="46" CornerRadius="6" Background="#FF2A2A30"><Border Height="10" Width="40" VerticalAlignment="Top" CornerRadius="0,0,6,6" Background="Black"/></Border>
                  <TextBlock Text="Notch" HorizontalAlignment="Center" Margin="0,5,0,0"/>
                </StackPanel>
              </RadioButton>
            </UniformGrid>
            <TextBlock x:Name="SMode" Style="{StaticResource Desc}" Margin="2,8,0,14"/>
            <Border x:Name="PDual" Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <CheckBox x:Name="CDual" Style="{StaticResource Sw}">
                    <StackPanel>
                      <TextBlock Text="Dua monitor"/>
                      <TextBlock x:Name="SDual" Style="{StaticResource Desc}"/>
                    </StackPanel>
                  </CheckBox>
                </Border>
                <Border x:Name="RowDualP" Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Text="Monitor utama" VerticalAlignment="Center"/>
                    <ComboBox x:Name="CDualP" Width="200" Height="30" HorizontalAlignment="Right"/>
                  </Grid>
                </Border>
                <Border x:Name="RowDualS" Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Text="Monitor kedua" VerticalAlignment="Center"/>
                    <ComboBox x:Name="CDualS" Width="200" Height="30" HorizontalAlignment="Right"/>
                  </Grid>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <CheckBox x:Name="CMinTask" Style="{StaticResource Sw}">
                  <StackPanel>
                    <TextBlock Text="Tombol kecilkan jadi lirik di taskbar"/>
                    <TextBlock Style="{StaticResource Desc}" Text="Nyala: tombol - di pojok jendela mengecilkan Mini Lirik menjadi lirik di taskbar monitor itu; klik lirik di taskbar untuk membukanya lagi. Mati: tombol - hanya menyembunyikan jendela; buka lagi lewat ikon Mini Lirik di tray."/>
                  </StackPanel>
                </CheckBox>
              </Border>
            </Border>
            <Border x:Name="PNotch" Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <Grid>
                    <TextBlock Text="Posisi notch" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RNL" Content="Kiri" GroupName="np" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RNC" Content="Tengah" GroupName="np" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RNR" Content="Kanan" GroupName="np" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Text="Monitor" VerticalAlignment="Center"/>
                    <ComboBox x:Name="CMon" Width="250" Height="30" HorizontalAlignment="Right"/>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <Grid>
                      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="44"/></Grid.ColumnDefinitions>
                      <TextBlock Text="Latar notch" VerticalAlignment="Center"/>
                      <Slider x:Name="SBg" Grid.Column="1" Minimum="0" Maximum="100" TickFrequency="5" IsSnapToTickEnabled="True" Margin="18,0,10,0" VerticalAlignment="Center"/>
                      <TextBlock x:Name="SBgV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Latar 0% berarti hanya logo, lirik, dan spektrum yang terlihat."/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
            <Border x:Name="PTask" Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <StackPanel>
                  <Grid>
                    <TextBlock Text="Tampil di" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RTm0" Content="Monitor utama" GroupName="tm" Tag="taskMon|p" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RTm1" Content="Monitor kedua" GroupName="tm" Tag="taskMon|s" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RTm2" Content="Keduanya" GroupName="tm" Tag="taskMon|b" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                  <TextBlock x:Name="STaskMon" Style="{StaticResource Desc}"/>
                </StackPanel>
              </Border>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <Grid>
                    <TextBlock Text="Sampul album" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RCA" Content="Lebih besar" GroupName="c" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RCB" Content="Penuh setinggi jendela" GroupName="c" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Tema" VerticalAlignment="Center"/>
                      <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                        <RadioButton x:Name="RTW" Content="Warna sampul" GroupName="t" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="RTG" Content="Kaca gelap" GroupName="t" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="RTL" Content="Kaca terang" GroupName="t" Style="{StaticResource Seg}"/>
                      </StackPanel></Border>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Sampul dan tema berlaku untuk tampilan Jendela dan Minimal."/>
                  </StackPanel>
                </Border>
                <Border x:Name="RowGlass" Style="{StaticResource Row}">
                  <StackPanel>
                    <Grid>
                      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="44"/></Grid.ColumnDefinitions>
                      <TextBlock Text="Kepekatan kaca" VerticalAlignment="Center"/>
                      <Slider x:Name="SGlass" Grid.Column="1" Minimum="0" Maximum="90" TickFrequency="5" IsSnapToTickEnabled="True" Margin="18,0,10,0" VerticalAlignment="Center"/>
                      <TextBlock x:Name="SGlassV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Makin kecil, makin bening: latar di belakang jendela makin terlihat. Kaca yang sangat tipis memberi bayangan halus pada lirik supaya tetap terbaca."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <CheckBox x:Name="CSrcLogo" Style="{StaticResource Sw}" Content="Logo pemutar"/>
                    <TextBlock Style="{StaticResource Desc}" Text="Logo kecil YouTube, Spotify, atau Apple Music di depan judul lagu dan di pojok sampul taskbar, supaya kelihatan lagu diputar dari mana. Arahkan mouse ke logo untuk melihat nama browsernya."/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Layar penuh" VerticalAlignment="Center"/>
                      <Button x:Name="BFsOpen" Style="{StaticResource Btn}" Content="Buka layar penuh" HorizontalAlignment="Right"/>
                    </Grid>
                    <Border Style="{StaticResource SegBox}" HorizontalAlignment="Left" Margin="0,10,0,0"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RFs0" Content="Panggung" GroupName="fsl" Tag="fsLayout|panggung" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RFs1" Content="Tengah" GroupName="fsl" Tag="fsLayout|tengah" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RFs2" Content="Sinema" GroupName="fsl" Tag="fsLayout|sinema" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RFs3" Content="Piringan" GroupName="fsl" Tag="fsLayout|piringan" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RFs4" Content="Poster" GroupName="fsl" Tag="fsLayout|poster" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                    <TextBlock Style="{StaticResource Desc}" Text="Buka dengan tombol layar penuh di Mini Lirik, tombol F11, atau menu klik kanan. Tekan Esc untuk keluar. Kontrol muncul saat mouse digerakkan."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <CheckBox x:Name="CFsPhoto" Style="{StaticResource Sw}" Content="Slideshow foto artis di Sinema"/>
                    <TextBlock Style="{StaticResource Desc}" Text="Foto diambil langsung dari TheAudioDB dan Deezer saat ada internet dan tidak disimpan. Nama artis dan judul lagu dikirim ke kedua layanan itu. Tanpa internet, atau kalau foto artis tidak ada, Sinema memakai sampul album."/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <StackPanel>
                    <CheckBox x:Name="COv" Style="{StaticResource Sw}" Content="Lirik besar di atas video YouTube"/>
                    <TextBlock Style="{StaticResource Desc}" Text="Saat Mini Lirik mengikuti YouTube, jendelanya disembunyikan dan lirik tampil besar, rata tengah, di bagian bawah layar tempat browser berada. Klik tembus ke video, jadi YouTube tetap bisa diklik. Tampilan biasa kembali saat Apple Music atau Spotify diputar. Bisa juga dinyalakan dari menu klik kanan, Tampilan."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Text="Ukuran huruf" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="ROz0" Content="Sedang" GroupName="oz" Tag="ovSize|sedang" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="ROz1" Content="Besar" GroupName="oz" Tag="ovSize|besar" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="ROz2" Content="Sangat besar" GroupName="oz" Tag="ovSize|sangat" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Text="Latar" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="ROb0" Content="Pita gelap" GroupName="ob" Tag="ovBg|pita" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="ROb1" Content="Kotak" GroupName="ob" Tag="ovBg|kotak" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="ROb2" Content="Bayangan saja" GroupName="ob" Tag="ovBg|none" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="110"/></Grid.ColumnDefinitions>
                    <TextBlock Text="Posisi" VerticalAlignment="Center"/>
                    <Slider x:Name="SOvPos" Grid.Column="1" Minimum="50" Maximum="88" TickFrequency="1" IsSnapToTickEnabled="True" Margin="18,0,10,0" VerticalAlignment="Center"/>
                    <TextBlock x:Name="SOvPosV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Style="{StaticResource Desc}" Margin="0" VerticalAlignment="Center" Text="Lihat hasilnya di layar selama 6 detik."/>
                    <Button x:Name="BOvTry" Style="{StaticResource Btn}" Content="Lihat contoh" HorizontalAlignment="Right"/>
                  </Grid>
                </Border>
              </StackPanel>
            </Border>
          </StackPanel>
          <StackPanel x:Name="PgM">
            <TextBlock Text="Sumber musik" Style="{StaticResource H}"/>
            <Border Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <StackPanel>
                  <Grid>
                    <TextBlock Text="Pemutar" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RSA" Content="Otomatis" GroupName="s" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSM" Content="Apple Music" GroupName="s" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSS" Content="Spotify" GroupName="s" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSY" Content="YouTube" GroupName="s" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSE" Content="Aeri" GroupName="s" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                   <TextBlock Style="{StaticResource Desc}" Text="Otomatis mengikuti pemutar yang sedang memutar lagu. Apple Music dan Spotify didahulukan; YouTube di browser atau Aeri diikuti kalau hanya salah satunya yang memutar. Video yang bukan lagu dan iklan diabaikan."/>
                  <TextBlock x:Name="TSrcNow" Style="{StaticResource Desc}" FontWeight="SemiBold" Opacity="0.85"/>
                </StackPanel>
              </Border>
            </Border>
          </StackPanel>
          <StackPanel x:Name="PgL">
            <TextBlock Text="Lirik" Style="{StaticResource H}"/>
            <Border x:Name="PVBox" Background="#FF7A1F2B" CornerRadius="10" Padding="16,12" Margin="0,0,0,12">
              <StackPanel>
                <TextBlock x:Name="PV1" Foreground="White" Text="Hujan turun pelan di jendela" TextTrimming="CharacterEllipsis"/>
                <TextBlock x:Name="PV2" Foreground="White" Text="Kopi tinggal separuh di meja" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Font" VerticalAlignment="Center"/>
                      <ComboBox x:Name="CFont" Width="290" Height="30" HorizontalAlignment="Right" MaxDropDownHeight="360" VirtualizingStackPanel.IsVirtualizing="True">
                        <ComboBox.ItemsPanel><ItemsPanelTemplate><VirtualizingStackPanel/></ItemsPanelTemplate></ComboBox.ItemsPanel>
                      </ComboBox>
                    </Grid>
                    <TextBlock x:Name="SFont" Style="{StaticResource Desc}"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="48"/></Grid.ColumnDefinitions>
                    <TextBlock Text="Ukuran" VerticalAlignment="Center"/>
                    <Slider x:Name="SSize" Grid.Column="1" Minimum="12" Maximum="30" TickFrequency="1" IsSnapToTickEnabled="True" Margin="18,0,10,0" VerticalAlignment="Center"/>
                    <TextBlock x:Name="SSizeV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}"><CheckBox x:Name="CBold" Style="{StaticResource Sw}" Content="Tebal"/></Border>
                <Border Style="{StaticResource Row}"><CheckBox x:Name="CDim" Style="{StaticResource Sw}" Content="Baris lain dibuat samar"/></Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <StackPanel>
                    <Grid>
                      <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="130"/></Grid.ColumnDefinitions>
                      <TextBlock Text="Waktu lirik" VerticalAlignment="Center"/>
                      <Slider x:Name="SLead" Grid.Column="1" Minimum="-1" Maximum="1" TickFrequency="0.05" IsSnapToTickEnabled="True" Margin="18,0,10,0" VerticalAlignment="Center"/>
                      <TextBlock x:Name="SLeadV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Bawaannya 0,25 detik lebih awal, untuk semua lagu. Geser lirik di menu klik kanan tetap bisa dipakai untuk lagu tertentu dan ditambahkan di atas angka ini. Angka ini tidak dipakai saat memutar dari Aeri supaya waktunya sama dengan lirik di Aeri."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Sumber lirik utama" VerticalAlignment="Center"/>
                      <ComboBox x:Name="CLySrc" Width="230" Height="30" HorizontalAlignment="Right"/>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Kalau sumber ini tidak punya liriknya, atau waktunya meleset, sumber lain dipakai. Otomatis mengikuti urutan dan pilihan di Aeri kalau ada. Untuk satu lagu saja, pakai Pilih versi lirik lain di menu Sinkron. Lagu yang sudah kamu sinkronkan sendiri tidak berubah."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <CheckBox x:Name="CRom" Style="{StaticResource Sw}">
                    <StackPanel>
                      <TextBlock Text="Huruf Latin (romanisasi)"/>
                      <TextBlock Style="{StaticResource Desc}" Text="Cara baca lirik Jepang, Korea, Mandarin, Rusia, dan lainnya, kecil di bawah lirik asli. Taskbar, Notch, Lirik 1 baris, Sinema, dan lirik di atas video menampilkan huruf Latinnya saja. Kalau sumber liriknya tidak punya, teks lirik dikirim ke Google Translate; Korea diubah di PC."/>
                    </StackPanel>
                  </CheckBox>
                </Border>
                <Border x:Name="RowRomOnly" Style="{StaticResource Row}">
                  <CheckBox x:Name="CRomOnly" Style="{StaticResource Sw}">
                    <StackPanel>
                      <TextBlock Text="Huruf Latin saja"/>
                      <TextBlock Style="{StaticResource Desc}" Text="Menggantikan lirik asli di semua tampilan. Baris yang tidak bisa diubah tetap memakai huruf aslinya."/>
                    </StackPanel>
                  </CheckBox>
                </Border>
                <Border Style="{StaticResource Row}">
                  <Grid>
                    <TextBlock Text="Tampilan lirik" VerticalAlignment="Center"/>
                    <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RLy0" Content="Bergulir" GroupName="ly" Tag="oneLine|0" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RLy1" Content="1 baris" GroupName="ly" Tag="oneLine|1" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Gaya 1 baris" VerticalAlignment="Center"/>
                      <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                        <RadioButton x:Name="ROs0" Content="Geser naik" GroupName="os" Tag="oneStyle|geser" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="ROs1" Content="Pudar" GroupName="os" Tag="oneStyle|pudar" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="ROs2" Content="Karaoke" GroupName="os" Tag="oneStyle|karaoke" Style="{StaticResource Seg}"/>
                      </StackPanel></Border>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Karaoke mengisi warna baris dari kiri ke kanan selama baris itu dinyanyikan. Kalau liriknya punya waktu per kata, warnanya mengikuti penyanyi; kalau tidak, kecepatannya rata."/>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
          </StackPanel>
          <StackPanel x:Name="PgA">
            <TextBlock Text="Efek dan transisi" Style="{StaticResource H}"/>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Latar ambient" VerticalAlignment="Center"/>
                      <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                        <RadioButton x:Name="RAm0" Content="Mati" GroupName="a" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="RAm1" Content="Lembut" GroupName="a" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="RAm2" Content="Kuat" GroupName="a" Style="{StaticResource Seg}"/>
                      </StackPanel></Border>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Warna dari sampul album bergerak pelan di belakang lirik dan berganti halus saat lagu berganti."/>
                    <TextBlock Text="Gaya" Foreground="#FF6E6E73" FontSize="12" Margin="0,10,0,6"/>
                    <Border Style="{StaticResource SegBox}" HorizontalAlignment="Left"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RAs0" Content="Aurora" GroupName="as" Tag="ambStyle|aurora" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RAs1" Content="Gelombang" GroupName="as" Tag="ambStyle|gelombang" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RAs2" Content="Bokeh" GroupName="as" Tag="ambStyle|bokeh" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RAs3" Content="Denyut" GroupName="as" Tag="ambStyle|denyut" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RAs4" Content="Sorot lampu" GroupName="as" Tag="ambStyle|sorot" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Row}">
                  <StackPanel>
                    <Grid>
                      <TextBlock Text="Spektrum audio" VerticalAlignment="Center"/>
                      <Border Style="{StaticResource SegBox}"><StackPanel Orientation="Horizontal">
                        <RadioButton x:Name="RSp0" Content="Mati" GroupName="sp" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="RSp1" Content="Bawah" GroupName="sp" Style="{StaticResource Seg}"/>
                        <RadioButton x:Name="RSp2" Content="Belakang lirik" GroupName="sp" Style="{StaticResource Seg}"/>
                      </StackPanel></Border>
                    </Grid>
                    <TextBlock Style="{StaticResource Desc}" Text="Ikut naik-turun dengan suara lagu. Bawah: tepat di bawah lirik. Belakang lirik: lebih tinggi dan memudar ke atas, tidak menutupi baris yang aktif. Notch punya spektrumnya sendiri."/>
                    <TextBlock Text="Gaya" Foreground="#FF6E6E73" FontSize="12" Margin="0,10,0,6"/>
                    <Border Style="{StaticResource SegBox}" HorizontalAlignment="Left"><StackPanel Orientation="Horizontal">
                      <RadioButton x:Name="RSs0" Content="Batang" GroupName="ss" Tag="specStyle|batang" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSs1" Content="Cermin" GroupName="ss" Tag="specStyle|cermin" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSs2" Content="Garis gelombang" GroupName="ss" Tag="specStyle|garis" Style="{StaticResource Seg}"/>
                      <RadioButton x:Name="RSs3" Content="Titik LED" GroupName="ss" Tag="specStyle|titik" Style="{StaticResource Seg}"/>
                    </StackPanel></Border>
                  </StackPanel>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <StackPanel>
                  <TextBlock Text="Efek sampul album"/>
                  <Border Style="{StaticResource SegBox}" HorizontalAlignment="Left" Margin="0,8,0,0"><StackPanel Orientation="Horizontal">
                    <RadioButton x:Name="RCf0" Content="Diam" GroupName="cf" Tag="coverFx|off" Style="{StaticResource Seg}"/>
                    <RadioButton x:Name="RCf1" Content="Kilap" GroupName="cf" Tag="coverFx|kilap" Style="{StaticResource Seg}"/>
                    <RadioButton x:Name="RCf2" Content="Melayang" GroupName="cf" Tag="coverFx|melayang" Style="{StaticResource Seg}"/>
                    <RadioButton x:Name="RCf3" Content="Denyut" GroupName="cf" Tag="coverFx|denyut" Style="{StaticResource Seg}"/>
                    <RadioButton x:Name="RCf4" Content="Vinyl" GroupName="cf" Tag="coverFx|vinyl" Style="{StaticResource Seg}"/>
                    <RadioButton x:Name="RCf5" Content="Zoom pelan" GroupName="cf" Tag="coverFx|zoom" Style="{StaticResource Seg}"/>
                  </StackPanel></Border>
                  <TextBlock Style="{StaticResource Desc}" Text="Kilap: kilau cahaya menyapu sampul. Melayang: bergerak naik-turun halus. Denyut: membesar sedikit mengikuti keras-pelan lagu. Vinyl: sampul jadi piringan hitam yang berputar. Zoom pelan: diperbesar dan digeser perlahan."/>
                </StackPanel>
              </Border>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <CheckBox x:Name="CNext" Style="{StaticResource Sw}">
                    <StackPanel>
                      <TextBlock Text="Kartu lagu berikutnya"/>
                      <TextBlock Style="{StaticResource Desc}" Text="Muncul 5 detik sebelum lagu habis."/>
                    </StackPanel>
                  </CheckBox>
                </Border>
                <Border Style="{StaticResource Row}"><CheckBox x:Name="CTrans" Style="{StaticResource Sw}" Content="Animasi saat lagu berganti"/></Border>
                <Border Style="{StaticResource Row}">
                  <CheckBox x:Name="CFade" Style="{StaticResource Sw}">
                    <StackPanel>
                      <TextBlock Text="Pudar di akhir lagu"/>
                      <TextBlock Style="{StaticResource Desc}" Text="Volume pemutar turun perlahan sebelum lagu habis, lalu naik lagi saat lagu berikutnya mulai. Bukan crossfade sungguhan: dua lagu tidak berbunyi bersamaan. Untuk YouTube, yang turun adalah volume browser."/>
                    </StackPanel>
                  </CheckBox>
                </Border>
                <Border x:Name="RowFadeOut" Style="{StaticResource Row}">
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="150"/><ColumnDefinition Width="*"/><ColumnDefinition Width="60"/></Grid.ColumnDefinitions>
                    <TextBlock Text="Turun sebelum habis" VerticalAlignment="Center"/>
                    <Slider x:Name="SFadeOut" Grid.Column="1" Minimum="1" Maximum="20" TickFrequency="1" IsSnapToTickEnabled="True" Margin="10,0,10,0" VerticalAlignment="Center"/>
                    <TextBlock x:Name="SFadeOutV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                  </Grid>
                </Border>
                <Border x:Name="RowFadeIn" Style="{StaticResource Row}">
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="150"/><ColumnDefinition Width="*"/><ColumnDefinition Width="60"/></Grid.ColumnDefinitions>
                    <TextBlock Text="Naik di awal lagu" VerticalAlignment="Center"/>
                    <Slider x:Name="SFadeIn" Grid.Column="1" Minimum="0" Maximum="10" TickFrequency="1" IsSnapToTickEnabled="True" Margin="10,0,10,0" VerticalAlignment="Center"/>
                    <TextBlock x:Name="SFadeInV" Grid.Column="2" VerticalAlignment="Center" TextAlignment="Right"/>
                  </Grid>
                </Border>
              </StackPanel>
            </Border>
          </StackPanel>
          <StackPanel x:Name="PgO">
            <TextBlock Text="Lainnya" Style="{StaticResource H}"/>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0"><CheckBox x:Name="CTop" Style="{StaticResource Sw}" Content="Selalu di atas jendela lain"/></Border>
                <Border Style="{StaticResource Row}"><CheckBox x:Name="CAuto" Style="{StaticResource Sw}" Content="Mulai bersama Windows"/></Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel VerticalAlignment="Center" Margin="0,0,14,0">
                    <TextBlock Text="Folder Lirik saya"/>
                    <TextBlock Style="{StaticResource Desc}" Text="Lirik buatanmu tersimpan di sini. Tempel file Artis - Judul.lrc atau .txt ke folder ini dan Mini Lirik langsung memakainya, mendahului lirik online."/>
                  </StackPanel>
                  <Button x:Name="BMyDir" Grid.Column="1" Style="{StaticResource Btn}" Content="Buka folder" VerticalAlignment="Center"/>
                </Grid>
              </Border>
            </Border>            <Border Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel VerticalAlignment="Center" Margin="0,0,14,0">
                    <TextBlock Text="Kembalikan pengaturan lirik"/>
                    <TextBlock Style="{StaticResource Desc}" Text="Font, ukuran, tebal, dan baris samar kembali ke bawaan."/>
                  </StackPanel>
                  <Button x:Name="BReset" Grid.Column="1" Style="{StaticResource Btn}" Content="Kembalikan bawaan" VerticalAlignment="Center"/>
                </Grid>
              </Border>
            </Border>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <Border Style="{StaticResource Row}" BorderThickness="0">
                  <Grid>
                    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                    <StackPanel VerticalAlignment="Center" Margin="0,0,14,0">
                      <TextBlock x:Name="SUpdVer" Text="Pembaruan"/>
                      <TextBlock x:Name="SUpd" Style="{StaticResource Desc}"/>
                    </StackPanel>
                    <Button x:Name="BUpd" Grid.Column="1" Style="{StaticResource Btn}" Content="Periksa pembaruan" VerticalAlignment="Center"/>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Row}">
                  <CheckBox x:Name="CUpdAuto" Style="{StaticResource Sw}">
                    <StackPanel>
                      <TextBlock x:Name="SUpdAutoT" Text="Periksa otomatis sekali sehari"/>
                      <TextBlock x:Name="SUpdAutoD" Style="{StaticResource Desc}" Text="Lirik baru langsung dipasang. Kalau ada versi aplikasi baru, muncul pemberitahuan dan baru dipasang setelah kamu setujui."/>
                    </StackPanel>
                  </CheckBox>
                </Border>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource Card}">
              <Border Style="{StaticResource Row}" BorderThickness="0">
                <StackPanel>
                  <TextBlock Text="Tentang Mini Lirik"/>
                  <TextBlock Style="{StaticResource Desc}" Text="Lirik dari LRCLIB, atau dari lrc.cx kalau lagunya tidak ada di LRCLIB. Sampul album dari iTunes. Nama artis dan judul lagu dikirim ke layanan itu untuk mencari. Tidak berafiliasi dengan Apple, Spotify, atau YouTube."/>
                </StackPanel>
              </Border>
            </Border>
          </StackPanel>
        </Grid>
      </ScrollViewer>
      <Border Grid.Row="1" BorderBrush="#14000000" BorderThickness="0,1,0,0" Padding="22,10">
        <Grid>
          <TextBlock Text="Perubahan langsung tersimpan" Foreground="#FF6E6E73" FontSize="12" VerticalAlignment="Center"/>
          <Button x:Name="BClose" Style="{StaticResource Btn}" Content="Tutup" HorizontalAlignment="Right" IsDefault="True" IsCancel="True"/>
        </Grid>
      </Border>
    </Grid>
  </Grid>
</Window>
'@
[xml]$SXaml = $SXamlText
# Pengaturan ikut mode aplikasi Windows (Settings > Personalization > Colors > Choose your app mode); hanya dibaca
function Win-Dark {
  try { return ((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop).AppsUseLightTheme -eq 0) } catch { return $false }
}
$DarkSetStyles = @'
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="#FFF2F2F2"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="bd" Background="#FF333333" BorderBrush="#33FFFFFF" BorderThickness="1" CornerRadius="6">
                      <TextBlock Text="&#xE70D;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10" Foreground="#FFBBBBBB" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0"/>
                    </Border>
                    <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#FF3D3D3D"/></Trigger></ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter IsHitTestVisible="False" Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}" Margin="10,0,28,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
              <Popup IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                <Border Background="#FF2B2B2B" BorderBrush="#33FFFFFF" BorderThickness="1" CornerRadius="6" Padding="0,4" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}">
                  <ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsPresenter KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="#FFF2F2F2"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="b" Padding="10,6" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="b" Property="Background" Value="#FF3D3D3D"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="#FF8A8A8A"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="10"/>
      <Setter Property="MinWidth" Value="10"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#55FFFFFF" CornerRadius="3" Margin="3,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
'@
function Dark-Xaml([string]$x) {
  $map = @(
    @('Background="#FFF6F6F7" Foreground="#FF1D1D1F"', 'Background="#FF202020" Foreground="#FFF2F2F2"'),
    @('<Setter Property="Foreground" Value="#FF3A3A3C"/>', '<Setter Property="Foreground" Value="#FFC8C8C8"/>'),
    @('Property="Background" Value="#0F000000"/>', 'Property="Background" Value="#14FFFFFF"/>'),
    @('Property="Background" Value="#0A000000"/>', 'Property="Background" Value="#10FFFFFF"/>'),
    @('<Setter TargetName="b" Property="Background" Value="White"/>', '<Setter TargetName="b" Property="Background" Value="#FF3A3A3A"/>'),
    @('<Setter Property="Foreground" Value="#FF1D1D1F"/>', '<Setter Property="Foreground" Value="#FFFFFFFF"/>'),
    @('<Setter Property="Background" Value="#FFE9E9EB"/>', '<Setter Property="Background" Value="#FF1A1A1A"/>'),
    @('Background="#FFD1D1D6"', 'Background="#FF5A5A5A"'),
    @('<Border x:Name="b" Background="White" CornerRadius="10" BorderBrush="#1A000000"', '<Border x:Name="b" Background="#FF2B2B2B" CornerRadius="10" BorderBrush="#1FFFFFFF"'),
    @('Property="BorderBrush" Value="#33000000"/>', 'Property="BorderBrush" Value="#40FFFFFF"/>'),
    @('<Setter Property="Background" Value="White"/>', '<Setter Property="Background" Value="#FF2B2B2B"/>'),
    @('<Setter Property="BorderBrush" Value="#14000000"/>', '<Setter Property="BorderBrush" Value="#14FFFFFF"/>'),
    @('<Setter Property="BorderBrush" Value="#12000000"/>', '<Setter Property="BorderBrush" Value="#14FFFFFF"/>'),
    @('#FF6E6E73', '#FFA1A1A6'),
    @('<Border x:Name="b" Background="White" CornerRadius="7" BorderBrush="#26000000"', '<Border x:Name="b" Background="#FF333333" CornerRadius="7" BorderBrush="#33FFFFFF"'),
    @('Value="#FFF2F2F4"/>', 'Value="#FF3D3D3D"/>'),
    @('Value="#FFE6E6E9"/>', 'Value="#FF474747"/>'),
    @('<Border Background="#FFEDEDEF"', '<Border Background="#FF1A1A1A"'),
    @('BorderBrush="#14000000" BorderThickness="0,1,0,0"', 'BorderBrush="#14FFFFFF" BorderThickness="0,1,0,0"'),
    @('<Style x:Key="Btn" TargetType="Button">', '<Style x:Key="Btn" TargetType="Button"><Setter Property="Foreground" Value="#FFF2F2F2"/>'),
    @('<Style x:Key="Sw" TargetType="CheckBox">', '<Style x:Key="Sw" TargetType="CheckBox"><Setter Property="Foreground" Value="#FFF2F2F2"/>'),
    @('<Style x:Key="Tile" TargetType="RadioButton">', '<Style x:Key="Tile" TargetType="RadioButton"><Setter Property="Foreground" Value="#FFF2F2F2"/>')
  )
  foreach ($m in $map) { $x = $x.Replace($m[0], $m[1]) }
  $x.Replace("  <Window.Resources>`n", "  <Window.Resources>`n" + $DarkSetStyles + "`n")
}
$script:SetWin = $null; $script:populating = $false; $script:setPage = 'T'
# pilihan bertombol: Tag di XAML berisi "kunci|nilai"
$script:lySrcOpts = @(@('', 'Otomatis'), @('unison', 'Unison (komunitas)'), @('lrclib', 'LRCLIB'))
$script:optNames = @('RTm0','RTm1','RTm2','ROz0','ROz1','ROz2','ROb0','ROb1','ROb2','RFs0','RFs1','RFs2','RFs3','RFs4','RLy0','RLy1','ROs0','ROs1','ROs2','RAs0','RAs1','RAs2','RAs3','RAs4','RSs0','RSs1','RSs2','RSs3','RCf0','RCf1','RCf2','RCf3','RCf4','RCf5')
function Set-Opt([string]$k, [string]$v) {
  if ($k -eq 'oneLine') { $Cfg.oneLine = ($v -eq '1') } else { $Cfg[$k] = $v }
  $script:dirty = $true
  switch ($k) {
    'oneLine' { Apply-One } 'oneStyle' { Apply-One } 'coverFx' { Apply-CoverFx } 'fsLayout' { Layout-Fs }
    'taskMon' { $script:taskPlaced2 = $false; Start-Gap; Update-Visibility }
    'ovSize' { $script:ovStyleKey = ''; if ($OvWin.IsVisible) { Style-Ov; Place-Ov } }
    'ovBg' { $script:ovStyleKey = ''; if ($OvWin.IsVisible) { Style-Ov; Place-Ov } }
    default { Apply-Fx }
  }
}
function Show-SetPage([string]$k) {
  $script:setPage = $k
  foreach ($p in 'T', 'M', 'L', 'A', 'O') { Show-If (Get-Variable -Name "Pg$p" -Scope Script).Value ($p -eq $k) }
  try { $PgT.Parent.Parent.ScrollToTop() } catch {}
}
function Set-Autostart([bool]$on) {
  if ($on) {
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($StartLnk)
    if (Test-Path $ExePath) { $s.TargetPath = $ExePath; $s.Arguments = ''; $s.IconLocation = "$ExePath,0" }
    else { $s.TargetPath = "$env:WINDIR\System32\wscript.exe"; $s.Arguments = '"' + (Join-Path $AppDir 'Mulai Mini Lirik.vbs') + '"'; if (Test-Path $IcoPath) { $s.IconLocation = $IcoPath } }
    $s.WorkingDirectory = $AppDir
    $s.Description = 'Mini Lirik: lirik otomatis untuk Apple Music'
    $s.Save()
  } else { Remove-Item $StartLnk -ErrorAction SilentlyContinue }
}
# shortcut lama (wscript + .vbs) dipindah ke MiniLirik.exe supaya logonya ikut
if ((Test-Path $StartLnk) -and (Test-Path $ExePath)) {
  try { $lk = (New-Object -ComObject WScript.Shell).CreateShortcut($StartLnk); if ($lk.TargetPath -notlike '*MiniLirik.exe') { Set-Autostart $true; Log 'Shortcut mulai bersama Windows sekarang memakai MiniLirik.exe' } } catch { Log "Autostart: $_" }
}
function Update-SettingsPreview {
  if (-not $script:SetWin) { return }
  $PV1.FontFamily = $script:lyrFamily; $PV1.FontWeight = $script:lyrWeight; $PV1.FontSize = [double]$Cfg.size * 1.1
  $PV2.FontFamily = $script:lyrFamily; $PV2.FontWeight = $script:lyrWeight; $PV2.FontSize = [double]$Cfg.size * 1.1; $PV2.Opacity = $script:dimOp
  $SSizeV.Text = "$([int]$Cfg.size) px"
}
function Fill-MonList {
  $CMon.Items.Clear()
  $items = @(@{ t = 'Monitor utama'; v = 'u' }, @{ t = 'Ikut pemutar musik'; v = 'a' })
  $i = 0
  foreach ($s in ([System.Windows.Forms.Screen]::AllScreens | Sort-Object { $_.Bounds.X })) {
    $i++; $items += @{ t = "Monitor $i  ($($s.Bounds.Width)x$($s.Bounds.Height)$(if ($s.Primary) { ', utama' }))"; v = $s.DeviceName }
  }
  foreach ($it in $items) {
    $ci = New-Object System.Windows.Controls.ComboBoxItem; $ci.Content = $it.t; $ci.Tag = $it.v
    [void]$CMon.Items.Add($ci)
    if ("$($Cfg.notchMon)" -eq $it.v) { $CMon.SelectedItem = $ci }
  }
  if (-not $CMon.SelectedItem) { $CMon.SelectedIndex = 0 }
}
$script:dualOpts = @(@{ t = 'Taskbar'; v = 'taskbar' }, @{ t = 'Notch'; v = 'notch' }, @{ t = 'Jendela'; v = 'jendela' }, @{ t = 'Minimal'; v = 'minimal' }, @{ t = 'Kosong'; v = 'off' })
function Fill-Dual {
  $two = [bool]$script:mon2
  $CDual.IsChecked = [bool]$Cfg.dual; $CDual.IsEnabled = $two -or [bool]$Cfg.dual
  $SDual.Text = $(if (-not $two -and $Cfg.dual) { "Monitor kedua belum tersambung. Sementara memakai tampilan $(Mode-Name "$($Cfg.mode)"); tampilan dua monitor kembali sendiri saat monitornya tersambung." }
    elseif (-not $two) { 'Sambungkan monitor kedua untuk memakai pilihan ini.' }
    else { 'Tampilan berbeda di monitor utama dan monitor kedua, misalnya Taskbar di utama dan Minimal di kedua. Lirik besar YouTube tetap muncul di monitor tempat videonya.' })
  Show-If $RowDualP ([bool]$Cfg.dual); Show-If $RowDualS ([bool]$Cfg.dual)
  foreach ($pair in @(@($CDualP, "$($Cfg.dualP)"), @($CDualS, "$($Cfg.dualS)"))) {
    $cb = $pair[0]
    if ($cb.Items.Count -eq 0) { foreach ($o in $script:dualOpts) { $ci = New-Object System.Windows.Controls.ComboBoxItem; $ci.Content = $o.t; $ci.Tag = $o.v; [void]$cb.Items.Add($ci) } }
    foreach ($ci in $cb.Items) { if ("$($ci.Tag)" -eq $pair[1]) { $cb.SelectedItem = $ci } }
  }
}
function Update-SettingsForm {
  if (-not $script:SetWin) { return }
  $script:populating = $true
  $sm = $(if ($Cfg.dual) { '' } else { "$($Cfg.mode)" })
  $RJ.IsChecked = $sm -eq 'jendela'; $RM.IsChecked = $sm -eq 'minimal'; $RT.IsChecked = $sm -eq 'taskbar'; $RN.IsChecked = $sm -eq 'notch'
  Show-If $PNotch (Has-Mode 'notch')
  Fill-Dual
  $sv = "$($Cfg.source)"; $RSA.IsChecked = $sv -eq 'auto'; $RSS.IsChecked = $sv -eq 'sp'; $RSY.IsChecked = $sv -eq 'yt'; $RSE.IsChecked = $sv -eq 'aeri'; $RSM.IsChecked = ($sv -ne 'auto' -and $sv -ne 'sp' -and $sv -ne 'yt' -and $sv -ne 'aeri')
  Update-SrcNow
  $np = "$($Cfg.notchPos)"; $RNL.IsChecked = $np -eq 'l'; $RNR.IsChecked = $np -eq 'r'; $RNC.IsChecked = ($np -ne 'l' -and $np -ne 'r')
  $SBg.Value = [double]$Cfg.notchBg; $SBgV.Text = "$([int]$Cfg.notchBg)%"
  Fill-MonList
  $SMode.Text = if (Dual) { "Dua monitor: $(Mode-Name (Mode-P)) di monitor utama, $(Mode-Name (Mode-S)) di monitor kedua. Memilih salah satu kotak di atas mematikan Dua monitor." } else { switch ($Cfg.mode) {
    'jendela' { 'Jendela kecil dengan tombol dan progres di bawah.' }
    'minimal' { 'Hanya sampul dan lirik. Tombol muncul saat mouse diarahkan ke jendela.' }
    'taskbar' { 'Lirik menumpang di ruang kosong taskbar. Klik ikon lirik di sana untuk membuka jendela.' }
    'notch'   { 'Notch kecil di tepi atas layar: satu baris lirik, logo, dan spektrum. Arahkan mouse ke notch untuk tombol dan progres.' }
  } }
  $CNext.IsChecked = [bool]$Cfg.upNext; $CTrans.IsChecked = [bool]$Cfg.trans
  $amb = [int]$Cfg.ambient; $RAm0.IsChecked = $amb -le 0; $RAm1.IsChecked = $amb -eq 1; $RAm2.IsChecked = $amb -ge 2
  $spv = "$($Cfg.spec)"; $RSp1.IsChecked = $spv -eq 'bottom'; $RSp2.IsChecked = $spv -eq 'behind'; $RSp0.IsChecked = ($spv -ne 'bottom' -and $spv -ne 'behind')
  foreach ($n in $script:optNames) {
    $rb = (Get-Variable -Name $n -Scope Script).Value; $kv = "$($rb.Tag)".Split('|')
    $cv = $(if ($kv[0] -eq 'oneLine') { if ($Cfg.oneLine) { '1' } else { '0' } } else { "$($Cfg[$kv[0]])" })
    $rb.IsChecked = $cv -eq $kv[1]
  }
  $SLead.Value = [double]$Cfg.lead; $SLeadV.Text = Lead-Text ([double]$Cfg.lead)
  $CFsPhoto.IsChecked = [bool]$Cfg.fsPhoto
  if ($CLySrc.Items.Count -eq 0) { foreach ($o in $script:lySrcOpts) { $ci = New-Object System.Windows.Controls.ComboBoxItem; $ci.Content = $o[1]; $ci.Tag = $o[0]; [void]$CLySrc.Items.Add($ci) } }
  $pp = $script:populating; $script:populating = $true
  foreach ($ci in $CLySrc.Items) { if ("$($ci.Tag)" -eq "$($Cfg.lyrSrc)") { $CLySrc.SelectedItem = $ci } }
  # sumber pilihan lama yang tidak ada lagi di daftar tetap ditampilkan, supaya simpanannya tetap dipakai
  if (-not $CLySrc.SelectedItem) { $ci = New-Object System.Windows.Controls.ComboBoxItem; $ci.Content = $(switch ("$($Cfg.lyrSrc)") { 'bLyrics' { 'Better Lyrics' } 'binimum' { 'BiniLyrics' } 'portato' { 'QQ Music' } 'legato' { 'KuGou' } default { "$_" } }) + ' (simpanan)'; $ci.Tag = "$($Cfg.lyrSrc)"; [void]$CLySrc.Items.Add($ci); $CLySrc.SelectedItem = $ci }
  $script:populating = $pp
  $CSrcLogo.IsChecked = [bool]$Cfg.srcLogo; $CRom.IsChecked = [bool]$Cfg.rom; $CRomOnly.IsChecked = [bool]$Cfg.romOnly; Show-If $RowRomOnly ([bool]$Cfg.rom)
  Show-If $PTask (Has-Mode 'taskbar')
  $two = @([System.Windows.Forms.Screen]::AllScreens).Count -gt 1
  $dl = Dual; $tmv = Task-Mon
  $RTm0.IsEnabled = -not $dl; $RTm1.IsEnabled = $two -and -not $dl; $RTm2.IsEnabled = $two -and -not $dl
  if ($dl) { $RTm0.IsChecked = $tmv -eq 'p'; $RTm1.IsChecked = $tmv -eq 's'; $RTm2.IsChecked = $tmv -eq 'b' }
  $CMon.IsEnabled = -not $dl
  $STaskMon.Text = $(if ($dl -and $tmv -eq 'p') { 'Diatur oleh pilihan Dua monitor di atas.' } elseif ($two) { 'Di monitor kedua, taskbar Windows harus tampil di semua layar: Settings > Personalization > Taskbar > Taskbar behaviors > Show my taskbar on all displays.' } else { 'Monitor kedua belum tersambung.' })
  $COv.IsChecked = [bool]$Cfg.ytOv; $SOvPos.Value = [double]$Cfg.ovPos; $SOvPosV.Text = "$([int]$Cfg.ovPos)% dari atas"
  $CFade.IsChecked = [bool]$Cfg.fadeEnd
  $SFadeOut.Value = Fade-Out; $SFadeOutV.Text = "$([int](Fade-Out)) detik"; $SFadeIn.Value = [double]$Cfg.fadeIn; $SFadeInV.Text = "$([int]$Cfg.fadeIn) detik"
  Show-If $RowFadeOut ([bool]$Cfg.fadeEnd); Show-If $RowFadeIn ([bool]$Cfg.fadeEnd)
  $RCA.IsChecked = "$($Cfg.cover)" -eq 'A'; $RCB.IsChecked = "$($Cfg.cover)" -ne 'A'
  $gl = "$($Cfg.theme)" -eq 'gelap' -or "$($Cfg.theme)" -eq 'terang'; Show-If $RowGlass $gl; $gk0 = Glass-K ("$($Cfg.theme)" -ne 'terang'); $SGlass.Value = $gk0; $SGlassV.Text = "$gk0%"
  $RTW.IsChecked = "$($Cfg.theme)" -eq 'warna'; $RTG.IsChecked = "$($Cfg.theme)" -eq 'gelap'; $RTL.IsChecked = "$($Cfg.theme)" -eq 'terang'
  $SSize.Value = [double]$Cfg.size; $CBold.IsChecked = [bool]$Cfg.bold; $CDim.IsChecked = [bool]$Cfg.dim
  $CMinTask.IsChecked = $Cfg.minTask -ne $false
  $CTop.IsChecked = [bool]$Cfg.onTop; $CAuto.IsChecked = Test-Path $StartLnk
  foreach ($it in $CFont.Items) { if ($it.Tag -and $it.Tag.name -eq $Cfg.font -and $it.Tag.src -eq $Cfg.fontSrc) { $CFont.SelectedItem = $it; break } }
  $script:populating = $false
  Update-SettingsPreview
}
function Open-Settings {
  if ($script:SetWin) { $script:SetWin.Activate() | Out-Null; return }
  $script:setDark = Win-Dark
  $sx = $(if ($script:setDark) { [xml](Dark-Xaml $SXamlText) } else { $SXaml })
  $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $sx))
  $w.Add_SourceInitialized({ param($s, $e) $h = (New-Object System.Windows.Interop.WindowInteropHelper($s)).Handle; $v = $(if ($script:setDark) { 1 } else { 0 }); [void][MiniWin]::DwmSetWindowAttribute($h, 20, [ref]$v, 4) })
  foreach ($n in 'NavT','NavM','NavL','NavA','NavO','PgT','PgM','PgL','PgA','PgO','RAm0','RAm1','RAm2','RSp0','RSp1','RSp2','RSA','RSM','RSS','RSY','RSE','TSrcNow','RN','PNotch','RNL','RNC','RNR','CMon','SBg','SBgV','CMinTask','RowGlass','SGlass','SGlassV','CNext','CTrans','RCA','RCB','RTW','RTG','RTL','RJ','RM','RT','SMode','CFont','SFont','PV1','PV2','SSize','SSizeV','CBold','CDim','CTop','CAuto','BReset','BClose') { Set-Variable -Name $n -Value $w.FindName($n) -Scope Script }
  $script:SetWin = $w
  foreach ($n in $script:optNames + @('SLead', 'SLeadV', 'CFsPhoto', 'BFsOpen', 'BMyDir', 'PTask', 'STaskMon', 'COv', 'SOvPos', 'SOvPosV', 'BOvTry', 'CFade', 'CSrcLogo', 'CLySrc', 'CRom', 'CRomOnly', 'RowRomOnly', 'SFadeOut', 'SFadeOutV', 'SFadeIn', 'SFadeInV', 'RowFadeOut', 'RowFadeIn')) { Set-Variable -Name $n -Value $w.FindName($n) -Scope Script }
  foreach ($nm in 'PDual', 'CDual', 'SDual', 'RowDualP', 'RowDualS', 'CDualP', 'CDualS') { Set-Variable -Name $nm -Value $w.FindName($nm) -Scope Script }
  foreach ($nm in 'SUpdVer', 'SUpd', 'BUpd', 'CUpdAuto', 'SUpdAutoT', 'SUpdAutoD') { Set-Variable -Name $nm -Value $w.FindName($nm) -Scope Script }
  $BUpd.Add_Click({ Start-UpdCheck $true })
  $CUpdAuto.Add_Click({ $Cfg.updAuto = [bool]$CUpdAuto.IsChecked; $script:dirty = $true })
  $CUpdAuto.IsChecked = $Cfg.updAuto -ne $false
  if ($Edisi -eq 'umum') { $SUpdAutoT.Text = 'Perbarui otomatis'; $SUpdAutoD.Text = 'Diperiksa sekali sehari. Lirik baru langsung dipasang. Versi baru aplikasi diunduh, diperiksa tanda tangannya, lalu dipasang saat Mini Lirik dibuka berikutnya.' }
  Update-UpdForm
  $CDual.Add_Click({ Set-Dual ([bool]$CDual.IsChecked) })
  $CDualP.Add_SelectionChanged({ if ($script:populating -or -not $CDualP.SelectedItem) { return }; Set-DualMode 'p' "$($CDualP.SelectedItem.Tag)" })
  $CDualS.Add_SelectionChanged({ if ($script:populating -or -not $CDualS.SelectedItem) { return }; Set-DualMode 's' "$($CDualS.SelectedItem.Tag)" })
  $CSrcLogo.Add_Click({ $Cfg.srcLogo = [bool]$CSrcLogo.IsChecked; $script:dirty = $true; Apply-SrcLogo })
  $CLySrc.Add_SelectionChanged({
    if ($script:populating -or -not $CLySrc.SelectedItem) { return }
    $v = "$($CLySrc.SelectedItem.Tag)"; if ($v -eq "$($Cfg.lyrSrc)") { return }
    $Cfg.lyrSrc = $v; $script:dirty = $true
    if ($script:cur -and $script:src -ne 'Lirik saya') { Start-Lyr $false }
  })
  $CRom.Add_Click({ $Cfg.rom = [bool]$CRom.IsChecked; $script:dirty = $true; Show-If $RowRomOnly ([bool]$Cfg.rom); if ($script:lyr) { $script:lyr.romAsk = $false }; Rom-Refresh })
  $CRomOnly.Add_Click({ $Cfg.romOnly = [bool]$CRomOnly.IsChecked; $script:dirty = $true; Rom-Refresh })
  $COv.Add_Click({ Set-YtOv ([bool]$COv.IsChecked) })
  $CFade.Add_Click({ $Cfg.fadeEnd = [bool]$CFade.IsChecked; $script:dirty = $true; if (-not $Cfg.fadeEnd) { Fade-Restore }; Show-If $RowFadeOut ([bool]$Cfg.fadeEnd); Show-If $RowFadeIn ([bool]$Cfg.fadeEnd) })
  $SFadeOut.Add_ValueChanged({ if ($script:populating) { return }; $Cfg.fadeOut = [int]$SFadeOut.Value; $SFadeOutV.Text = "$([int]$SFadeOut.Value) detik"; $script:dirty = $true })
  $SFadeIn.Add_ValueChanged({ if ($script:populating) { return }; $Cfg.fadeIn = [int]$SFadeIn.Value; $SFadeInV.Text = "$([int]$SFadeIn.Value) detik"; $script:dirty = $true })
  $SOvPos.Add_ValueChanged({
    if ($script:populating) { return }
    $Cfg.ovPos = [int]$SOvPos.Value; $SOvPosV.Text = "$([int]$Cfg.ovPos)% dari atas"; $script:dirty = $true
    if ($OvWin.IsVisible) { Place-Ov } })
  $BOvTry.Add_Click({ $script:ovTryUntil = $SW.ElapsedMilliseconds + 6000 })
  $CFsPhoto.Add_Click({
    $Cfg.fsPhoto = [bool]$CFsPhoto.IsChecked; $script:dirty = $true
    if (-not $Cfg.fsPhoto) { Stop-FsPhotos; $script:fsPics.Clear(); $script:fsPend.Clear(); $script:fsPicFor = ''; Layout-Fs }
  })
  $BFsOpen.Add_Click({ Open-Fs })
  $BMyDir.Add_Click({ Open-MyDir })
  $optH = { param($s, $e) if ($script:populating) { return }; $kv = "$($s.Tag)".Split('|'); Set-Opt $kv[0] $kv[1] }
  foreach ($n in $script:optNames) { (Get-Variable -Name $n -Scope Script).Value.Add_Checked($optH) }
  $SLead.Add_ValueChanged({
    if ($script:populating) { return }
    $Cfg.lead = [Math]::Round($SLead.Value, 2); $SLeadV.Text = Lead-Text ([double]$Cfg.lead); $script:dirty = $true; Sync $true })
  $ico = $IcoPath
  if (Test-Path $ico) { try { $w.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $ico)) } catch {} }
  if (Test-Path $ico) { try { $dec = New-Object System.Windows.Media.Imaging.IconBitmapDecoder((New-Object Uri $ico), 'None', 'OnLoad'); $fr = @($dec.Frames | Where-Object { $_.PixelWidth -ge 48 } | Sort-Object PixelWidth)[0]; if ($fr) { $w.FindName('SLogo').Source = $fr } } catch {} }
  # daftar font: Google dulu, lalu semua font yang terpasang di komputer
  foreach ($g in $GoogleFonts) {
    $ci = New-Object System.Windows.Controls.ComboBoxItem
    $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = "$g  (Google, diunduh sekali)"
    $dir = Join-Path $FontDir ($g -replace '\s', '')
    if (Test-Path $dir) { try { $tb.FontFamily = New-Object System.Windows.Media.FontFamily((New-Object Uri ($dir + '\')), "./#$g") } catch {} }
    $ci.Content = $tb; $ci.Tag = @{ name = $g; src = 'google' }
    [void]$CFont.Items.Add($ci)
  }
  $sep = New-Object System.Windows.Controls.ComboBoxItem; $sep.Content = '- Font di komputermu -'; $sep.IsEnabled = $false; [void]$CFont.Items.Add($sep)
  foreach ($f in ([System.Windows.Media.Fonts]::SystemFontFamilies | Sort-Object Source)) {
    $ci = New-Object System.Windows.Controls.ComboBoxItem
    $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = $f.Source; $tb.FontFamily = $f
    $ci.Content = $tb; $ci.Tag = @{ name = $f.Source; src = 'system' }
    [void]$CFont.Items.Add($ci)
  }
  $RJ.Add_Checked({ if (-not $script:populating) { Set-Mode 'jendela' } })
  $RM.Add_Checked({ if (-not $script:populating) { Set-Mode 'minimal' } })
  $RT.Add_Checked({ if (-not $script:populating) { Set-Mode 'taskbar' } })
  $RN.Add_Checked({ if (-not $script:populating) { Set-Mode 'notch' } })
  $NavT.Add_Checked({ Show-SetPage 'T' }); $NavM.Add_Checked({ Show-SetPage 'M' }); $NavL.Add_Checked({ Show-SetPage 'L' })
  $NavA.Add_Checked({ Show-SetPage 'A' }); $NavO.Add_Checked({ Show-SetPage 'O' })
  $RAm0.Add_Checked({ if (-not $script:populating) { $Cfg.ambient = 0; $script:dirty = $true; Apply-Fx } })
  $RAm1.Add_Checked({ if (-not $script:populating) { $Cfg.ambient = 1; $script:dirty = $true; Apply-Fx } })
  $RAm2.Add_Checked({ if (-not $script:populating) { $Cfg.ambient = 2; $script:dirty = $true; Apply-Fx } })
  $RSp0.Add_Checked({ if (-not $script:populating) { $Cfg.spec = 'off'; $script:dirty = $true; Apply-Fx } })
  $RSp1.Add_Checked({ if (-not $script:populating) { $Cfg.spec = 'bottom'; $script:dirty = $true; Apply-Fx } })
  $RSp2.Add_Checked({ if (-not $script:populating) { $Cfg.spec = 'behind'; $script:dirty = $true; Apply-Fx } })
  $RSA.Add_Checked({ if (-not $script:populating) { Set-Source 'auto' } })
  $RSM.Add_Checked({ if (-not $script:populating) { Set-Source 'am' } })
  $RSS.Add_Checked({ if (-not $script:populating) { Set-Source 'sp' } })
  $RSY.Add_Checked({ if (-not $script:populating) { Set-Source 'yt' } })
  $RSE.Add_Checked({ if (-not $script:populating) { Set-Source 'aeri' } })
  $RNL.Add_Checked({ if (-not $script:populating) { $Cfg.notchPos = 'l'; $script:dirty = $true; [void](Place-Notch) } })
  $RNC.Add_Checked({ if (-not $script:populating) { $Cfg.notchPos = 'c'; $script:dirty = $true; [void](Place-Notch) } })
  $RNR.Add_Checked({ if (-not $script:populating) { $Cfg.notchPos = 'r'; $script:dirty = $true; [void](Place-Notch) } })
  $CMon.Add_SelectionChanged({
    if ($script:populating -or -not $CMon.SelectedItem) { return }
    $Cfg.notchMon = "$($CMon.SelectedItem.Tag)"; $script:dirty = $true; $script:amScrAt = 0; [void](Place-Notch) })
  $SBg.Add_ValueChanged({ if ($script:populating) { return }; $Cfg.notchBg = [int]$SBg.Value; $SBgV.Text = "$([int]$SBg.Value)%"; $script:dirty = $true; Apply-NotchBg })
  $RCA.Add_Checked({ if (-not $script:populating) { $Cfg.cover = 'A'; $script:dirty = $true; Apply-Layout; Update-Hover } })
  $RCB.Add_Checked({ if (-not $script:populating) { $Cfg.cover = 'B'; $script:dirty = $true; Apply-Layout; Update-Hover } })
  $RTW.Add_Checked({ if (-not $script:populating) { $Cfg.theme = 'warna'; $script:dirty = $true; Apply-Theme } })
  $RTG.Add_Checked({ if (-not $script:populating) { $Cfg.theme = 'gelap'; $script:dirty = $true; Apply-Theme } })
  $RTL.Add_Checked({ if (-not $script:populating) { $Cfg.theme = 'terang'; $script:dirty = $true; Apply-Theme } })
foreach ($rb in $RTW, $RTG, $RTL) { $rb.Add_Checked({ if (-not $script:populating) { Update-SettingsForm; Style-W2 } }) }
$SGlass.Add_ValueChanged({
  if ($script:populating) { return }
  $Cfg.glassK = [int]$SGlass.Value; $SGlassV.Text = "$([int]$SGlass.Value)%"; $script:dirty = $true
  Apply-Theme; Style-W2
})
  $CFont.Add_SelectionChanged({
    if ($script:populating) { return }
    $it = $CFont.SelectedItem
    if (-not $it -or -not $it.Tag) { return }
    $prev = @($Cfg.font, $Cfg.fontSrc)
    if ($it.Tag.src -eq 'google') {
      $SFont.Text = "Mengunduh $($it.Tag.name)..."
      $script:SetWin.Dispatcher.Invoke([action] {}, [System.Windows.Threading.DispatcherPriority]::Render)
      try { [void](Get-GFont $it.Tag.name); $SFont.Text = "$($it.Tag.name) tersimpan di folder font Mini Lirik." }
      catch { $SFont.Text = "Gagal mengunduh $($it.Tag.name). Cek koneksi internet."; Update-SettingsForm; return }
    } else { $SFont.Text = '' }
    $Cfg.font = $it.Tag.name; $Cfg.fontSrc = $it.Tag.src; $script:dirty = $true
    Apply-Font
  })
  $SSize.Add_ValueChanged({ if ($script:populating) { return }; $Cfg.size = [int]$SSize.Value; $script:dirty = $true; Apply-Font })
  $CBold.Add_Click({ $Cfg.bold = [bool]$CBold.IsChecked; $script:dirty = $true; Apply-Font })
  $CDim.Add_Click({ $Cfg.dim = [bool]$CDim.IsChecked; $script:dirty = $true; Apply-Font })
  $CNext.Add_Click({ $Cfg.upNext = [bool]$CNext.IsChecked; $script:dirty = $true; if (-not $Cfg.upNext) { Hide-Card } })
  $CTrans.Add_Click({ $Cfg.trans = [bool]$CTrans.IsChecked; $script:dirty = $true })
  $CMinTask.Add_Click({ $Cfg.minTask = [bool]$CMinTask.IsChecked; $script:dirty = $true; Update-MinTip })
$CTop.Add_Click({ $Cfg.onTop = [bool]$CTop.IsChecked; $Win.Topmost = $Cfg.onTop; $Win2.Topmost = $Cfg.onTop; $script:dirty = $true })
  $CAuto.Add_Click({ try { Set-Autostart ([bool]$CAuto.IsChecked) } catch { Log "Autostart: $_" }; $CAuto.IsChecked = Test-Path $StartLnk })
  $BReset.Add_Click({
    $Cfg.font = 'Segoe UI Variable Display'; $Cfg.fontSrc = 'system'; $Cfg.size = 16; $Cfg.bold = $true; $Cfg.dim = $true
    $script:dirty = $true; Apply-Font; Update-SettingsForm })
  $BClose.Add_Click({ param($s0, $e0) $wnd = [System.Windows.Window]::GetWindow($s0); if ($wnd) { $wnd.Close() } })
  $w.Add_Closed({ $script:SetWin = $null })
  Update-SettingsForm
  $pg = $(if ($script:setPage) { $script:setPage } else { 'T' })
  (Get-Variable -Name "Nav$pg" -Scope Script).Value.IsChecked = $true; Show-SetPage $pg
  $w.Show(); [void]$w.Activate()
}
# mode aplikasi Windows diganti saat Pengaturan terbuka: buka ulang dengan warna yang sesuai di posisi yang sama
function Watch-SetTheme {
  if (-not $script:SetWin -or (Win-Dark) -eq [bool]$script:setDark) { return }
  $l0 = $script:SetWin.Left; $t0 = $script:SetWin.Top
  $script:SetWin.Close(); Open-Settings
  if ($script:SetWin) { $script:SetWin.WindowStartupLocation = 'Manual'; $script:SetWin.Left = $l0; $script:SetWin.Top = $t0 }
}

# ---------- ikon tray ----------
$TrayBmp = New-Object System.Drawing.Bitmap 32, 32
$g = [System.Drawing.Graphics]::FromImage($TrayBmp)
$g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
$g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(200, 24, 32))), 1, 1, 30, 30)
$sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
$g.DrawString([string][char]0x266B, (New-Object System.Drawing.Font('Segoe UI Symbol', 15, [System.Drawing.FontStyle]::Bold)), [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF 0, 1, 32, 32), $sf)
$g.Dispose()
$Tray = New-Object System.Windows.Forms.NotifyIcon
$Tray.Icon = [System.Drawing.Icon]::FromHandle($TrayBmp.GetHicon())
if (Test-Path $IcoPath) { try { $Tray.Icon = New-Object System.Drawing.Icon($IcoPath, [System.Windows.Forms.SystemInformation]::SmallIconSize) } catch { Log "Ikon tray: $_" } }
$Tray.Text = 'Mini Lirik'
$TrayMenu = New-Object System.Windows.Forms.ContextMenuStrip
[void]$TrayMenu.Items.Add('Tampilkan Mini Lirik', $null, { Show-Win })
[void]$TrayMenu.Items.Add('Layar penuh', $null, { Open-Fs })
$TrayOv = New-Object System.Windows.Forms.ToolStripMenuItem 'Lirik besar di video YouTube'
$TrayOv.CheckOnClick = $true
$TrayOv.Add_Click({ Set-YtOv $TrayOv.Checked })
[void]$TrayMenu.Items.Add($TrayOv)
$TrayMenu.Add_Opening({ $TrayOv.Checked = [bool]$Cfg.ytOv })
[void]$TrayMenu.Items.Add('Sinkronkan lirik...', $null, { Open-Sync })
[void]$TrayMenu.Items.Add('Buat / perbaiki lirik...', $null, { Open-Editor })
[void]$TrayMenu.Items.Add('Buka folder Lirik saya', $null, { Open-MyDir })
[void]$TrayMenu.Items.Add('Pengaturan...', $null, { Open-Settings })
[void]$TrayMenu.Items.Add('Tutup (muncul lagi saat musik dibuka)', $null, { Close-Mini })
[void]$TrayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$TrayMenu.Items.Add('Matikan Mini Lirik sepenuhnya', $null, { Exit-App })
$Tray.ContextMenuStrip = $TrayMenu
$Tray.Add_MouseClick({ param($s, $e) if ($e.Button -eq 'Left') { Show-Win } })
$Tray.Visible = $true

function Save-Cfg {
  if ($script:ovrPos) { $Cfg.Left = $script:ovrPos.L; $Cfg.Top = $script:ovrPos.T }
  elseif ($Win.WindowState -eq 'Normal' -and $Win.IsVisible) { $Cfg.Left = $Win.Left; $Cfg.Top = $Win.Top }
  try { [IO.File]::WriteAllText($CfgFile, ($Cfg | ConvertTo-Json -Depth 4), [Text.Encoding]::UTF8) } catch {}
}
# Tutup: sembunyikan semua jendela, tetap memantau; muncul lagi saat pemutar musik dibuka ulang.
# Watch-AM mengosongkan userHidden saat pemutar ditutup lalu dibuka lagi.
function Close-Mini {
  $script:companion = $false; $script:userHidden = $true
  if (Has-Mode 'taskbar') { $script:taskSup = $true }
  Update-Visibility
  $Win.Hide(); $TaskWin.Hide(); $TaskWin2.Hide(); $NotchWin.Hide(); $OvWin.Hide(); $OvBtnWin.Hide(); $SyncWin.Hide(); Hide-Second
  Save-Cfg
  try { $Tray.ShowBalloonTip(4000, 'Mini Lirik ditutup', "Mini Lirik muncul lagi saat $(Src-Name) dibuka. Untuk mematikan sepenuhnya, klik kanan ikon ini.", 'Info') } catch {}
}
function Exit-App {
  Fade-Restore
  Save-Cfg
  $script:fsQuit = $true
  $Tray.Visible = $false; $Tray.Dispose()
  Log 'Mini Lirik berhenti'
  $App.Shutdown()
}
function Watch-AM {
  $names = @(switch ("$($Cfg.source)") { 'sp' { 'Spotify' } 'yt' { } 'aeri' { } 'auto' { 'AppleMusic', 'Spotify' } default { 'AppleMusic' } })
  $am = ($names.Count -gt 0 -and [bool](Get-Process -Name $names -ErrorAction SilentlyContinue)) -or ($script:ytLive -and ("$($Cfg.source)" -eq 'yt' -or "$($Cfg.source)" -eq 'aeri' -or "$($Cfg.source)" -eq 'auto'))
  if ($am -ne $script:amRunning) {
    $script:amRunning = $am; $script:amSeen = $am; $script:userHidden = $false; $script:taskSup = $false
    if ($script:ovrP -or $script:ovrS) { $script:ovrP = ''; $script:ovrS = ''; if ($script:ovrPos) { $o = $script:ovrPos; $script:ovrPos = $null; $Win.Left = $o.L; $Win.Top = $o.T } }
    if ($am -and (Has-Mode 'taskbar')) { Start-Gap }
    Update-Visibility
  }
}
# taskbar di monitor tempat kotak taskbar $tb berada: tersembunyi saat ada aplikasi layar penuh di monitor itu
# (atau taskbar utama sedang disembunyikan otomatis)
function Task-Sup($tb) {
  if (-not $tb) { $tb = [MiniWin]::TaskbarRect() }
  $s = [System.Windows.Forms.Screen]::FromPoint((New-Object System.Drawing.Point ([int]$tb[0] + 4), ([int]$tb[1] + 4)))
  $b = $s.Bounds
  if ($s.Primary) { $p = [MiniWin]::TaskbarRect(); if ($p[1] -ge $Scr.Height - 4) { return $true } }
  [MiniWin]::FullscreenOn($b.Left, $b.Top, $b.Right, $b.Bottom)
}
function Watch-Taskbar {
  # sembunyikan saat video/aplikasi layar penuh atau taskbar sedang tersembunyi; jaga agar tetap di atas taskbar
  if (-not (Has-Mode 'taskbar') -or -not $script:amSeen -or $script:ovOn) { return }
  $sup = $script:userHidden -or (Task-Sup $script:taskB1)
  if ($sup -ne $script:taskSup) { $script:taskSup = $sup; Update-Visibility }
  if ((Task-Mon) -eq 'b' -and $script:taskB2) {
    $sup2 = $script:userHidden -or (Task-Sup $script:taskB2)
    if ($sup2 -ne $script:taskSup2) { $script:taskSup2 = $sup2; Update-Visibility }
  }
  if ($TaskWin.IsVisible -and $script:taskHwnd -ne [IntPtr]::Zero) { [MiniWin]::KeepTop($script:taskHwnd) }
  if ($TaskWin2.IsVisible -and $script:task2Hwnd -ne [IntPtr]::Zero) { [MiniWin]::KeepTop($script:task2Hwnd) }
}

# ---------- efek: latar ambient, spektrum, sampul, lirik 1 baris (tampilan Jendela dan Minimal) ----------
$script:fxReady = $false; $script:ambCols = $null; $script:ambKey = ''; $script:fxKey = ''
$script:fxLvl = 0.0; $script:fxMax = 0.1; $script:fxMin = 1.0; $script:specFillKey = ''
$script:specN = 32; $script:specH = New-Object double[] 40; $script:fxX0 = 16.0
$script:ambAur = @(); $script:ambPulseT = $null; $script:ambAnims = @()
$script:specA = @(); $script:specB = @(); $script:specLine = $null; $script:specPoly = $null
$script:artBrush = $null; $script:artBS = $null; $script:artBT = $null; $script:vinylOn = $null
$script:oneIdx = -9; $script:oneFg = $null; $script:oneSt = $null; $script:oneFgC = $null
$TrT = [System.Windows.Media.TranslateTransform]; $ScT = [System.Windows.Media.ScaleTransform]

function New-DA([double]$from, [double]$to, [double]$sec, [bool]$rev = $true, [bool]$ease = $true, [int]$fps = 15) {
  $a = New-Object System.Windows.Media.Animation.DoubleAnimation($from, $to, [System.Windows.Duration][TimeSpan]::FromSeconds($sec))
  $a.AutoReverse = $rev; $a.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
  if ($ease) { $ez = New-Object System.Windows.Media.Animation.SineEase; $ez.EasingMode = 'EaseInOut'; $a.EasingFunction = $ez }
  # gerakan pelan tidak perlu 60 gambar per detik; ini memangkas pemakaian CPU
  [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($a, $fps)
  $a
}
function Argb([int]$al, $c) { [System.Windows.Media.Color]::FromArgb([byte]$al, $c.R, $c.G, $c.B) }
function New-Grad([string]$p0, [string]$p1, $stops) {
  $g = New-Object System.Windows.Media.LinearGradientBrush; $g.StartPoint = $p0; $g.EndPoint = $p1
  foreach ($s in $stops) { [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop $s[0], $s[1])) }
  $g
}
function New-DotBrush($col) {
  $geo = New-Object System.Windows.Media.EllipseGeometry ((New-Object System.Windows.Point 2.5, 2.5), 1.8, 1.8)
  $gd = New-Object System.Windows.Media.GeometryDrawing ((New-Object System.Windows.Media.SolidColorBrush $col), $null, $geo)
  $db = New-Object System.Windows.Media.DrawingBrush $gd
  $db.TileMode = 'Tile'; $db.Stretch = 'None'
  $db.ViewboxUnits = 'Absolute'; $db.Viewbox = New-Object System.Windows.Rect 0, 0, 5, 5
  $db.ViewportUnits = 'Absolute'; $db.Viewport = New-Object System.Windows.Rect 0, 0, 5, 5
  $db
}
function Art-Center {
  if ($script:artCtrOv) { return $script:artCtrOv }
  try {
    $el = $(if ($EdgeArt.Visibility -eq 'Visible') { $EdgeArt } else { $ArtWrap })
    return $el.TranslatePoint((New-Object System.Windows.Point ($el.ActualWidth / 2), ($el.ActualHeight / 2)), $Root)
  } catch { return New-Object System.Windows.Point 60, 60 }
}

function Init-Fx {
  $script:Amb = $Win.FindName('Amb'); $script:SpecC = $Win.FindName('SpecC')
  # pudar di bawah lirik: diukur dari tinggi jendela lirik (bukan tinggi seluruh lirik lagu),
  # supaya baris aktif tidak ikut pudar makin jauh lagunya berjalan
  $mk = New-Object System.Windows.Media.LinearGradientBrush; $mk.MappingMode = 'Absolute'
  foreach ($gs in @(@('Black', 0.0), @('Black', 0.62), @('Transparent', 1.0))) { [void]$mk.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Colors]::($gs[0])), $gs[1])) }
  $script:stripMask = $mk; $Strip.OpacityMask = $mk
  $setMask = { $hh = [Math]::Max(1.0, $Strip.ActualHeight); $script:stripMask.StartPoint = New-Object System.Windows.Point 0, 0; $script:stripMask.EndPoint = New-Object System.Windows.Point 0, $hh }
  & $setMask; $Strip.Add_SizeChanged($setMask)
  foreach ($n in 'OneBox', 'OneTB', 'OneT', 'ArtShine', 'ArtVinyl', 'EdgeShine', 'EdgeVinyl') { Set-Variable -Name $n -Value $Win.FindName($n) -Scope Script }
  # kuas warna ambient (3 warna dari sampul), dipakai bersama oleh semua gaya
  $script:ambRad = @(); $script:ambRadSt = @(); $script:ambSol = @(); $script:ambLin = @(); $script:ambLinSt = @()
  $tr0 = [System.Windows.Media.Colors]::Transparent
  for ($i = 0; $i -lt 3; $i++) {
    $rb = New-Object System.Windows.Media.RadialGradientBrush; $sts = @()
    foreach ($o in 0.0, 0.5, 1.0) { $g = New-Object System.Windows.Media.GradientStop $tr0, $o; [void]$rb.GradientStops.Add($g); $sts += $g }
    $script:ambRad += $rb; $script:ambRadSt += , $sts
    $script:ambSol += (New-Object System.Windows.Media.SolidColorBrush $tr0)
    $lb = New-Object System.Windows.Media.LinearGradientBrush; $lb.StartPoint = '0.5,1'; $lb.EndPoint = '0.5,0'; $sts = @()
    foreach ($o in 0.0, 1.0) { $g = New-Object System.Windows.Media.GradientStop $tr0, $o; [void]$lb.GradientStops.Add($g); $sts += $g }
    $script:ambLin += $lb; $script:ambLinSt += , $sts
  }
  # sampul: kilap, piringan hitam, denyut
  $script:shineT = New-Object System.Windows.Media.TranslateTransform -1.5, 0
  $sb = New-Grad '0,0' '1,1' @(@([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.36), @([System.Windows.Media.Color]::FromArgb(110, 255, 255, 255), 0.5), @([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.64))
  $sb.RelativeTransform = $script:shineT
  foreach ($pair in @(@($ArtShine, 6), @($EdgeShine, 0), @($script:W2.ArtShine2, 6), @($script:W2.EdgeShine2, 0))) {
    $pair[0].Background = $sb
    $gl = New-Object System.Windows.Controls.Border; $gl.CornerRadius = $pair[1]
    $gl.Background = New-Grad '0,0' '0,1' @(@([System.Windows.Media.Color]::FromArgb(44, 255, 255, 255), 0.0), @([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.5))
    $pair[0].Child = $gl
  }
  $script:artWS = New-Object System.Windows.Media.ScaleTransform; $script:artWT = New-Object System.Windows.Media.TranslateTransform
  $wg = New-Object System.Windows.Media.TransformGroup; [void]$wg.Children.Add($script:artWS); [void]$wg.Children.Add($script:artWT)
  $ArtWrap.RenderTransformOrigin = '0.5,0.5'; $ArtWrap.RenderTransform = $wg
  $script:W2.ArtWrap2.RenderTransformOrigin = '0.5,0.5'; $script:W2.ArtWrap2.RenderTransform = $wg
  $script:vinylRot = New-Object System.Windows.Media.RotateTransform
  $script:vinylLbl = @()
  foreach ($pair in @(@($ArtVinyl, 6), @($EdgeVinyl, 0), @($script:W2.ArtVinyl2, 6), @($script:W2.EdgeVinyl2, 0))) { Build-Vinyl $pair[0] $pair[1] }
  $va = New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 360.0, [System.Windows.Duration][TimeSpan]::FromSeconds(4.5))
  $va.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever; [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($va, 20)
  $script:vinylClock = $va.CreateClock()
  $script:vinylRot.ApplyAnimationClock([System.Windows.Media.RotateTransform]::AngleProperty, $script:vinylClock)
  try { $script:vinylClock.Controller.Pause() } catch {}
  $script:fxReady = $true
  if ($script:ambCols) { Set-AmbColors $script:ambCols }
  else { $h = $script:hue; Set-AmbColors @((HslToRgb $h[0] 75 52), (HslToRgb ($h[0] + 40) 75 48), (HslToRgb ($h[0] - 40) 70 42)) }
  Apply-Fx
  Apply-CoverFx
  Apply-One
}
function Build-Vinyl($host0, [double]$corner) {
  $bg = New-Object System.Windows.Controls.Border; $bg.CornerRadius = $corner; $bg.Background = Brush '#F214141A'
  [void]$host0.Children.Add($bg)
  $vb = New-Object System.Windows.Controls.Viewbox; $vb.Margin = '4'
  $box = New-Object System.Windows.Controls.Grid; $box.Width = 100; $box.Height = 100
  $disc = New-Object System.Windows.Controls.Grid; $disc.RenderTransformOrigin = '0.5,0.5'; $disc.RenderTransform = $script:vinylRot
  $bc = New-Object System.Windows.Media.BitmapCache; $bc.RenderAtScale = 2; $disc.CacheMode = $bc
  $e = New-Object System.Windows.Shapes.Ellipse; $e.Fill = Brush '#FF0C0C0E'; [void]$disc.Children.Add($e)
  foreach ($r in 94, 87, 80, 73, 66, 59, 52, 46) {
    $e = New-Object System.Windows.Shapes.Ellipse; $e.Width = $r; $e.Height = $r; $e.Stroke = Brush '#16FFFFFF'; $e.StrokeThickness = 0.6
    [void]$disc.Children.Add($e)
  }
  $lbl = New-Object System.Windows.Shapes.Ellipse; $lbl.Width = 40; $lbl.Height = 40; $lbl.Fill = Brush '#FF3A3A40'
  [void]$disc.Children.Add($lbl); $script:vinylLbl += $lbl
  $e = New-Object System.Windows.Shapes.Ellipse; $e.Width = 4; $e.Height = 4; $e.Fill = Brush '#FF14141A'; [void]$disc.Children.Add($e)
  [void]$box.Children.Add($disc)
  # kilau diam di atas piringan (tidak ikut berputar)
  $sh = New-Object System.Windows.Shapes.Ellipse
  $sh.Fill = New-Grad '0,0' '1,1' @(@([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.25), @([System.Windows.Media.Color]::FromArgb(34, 255, 255, 255), 0.42), @([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.55), @([System.Windows.Media.Color]::FromArgb(22, 255, 255, 255), 0.72), @([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.85))
  [void]$box.Children.Add($sh)
  $vb.Child = $box; [void]$host0.Children.Add($vb)
}
function Anim-Color($target, $dp, $col, $d) {
  $target.BeginAnimation($dp, (New-Object System.Windows.Media.Animation.ColorAnimation($col, $d)))
}
function Set-AmbColors($cols) {
  $script:ambCols = $cols
  if (-not $script:fxReady) { return }
  $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(1400)
  $gsp = [System.Windows.Media.GradientStop]::ColorProperty; $scp = [System.Windows.Media.SolidColorBrush]::ColorProperty
  for ($i = 0; $i -lt 3; $i++) {
    $c = $cols[$i % $cols.Count]; $al = 255, 120, 0
    for ($j = 0; $j -lt 3; $j++) { Anim-Color $script:ambRadSt[$i][$j] $gsp (Argb $al[$j] $c) $d }
    Anim-Color $script:ambSol[$i] $scp (Argb 255 $c) $d
    Anim-Color $script:ambLinSt[$i][0] $gsp (Argb 235 $c) $d
    Anim-Color $script:ambLinSt[$i][1] $gsp (Argb 0 $c) $d
  }
}

# ----- latar ambient -----
function Start-Anim($el, $dp, $a) { $el.BeginAnimation($dp, $a); $script:ambAnims += , @($el, $dp) }
function Clear-Amb {
  foreach ($p in $script:ambAnims) { try { $p[0].BeginAnimation($p[1], $null) } catch {} }
  $script:ambAnims = @(); $script:ambAur = @(); $script:ambPulseT = $null
  if ($script:Amb) { $script:Amb.Children.Clear() }
}
function Build-Amb([string]$sty, [double]$rw, [double]$rh) {
  Clear-Amb
  $cv = [System.Windows.Controls.Canvas]
  $ac = Art-Center
  switch ($sty) {
    'gelombang' {
      $lam = $rw / 2; $amp = [Math]::Max(6.0, $rh * 0.09)
      for ($i = 0; $i -lt 3; $i++) {
        $y0 = $rh * (0.36 + $i * 0.2)
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.Append('M0,' + [int]$rh + ' ')
        for ($x = 0; $x -le 2 * $rw + 8; $x += 8) { $y = $y0 + $amp * [Math]::Sin(2 * [Math]::PI * $x / $lam + $i * 2); [void]$sb.Append('L' + [int]$x + ',' + [int]$y + ' ') }
        [void]$sb.Append('L' + [int](2 * $rw + 8) + ',' + [int]$rh + ' Z')
        $p = New-Object System.Windows.Shapes.Path; $p.Data = [System.Windows.Media.Geometry]::Parse($sb.ToString())
        $p.Fill = $script:ambSol[$i]; $p.Opacity = 0.42
        $tr = New-Object System.Windows.Media.TranslateTransform; $p.RenderTransform = $tr
        [void]$script:Amb.Children.Add($p)
        $from = 0.0; $to = -$rw; if ($i % 2) { $from = -$rw; $to = 0.0 }
        Start-Anim $tr ($TrT::XProperty) (New-DA $from $to (11 + $i * 4) $false $false)
      }
    }
    'bokeh' {
      $rnd = New-Object System.Random 7; $k = [Math]::Max(0.8, $rh / 150)
      for ($i = 0; $i -lt 12; $i++) {
        $r = (9 + $rnd.NextDouble() * 22) * $k
        $el = New-Object System.Windows.Shapes.Ellipse; $el.Width = 2 * $r; $el.Height = 2 * $r
        $el.Fill = $script:ambRad[$i % 3]; $el.Opacity = 0.5 + 0.45 * $rnd.NextDouble()
        $x = $rnd.NextDouble() * $rw - $r
        $cv::SetLeft($el, $x); $cv::SetTop($el, $rh)
        [void]$script:Amb.Children.Add($el)
        $dur = 10 + $rnd.NextDouble() * 10
        $a = New-DA ($rh + 2) (-2 * $r) $dur $false $false; $a.BeginTime = [TimeSpan]::FromSeconds(-$rnd.NextDouble() * $dur)
        Start-Anim $el ($cv::TopProperty) $a
        Start-Anim $el ($cv::LeftProperty) (New-DA ($x - 10 * $k) ($x + 10 * $k) (3 + $rnd.NextDouble() * 3))
      }
    }
    'denyut' {
      $d = [Math]::Max($rw, $rh) * 1.25
      $el = New-Object System.Windows.Shapes.Ellipse; $el.Width = $d; $el.Height = $d; $el.Fill = $script:ambRad[0]
      $cv::SetLeft($el, $ac.X - $d / 2); $cv::SetTop($el, $ac.Y - $d / 2)
      $sc = New-Object System.Windows.Media.ScaleTransform; $sc.CenterX = $d / 2; $sc.CenterY = $d / 2; $el.RenderTransform = $sc
      [void]$script:Amb.Children.Add($el); $script:ambPulseT = $sc
    }
    'sorot' {
      $len = [Math]::Max($rw, $rh) * 1.7; $half = $len * 0.2
      for ($i = 0; $i -lt 4; $i++) {
        $pg = New-Object System.Windows.Shapes.Polygon
        $pc = New-Object System.Windows.Media.PointCollection
        $pc.Add((New-Object System.Windows.Point -3, 0)); $pc.Add((New-Object System.Windows.Point (-$half), (-$len)))
        $pc.Add((New-Object System.Windows.Point $half, (-$len))); $pc.Add((New-Object System.Windows.Point 3, 0))
        $pg.Points = $pc; $pg.Fill = $script:ambLin[$i % 3]; $pg.Opacity = 0.5
        $cv::SetLeft($pg, $ac.X); $cv::SetTop($pg, $rh + 12)
        $rt = New-Object System.Windows.Media.RotateTransform; $pg.RenderTransform = $rt
        [void]$script:Amb.Children.Add($pg)
        $a = New-DA -48 48 (6.5 + $i * 1.6); $a.BeginTime = [TimeSpan]::FromSeconds(-$i * 2.3)
        Start-Anim $rt ([System.Windows.Media.RotateTransform]::AngleProperty) $a
      }
    }
    default {
      $d = [Math]::Max($rw, $rh) * 1.15
      for ($i = 0; $i -lt 3; $i++) {
        $el = New-Object System.Windows.Shapes.Ellipse; $el.Width = $d; $el.Height = $d; $el.Fill = $script:ambRad[$i]
        [void]$script:Amb.Children.Add($el); $script:ambAur += $el
      }
    }
  }
}

# ----- spektrum -----
function Build-Spec([string]$sty, [double]$rw, [double]$rh, [double]$x0, [bool]$behind) {
  $script:SpecC.Children.Clear(); $script:specFillKey = ''
  $script:specA = @(); $script:specB = @(); $script:specLine = $null; $script:specPoly = $null
  $N = $(if ($sty -eq 'titik') { 24 } else { 32 }); $script:specN = $N
  $bw = ($rw - 14 - $x0) / $N; $script:specBw = $bw
  $script:specMaxH = $(if ($behind) { [Math]::Round($rh * 0.3) } else { 16.0 })
  $mn = $(if ($null -ne $script:specMinOv) { $script:specMinOv } else { (Float-Mode) -eq 'minimal' })
  $script:specBase = $rh - $(if ($mn) { 5 } else { 3 })
  if ($script:specBaseY -gt 20) { $script:specBase = $script:specBaseY; $script:specMaxH = [Math]::Round([Math]::Min($rh * 0.3, $script:specBaseY * 0.55)) }
  $cv = [System.Windows.Controls.Canvas]
  switch ($sty) {
    'garis' {
      $script:specPoly = New-Object System.Windows.Shapes.Polygon
      $script:specLine = New-Object System.Windows.Shapes.Polyline; $script:specLine.StrokeThickness = 2; $script:specLine.StrokeLineJoin = 'Round'
      [void]$script:SpecC.Children.Add($script:specPoly); [void]$script:SpecC.Children.Add($script:specLine)
    }
    'titik' {
      $full = [Math]::Max(5, [Math]::Floor($script:specMaxH / 5) * 5); $dim = New-DotBrush ([System.Windows.Media.Color]::FromArgb(30, 255, 255, 255))
      for ($i = 0; $i -lt $N; $i++) {
        $lx = $x0 + $i * $bw + ($bw - 5) / 2
        $bgR = New-Object System.Windows.Shapes.Rectangle; $bgR.Width = 5; $bgR.Height = $full; $bgR.Fill = $dim
        $cv::SetLeft($bgR, $lx); $cv::SetTop($bgR, $script:specBase - $full); [void]$script:SpecC.Children.Add($bgR); $script:specB += $bgR
        $rc = New-Object System.Windows.Shapes.Rectangle; $rc.Width = 5; $rc.Height = 5
        $cv::SetLeft($rc, $lx); [void]$script:SpecC.Children.Add($rc); $script:specA += $rc
      }
    }
    default {
      for ($i = 0; $i -lt $N; $i++) {
        $rc = New-Object System.Windows.Shapes.Rectangle; $rc.RadiusX = 1.5; $rc.RadiusY = 1.5; $rc.Width = [Math]::Max(1.5, $bw - 2); $rc.Height = 2
        $cv::SetLeft($rc, $x0 + $i * $bw); [void]$script:SpecC.Children.Add($rc); $script:specA += $rc
        if ($sty -eq 'cermin') {
          $rf = New-Object System.Windows.Shapes.Rectangle; $rf.RadiusX = 1.5; $rf.RadiusY = 1.5; $rf.Width = $rc.Width; $rf.Height = 1
          $cv::SetLeft($rf, $x0 + $i * $bw); [void]$script:SpecC.Children.Add($rf); $script:specB += $rf
        }
      }
    }
  }
}
function Set-SpecFill([string]$sty, [bool]$behind) {
  $c = $(if ($script:accent) { $script:accent.Color } else { [System.Windows.Media.Color]::FromRgb(250, 45, 72) })
  $k = "$c|$sty|$behind"
  if ($k -eq $script:specFillKey) { return }
  $script:specFillKey = $k
  $main = $(if ($behind) { New-Grad '0,0' '0,1' @(@((Argb 0 $c), 0.0), @((Argb 150 $c), 1.0)) } else { New-Object System.Windows.Media.SolidColorBrush $c })
  switch ($sty) {
    'garis' {
      $script:specLine.Stroke = New-Object System.Windows.Media.SolidColorBrush (Argb $(if ($behind) { 170 } else { 240 }) $c)
      $script:specPoly.Fill = $(if ($behind) { New-Grad '0,0' '0,1' @(@((Argb 0 $c), 0.0), @((Argb 60 $c), 1.0)) } else { New-Object System.Windows.Media.SolidColorBrush (Argb 70 $c) })
    }
    'titik' { $db = New-DotBrush (Argb 235 $c); foreach ($rc in $script:specA) { $rc.Fill = $db } }
    default {
      foreach ($rc in $script:specA) { $rc.Fill = $main }
      $rb = New-Object System.Windows.Media.SolidColorBrush (Argb $(if ($behind) { 50 } else { 80 }) $c)
      foreach ($rc in $script:specB) { $rc.Fill = $rb }
    }
  }
}

# ----- sampul -----
function Stop-DA($obj, $dp, [double]$val) { $obj.BeginAnimation($dp, $null); $obj.SetValue($dp, $val) }
function Apply-ArtBrushFx {
  if (-not $script:fxReady) { return }
  $b = $script:artBrush
  $lf = $(if ($b) { $x = New-Object System.Windows.Media.ImageBrush $b.ImageSource; $x.Stretch = 'UniformToFill'; $x } else { Brush '#FF3A3A40' })
  foreach ($e in $script:vinylLbl) { $e.Fill = $lf }
  if (-not $b) { $script:artBS = $null; return }
  $sc = New-Object System.Windows.Media.ScaleTransform; $sc.CenterX = 0.5; $sc.CenterY = 0.5
  $tr = New-Object System.Windows.Media.TranslateTransform
  $g = New-Object System.Windows.Media.TransformGroup; [void]$g.Children.Add($sc); [void]$g.Children.Add($tr)
  $b.RelativeTransform = $g; $script:artBS = $sc; $script:artBT = $tr
  switch ("$($Cfg.coverFx)") {
    'melayang' {
      $sc.ScaleX = 1.06; $sc.ScaleY = 1.06
      $tr.BeginAnimation(($TrT::YProperty), (New-DA -0.015 0.015 3.6)); $tr.BeginAnimation(($TrT::XProperty), (New-DA -0.01 0.01 5.1))
    }
    'zoom' {
      $sc.BeginAnimation(($ScT::ScaleXProperty), (New-DA 1.06 1.22 16)); $sc.BeginAnimation(($ScT::ScaleYProperty), (New-DA 1.06 1.22 16))
      $tr.BeginAnimation(($TrT::XProperty), (New-DA -0.04 0.04 11)); $tr.BeginAnimation(($TrT::YProperty), (New-DA -0.03 0.03 13))
    }
  }
}
function Apply-CoverFx {
  if (-not $script:fxReady) { return }
  $cf = "$($Cfg.coverFx)"
  Stop-DA $script:artWS ($ScT::ScaleXProperty) 1.0; Stop-DA $script:artWS ($ScT::ScaleYProperty) 1.0
  Stop-DA $script:artWT ($TrT::YProperty) 0.0; Stop-DA $script:shineT ($TrT::XProperty) -1.5
  foreach ($e in $ArtShine, $EdgeShine, $script:W2.ArtShine2, $script:W2.EdgeShine2) { Show-If $e ($cf -eq 'kilap') }
  foreach ($e in $ArtVinyl, $EdgeVinyl, $script:W2.ArtVinyl2, $script:W2.EdgeVinyl2) { Show-If $e ($cf -eq 'vinyl') }
  if ($cf -eq 'kilap') {
    $ka = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $ka.Duration = [System.Windows.Duration][TimeSpan]::FromSeconds(5.0); $ka.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever; [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($ka, 30)
    foreach ($kf in @(@(-1.5, 0.0), @(-1.5, 3.4), @(1.5, 5.0))) {
      [void]$ka.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame($kf[0], [System.Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromSeconds($kf[1])))))
    }
    $script:shineT.BeginAnimation(($TrT::XProperty), $ka)
  }
  if ($cf -eq 'melayang') { $script:artWT.BeginAnimation(($TrT::YProperty), (New-DA -3 3 3.2 $true $true 20)) }
  $script:vinylOn = $null
  if ($cf -ne 'vinyl') { try { $script:vinylClock.Controller.Pause() } catch {} }
  Apply-ArtBrushFx
}

# ----- lirik 1 baris -----
function Apply-One {
  if (-not $script:OneBox) { return }
  $on = [bool]$Cfg.oneLine -and $null -ne $script:lyr
  Show-If $script:OneBox $on
  $Strip.Visibility = $(if ($on) { 'Hidden' } else { 'Visible' })
  $script:oneIdx = -9; $script:oneFg = $null
  $script:OneTB.ClearValue([System.Windows.Controls.TextBlock]::ForegroundProperty)
  if ($on) {
    $script:OneTB.FontSize = $script:fs * 1.05; $script:OneTB.FontFamily = $script:lyrFamily; $script:OneTB.FontWeight = $script:lyrWeight
    Set-One
  }
}
function Set-One {
  $i = $script:li
  $txt = $(if ($i -lt 0) { $Dots } else { Line-Text $i })
  if ($i -eq $script:oneIdx -and $script:OneTB.Text -eq $txt) { return }
  $script:oneIdx = $i
  $tb = $script:OneTB; $tb.Text = $txt
  $op = [System.Windows.UIElement]::OpacityProperty
  $ez = New-Object System.Windows.Media.Animation.CubicEase; $ez.EasingMode = 'EaseOut'
  switch ("$($Cfg.oneStyle)") {
    'pudar' {
      Stop-DA $script:OneT ($TrT::YProperty) 0.0
      $tb.BeginAnimation($op, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(450))))
    }
    'karaoke' {
      Stop-DA $script:OneT ($TrT::YProperty) 0.0
      $tb.BeginAnimation($op, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.3, 1.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(160))))
    }
    default {
      $a = New-Object System.Windows.Media.Animation.DoubleAnimation(($script:fs * 0.8), 0.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(380)); $a.EasingFunction = $ez
      $script:OneT.BeginAnimation(($TrT::YProperty), $a)
      $tb.BeginAnimation($op, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(300))))
    }
  }
}
function Update-One {
  if (-not $script:OneBox -or $script:OneBox.Visibility -ne 'Visible' -or "$($Cfg.oneStyle)" -ne 'karaoke' -or -not $script:lyr) {
    if ($script:oneFg) { $script:OneTB.ClearValue([System.Windows.Controls.TextBlock]::ForegroundProperty); $script:oneFg = $null }
    return
  }
  $p = Line-Prog
  $c = $null; try { $c = $TMini.Foreground.Color } catch {}
  if ($null -eq $c) { $c = [System.Windows.Media.Colors]::White }
  if (-not $script:oneFg -or $script:oneFgC -ne $c) {
    $g = New-Grad '0,0.5' '1,0.5' @(@($c, 0.0), @($c, $p), @((Argb 105 $c), $p), @((Argb 105 $c), 1.0))
    $script:oneFg = $g; $script:oneSt = $g.GradientStops; $script:oneFgC = $c; $script:OneTB.Foreground = $g
  }
  $script:oneSt[1].Offset = $p; $script:oneSt[2].Offset = $p
}

# ----- terapkan & perbarui -----
function Apply-Fx {
  if (-not $script:fxReady) { return }
  $a = [int]$Cfg.ambient; $light = "$($Cfg.theme)" -eq 'terang'
  Show-If $script:Amb ($a -gt 0)
  $script:Amb.Opacity = $(if ($a -ge 2) { if ($light) { 0.6 } else { 0.9 } } else { if ($light) { 0.35 } else { 0.55 } })
  if ($a -le 0) { Clear-Amb }
  $sp = "$($Cfg.spec)"; $on = ($sp -eq 'bottom' -or $sp -eq 'behind')
  Show-If $script:SpecC $on
  if (-not $on) { $script:SpecC.Children.Clear() }
  $script:SpecC.Opacity = $(if ($sp -eq 'behind') { 0.7 } else { 0.85 })
  $script:ambKey = ''; $script:fxKey = ''; $script:specFillKey = ''
  if ($script:s2) { $script:s2.ambKey = ''; $script:s2.fxKey = ''; $script:s2.specFillKey = '' }
}
function Update-Fx {
  if (-not $script:fxReady -or -not $Win.IsVisible -or $script:fsOn -or -not (Float-Mode)) { return }
  $rw = $Root.ActualWidth; $rh = $Root.ActualHeight
  if ($rw -lt 10) { return }
  $tt = $SW.ElapsedMilliseconds / 1000.0
  $ambOn = [int]$Cfg.ambient -gt 0; $ambS = "$($Cfg.ambStyle)"; $cf = "$($Cfg.coverFx)"
  $sp = "$($Cfg.spec)"; $specOn = ($sp -eq 'bottom' -or $sp -eq 'behind'); $behind = $sp -eq 'behind'
  if ($ambOn -and ($script:n % 5 -eq 0 -or -not $script:ambKey)) {
    $k = "$ambS|$rw|$rh|$(Float-Mode)|$($Cfg.cover)"
    if ($k -ne $script:ambKey) { $script:ambKey = $k; try { Build-Amb $ambS $rw $rh } catch { Log "Ambient: $_" } }
  }
  # aurora bergerak sangat pelan: cukup diperbarui tiap 3 tick supaya hemat CPU
  if ($ambOn -and $script:ambAur.Count -eq 3 -and $script:n % 3 -eq 0) {
    $d = $script:ambAur[0].Width
    for ($i = 0; $i -lt 3; $i++) {
      [System.Windows.Controls.Canvas]::SetLeft($script:ambAur[$i], $rw * (0.3 + 0.4 * [Math]::Sin($tt * 0.23 + $i * 2.1)) - $d / 2)
      [System.Windows.Controls.Canvas]::SetTop($script:ambAur[$i], $rh * (0.5 + 0.55 * [Math]::Cos($tt * 0.19 + $i * 1.7)) - $d / 2)
    }
  }
  if ($cf -eq 'vinyl' -and $script:vinylOn -ne $script:playing) {
    $script:vinylOn = $script:playing
    try { if ($script:playing) { $script:vinylClock.Controller.Resume() } else { $script:vinylClock.Controller.Pause() } } catch {}
  }
  $needL = $specOn -or $cf -eq 'denyut' -or ($ambOn -and $ambS -eq 'denyut')
  if (-not $needL) { return }
  # level suara pemutar, rentangnya menyesuaikan diri seperti spektrum notch
  $pk = 0.0
  if ($script:playing) {
    $pk = -1.0; try { $pk = [double][AmVol]::Peak() } catch {}
    if ($pk -lt 0) { $pk = 0.35 + 0.25 * [Math]::Abs([Math]::Sin($tt * 3.0)) }
  }
  $lv = 0.0
  if ($pk -gt 0) {
    $script:fxMax = [Math]::Max($pk, $script:fxMax * 0.995)
    $script:fxMin = [Math]::Min($pk, $script:fxMin + 0.004)
    $lv = 0.25 + 0.75 * (($pk - $script:fxMin) / [Math]::Max(0.08, $script:fxMax - $script:fxMin))
  }
  $script:fxLvl = [Math]::Max($lv, $script:fxLvl * 0.82)
  $lvl = $script:fxLvl
  if ($ambOn -and $script:ambPulseT) { $s = 0.78 + 0.4 * $lvl; $script:ambPulseT.ScaleX = $s; $script:ambPulseT.ScaleY = $s }
  if ($cf -eq 'denyut') {
    $s = 1 + 0.05 * [Math]::Min(1.0, $lvl)
    if ($EdgeArt.Visibility -eq 'Visible') { if ($script:artBS) { $script:artBS.ScaleX = $s + 0.02; $script:artBS.ScaleY = $s + 0.02 } }
    else { $script:artWS.ScaleX = $s; $script:artWS.ScaleY = $s }
  }
  if (-not $specOn) { return }
  # tata letak: di bawah kolom lirik (Minimal) atau selebar jendela (Jendela)
  if ($script:n % 25 -eq 0 -or -not $script:fxKey) {
    try {
      $pt = $LyrPanel.TranslatePoint((New-Object System.Windows.Point 0, 0), $Root)
      $jw = (Float-Mode) -ne 'minimal'
      $script:fxX0 = $(if (-not $jw -or $behind) { [Math]::Max(10.0, $pt.X) } else { 16.0 })
      $script:specBaseY = $(if ($jw -and $behind) { [Math]::Round($pt.Y + $LyrPanel.ActualHeight) } else { 0.0 })
    } catch {}
  }
  $sty = "$($Cfg.specStyle)"; if (@('batang', 'cermin', 'garis', 'titik') -notcontains $sty) { $sty = 'batang' }
  $x0 = $script:fxX0
  $key = "$sty|$rw|$rh|$x0|$sp|$(Float-Mode)|$($script:specBaseY)"
  if ($key -ne $script:fxKey) { $script:fxKey = $key; Build-Spec $sty $rw $rh $x0 $behind }
  Set-SpecFill $sty $behind
  Draw-Spec $sty $lvl $tt
}
function Draw-Spec([string]$sty, [double]$lvl, [double]$tt) {
  $x0 = $script:fxX0
  $N = $script:specN; $bw = $script:specBw; $maxH = $script:specMaxH; $base = $script:specBase
  $cv = [System.Windows.Controls.Canvas]
  $pts = $null; if ($sty -eq 'garis') { $pts = New-Object System.Windows.Media.PointCollection }
  for ($i = 0; $i -lt $N; $i++) {
    $v = $lvl * (0.35 + 0.65 * [Math]::Abs([Math]::Sin($tt * (1.9 + $i * 0.13) + $i * 0.9))) * (1 - $i / $N * 0.35)
    $hv = [Math]::Max($v, $script:specH[$i] * 0.82); $script:specH[$i] = $hv
    $hh = 2 + $maxH * [Math]::Min(1.0, $hv)
    switch ($sty) {
      'garis' { $pts.Add((New-Object System.Windows.Point ($x0 + ($i + 0.5) * $bw), ($base - $hh))) }
      'titik' { $nd = [Math]::Max(1, [Math]::Min([Math]::Floor($maxH / 5), [Math]::Round($hh / 5))); $rc = $script:specA[$i]; $rc.Height = $nd * 5; $cv::SetTop($rc, $base - $nd * 5) }
      'cermin' {
        $mid = $base - $maxH * 0.38; $up = $hh * 0.62; $dn = [Math]::Max(1, $hh * 0.38)
        $rc = $script:specA[$i]; $rc.Height = $up; $cv::SetTop($rc, $mid - $up)
        $rf = $script:specB[$i]; $rf.Height = $dn; $cv::SetTop($rf, $mid + 1)
      }
      default { $rc = $script:specA[$i]; $rc.Height = $hh; $cv::SetTop($rc, $base - $hh) }
    }
  }
  if ($sty -eq 'garis') {
    $script:specLine.Points = $pts
    $pp = New-Object System.Windows.Media.PointCollection
    $pp.Add((New-Object System.Windows.Point ($x0 + 0.5 * $bw), ($base + 3))); foreach ($q in $pts) { $pp.Add($q) }; $pp.Add((New-Object System.Windows.Point ($x0 + ($N - 0.5) * $bw), ($base + 3)))
    $script:specPoly.Points = $pp
  }
}
# ----- efek di jendela monitor kedua -----
# memakai fungsi yang sama dengan jendela utama; keadaan efek kedua jendela ditukar sebentar saat menggambar
$script:specMinOv = $null; $script:artCtrOv = $null; $script:s2 = $null; $script:specBaseY = 0.0
$FxKeys = @('Amb', 'SpecC', 'ambAur', 'ambPulseT', 'ambAnims', 'ambKey', 'specA', 'specB', 'specLine', 'specPoly', 'specN', 'specBw', 'specMaxH', 'specBase', 'specFillKey', 'specH', 'fxKey', 'fxX0', 'specMinOv', 'specBaseY')
function Swap-Fx {
  foreach ($k in $FxKeys) {
    $v = Get-Variable -Scope Script -Name $k -ValueOnly
    Set-Variable -Scope Script -Name $k -Value $script:s2[$k]
    $script:s2[$k] = $v
  }
}
function W2-ArtCenter {
  $W = $script:W2
  try {
    $el = $(if ($W.Edge2.Visibility -eq 'Visible') { $W.Edge2 } else { $W.ArtWrap2 })
    return $el.TranslatePoint((New-Object System.Windows.Point ($el.ActualWidth / 2), ($el.ActualHeight / 2)), $W.Root2)
  } catch { return New-Object System.Windows.Point 60, 60 }
}
function Update-Fx2 {
  if (-not $script:fxReady -or -not $Win2.IsVisible -or $script:fsOn) { return }
  $W = $script:W2
  if (-not $script:s2) {
    $script:s2 = @{ Amb = $W.Amb2; SpecC = $W.SpecC2; ambAur = @(); ambPulseT = $null; ambAnims = @(); ambKey = ''; specA = @(); specB = @(); specLine = $null; specPoly = $null
      specN = 32; specBw = 1.0; specMaxH = 16.0; specBase = 0.0; specFillKey = ''; specH = (New-Object double[] 40); fxKey = ''; fxX0 = 16.0; specMinOv = $false; specBaseY = 0.0 }
  }
  $rw = $W.Root2.ActualWidth; $rh = $W.Root2.ActualHeight
  if ($rw -lt 10) { return }
  $tt = $SW.ElapsedMilliseconds / 1000.0
  $ambOn = [int]$Cfg.ambient -gt 0; $ambS = "$($Cfg.ambStyle)"
  $sp = "$($Cfg.spec)"; $specOn = ($sp -eq 'bottom' -or $sp -eq 'behind'); $behind = $sp -eq 'behind'
  $W.Amb2.Visibility = $script:Amb.Visibility; $W.Amb2.Opacity = $script:Amb.Opacity
  $W.SpecC2.Visibility = $script:SpecC.Visibility; $W.SpecC2.Opacity = $script:SpecC.Opacity
  $lvl = $script:fxLvl; $min = W2-Min; $ctr = W2-ArtCenter
  Swap-Fx
  try {
    $script:specMinOv = $min; $script:artCtrOv = $ctr
    if (-not $ambOn) { if ($script:Amb.Children.Count) { Clear-Amb; $script:ambKey = '' } }
    elseif ($script:n % 5 -eq 0 -or -not $script:ambKey) {
      $k = "$ambS|$rw|$rh|$min|$($Cfg.cover)"
      if ($k -ne $script:ambKey) { $script:ambKey = $k; Build-Amb $ambS $rw $rh }
    }
    if ($ambOn -and $script:ambAur.Count -eq 3 -and $script:n % 3 -eq 0) {
      $d = $script:ambAur[0].Width
      for ($i = 0; $i -lt 3; $i++) {
        [System.Windows.Controls.Canvas]::SetLeft($script:ambAur[$i], $rw * (0.3 + 0.4 * [Math]::Sin($tt * 0.23 + $i * 2.1)) - $d / 2)
        [System.Windows.Controls.Canvas]::SetTop($script:ambAur[$i], $rh * (0.5 + 0.55 * [Math]::Cos($tt * 0.19 + $i * 1.7)) - $d / 2)
      }
    }
    if ($ambOn -and $script:ambPulseT) { $s = 0.78 + 0.4 * $lvl; $script:ambPulseT.ScaleX = $s; $script:ambPulseT.ScaleY = $s }
    if ($specOn) {
      if ($script:n % 25 -eq 0 -or -not $script:fxKey) {
        try { $pt = $W.LyrPanel2.TranslatePoint((New-Object System.Windows.Point 0, 0), $W.Root2); $script:fxX0 = $(if ($min -or $behind) { [Math]::Max(10.0, $pt.X) } else { 16.0 }); $script:specBaseY = $(if (-not $min -and $behind) { [Math]::Round($pt.Y + $W.LyrPanel2.ActualHeight) } else { 0.0 }) } catch {}
      }
      $sty = "$($Cfg.specStyle)"; if (@('batang', 'cermin', 'garis', 'titik') -notcontains $sty) { $sty = 'batang' }
      $x0 = $script:fxX0
      $key = "$sty|$rw|$rh|$x0|$sp|$min|$($script:specBaseY)"
      if ($key -ne $script:fxKey) { $script:fxKey = $key; Build-Spec $sty $rw $rh $x0 $behind }
      Set-SpecFill $sty $behind
      Draw-Spec $sty $lvl $tt
    } elseif ($script:SpecC.Children.Count) { $script:SpecC.Children.Clear(); $script:fxKey = '' }
  } catch { Log "Efek monitor kedua: $_" }
  finally { $script:specMinOv = $null; $script:artCtrOv = $null; Swap-Fx }
}
# ---------- pembaruan dari folder Google Drive ----------
# Satu folder bersama (link di $UpdUrlDefault): file MiniLirik-update*.mlu (aplikasi, wajib bertanda tangan)
# dan subfolder "Lirik saya" (lirik .lrc/.txt + sampul, tanpa tanda tangan karena hanya data).
$UpdTmp  = Join-Path $CacheDir 'pembaruan'
$UpdRec  = Join-Path $CacheDir 'lirik-drive.json'
$UpdOk   = Join-Path $AppDir 'update-belum-dikonfirmasi.txt'
$UpdBak  = Join-Path $AppDir 'mini-lirik.ps1.sebelum-update'
$UpdWait = Join-Path $AppDir 'update-siap.mlu'      # edisi umum: sudah diunduh, dipasang saat dibuka berikutnya
$UpdFail = Join-Path $AppDir 'update-gagal.txt'     # versi yang gagal berjalan, tidak dipasang otomatis lagi
$script:updJob = $null; $script:updManual = $false; $script:updMsg = ''
# pekerja latar: membaca daftar folder publik lalu mengunduh file update dan lirik ke $out
$UpdWorker = {
  param($fid, $out, $git)
  # git = alamat file update di GitHub (edisi umum); kosong = file update dicari di folder Drive
  $r = @{ err = ''; git = ''; mlu = @(); lirik = @(); gagal = 0 }
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    function New-Wc { $w = New-Object System.Net.WebClient; $w.Encoding = [Text.Encoding]::UTF8; $w.Headers.Add('User-Agent', 'Mozilla/5.0 MiniLirik'); $w }
    function Get-List([string]$id) {
      $w = New-Wc; $h = $w.DownloadString("https://drive.google.com/embeddedfolderview?id=$id"); $w.Dispose()
      foreach ($m in [regex]::Matches($h, '<div class="flip-entry" id="entry-([\w-]+)".*?<a href="([^"]+)".*?<div class="flip-entry-title">(.*?)</div>', 'Singleline')) {
        [pscustomobject]@{ id = $m.Groups[1].Value; nama = [System.Net.WebUtility]::HtmlDecode($m.Groups[3].Value).Trim(); folder = $m.Groups[2].Value -match '/folders/' }
      }
    }
    function Get-File([string]$id, [int]$max) {
      $w = New-Wc; $b = $w.DownloadData("https://drive.google.com/uc?export=download&id=$id"); $w.Dispose()
      if ($b.Length -gt $max) { return $null }
      $head = [Text.Encoding]::ASCII.GetString($b, 0, [Math]::Min(200, $b.Length)).TrimStart()
      if ($head -match '^(<!DOCTYPE html|<html)') { return $null }
      , $b
    }
    if (Test-Path $out) { Remove-Item $out -Recurse -Force }
    $ld = Join-Path $out 'lirik'; [void](New-Item -ItemType Directory -Force -Path $ld)
    if ($git) {
      try {
        $w = New-Wc; $b = $w.DownloadData($git); $w.Dispose()
        if ($b.Length -gt 30MB) { throw 'file terlalu besar' }
        $p = Join-Path $out 'upd-git.mlu'; [IO.File]::WriteAllBytes($p, $b); $r.mlu += $p
      } catch { $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; $r.git = "$($x.Message)" }
    }
    $root = @(Get-List $fid)
    if (-not $root.Count) { $r.err = 'Folder pembaruan kosong atau tidak dibagikan "Siapa saja yang memiliki link".'; return $r }
    $items = @($root | Where-Object { -not $_.folder })
    foreach ($d in @($root | Where-Object { $_.folder -and $_.nama -match '^lirik\s*saya$' })) { $items += @(Get-List $d.id | Where-Object { -not $_.folder }) }
    $k = 0
    foreach ($x in $items) {
      try {
        if ($x.nama -match '^MiniLirik-update.*\.mlu$') {
          if ($git) { continue }
          $b = Get-File $x.id 30MB; if ($null -eq $b) { $r.gagal++; continue }
          $p = Join-Path $out "upd-$k.mlu"; $k++; [IO.File]::WriteAllBytes($p, $b); $r.mlu += $p
        } elseif ($x.nama -match '\.(lrc|txt|json|jpe?g|png|bmp)$' -and -not $x.nama.StartsWith('_') -and $x.nama.IndexOfAny([char[]]'\/:*?"<>|') -lt 0) {
          $b = Get-File $x.id 8MB; if ($null -eq $b) { $r.gagal++; continue }
          [IO.File]::WriteAllBytes((Join-Path $ld $x.nama), $b); if ($r.lirik -notcontains $x.nama) { $r.lirik += $x.nama }
        }
      } catch { $r.gagal++ }
    }
  } catch { $r.err = "$($_.Exception.InnerException.Message)$(if (-not $_.Exception.InnerException) { $_.Exception.Message })" }
  $r
}
function Upd-Link { $u = "$($Cfg.updUrl)".Trim(); if (-not $u) { $u = "$UpdUrlDefault".Trim() }; $u }
# link folder Google Drive (.../folders/ID, ...?id=ID, atau ID saja) -> ID folder
function Upd-FolderId([string]$u) {
  if (-not $u) { return '' }
  $m = [regex]::Match($u, '/folders/([\w-]{20,})'); if (-not $m.Success) { $m = [regex]::Match($u, '[?&]id=([\w-]{20,})') }
  if ($m.Success) { return $m.Groups[1].Value }
  if ($u -match '^[\w-]{20,}$') { return $u }
  ''
}
function Upd-Status([string]$s) { $script:updMsg = $s; if ($script:SetWin -and $script:SUpd) { $script:SUpd.Text = $s } }
function Start-UpdCheck([bool]$manual) {
  if ($script:updJob) { return }
  $id = Upd-FolderId (Upd-Link)
  if (-not $id) { if ($manual) { Upd-Status 'Folder pembaruan belum diatur.' }; return }
  $script:updManual = $manual
  Upd-Status 'Memeriksa pembaruan...'
  if ($script:SetWin -and $script:BUpd) { $script:BUpd.IsEnabled = $false }
  $ps = [PowerShell]::Create(); [void]$ps.AddScript($UpdWorker.ToString()).AddArgument($id).AddArgument($UpdTmp).AddArgument($(if ($Edisi -eq 'umum') { $UpdGit } else { '' }))
  $script:updJob = @{ ps = $ps; h = $ps.BeginInvoke() }
}
function File-Md5([byte[]]$b) { $m = [Security.Cryptography.MD5]::Create(); $h = [Convert]::ToBase64String($m.ComputeHash($b)); $m.Dispose(); $h }
# lirik dari Drive ke folder Lirik saya: yang belum ada ditambahkan; yang berubah di Drive diganti,
# kecuali file itu sudah diubah sendiri di PC ini (isinya beda dari unduhan terakhir). Tidak ada yang dihapus.
function Sync-DriveLyrics([string]$dir, $names) {
  $rec = @{}
  if (Test-Path $UpdRec) { try { $o = Get-Content $UpdRec -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($pr in $o.PSObject.Properties) { $rec[$pr.Name] = "$($pr.Value)" } } catch {} }
  [void](New-Item -ItemType Directory -Force -Path $MyDir)
  $cnt = 0
  foreach ($nm in @($names)) {
    $src = Join-Path $dir $nm; if (-not (Test-Path -LiteralPath $src)) { continue }
    $b = [IO.File]::ReadAllBytes($src); $h = File-Md5 $b; $dst = Join-Path $MyDir $nm
    if ($nm -eq 'indeks.json') {
      # indeks digabung: entri yang sudah ada di PC ini tidak ditimpa
      $ix = My-Index; $add = 0
      try { $o = [Text.Encoding]::UTF8.GetString($b) | ConvertFrom-Json; foreach ($pr in $o.PSObject.Properties) { if (-not $ix.ContainsKey($pr.Name)) { $ix[$pr.Name] = "$($pr.Value)"; $add++ } } } catch {}
      if ($add) { [IO.File]::WriteAllText($dst, ($ix | ConvertTo-Json -Depth 2), (New-Object Text.UTF8Encoding $false)); $cnt++ }
      continue
    }
    if (-not (Test-Path -LiteralPath $dst)) { [IO.File]::WriteAllBytes($dst, $b); $cnt++ }
    else {
      $lh = File-Md5 ([IO.File]::ReadAllBytes($dst))
      if ($lh -ne $h -and $rec.ContainsKey($nm) -and $rec[$nm] -eq $lh) { [IO.File]::WriteAllBytes($dst, $b); $cnt++ }
    }
    $rec[$nm] = $h
  }
  try { [IO.File]::WriteAllText($UpdRec, ($rec | ConvertTo-Json -Depth 2), (New-Object Text.UTF8Encoding $false)) } catch {}
  if ($cnt) { $script:myScan.stamp = $null; Log "Pembaruan: $cnt lirik/sampul dari Google Drive ditambahkan atau diperbarui"; if ($script:cur) { Start-Lyr $false } }
  $cnt
}
function Gunzip([byte[]]$b) {
  $in = New-Object IO.MemoryStream (, $b); $gz = New-Object IO.Compression.GZipStream($in, [IO.Compression.CompressionMode]::Decompress)
  $ms = New-Object IO.MemoryStream; $gz.CopyTo($ms); $gz.Close(); $ms.ToArray()
}
# membaca dan memeriksa file update; hasil: hashtable data, atau teks alasan kalau ditolak
function Read-Upd([string]$path) {
  $all = [IO.File]::ReadAllBytes($path)
  $n1 = [Array]::IndexOf($all, [byte]10); $n2 = $(if ($n1 -ge 0) { [Array]::IndexOf($all, [byte]10, $n1 + 1) } else { -1 })
  if ($n1 -lt 0 -or $n2 -lt 0 -or [Text.Encoding]::ASCII.GetString($all, 0, $n1) -ne 'MINILIRIK-UPDATE 1') {
    return 'File di link itu bukan file update Mini Lirik. Pastikan file dibagikan "Siapa saja yang memiliki link".'
  }
  $sig = $null; try { $sig = [Convert]::FromBase64String([Text.Encoding]::ASCII.GetString($all, $n1 + 1, $n2 - $n1 - 1)) } catch { return 'Tanda tangan file update rusak.' }
  $pb = New-Object byte[] ($all.Length - $n2 - 1); [Array]::Copy($all, $n2 + 1, $pb, 0, $pb.Length)
  $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider; $rsa.PersistKeyInCsp = $false; $rsa.FromXmlString($UpdPub)
  if (-not $rsa.VerifyData($pb, 'SHA256', $sig)) { return 'Tanda tangan file update TIDAK cocok. File ditolak dan tidak dipasang.' }
  $d = [Text.Encoding]::UTF8.GetString($pb) | ConvertFrom-Json
  if ($d.jenis -ne 'mini-lirik-update' -or "$($d.versi)" -notmatch '^\d+\.\d+\.\d+$') { return 'Isi file update tidak dikenali.' }
  # file update untuk edisi lain ditolak (file lama tanpa tanda edisi = pribadi)
  $ed = $(if ("$($d.edisi)") { "$($d.edisi)" } else { 'pribadi' })
  if ($ed -ne $Edisi) { return "File update ini untuk edisi $ed, sedangkan Mini Lirik di PC ini edisi $Edisi. Tidak dipasang." }
  $d
}
# lirik di update yang belum ada atau lebih baru dari milik PC ini
function Upd-NewLyrics($d) {
  $list = @()
  foreach ($x in @($d.lirik)) {
    if (-not $x -or "$($x.nama)" -match '[\\/:*?"<>|]' -or -not "$($x.nama)") { continue }
    $dst = Join-Path $MyDir $x.nama
    $tu = [datetime]::Parse($x.ubah, $null, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    if ($x.nama -eq 'indeks.json') { $list += $x; continue }
    if (-not (Test-Path -LiteralPath $dst) -or (Get-Item -LiteralPath $dst).LastWriteTimeUtc -lt $tu.AddSeconds(-2)) { $list += $x }
  }
  $list
}
function Install-Lyrics($list) {
  [void](New-Item -ItemType Directory -Force -Path $MyDir)
  $cnt = 0
  foreach ($x in $list) {
    $b = Gunzip ([Convert]::FromBase64String($x.isi)); $dst = Join-Path $MyDir $x.nama
    if ($x.nama -eq 'indeks.json') {
      # indeks digabung: entri yang sudah ada di PC ini tidak ditimpa
      $h = My-Index; $add = 0
      try { $o = [Text.Encoding]::UTF8.GetString($b) | ConvertFrom-Json; foreach ($pr in $o.PSObject.Properties) { if (-not $h.ContainsKey($pr.Name)) { $h[$pr.Name] = "$($pr.Value)"; $add++ } } } catch {}
      if ($add) { [IO.File]::WriteAllText($dst, ($h | ConvertTo-Json -Depth 2), (New-Object Text.UTF8Encoding $false)) }
      continue
    }
    [IO.File]::WriteAllBytes($dst, $b)
    try { (Get-Item -LiteralPath $dst).LastWriteTimeUtc = [datetime]::Parse($x.ubah, $null, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime() } catch {}
    $cnt++
  }
  $script:myScan.stamp = $null
  $cnt
}
function Install-Upd($d) {
  $lyr = @(Upd-NewLyrics $d); $nl = 0
  if ($lyr.Count) { $nl = Install-Lyrics $lyr; if ($nl) { Log "Pembaruan: $nl lirik/sampul ditambahkan atau diperbarui" } }
  if ([version]"$($d.versi)" -le [version]$AppVersion) {
    Upd-Status $(if ($nl) { "$nl lirik baru dipasang. Mini Lirik sudah versi terbaru ($AppVersion)." } else { "Mini Lirik sudah versi terbaru ($AppVersion)." })
    if ($nl -and $script:cur) { Start-Lyr $false }
    return
  }
  $txt = [Text.Encoding]::UTF8.GetString((Gunzip ([Convert]::FromBase64String($d.skrip))))
  $err = $null; $tok = $null; [void][System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$tok, [ref]$err)
  if ($err.Count) { Upd-Status 'Skrip di file update rusak; tidak dipasang.'; Log "Pembaruan ditolak: $($err[0].Message)"; return }
  $ps1 = Join-Path $AppDir 'mini-lirik.ps1'
  Copy-Item -LiteralPath $ps1 -Destination $UpdBak -Force
  [IO.File]::WriteAllText($ps1, $txt, (New-Object Text.UTF8Encoding $false))
  [IO.File]::WriteAllText($UpdOk, "$AppVersion -> $($d.versi)")
  Log "Pembaruan $AppVersion -> $($d.versi) dipasang, Mini Lirik dijalankan ulang"
  # penjaga kecil: menjalankan ulang Mini Lirik; kalau versi baru tidak berhasil jalan dalam 60 detik,
  # versi lama dikembalikan dan dijalankan lagi
  $exe = $(if (Test-Path $ExePath) { $ExePath } else { '' })
  $guard = @"
`$old = $PID; `$exe = '$($exe -replace "'", "''")'; `$ps1 = '$($ps1 -replace "'", "''")'; `$ok = '$($UpdOk -replace "'", "''")'; `$bak = '$($UpdBak -replace "'", "''")'; `$log = '$($LogFile -replace "'", "''")'; `$fail = '$($UpdFail -replace "'", "''")'
for (`$i = 0; `$i -lt 30 -and (Get-Process -Id `$old -ErrorAction SilentlyContinue); `$i++) { Start-Sleep -Milliseconds 500 }
function Go { if (`$exe) { Start-Process `$exe -PassThru } else { Start-Process powershell -ArgumentList '-NoProfile','-STA','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',('"' + `$ps1 + '"') -PassThru } }
`$p = Go
for (`$i = 0; `$i -lt 60 -and (Test-Path `$ok); `$i++) { Start-Sleep 1 }
if (Test-Path `$ok) {
  try { Stop-Process -Id `$p.Id -Force -ErrorAction SilentlyContinue } catch {}
  Start-Sleep 1; Copy-Item `$bak `$ps1 -Force; Remove-Item `$ok -Force; Set-Content -Path `$fail -Value '$($d.versi)'
  Add-Content -Path `$log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  Pembaruan gagal berjalan; versi sebelumnya dikembalikan') -Encoding UTF8
  [void](Go)
}
"@
  Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($guard)))
  Exit-App
}
# edisi umum: versi baru disimpan dulu, lalu dipasang 2 detik setelah Mini Lirik dibuka berikutnya
function Save-Wait([string]$path, $d) {
  $v = "$($d.versi)"
  if ((Test-Path -LiteralPath $UpdFail) -and "$([IO.File]::ReadAllText($UpdFail))".Trim() -eq $v) { return "Versi $v pernah gagal berjalan di PC ini. Tekan Periksa pembaruan untuk mencoba lagi." }
  $old = $null; if (Test-Path -LiteralPath $UpdWait) { try { $old = Read-Upd $UpdWait } catch {} }
  $new = -not $old -or $old -is [string] -or "$($old.versi)" -ne $v
  Copy-Item -LiteralPath $path -Destination $UpdWait -Force
  if ($new) { Log "Pembaruan: versi $v sudah diunduh, dipasang saat Mini Lirik dibuka berikutnya"; try { $Tray.ShowBalloonTip(5000, 'Pembaruan Mini Lirik', "Versi $v dipasang saat Mini Lirik dibuka berikutnya.", 'Info') } catch {} }
  "Versi $v siap, dipasang saat Mini Lirik dibuka berikutnya."
}
function Apply-Wait {
  if (-not (Test-Path -LiteralPath $UpdWait)) { return }
  $d = $null; try { $d = Read-Upd $UpdWait } catch { $d = "File update tidak bisa dibaca: $_" }
  Remove-Item -LiteralPath $UpdWait -Force
  if ($d -is [string]) { Log "Pembaruan: $d"; return }
  if ($Cfg.updAuto -eq $false -or [version]"$($d.versi)" -le [version]$AppVersion) { return }
  try { Install-Upd $d } catch { Log "Pembaruan: gagal memasang: $_" }
}
function Check-Upd {
  if ($script:n -eq 50 -and $Edisi -eq 'umum' -and -not (Test-Path $UpdOk)) { Apply-Wait }
  # versi baru yang baru saja dipasang: berjalan lancar 15 detik = dikonfirmasi
  if ($script:n -eq 375 -and (Test-Path $UpdOk)) { Remove-Item $UpdOk -Force -ErrorAction SilentlyContinue; Log "Pembaruan berhasil: Mini Lirik versi $AppVersion" ; try { $Tray.ShowBalloonTip(4000, 'Mini Lirik diperbarui', "Sekarang versi $AppVersion.", 'Info') } catch {} }
  # pemeriksaan otomatis sekali sehari, 60 detik setelah mulai
  if ($script:n % 1500 -eq 1499 -and $Cfg.updAuto -ne $false -and (Upd-Link) -and "$($Cfg.updLast)" -ne (Get-Date -Format 'yyyy-MM-dd')) { $Cfg.updLast = Get-Date -Format 'yyyy-MM-dd'; $script:dirty = $true; Start-UpdCheck $false }
  $j = $script:updJob
  if (-not $j -or -not $j.h.IsCompleted) { return }
  $script:updJob = $null
  $r = $null; try { $r = @($j.ps.EndInvoke($j.h))[0] } catch { $r = @{ err = "$_"; mlu = @(); lirik = @(); gagal = 0 } }
  $j.ps.Dispose()
  if ($script:SetWin -and $script:BUpd) { $script:BUpd.IsEnabled = $true }
  Done-UpdCheck $r
}
function Done-UpdCheck($r) {
  # edisi umum: folder lirik dan GitHub terpisah, jadi yang satu gagal tidak menghentikan yang lain
  if (-not $r -or ($r.err -and ($Edisi -ne 'umum' -or $r.git))) { $e = $(if ($r) { $r.err } else { 'tidak ada jawaban' }); Upd-Status "Gagal memeriksa: $e"; Log "Pembaruan: gagal memeriksa: $e"; return }
  # 1. lirik: langsung dipasang (hanya data, tidak mengubah aplikasi)
  $nl = 0; if (-not $r.err) { $nl = Sync-DriveLyrics (Join-Path $UpdTmp 'lirik') $r.lirik }
  $lyrTxt = $(if ($nl) { "$nl lirik/sampul baru dipasang." } elseif ($r.err) { 'Lirik belum bisa diperiksa.' } else { 'Lirik sudah terbaru.' })
  if ($r.git) { Log "Pembaruan: GitHub tidak bisa diperiksa: $($r.git)" }
  # 2. aplikasi: file .mlu dengan tanda tangan sah dan versi tertinggi
  $best = $null; $bestP = ''; $bad = ''
  foreach ($p in @($r.mlu)) {
    $d = $null; try { $d = Read-Upd $p } catch { $d = "File update tidak bisa dibaca: $_" }
    if ($d -is [string]) { $bad = $d; Log "Pembaruan: $d"; continue }
    if (-not $best -or [version]"$($d.versi)" -gt [version]"$($best.versi)") { $best = $d; $bestP = $p }
  }
  $newer = $best -and [version]"$($best.versi)" -gt [version]$AppVersion
  if (-not $newer) {
    $s = "$lyrTxt Aplikasi sudah versi terbaru ($AppVersion)."
    if ($r.git) { $s = "$lyrTxt Versi aplikasi belum bisa diperiksa: $($r.git)" }
    if ($bad -and -not $best) { $s = "$lyrTxt $bad" }
    Upd-Status $s
    if (-not $script:updManual -and $nl) { try { $Tray.ShowBalloonTip(4000, 'Mini Lirik', $lyrTxt, 'Info') } catch {} }
    return
  }
  $what = "Versi baru $($best.versi) tersedia (sekarang $AppVersion)."
  if (-not $script:updManual) {
    if ($Edisi -eq 'umum') { Upd-Status "$lyrTxt $(Save-Wait $bestP $best)"; return }
    Upd-Status "$lyrTxt $what Tekan Periksa pembaruan untuk memasang."
    try { $Tray.ShowBalloonTip(6000, 'Pembaruan Mini Lirik', "$what Buka Pengaturan > Lainnya > Periksa pembaruan untuk memasang.", 'Info') } catch {}
    return
  }
  $msg = "$what`n" + $(if ($nl) { "$lyrTxt`n" } else { '' }) + "`n" + $(if ("$($best.catatan)") { "Yang baru:`n$($best.catatan)`n`n" } else { '' }) + 'Pasang sekarang? Mini Lirik akan dijalankan ulang.'
  $own = $(if ($script:SetWin -and $script:SetWin.IsVisible) { $script:SetWin } else { $null })
  $ans = $(if ($own) { [System.Windows.MessageBox]::Show($own, $msg, 'Pembaruan Mini Lirik', 'YesNo', 'Information') } else { [System.Windows.MessageBox]::Show($msg, 'Pembaruan Mini Lirik', 'YesNo', 'Information') })
  if ($ans -ne 'Yes') { Upd-Status "$lyrTxt $what Belum dipasang."; return }
  try { Install-Upd $best } catch { Upd-Status "Gagal memasang: $_"; Log "Pembaruan: gagal memasang: $_" }
}
function Update-UpdForm {
  if (-not $script:SetWin) { return }
  $script:SUpdVer.Text = "Pembaruan (versi $AppVersion)"
  $script:SUpd.Text = $(if ($script:updMsg) { $script:updMsg } elseif (Upd-Link) { 'Ambil versi terbaru Mini Lirik dan lirik baru.' } else { 'Folder pembaruan belum diatur.' })
  $script:BUpd.IsEnabled = -not $script:updJob
}

if ($script:migrated) { $script:dirty = $true }

# ---------- layar penuh (Panggung, Tengah, Sinema, Piringan, Poster) ----------
[xml]$FsXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Mini Lirik - Layar penuh" WindowStyle="None" ResizeMode="NoResize" Background="Black"
        Foreground="White" ShowInTaskbar="True" Topmost="True" FontFamily="Segoe UI Variable Display, Segoe UI">
  <Window.Resources>
    <Style x:Key="FB" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="26" Padding="{TemplateBinding Padding}" Opacity="0.85">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="1"/><Setter TargetName="b" Property="Background" Value="#33FFFFFF"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid x:Name="FRoot" ClipToBounds="True" Background="Black">
    <Image x:Name="FBg" Stretch="UniformToFill" Margin="-140">
      <Image.Effect><BlurEffect Radius="110" KernelType="Gaussian" RenderingBias="Performance"/></Image.Effect>
    </Image>
    <Border x:Name="FBgDim" Background="#AD000000"/>
    <Grid x:Name="FPh" Visibility="Collapsed" ClipToBounds="True">
      <Image x:Name="FPhA" Stretch="UniformToFill" Opacity="0" RenderTransformOrigin="0.5,0.5"/>
      <Image x:Name="FPhB" Stretch="UniformToFill" Opacity="0" RenderTransformOrigin="0.5,0.5"/>
    </Grid>
    <Border x:Name="FShade" Visibility="Collapsed" IsHitTestVisible="False">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
          <GradientStop Color="#73000000" Offset="0"/><GradientStop Color="#00000000" Offset="0.25"/>
          <GradientStop Color="#00000000" Offset="0.45"/><GradientStop Color="#E0000000" Offset="1"/>
        </LinearGradientBrush>
      </Border.Background>
    </Border>
    <Canvas x:Name="FCv">
      <Border x:Name="FCov" CornerRadius="14" Background="#33FFFFFF">
        <Border.Effect><DropShadowEffect x:Name="FGlow" ShadowDepth="0" BlurRadius="90" Opacity="0.85" Color="#FA2D48"/></Border.Effect>
      </Border>
      <Grid x:Name="FVinyl" Visibility="Collapsed">
        <Grid.Effect><DropShadowEffect x:Name="FGlowV" ShadowDepth="0" BlurRadius="90" Opacity="0.85" Color="#FA2D48"/></Grid.Effect>
      </Grid>
      <StackPanel x:Name="FHead" Orientation="Horizontal">
        <Border x:Name="FCovS" CornerRadius="8" Background="#33FFFFFF" Margin="0,0,18,0" VerticalAlignment="Center">
          <Border.Effect><DropShadowEffect x:Name="FGlowS" ShadowDepth="0" BlurRadius="40" Opacity="0.85" Color="#FA2D48"/></Border.Effect>
        </Border>
        <StackPanel VerticalAlignment="Center">
          <TextBlock x:Name="FTitle" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
          <TextBlock x:Name="FArtist" Opacity="0.72" TextTrimming="CharacterEllipsis" Margin="0,3,0,0"/>
        </StackPanel>
      </StackPanel>
      <Canvas x:Name="FLyrBox" ClipToBounds="True">
        <StackPanel x:Name="FLines">
          <StackPanel.RenderTransform><TranslateTransform x:Name="FLT"/></StackPanel.RenderTransform>
        </StackPanel>
      </Canvas>
      <StackPanel x:Name="FOneBox">
        <TextBlock x:Name="FOne" FontWeight="Bold" TextAlignment="Center" TextWrapping="Wrap" HorizontalAlignment="Center">
          <TextBlock.Effect><DropShadowEffect ShadowDepth="0" BlurRadius="26" Opacity="0.7" Color="Black"/></TextBlock.Effect>
        </TextBlock>
        <TextBlock x:Name="FNext" Opacity="0.6" TextAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,12,0,0">
          <TextBlock.Effect><DropShadowEffect ShadowDepth="0" BlurRadius="14" Opacity="0.7" Color="Black"/></TextBlock.Effect>
        </TextBlock>
      </StackPanel>
    </Canvas>
    <Border x:Name="FProgBg" Height="4" VerticalAlignment="Bottom" Background="#33FFFFFF" IsHitTestVisible="False">
      <Border x:Name="FProg" HorizontalAlignment="Left" Background="#E6FFFFFF" Width="0"/>
    </Border>
    <TextBlock x:Name="FCredit" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,26,20" FontSize="13" Opacity="0.75" IsHitTestVisible="False">
      <TextBlock.Effect><DropShadowEffect ShadowDepth="0" BlurRadius="6" Opacity="0.9" Color="Black"/></TextBlock.Effect>
    </TextBlock>
    <Border x:Name="FCtl" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,46" CornerRadius="36" Background="#99000000" Padding="10,6" Opacity="0">
      <StackPanel Orientation="Horizontal">
        <Button x:Name="FPrev" Style="{StaticResource FB}" Width="54" Height="54" ToolTip="Sebelumnya"><Path Fill="White" Width="24" Height="16" Stretch="Uniform" Data="M11.5 6.2v11.6L3 12zM21 6.2v11.6L12.5 12z"/></Button>
        <Button x:Name="FPlay" Style="{StaticResource FB}" Width="66" Height="66" Margin="12,0" ToolTip="Putar / jeda"><Path x:Name="FPIcon" Fill="White" Width="28" Height="28" Stretch="Uniform" Data="M7 4.6v14.8L19.5 12z"/></Button>
        <Button x:Name="FNextB" Style="{StaticResource FB}" Width="54" Height="54" ToolTip="Berikutnya"><Path Fill="White" Width="24" Height="16" Stretch="Uniform" Data="M3 6.2v11.6L11.5 12zM12.5 6.2v11.6L21 12z"/></Button>
      </StackPanel>
    </Border>
    <Button x:Name="FExit" Style="{StaticResource FB}" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,24,26,0" Padding="18,9" Background="#80000000" Opacity="0">
      <TextBlock Text="Keluar (Esc)" FontSize="15"/>
    </Button>
  </Grid>
</Window>
'@
$script:FsWin = $null; $script:fsOn = $false; $script:fsQuit = $false; $script:fsKey = '~'; $script:fsLyr = $null; $script:fsLi = -9; $script:fsMsg = ''
$script:fsMove = 0; $script:fsCtlOn = $false; $script:fsCx = -1; $script:fsCy = -1; $script:fsAnchor = 0.0
$script:fsPics = New-Object System.Collections.ArrayList; $script:fsPend = New-Object System.Collections.ArrayList
$script:fsPicFor = ''; $script:fsMA = ''; $script:fsNet = ''; $script:fsPhOn = $false; $script:fsPhIdx = -1; $script:fsPhAt = 0; $script:fsPhFront = $null; $script:fsPhSrc = ''
$script:fsKTe = $null; $script:fsKDim = $null; $script:fsArtSrc = $null; $script:fsBig = $null; $script:fsAcc = $null; $script:fsRotOn = $null
$FsLayouts = @('panggung', 'tengah', 'sinema', 'piringan', 'poster')

function Main-Artist([string]$a) { (("$a" -split '\s*(?:,|&|/|\bfeat\.?|\bft\.?|\bx\b|\bwith\b|\bdan\b)\s*', 2)[0]).Trim() }
function Fs-Mode { $m = "$($Cfg.fsLayout)"; if ($FsLayouts -notcontains $m) { $m = 'panggung' }; $m }
# letak huruf ke-p dalam lebar baris (0..1), diukur dengan font lirik lalu disimpan di barisnya
function Word-Fracs($ln) {
  $k = "$($script:lyrFamily)|$($script:lyrWeight)"
  if ($ln.wf -and $ln.wk -eq $k) { return }
  $tf = New-Object System.Windows.Media.Typeface($script:lyrFamily, [System.Windows.FontStyles]::Normal, $script:lyrWeight, [System.Windows.FontStretches]::Normal)
  $wid = { param($s) (New-Object System.Windows.Media.FormattedText($s, $Inv, 'LeftToRight', $tf, 40.0, [System.Windows.Media.Brushes]::White)).WidthIncludingTrailingWhitespace }
  $all = [Math]::Max(1.0, [double](& $wid $ln.text))
  $ln.wf = @(foreach ($x in $ln.w) { [Math]::Min(1.0, [double](& $wid $ln.text.Substring(0, $x.p)) / $all) }); $ln.wk = $k
}
# kemajuan baris yang sedang dinyanyikan: f = bagian lebar baris, c = jumlah huruf.
# Dengan waktu per kata mengikuti penyanyinya; tanpa itu rata sepanjang baris.
function Line-At {
  $i = $script:li
  if (-not $script:lyr -or $i -lt 0 -or $i -ge $script:lyr.lines.Count) { return @{ f = 0.0; c = 0 } }
  $ln = Act-Line $i; $t0 = Line-Time $i
  $t1 = $(if ($i + 1 -lt $script:lyr.lines.Count) { Line-Time ($i + 1) } elseif ($script:dur -gt 0) { $script:dur } else { $t0 + 4 })
  $now = (Now-Pos) + (Lyr-Off) + 0.15
  if ($ln.w) {
    # baris boleh muncul lebih awal (Cfg.lead), tapi warna per kata harus tepat di suaranya
    if (-not (Aeri-Exact)) { $now -= [double]$Cfg.lead }
    Word-Fracs $ln
    $k = -1; while ($k + 1 -lt $ln.w.Count -and $ln.w[$k + 1].t -le $now) { $k++ }
    if ($k -lt 0) { return @{ f = 0.0; c = 0 } }
    if ($k -eq $ln.w.Count - 1) { $pe = $ln.text.Length; $fe = 1.0; $te = [Math]::Min([Math]::Max($t1, $ln.w[$k].t + 0.2), $ln.w[$k].t + 1.0) }
    else { $pe = $ln.w[$k + 1].p; $fe = $ln.wf[$k + 1]; $te = $ln.w[$k + 1].t }
    $r = Clamp (($now - $ln.w[$k].t) / [Math]::Max(0.05, $te - $ln.w[$k].t)) 0 1
    return @{ f = $ln.wf[$k] + ($fe - $ln.wf[$k]) * $r; c = [int][Math]::Ceiling($ln.w[$k].p + ($pe - $ln.w[$k].p) * $r) }
  }
  $len = [Math]::Min([Math]::Max(0.6, $t1 - $t0), 7.0) * 0.92
  $r = Clamp (($now - $t0) / $len) 0 1
  @{ f = $r; c = [int]($r * (Line-Text $i).Length) }
}
function Line-Prog { (Line-At).f }
# Sinema: baris panjang terbagi beberapa baris layar, jadi warnanya diisi per huruf, bukan satu gradasi selebar kotak
function Fs-Kara {
  $a = Line-At; $ln = $(if ($script:li -ge 0) { Act-Line $script:li } else { $null })
  if ($ln -and $ln.w -and $FOne.ActualHeight -gt $FOne.FontSize * 2) {
    if (-not $script:fsKTe) {
      $script:fsKTe = New-Object System.Windows.Media.TextEffect; $script:fsKTe.Foreground = [System.Windows.Media.Brushes]::White; $script:fsKTe.PositionStart = 0
      $script:fsKDim = Brush '#73FFFFFF'
    }
    if ($FOne.TextEffects.Count -eq 0) { $FOne.TextEffects.Add($script:fsKTe) }
    if ($FOne.Foreground -ne $script:fsKDim) { $FOne.Foreground = $script:fsKDim }
    if ($script:fsKTe.PositionCount -ne $a.c) { $script:fsKTe.PositionCount = $a.c; $FOne.InvalidateVisual() }
    return
  }
  if ($FOne.TextEffects.Count) { $FOne.TextEffects.Clear() }
  if ($FOne.Foreground -ne $script:fsKBr) { $FOne.Foreground = $script:fsKBr }
  $script:fsKSt[1].Offset = $a.f; $script:fsKSt[2].Offset = $a.f
}
function Init-Fs {
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $FsXaml))
  foreach ($n in 'FRoot','FBg','FBgDim','FPh','FPhA','FPhB','FShade','FCv','FCov','FGlow','FVinyl','FGlowV','FHead','FCovS','FGlowS','FTitle','FArtist','FLyrBox','FLines','FLT','FOneBox','FOne','FNext','FProgBg','FProg','FCredit','FCtl','FPrev','FPlay','FPIcon','FNextB','FExit') {
    Set-Variable -Name $n -Value $w.FindName($n) -Scope Script
  }
  $ico = $IcoPath
  if (Test-Path $ico) { try { $w.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $ico)) } catch {} }
  # piringan hitam
  $vb = New-Object System.Windows.Controls.Viewbox
  $box = New-Object System.Windows.Controls.Grid; $box.Width = 100; $box.Height = 100
  $disc = New-Object System.Windows.Controls.Grid; $disc.RenderTransformOrigin = '0.5,0.5'
  $script:fsRot = New-Object System.Windows.Media.RotateTransform; $disc.RenderTransform = $script:fsRot
  $bc = New-Object System.Windows.Media.BitmapCache; $bc.RenderAtScale = 4; $disc.CacheMode = $bc
  $el = New-Object System.Windows.Shapes.Ellipse; $el.Fill = Brush '#FF0C0C0E'; [void]$disc.Children.Add($el)
  for ($r = 96; $r -ge 42; $r -= 4) { $el = New-Object System.Windows.Shapes.Ellipse; $el.Width = $r; $el.Height = $r; $el.Stroke = Brush '#14FFFFFF'; $el.StrokeThickness = 0.4; [void]$disc.Children.Add($el) }
  $script:fsVLbl = New-Object System.Windows.Shapes.Ellipse; $script:fsVLbl.Width = 36; $script:fsVLbl.Height = 36; $script:fsVLbl.Fill = Brush '#FF3A3A40'
  [void]$disc.Children.Add($script:fsVLbl)
  $el = New-Object System.Windows.Shapes.Ellipse; $el.Width = 3; $el.Height = 3; $el.Fill = Brush '#FF0C0C0E'; [void]$disc.Children.Add($el)
  [void]$box.Children.Add($disc)
  $sh = New-Object System.Windows.Shapes.Ellipse
  $sh.Fill = New-Grad '0,0' '1,1' @(@([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.25), @([System.Windows.Media.Color]::FromArgb(30, 255, 255, 255), 0.42), @([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.55), @([System.Windows.Media.Color]::FromArgb(18, 255, 255, 255), 0.72), @([System.Windows.Media.Color]::FromArgb(0, 255, 255, 255), 0.85))
  [void]$box.Children.Add($sh)
  $vb.Child = $box; [void]$FVinyl.Children.Add($vb)
  $va = New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 360.0, [System.Windows.Duration][TimeSpan]::FromSeconds(5))
  $va.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever; [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($va, 30)
  $script:fsRotClock = $va.CreateClock(); $script:fsRot.ApplyAnimationClock([System.Windows.Media.RotateTransform]::AngleProperty, $script:fsRotClock)
  try { $script:fsRotClock.Controller.Pause() } catch {}
  # isian karaoke untuk Sinema
  $wc = [System.Windows.Media.Colors]::White
  $script:fsKBr = New-Grad '0,0.5' '1,0.5' @(@($wc, 0.0), @($wc, 0.0), @(([System.Windows.Media.Color]::FromArgb(115, 255, 255, 255)), 0.0), @(([System.Windows.Media.Color]::FromArgb(115, 255, 255, 255)), 1.0))
  $script:fsKSt = $script:fsKBr.GradientStops
  $script:fsMask = New-Object System.Windows.Media.LinearGradientBrush; $script:fsMask.MappingMode = 'Absolute'
  $FLyrBox.OpacityMask = $script:fsMask
  $w.Add_KeyDown({ param($s, $e)
    switch ($e.Key) {
      'Escape' { Close-Fs } 'F11' { Close-Fs } 'Space' { Toggle-Play }
      'Right' { Seek-To ([Math]::Min($script:dur, (Now-Pos) + 5)) } 'Left' { Seek-To ([Math]::Max(0, (Now-Pos) - 5)) }
    }
  })
  $w.Add_Closing({ param($s, $e) if (-not $script:fsQuit) { $e.Cancel = $true; Close-Fs } })
  $w.Add_MouseDown({ Fs-Wake })
  $FExit.Add_Click({ Close-Fs }); $FPlay.Add_Click({ Toggle-Play }); $FNextB.Add_Click({ Skip 1 }); $FPrev.Add_Click({ Skip -1 })
  $FRoot.Add_SizeChanged({ Layout-Fs })
  $FPIcon.Data = $PIcon.Data
  # hasil blur dan glow disimpan sebagai gambar supaya tidak dihitung ulang tiap kali layar digambar
  foreach ($el in $FBg, $FCov, $FCovS) { $bc = New-Object System.Windows.Media.BitmapCache; $el.CacheMode = $bc }
  $script:FsWin = $w
}
function Open-Fs {
  try {
    if (-not $script:FsWin) { Init-Fs }
    if ($script:fsOn) { $script:FsWin.Activate() | Out-Null; return }
    $src = $(if ($Win.IsVisible) { $Win } elseif ($NotchWin.IsVisible) { $NotchWin } elseif ($TaskWin.IsVisible) { $TaskWin } else { $null })
    $scr = [System.Windows.Forms.Screen]::PrimaryScreen; $k = 1.0
    if ($src) {
      $scr = [System.Windows.Forms.Screen]::FromHandle((New-Object System.Windows.Interop.WindowInteropHelper $src).Handle)
      try { $k = [System.Windows.PresentationSource]::FromVisual($src).CompositionTarget.TransformToDevice.M11 } catch {}
    }
    $fw = $script:FsWin
    $fw.WindowState = 'Normal'; $fw.Width = 400; $fw.Height = 300
    $fw.Left = $scr.Bounds.X / $k + 60; $fw.Top = $scr.Bounds.Y / $k + 60
    $script:fsOn = $true; $script:fsKey = '~'; $script:fsLyr = 0; $script:fsLi = -9; $script:fsMsg = ''
    $fw.Show()
    # ukuran diatur langsung sebesar monitor (lebih andal daripada Maximized saat jendela dibuka ulang)
    $k2 = $k; try { $k2 = [System.Windows.PresentationSource]::FromVisual($fw).CompositionTarget.TransformToDevice.M11 } catch {}
    $fw.Left = $scr.Bounds.X / $k2; $fw.Top = $scr.Bounds.Y / $k2; $fw.Width = $scr.Bounds.Width / $k2; $fw.Height = $scr.Bounds.Height / $k2
    [void]$fw.Activate()
    Fs-Wake
    Update-Fs
  } catch { Log "Layar penuh: $_" }
}
function Close-Fs {
  if (-not $script:fsOn) { return }
  $script:fsOn = $false
  try { $script:FsWin.Hide() } catch {}
  Stop-FsPhotos
  $script:fsPics.Clear(); $script:fsPend.Clear(); $script:fsPicFor = ''
  try { $script:fsRotClock.Controller.Pause() } catch {}; $script:fsRotOn = $null
}
function Toggle-Fs { if ($script:fsOn) { Close-Fs } else { Open-Fs } }
function Fs-Wake {
  $script:fsMove = $SW.ElapsedMilliseconds
  if ($script:fsCtlOn -or -not $script:FsWin) { return }
  $script:fsCtlOn = $true; Fade $FCtl 1.0 200; Fade $FExit 1.0 200; $script:FsWin.Cursor = $null
}

function Layout-Fs {
  if (-not $script:fsOn -or -not $script:FsWin) { return }
  $vw = $FRoot.ActualWidth; $vh = $FRoot.ActualHeight
  if ($vw -lt 100) { return }
  $md = Fs-Mode
  $cv = [System.Windows.Controls.Canvas]
  $FTitle.FontSize = [Math]::Round($vh * 0.027); $FArtist.FontSize = [Math]::Round($vh * 0.021)
  $FTitle.FontFamily = $script:lyrFamily; $FArtist.FontFamily = $script:lyrFamily
  $sinema = $md -eq 'sinema'
  Show-If $FLyrBox (-not $sinema); Show-If $FOneBox $sinema; Show-If $FShade $sinema
  Show-If $FVinyl ($md -eq 'piringan')
  Show-If $FCov ($md -eq 'panggung' -or $md -eq 'poster' -or ($sinema -and -not $script:fsPhOn))
  Show-If $FCovS ($md -eq 'tengah' -or $sinema)
  $FCov.CornerRadius = $(if ($md -eq 'panggung') { 16 } else { 0 })
  $hx = 0; $hy = 0; $hw = $vw * 0.4; $bx = 0; $by = 0; $bw = $vw * 0.47; $bh = $vh; $font = $vh * 0.05; $align = 'Left'; $anc = 0.38; $topFade = $true
  switch ($md) {
    'panggung' {
      $s = [Math]::Min($vh * 0.56, $vw * 0.36); $x = $vw * 0.07; $y = $vh * 0.45 - $s / 2
      $FCov.Width = $s; $FCov.Height = $s; $cv::SetLeft($FCov, $x); $cv::SetTop($FCov, $y)
      $FGlow.BlurRadius = [Math]::Min(150, $s * 0.28)
      $hx = $x; $hy = $y + $s + $vh * 0.04; $hw = $s
      $bx = $vw * 0.48; $bw = $vw * 0.46
    }
    'tengah' {
      $bx = $vw * 0.08; $by = $vh * 0.04; $bw = $vw * 0.84; $bh = $vh * 0.74; $font = $vh * 0.056; $align = 'Center'; $anc = 0.42
      $hx = $vw * 0.1; $hy = $vh * 0.84; $hw = $vw * 0.7
    }
    'sinema' {
      $FCov.Width = $vh; $FCov.Height = $vh; $cv::SetLeft($FCov, ($vw - $vh) / 2); $cv::SetTop($FCov, 0)
      $FGlow.BlurRadius = 150
      $hx = $vw * 0.035; $hy = $vh * 0.05; $hw = $vw * 0.5
      $FOneBox.Width = $vw * 0.88; $cv::SetLeft($FOneBox, $vw * 0.06); $cv::SetTop($FOneBox, $vh * 0.66)
      $FOne.MaxWidth = $vw * 0.88; $FOne.FontSize = $vh * 0.07; $FNext.FontSize = $vh * 0.03; $FNext.MaxWidth = $vw * 0.8
      $FOne.FontFamily = $script:lyrFamily; $FNext.FontFamily = $script:lyrFamily
    }
    'piringan' {
      $s = [Math]::Min($vh * 0.66, $vw * 0.4); $x = $vw * 0.06; $y = $vh * 0.45 - $s / 2
      $FVinyl.Width = $s; $FVinyl.Height = $s; $cv::SetLeft($FVinyl, $x); $cv::SetTop($FVinyl, $y)
      $FGlowV.BlurRadius = [Math]::Min(150, $s * 0.25)
      $hx = $x; $hy = $y + $s + $vh * 0.035; $hw = $s
      $bx = $vw * 0.5; $bw = $vw * 0.45
    }
    'poster' {
      $FCov.Width = $vw * 0.46; $FCov.Height = $vh; $cv::SetLeft($FCov, 0); $cv::SetTop($FCov, 0)
      $FGlow.BlurRadius = 120
      $hx = $vw * 0.52; $hy = $vh * 0.07; $hw = $vw * 0.44
      $bx = $vw * 0.52; $by = $vh * 0.17; $bw = $vw * 0.44; $bh = $vh * 0.72; $font = $vh * 0.066; $anc = 0.02; $topFade = $false
    }
  }
  $ss = [Math]::Round($vh * 0.085); $FCovS.Width = $ss; $FCovS.Height = $ss
  $FTitle.MaxWidth = $hw; $FArtist.MaxWidth = $hw
  $cv::SetLeft($FHead, $hx); $cv::SetTop($FHead, $hy)
  # kolom lirik bergulir
  $cv::SetLeft($FLyrBox, $bx); $cv::SetTop($FLyrBox, $by); $FLyrBox.Width = $bw; $FLyrBox.Height = $bh
  $FLines.Width = $bw; $script:fsAnchor = $bh * $anc
  $mk = $script:fsMask; $mk.GradientStops.Clear(); $mk.StartPoint = New-Object System.Windows.Point 0, 0; $mk.EndPoint = New-Object System.Windows.Point 0, $bh
  $stops = $(if ($topFade) { @(@('Transparent', 0.0), @('Black', 0.2), @('Black', 0.72), @('Transparent', 1.0)) } else { @(@('Black', 0.0), @('Black', 0.78), @('Transparent', 1.0)) })
  foreach ($g in $stops) { [void]$mk.GradientStops.Add((New-Object System.Windows.Media.GradientStop ([System.Windows.Media.Colors]::($g[0])), $g[1])) }
  foreach ($tb in $FLines.Children) {
    $tb.Width = $bw; $tb.TextAlignment = $align; $tb.FontFamily = $script:lyrFamily
    $tb.FontSize = $(if ($null -eq $tb.Tag) { $font * 0.7 } else { $font }); Rom-Size $tb; $tb.Margin = New-Object System.Windows.Thickness 0, ($font * 0.32), 0, ($font * 0.32)
  }
  $FLines.UpdateLayout()
  Fs-Sync $true
}
function Fs-Lines {
  $script:fsLyr = $script:lyr; $script:fsLi = -9
  $FLT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $null); $FLT.Y = 0
  $FLines.Children.Clear()
  if ($script:lyr) {
    for ($i = 0; $i -lt $script:lyr.lines.Count; $i++) {
      $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = Line-Text $i; $tb.TextWrapping = 'Wrap'; $tb.FontWeight = 'Bold'; $tb.Opacity = 0.3; $tb.Tag = $i; Rom-Under $tb $i
      [void]$FLines.Children.Add($tb)
    }
  } else {
    $tb = New-Object System.Windows.Controls.TextBlock; $tb.Text = $script:fsMsg; $tb.TextWrapping = 'Wrap'; $tb.FontWeight = 'SemiBold'; $tb.Opacity = 0.75
    [void]$FLines.Children.Add($tb)
  }
  Layout-Fs
}
function Fs-Sync([bool]$force) {
  $i = $script:li
  if ($i -eq $script:fsLi -and -not $force) { return }
  $old = $script:fsLi; $script:fsLi = $i
  $kids = $FLines.Children
  if ($script:lyr) {
    if ($old -ge 0 -and $old -lt $kids.Count -and $old -ne $i) { Fade $kids[$old] 0.3 450 }
    if ($i -ge 0 -and $i -lt $kids.Count) { Fade $kids[$i] 1.0 $(if ($force) { 1 } else { 300 }) }
    $FOne.Text = $(if ($i -lt 0) { $Dots } else { Line-Text $i })
    $FNext.Text = $(if ($i + 1 -lt $script:lyr.lines.Count) { Line-Text ($i + 1) } else { '' })
  } else { $FOne.Text = $script:fsMsg; $FNext.Text = '' }
  $FOne.Foreground = $(if ($script:lyr) { $script:fsKBr } else { [System.Windows.Media.Brushes]::White })
  if (-not $force) { $FOne.BeginAnimation([System.Windows.UIElement]::OpacityProperty, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, [System.Windows.Duration][TimeSpan]::FromMilliseconds(380)))) }
  $t = [Math]::Max(0, $i); if (-not $script:lyr) { $t = 0 }
  if ($t -lt $kids.Count) {
    $y = $kids[$t].TranslatePoint((New-Object System.Windows.Point 0, 0), $FLines).Y
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation(($script:fsAnchor - $y), [System.Windows.Duration][TimeSpan]::FromMilliseconds($(if ($force) { 1 } else { 650 })))
    $ez = New-Object System.Windows.Media.Animation.CubicEase; $ez.EasingMode = 'EaseOut'; $a.EasingFunction = $ez
    $FLT.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $a)
  }
}
function Fs-Song {
  $script:fsBig = $null; $script:fsMA = ''
  $FTitle.Text = $(if ($script:cur) { "$($script:cur.title)" } else { '' }); $FArtist.Text = $(if ($script:cur) { "$($script:cur.artist)" } else { '' })
  if ($script:cur) { $script:fsMA = Main-Artist "$($script:cur.artist)"; $mc = My-Cover (Song-Now); if ($mc) { Set-FsBigArt $mc } else { Start-Work 'bigart' $false } }
}
function Set-FsBigArt($path) {
  try {
    $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
    $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.UriSource = New-Object Uri $path; $bmp.EndInit(); $bmp.Freeze()
    $script:fsBig = $bmp
  } catch { Log "Sampul besar: $_" }
}
function Set-FsArtSrc($src) {
  $script:fsArtSrc = $src
  $FBg.Source = $src
  $br = $(if ($src) { $x = New-Object System.Windows.Media.ImageBrush $src; $x.Stretch = 'UniformToFill'; $x } else { Brush '#33FFFFFF' })
  $FCov.Background = $br; $FCovS.Background = $br; $script:fsVLbl.Fill = $br
}
# foto artis: dibaca langsung dari internet ke memori, tidak disimpan ke disk
function Set-FsPhotos($out) {
  if (-not $out) { return }
  $o = $null; try { $o = $out | ConvertFrom-Json } catch { return }
  if ("$($o.a)" -ne $script:fsPicFor) { return }
  $script:fsNet = $(if (-not $o.net) { 'off' } elseif (@($o.u | Where-Object { $_ -and $_.u }).Count) { 'ok' } else { 'none' })
  $nc = New-Object System.Net.Cache.RequestCachePolicy ([System.Net.Cache.RequestCacheLevel]::BypassCache)
  foreach ($p in @($o.u)) {
    if (-not $p -or -not $p.u) { continue }
    try {
      $b = New-Object System.Windows.Media.Imaging.BitmapImage
      $b.BeginInit(); $b.UriSource = New-Object Uri "$($p.u)"; $b.UriCachePolicy = $nc; $b.DecodePixelWidth = 1920; $b.CacheOption = 'OnLoad'; $b.EndInit()
      [void]$script:fsPend.Add(@{ b = $b; s = "$($p.s)" })
    } catch {}
  }
}
function Stop-FsPhotos {
  $script:fsPhOn = $false; $script:fsPhIdx = -1; $script:fsPhFront = $null
  if (-not $script:FsWin) { return }
  Show-If $FPh $false
  foreach ($im in $FPhA, $FPhB) { $im.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null); $im.Opacity = 0; $im.Source = $null; $im.RenderTransform = $null }
}
function Fs-Slide([double]$now) {
  for ($i = $script:fsPend.Count - 1; $i -ge 0; $i--) {
    $p = $script:fsPend[$i]
    if ($p.b.IsDownloading) { continue }
    $script:fsPend.RemoveAt($i)
    try { if ($p.b.PixelWidth -gt 200) { [void]$script:fsPics.Add($p) } } catch {}
  }
  if ($script:fsPics.Count -eq 0) { if ($script:fsPhOn) { Stop-FsPhotos; Layout-Fs }; return }
  if ($script:fsPhOn -and $now - $script:fsPhAt -lt 9000) { return }
  $script:fsPhAt = $now; $script:fsPhIdx = ($script:fsPhIdx + 1) % $script:fsPics.Count
  $front = $(if ([object]::ReferenceEquals($script:fsPhFront, $FPhA)) { $FPhB } else { $FPhA })
  $back = $(if ([object]::ReferenceEquals($front, $FPhA)) { $FPhB } else { $FPhA })
  $pic = $script:fsPics[$script:fsPhIdx]; $front.Source = $pic.b; $script:fsPhSrc = $pic.s
  # foto persegi (misalnya dari Deezer) tampil utuh setinggi layar, sisi kiri-kanannya latar sampul yang diburamkan
  $front.Stretch = $(if ($pic.b.PixelWidth / [Math]::Max(1, $pic.b.PixelHeight) -lt 1.3) { 'Uniform' } else { 'UniformToFill' })
  [System.Windows.Controls.Panel]::SetZIndex($front, 1); [System.Windows.Controls.Panel]::SetZIndex($back, 0)
  $d = [System.Windows.Duration][TimeSpan]::FromMilliseconds(1500); $op = [System.Windows.UIElement]::OpacityProperty
  $front.BeginAnimation($op, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, 1.0, $d)))
  if ($back.Source) { $back.BeginAnimation($op, (New-Object System.Windows.Media.Animation.DoubleAnimation(0.0, $d))) }
  $sc = New-Object System.Windows.Media.ScaleTransform; $front.RenderTransform = $sc
  foreach ($dp in [System.Windows.Media.ScaleTransform]::ScaleXProperty, [System.Windows.Media.ScaleTransform]::ScaleYProperty) {
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation(1.03, 1.14, [System.Windows.Duration][TimeSpan]::FromSeconds(11)); [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($a, 30)
    $sc.BeginAnimation($dp, $a)
  }
  $script:fsPhFront = $front
  if (-not $script:fsPhOn) { $script:fsPhOn = $true; Show-If $FPh $true; Layout-Fs }
}
function Update-Fs {
  if (-not $script:fsOn) { return }
  $now = $SW.ElapsedMilliseconds
  $md = Fs-Mode
  if ($script:key -ne $script:fsKey) { $script:fsKey = $script:key; Fs-Song }
  $msg = ''; if (-not $script:lyr -and $Lines.Children.Count) { $msg = "$($Lines.Children[0].Text)" }
  if (-not [object]::ReferenceEquals($script:lyr, $script:fsLyr) -or $msg -ne $script:fsMsg) { $script:fsMsg = $msg; Fs-Lines }
  Fs-Sync $false
  $src = $(if ($script:fsBig) { $script:fsBig } elseif ($script:artBrush) { $script:artBrush.ImageSource } else { $null })
  if (-not [object]::ReferenceEquals($src, $script:fsArtSrc)) { Set-FsArtSrc $src }
  $ac = $(if ($script:accent) { $script:accent.Color } else { [System.Windows.Media.Color]::FromRgb(250, 45, 72) })
  if ($ac -ne $script:fsAcc) { $script:fsAcc = $ac; $FGlow.Color = $ac; $FGlowV.Color = $ac; $FGlowS.Color = $ac }
  if ($script:dur -gt 0) { $pw = [Math]::Round([Math]::Max(0, [Math]::Min(1, (Now-Pos) / $script:dur)) * $FProgBg.ActualWidth); if ($pw -ne $FProg.Width) { $FProg.Width = $pw } }
  if ($md -eq 'sinema' -and $script:lyr) { Fs-Kara }
  if ($md -eq 'piringan') {
    if ($script:fsRotOn -ne $script:playing) { $script:fsRotOn = $script:playing; try { if ($script:playing) { $script:fsRotClock.Controller.Resume() } else { $script:fsRotClock.Controller.Pause() } } catch {} }
  } elseif ($script:fsRotOn) { $script:fsRotOn = $false; try { $script:fsRotClock.Controller.Pause() } catch {} }
  # kontrol muncul saat mouse bergerak, hilang lagi setelah 2,5 detik
  $cp = [System.Windows.Forms.Cursor]::Position
  if ($cp.X -ne $script:fsCx -or $cp.Y -ne $script:fsCy) { $script:fsCx = $cp.X; $script:fsCy = $cp.Y; Fs-Wake }
  if ($script:fsCtlOn -and $now - $script:fsMove -gt 2500 -and -not $FCtl.IsMouseOver -and -not $FExit.IsMouseOver) {
    $script:fsCtlOn = $false; Fade $FCtl 0.0 400; Fade $FExit 0.0 400; $script:FsWin.Cursor = [System.Windows.Input.Cursors]::None
  }
  # Sinema: slideshow foto artis (hanya kalau dinyalakan dan ada internet), cadangannya sampul
  $cr = ''
  if ($md -eq 'sinema' -and $Cfg.fsPhoto -and $script:cur) {
    if ($script:fsMA -and $script:fsMA -ne $script:fsPicFor) {
      Stop-FsPhotos; $script:fsPics.Clear(); $script:fsPend.Clear(); $script:fsPicFor = $script:fsMA; $script:fsNet = 'wait'
      Start-Work 'photos' $false @{ title = "$($script:cur.title)"; artist = $script:fsMA; album = '' } 'photos'
      Layout-Fs
    }
    Fs-Slide $now
    if ($script:fsPhOn) { $cr = "Foto: $($script:fsPhSrc)  $([char]0x00B7)  $($script:fsPicFor)" }
    elseif ($script:fsNet -eq 'off') { $cr = 'Tanpa internet: memakai sampul album' }
    elseif ($script:fsNet -eq 'none' -or ($script:fsNet -eq 'ok' -and $script:fsPend.Count -eq 0)) { $cr = "Foto $($script:fsPicFor) tidak ditemukan: memakai sampul album" }
  } elseif ($script:fsPhOn) { Stop-FsPhotos; Layout-Fs }
  if ($FCredit.Text -ne $cr) { $FCredit.Text = $cr }
}

# tombol layar penuh di jendela utama
$BFs = $Win.FindName('BFs'); $BFs2 = $Win.FindName('BFs2')
foreach ($b in $BFs, $BFs2) { if ($b) { $b.Add_Click({ Toggle-Fs }) } }

# ---------- jalan ----------
Init-Fx
$Timer = New-Object System.Windows.Threading.DispatcherTimer
$Timer.Interval = [TimeSpan]::FromMilliseconds(40)
$Timer.Add_Tick({
  try {
    $script:n++
    if ($script:n % 5 -eq 1) { Poll }
    if ($script:n % 12 -eq 3) { Watch-Taskbar }
    if ($script:n % 12 -eq 9) { Watch-Notch }
    if ($script:n % 50 -eq 1) {
      Watch-AM
      if ($ShowEvt.WaitOne(0)) { Show-Win }
      if ($SetEvt.WaitOne(0)) { Open-Settings }
      Watch-SetTheme
      if ($script:dirty) { $script:dirty = $false; Save-Cfg }
    }
    if ($script:n % 75 -eq 7 -and (Has-Mode 'taskbar') -and $script:amSeen) { Start-Gap }
    Check-Work
    Render-Frame
    Update-Notch
    Update-Fx
    Update-Fx2
    Check-Upd
    Update-One
    Update-Fs
    YT-Onset
    Update-FadeEnd
    Update-Ov
    Mirror-Task
    Mirror-Second
    if ($script:n % 50 -eq 27) { Watch-Mon }
    if ($script:n % 50 -eq 39) { Watch-AeriLyr; Pre-Next }
    if ($script:n % 3 -eq 0) { Update-SyncBar }
  } catch { Log "Tick: $_ @ $($_.InvocationInfo.ScriptLineNumber)" }
})

$App = New-Object System.Windows.Application
$App.ShutdownMode = 'OnExplicitShutdown'
$App.Add_DispatcherUnhandledException({ param($s, $e) $w0 = ''; try { $w0 = ($e.Exception.ErrorRecord.InvocationInfo.PositionMessage -split "`n")[0] } catch {}; Log "UI: $($e.Exception.Message) $w0"; $e.Handled = $true })
$script:lyrFamily = Resolve-Font
$script:lyrWeight = $(if ($Cfg.bold) { [System.Windows.FontWeights]::Bold } else { [System.Windows.FontWeights]::Normal })
$script:dimOp = $(if ($Cfg.dim) { 0.36 } else { 0.62 })
$TL1.FontFamily = $script:lyrFamily; $TL1.FontWeight = $script:lyrWeight; $TL2.FontFamily = $script:lyrFamily
if ($Cfg.mode -eq 'jendela' -or $Cfg.mode -eq 'minimal') { $Cfg.floatStyle = $Cfg.mode }
$script:styled = $false
if ($Pengaturan) { $Win.Dispatcher.BeginInvoke([action] { Open-Settings }) | Out-Null }
$script:monKey = "$(if ($script:mon2) { $script:mon2.DeviceName + $script:mon2.Bounds })"
if (Dual) { $fm = Float-Mode; if ($fm) { $Cfg.floatStyle = $fm }; Log "Dua monitor: utama $(Mode-Name $Cfg.dualP), kedua $(Mode-Name $Cfg.dualS)" }
Apply-Style
if (Dual) { Place-WinMon }
Set-Idle 'Menghubungkan...' ''
$Timer.Start()
[void]$App.Run()
$GapRs.Close()
$Mutex.ReleaseMutex()
