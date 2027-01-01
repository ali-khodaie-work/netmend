// Netmend desktop launcher: a small WinExe with an embedded brand icon that starts the
// PowerShell UI without showing a console window. Compiled by Install.ps1 with the .NET
// Framework C# compiler (C# 5 compatible).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Netmend")]
[assembly: AssemblyDescription("Netmend — automatic internet repair")]
[assembly: AssemblyProduct("Netmend")]
[assembly: AssemblyCompany("Netmend")]
[assembly: AssemblyVersion("2.2.0.0")]
[assembly: AssemblyFileVersion("2.2.0.0")]

namespace NetmendLauncher
{
    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
            string root = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(Path.Combine(root, "src"), "Netmend.ps1");
            if (!File.Exists(script))
            {
                MessageBox.Show(
                    "فایل‌های برنامه پیدا نشدند. لطفاً Netmend را دوباره نصب کنید.\n" + script,
                    "Netmend",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
                return 1;
            }

            string powershell = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.System),
                @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(powershell)) { powershell = "powershell.exe"; }

            string arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + script + "\"";
            ProcessStartInfo psi = new ProcessStartInfo(powershell, arguments);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = root;
            try
            {
                Process.Start(psi);
                return 0;
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "اجرای Netmend ناموفق بود:\n" + ex.Message,
                    "Netmend",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
                return 1;
            }
        }
    }
}
