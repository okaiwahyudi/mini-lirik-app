; Installer Mini Lirik (Inno Setup). Buat ulang setup.exe dengan: buat-setup.ps1
; Dipasang per pengguna (tanpa hak admin) ke %LOCALAPPDATA%\Programs\Mini Lirik.

#define AppVer "1.6.1"

[Setup]
AppId={{6E1F3C52-8B4A-4C7E-9F1D-2A7B5C3E9D41}
AppName=Mini Lirik
AppVersion={#AppVer}
AppVerName=Mini Lirik {#AppVer}
AppPublisher=Okai Wahyudi
AppCopyright=(c) 2026 Okai Wahyudi
VersionInfoCompany=Okai Wahyudi
VersionInfoCopyright=(c) 2026 Okai Wahyudi
VersionInfoDescription=Mini Lirik Setup - by Okai Wahyudi
AppComments=Lirik otomatis untuk Apple Music, Spotify, dan YouTube
DefaultDirName={autopf}\Mini Lirik
DisableProgramGroupPage=yes
DisableWelcomePage=no
PrivilegesRequired=lowest
OutputDir=output
OutputBaseFilename=MiniLirik-Setup-{#AppVer}
; ikon setup.exe dan aplikasi memakai logo Mini Lirik (mini-lirik.ico)
SetupIconFile=mini-lirik.ico
UninstallDisplayIcon={app}\MiniLirik.exe
UninstallDisplayName=Mini Lirik
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
WizardImageFile=wizard-besar-1x.bmp,wizard-besar-2x.bmp
WizardSmallImageFile=wizard-kecil-55.bmp,wizard-kecil-110.bmp
MinVersion=10.0.17763
CloseApplications=no

[Languages]
Name: "id"; MessagesFile: "compiler:Default.isl"

[Messages]
SetupAppTitle=Pemasangan
SetupWindowTitle=Pemasangan - %1
UninstallAppTitle=Copot
UninstallAppFullTitle=Copot %1
ConfirmTitle=Konfirmasi
ErrorTitle=Kesalahan
SetupLdrStartupMessage=Ini akan memasang %1. Lanjutkan?
ExitSetupTitle=Keluar
ExitSetupMessage=Pemasangan belum selesai. Kalau keluar sekarang, program tidak akan terpasang.%n%nKeluar dari pemasangan?
ButtonBack=< &Kembali
ButtonNext=&Lanjut >
ButtonInstall=&Pasang
ButtonOK=OK
ButtonCancel=Batal
ButtonYes=&Ya
ButtonNo=&Tidak
ButtonFinish=&Selesai
ButtonBrowse=&Telusuri...
ButtonWizardBrowse=T&elusuri...
BrowseDialogTitle=Pilih Folder
BrowseDialogLabel=Pilih folder di daftar bawah, lalu klik OK.
WelcomeLabel1=Selamat datang di pemasangan [name]
WelcomeLabel2=Ini akan memasang [name/ver] di komputermu.%n%nMini Lirik menampilkan lirik lagu yang sedang diputar Apple Music, Spotify, atau YouTube di browser, lengkap dengan sampul album, kontrol putar, dan mode layar penuh. Mini Lirik muncul sendiri saat lagu diputar.%n%nDibuat oleh Okai Wahyudi.%n%nYang dibutuhkan: Windows 10 (versi 1809 atau lebih baru) atau Windows 11.
WizardSelectDir=Pilih Lokasi Pemasangan
SelectDirDesc=Di mana [name] akan dipasang?
SelectDirLabel3=[name] akan dipasang di folder berikut.
SelectDirBrowseLabel=Klik Lanjut untuk melanjutkan. Untuk memilih folder lain, klik Telusuri.
DiskSpaceGBLabel=Butuh ruang kosong minimal [gb] GB.
DiskSpaceMBLabel=Butuh ruang kosong minimal [mb] MB.
DirExistsTitle=Folder Sudah Ada
DirExists=Folder:%n%n%1%n%nsudah ada. Tetap pasang di folder itu?
DirDoesntExistTitle=Folder Belum Ada
DirDoesntExist=Folder:%n%n%1%n%nbelum ada. Buat folder itu?
WizardSelectTasks=Pilihan Tambahan
SelectTasksDesc=Apa saja yang perlu disiapkan?
SelectTasksLabel2=Pilih yang kamu inginkan, lalu klik Lanjut.
WizardReady=Siap Dipasang
ReadyLabel1=[name] siap dipasang di komputermu.
ReadyLabel2a=Klik Pasang untuk mulai, atau Kembali untuk mengubah pilihan.
ReadyLabel2b=Klik Pasang untuk mulai.
ReadyMemoDir=Lokasi pemasangan:
ReadyMemoTasks=Pilihan tambahan:
WizardPreparing=Bersiap Memasang
PreparingDesc=Menyiapkan pemasangan [name].
WizardInstalling=Memasang
InstallingLabel=Tunggu sebentar, [name] sedang dipasang.
FinishedHeadingLabel=Pemasangan [name] selesai
FinishedLabelNoIcons=[name] sudah terpasang di komputermu.
FinishedLabel=[name] sudah terpasang. Biarkan pilihan di bawah tercentang untuk langsung membuka Pengaturan. Nanti buka lewat Start Menu, atau cukup putar lagu di Apple Music, Spotify, atau YouTube: Mini Lirik muncul sendiri.%n%nTerima kasih sudah memakai Mini Lirik.%nby Okai Wahyudi
ClickFinish=Klik Selesai untuk menutup.
ClickNext=Klik Lanjut untuk melanjutkan, atau Batal untuk keluar dari pemasangan.
RunEntryExec=Jalankan %1
StatusClosingApplications=Menutup aplikasi...
StatusExtractFiles=Menyalin file...
StatusCreateIcons=Membuat shortcut...
StatusRunProgram=Menyelesaikan pemasangan...
StatusRollback=Membatalkan perubahan...
ConfirmUninstall=Yakin ingin menghapus %1 beserta pengaturan dan cache-nya?
UninstallStatusLabel=Tunggu sebentar, %1 sedang dihapus dari komputermu.
UninstalledAll=%1 sudah dihapus dari komputermu.
UninstalledMost=%1 sudah dicopot.%n%nAda beberapa file yang tidak bisa dihapus; hapus manual kalau perlu.
WizardUninstalling=Mencopot
StatusUninstalling=Mencopot %1...
AdditionalIcons=Shortcut tambahan:
CreateDesktopIcon=Buat shortcut di &desktop

[Tasks]
Name: "autostart"; Description: "Jalankan Mini Lirik otomatis saat Windows menyala (disarankan)"; GroupDescription: "Pilihan tambahan:"
Name: "desktopicon"; Description: "Buat shortcut di desktop"; GroupDescription: "Pilihan tambahan:"; Flags: unchecked

[Files]
Source: "..\otomatis\MiniLirik.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\otomatis\mini-lirik.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\otomatis\Mulai Mini Lirik.vbs"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\otomatis\Pengaturan Mini Lirik.vbs"; DestDir: "{app}"; Flags: ignoreversion
Source: "mini-lirik.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "berhenti.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Mini Lirik"; Filename: "{app}\MiniLirik.exe"; WorkingDir: "{app}"; Comment: "Lirik otomatis untuk Apple Music, Spotify, dan YouTube"
Name: "{userprograms}\Pengaturan Mini Lirik"; Filename: "{app}\MiniLirik.exe"; Parameters: "-Pengaturan"; WorkingDir: "{app}"; Comment: "Atur tampilan Mini Lirik"
Name: "{userdesktop}\Mini Lirik"; Filename: "{app}\MiniLirik.exe"; WorkingDir: "{app}"; Tasks: desktopicon
; nama yang sama dengan pilihan "Mulai bersama Windows" di Pengaturan, jadi keduanya tetap sejalan
Name: "{userstartup}\Mini Lirik"; Filename: "{app}\MiniLirik.exe"; WorkingDir: "{app}"; Comment: "Mini Lirik: lirik otomatis untuk Apple Music, Spotify, dan YouTube"; Tasks: autostart

[Run]
Filename: "{app}\MiniLirik.exe"; Parameters: "-Pengaturan"; WorkingDir: "{app}"; Description: "Jalankan Mini Lirik dan buka Pengaturan"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\berhenti.ps1"" -Dir ""{app}"" -Copot"; Flags: runhidden waituntilterminated; RunOnceId: "BerhentiMiniLirik"

[UninstallDelete]
Type: filesandordirs; Name: "{app}\cache"
Type: filesandordirs; Name: "{app}\font"
Type: files; Name: "{app}\log.txt"
Type: files; Name: "{app}\pengaturan.json"
Type: dirifempty; Name: "{app}"

[Code]
// Hentikan Mini Lirik yang sedang berjalan sebelum file diganti, supaya versi baru yang jalan setelah pemasangan.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Rc: Integer;
begin
  ExtractTemporaryFile('berhenti.ps1');
  Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + ExpandConstant('{tmp}\berhenti.ps1') + '" -Dir "' + ExpandConstant('{app}') + '" -Semua',
    '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Result := '';
end;
