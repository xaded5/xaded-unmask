// Xaded Unmask launcher: unpacks the app's files and starts it
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("Xaded Unmask")]
[assembly: AssemblyProduct("Xaded Unmask")]
[assembly: AssemblyCompany("xadedd")]
[assembly: AssemblyVersion("1.4.2.0")]
[assembly: AssemblyFileVersion("1.4.2.0")]

class Launcher
{
    // Clean uninstall: waits for the app to close, then deletes only the files this launcher unpacked.
    // The Quarantine folder is never touched.
    static void Cleanup(string pid)
    {
        int id;
        if (int.TryParse(pid, out id)) { try { Process.GetProcessById(id).WaitForExit(60000); } catch (Exception) { } }
        string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "XadedChecker");
        foreach (string name in Assembly.GetExecutingAssembly().GetManifestResourceNames())
        {
            try { File.Delete(Path.Combine(folder, name)); } catch (Exception) { }
        }
        try { Directory.Delete(folder); } catch (Exception) { } // only works if it is empty
    }

    // After an update: wait until the old version has closed, then remove the copy it left behind
    static void FinishUpdate(string pid)
    {
        int id;
        if (int.TryParse(pid, out id)) { try { Process.GetProcessById(id).WaitForExit(30000); } catch (Exception) { } }
        string old = Assembly.GetExecutingAssembly().Location + ".old";
        for (int i = 0; i < 20 && File.Exists(old); i++)
        {
            try { File.Delete(old); } catch (Exception) { System.Threading.Thread.Sleep(250); }
        }
    }

    [STAThread]
    static void Main(string[] args)
    {
        if (args.Length > 0 && args[0] == "--cleanup") { Cleanup(args.Length > 1 ? args[1] : ""); return; }
        if (args.Length > 0 && args[0] == "--updated") { FinishUpdate(args.Length > 1 ? args[1] : ""); args = new string[0]; }
        try
        {
            string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "XadedChecker");
            Directory.CreateDirectory(folder);
            Assembly me = Assembly.GetExecutingAssembly();
            foreach (string name in me.GetManifestResourceNames())
            {
                if (name.EndsWith(".bat")) continue; // the script stays inside the exe
                string target = Path.Combine(folder, name);
                try
                {
                    using (Stream source = me.GetManifestResourceStream(name))
                    using (FileStream file = File.Create(target))
                        source.CopyTo(file);
                }
                catch (IOException)
                {
                    // Already open in another copy of the app
                    if (!File.Exists(target)) throw;
                }
            }
            string script;
            using (StreamReader reader = new StreamReader(me.GetManifestResourceStream("pc_safety_check.bat")))
                script = reader.ReadToEnd();
            string powershell = Path.Combine(Environment.SystemDirectory, "WindowsPowerShell\\v1.0\\powershell.exe");
            ProcessStartInfo start = new ProcessStartInfo(powershell,
                "-NoProfile -STA -ExecutionPolicy Bypass -Command \"iex ([Console]::In.ReadToEnd())\"");
            start.UseShellExecute = false;
            start.CreateNoWindow = true;
            start.RedirectStandardInput = true;
            start.EnvironmentVariables["SELF"] = Path.Combine(folder, "pc_safety_check.bat");
            start.EnvironmentVariables["XADED_EXE"] = me.Location;
            if (args.Length > 0 && args[0] == "--quick") start.EnvironmentVariables["XADED_AUTO"] = "quick";
            else if (args.Length > 0) start.EnvironmentVariables["XADED_FILE"] = args[0];
            Process app = Process.Start(start);
            app.StandardInput.Write(script);
            app.StandardInput.Close();
            // If Windows or an antivirus blocks it, say so. Without this, nothing would happen at all.
            if (app.WaitForExit(12000) && app.ExitCode != 0)
                MessageBox.Show("Xaded Unmask was stopped while it was starting.\n\nThis can happen on a school or work PC that blocks scripts, or when an antivirus blocks PowerShell. Nothing on your PC was changed.", "Xaded Unmask");
        }
        catch (Exception error)
        {
            MessageBox.Show("Xaded Unmask could not start.\n\n" + error.Message, "Xaded Unmask");
        }
    }
}
