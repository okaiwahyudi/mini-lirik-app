// Peluncur Mini Lirik: menjalankan mini-lirik.ps1 di dalam proses ini (bukan powershell.exe),
// jadi di Task Manager, taskbar, dan Alt+Tab tampil "Mini Lirik" dengan logonya sendiri.
// Dikompilasi dengan csc bawaan Windows (.NET Framework 4): lihat buat-exe.ps1
using System;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Management.Automation;
using System.Management.Automation.Runspaces;

[assembly: AssemblyTitle("Mini Lirik")]
[assembly: AssemblyDescription("Mini Lirik - lirik otomatis untuk Apple Music, Spotify, dan YouTube")]
[assembly: AssemblyProduct("Mini Lirik")]
[assembly: AssemblyCompany("Okai Wahyudi")]
[assembly: AssemblyCopyright("(c) 2026 Okai Wahyudi")]
[assembly: AssemblyVersion("1.3.0.0")]
[assembly: AssemblyFileVersion("1.3.0.0")]

static class Program
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern int SetCurrentProcessExplicitAppUserModelID(string id);

    static void Log(string dir, string m)
    {
        try { File.AppendAllText(Path.Combine(dir, "log.txt"), DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  [exe] " + m + Environment.NewLine); }
        catch { }
    }

    [STAThread]
    static int Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string ps1 = Path.Combine(dir, "mini-lirik.ps1");
        try { SetCurrentProcessExplicitAppUserModelID("OkaiWahyudi.MiniLirik"); } catch { }
        if (!File.Exists(ps1)) { Log(dir, "mini-lirik.ps1 tidak ditemukan di " + dir); return 2; }

        var iss = InitialSessionState.CreateDefault();
        // hanya untuk proses ini; pengaturan PowerShell di Windows tidak diubah
        iss.ExecutionPolicy = Microsoft.PowerShell.ExecutionPolicy.Bypass;
        iss.ApartmentState = ApartmentState.STA;
        iss.ThreadOptions = PSThreadOptions.UseCurrentThread;
        try
        {
            using (var rs = RunspaceFactory.CreateRunspace(iss))
            {
                rs.ApartmentState = ApartmentState.STA;
                rs.ThreadOptions = PSThreadOptions.UseCurrentThread;
                rs.Open();
                using (var ps = PowerShell.Create())
                {
                    ps.Runspace = rs;
                    ps.AddCommand(ps1);
                    foreach (var a in args)
                    {
                        if (string.Equals(a.TrimStart('-', '/'), "Pengaturan", StringComparison.OrdinalIgnoreCase)) ps.AddParameter("Pengaturan");
                    }
                    ps.Invoke();
                    if (ps.HadErrors)
                        foreach (var e in ps.Streams.Error) Log(dir, e.ToString() + " " + e.InvocationInfo.PositionMessage);
                }
            }
        }
        catch (Exception ex) { Log(dir, ex.ToString()); return 1; }
        return 0;
    }
}
