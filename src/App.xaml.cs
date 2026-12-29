using System.IO;
using System.Diagnostics;
using System.Reflection;
using System.Security.Principal;
using System.Windows;

namespace PortalPlay;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        if (!new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator))
        {
            try { Process.Start(new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = true, Verb = "runas" }); }
            catch { }
            Shutdown();
            return;
        }

        var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PortalPlay");
        Directory.CreateDirectory(root);
        Extract("PortalPlay.Assets.PortalPlay.ps1", Path.Combine(root, "PortalPlay.ps1"));
        Extract("PortalPlay.Assets.usque.exe", Path.Combine(root, "usque.exe"));
        Extract("PortalPlay.Assets.wintun.dll", Path.Combine(root, "wintun.dll"));

        var psi = new ProcessStartInfo("powershell.exe") { UseShellExecute = false, CreateNoWindow = true, WorkingDirectory = root };
        foreach (var arg in new[] { "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(root, "PortalPlay.ps1") })
            psi.ArgumentList.Add(arg);
        try { Process.Start(psi); }
        catch (Exception ex) { MessageBox.Show(ex.Message, "Portal Play", MessageBoxButton.OK, MessageBoxImage.Error); }
        Shutdown();
    }

    private static void Extract(string resource, string path)
    {
        using var input = Assembly.GetExecutingAssembly().GetManifestResourceStream(resource)
            ?? throw new FileNotFoundException("Embedded resource missing: " + resource);
        using var output = File.Create(path);
        input.CopyTo(output);
    }
}
