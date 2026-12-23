' Menjalankan Mini Lirik di latar belakang tanpa jendela konsol.
' Memakai MiniLirik.exe kalau ada (logo Mini Lirik), kalau tidak lewat PowerShell.
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
If fso.FileExists(dir & "\MiniLirik.exe") Then
  sh.Run """" & dir & "\MiniLirik.exe""", 1, False
Else
  sh.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\mini-lirik.ps1""", 0, False
End If