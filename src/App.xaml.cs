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
            var start = new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = true, Verb = "runas" };
            try { Process.Start(start); } catch { }
            Shutdown();
            return;
        }
        var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PortalPlay");
        Directory.CreateDirectory(root);
        Extract("PortalPlay.Assets.PortalPlay.ps1", Path.Combine(root, "PortalPlay.ps1"), required: true);
        Extract("PortalPlay.Assets.usque.exe", Path.Combine(root, "usque.exe"), required: false);
        Extract("PortalPlay.Assets.wintun.dll", Path.Combine(root, "wintun.dll"), required: false);
        var psi = new ProcessStartInfo("powershell.exe")
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            WorkingDirectory = root
        };
        psi.ArgumentList.Add("-NoLogo"); psi.ArgumentList.Add("-NoProfile");
        psi.ArgumentList.Add("-ExecutionPolicy"); psi.ArgumentList.Add("Bypass");
        psi.ArgumentList.Add("-File"); psi.ArgumentList.Add(Path.Combine(root, "PortalPlay.ps1"));
        try { Process.Start(psi); }
        catch (Exception ex) { MessageBox.Show(ex.Message, "Portal Play", MessageBoxButton.OK, MessageBoxImage.Error); }
        Shutdown();
    }

    private static void Extract(string resource, string path, bool required)
    {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resource);
        if (stream is null) { if (required) throw new FileNotFoundException("Missing embedded resource: " + resource); return; }
        using var output = File.Create(path);
        stream.CopyTo(output);
    }
}
