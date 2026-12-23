' Membuka jendela Pengaturan Mini Lirik (Mini Lirik ikut dijalankan kalau belum berjalan).
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
If fso.FileExists(dir & "\MiniLirik.exe") Then
  sh.Run """" & dir & "\MiniLirik.exe"" -Pengaturan", 1, False
Else
  sh.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\mini-lirik.ps1"" -Pengaturan", 0, False
End If