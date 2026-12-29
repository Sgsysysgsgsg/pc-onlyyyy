# Portal Play - Windows x64 one-button tunnel launcher
# Requires: usque.exe (x64) and the matching official Wintun x64 DLL.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing

$script:proc = $null
$script:endpoint = $null
$script:endpointRoute = $false
$script:tunnelIfIndex = $null
$script:splitRoutes = @()
$script:oldDns = $null
$script:logOut = Join-Path $PSScriptRoot 'usque.stdout.log'
$script:logErr = Join-Path $PSScriptRoot 'usque.stderr.log'
$script:tunnelAdapterName = 'PortalPlay'
$script:physicalIfIndex = $null
$script:ownedRoutes = @()
$script:createdAdapterPnpId = $null

function Ensure-Route([string]$Prefix, [int]$IfIndex, [string]$NextHop, [int]$Metric) {
    $existing = @(Get-NetRoute -DestinationPrefix $Prefix -InterfaceIndex $IfIndex -PolicyStore ActiveStore -ErrorAction SilentlyContinue)
    $match = $existing | Where-Object { $_.NextHop -eq $NextHop } | Select-Object -First 1
    if ($match) {
        Write-AppLog "Reusing existing route $Prefix on interface $IfIndex; it will not be removed on disconnect."
        return [pscustomobject]@{ Route = $match; Created = $false }
    }
    if ($existing.Count -gt 0) {
        throw "يوجد مسار متعارض بالفعل للعنوان $Prefix على واجهة الشبكة $IfIndex. افصل أي VPN آخر ثم أعد المحاولة."
    }
    $created = New-NetRoute -DestinationPrefix $Prefix -InterfaceIndex $IfIndex -NextHop $NextHop -RouteMetric $Metric -PolicyStore ActiveStore -ErrorAction Stop
    return [pscustomobject]@{ Route = $created; Created = $true }
}

function Write-AppLog([string]$Message) {
    Add-Content -LiteralPath (Join-Path $PSScriptRoot 'portalplay.log') -Value "[$(Get-Date -Format o)] $Message"
}

function Restore-Dns {
    if ($null -ne $script:oldDns -and $null -ne $script:tunnelIfIndex) {
        try {
            $alias = (Get-NetAdapter -InterfaceIndex $script:tunnelIfIndex -ErrorAction Stop).Name
            $servers = @($script:oldDns)
            if ($servers.Count -gt 0) {
                Set-DnsClientServerAddress -InterfaceAlias $alias -ServerAddresses $servers -ErrorAction Stop
            } else {
                Set-DnsClientServerAddress -InterfaceAlias $alias -ResetServerAddresses -ErrorAction Stop
            }
        } catch { Write-AppLog "DNS restore: $($_.Exception.Message)" }
    }
    $script:oldDns = $null
}

function Stop-Tunnel {
    # Stop the engine first, then remove only routes created by Portal Play.
    if ($script:proc) {
        try {
            if (-not $script:proc.HasExited) {
                $script:proc.Kill()
                $script:proc.WaitForExit(5000) | Out-Null
            }
        } catch { Write-AppLog "Process stop: $($_.Exception.Message)" }
    }

    foreach ($owned in @($script:ownedRoutes)) {
        try {
            if ($null -ne $owned -and $null -ne $owned.InterfaceIndex) {
                Get-NetRoute -DestinationPrefix $owned.DestinationPrefix -InterfaceIndex $owned.InterfaceIndex -PolicyStore ActiveStore -ErrorAction SilentlyContinue |
                    Where-Object { $_.NextHop -eq $owned.NextHop } |
                    Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
            }
        } catch { Write-AppLog "Owned route cleanup: $($_.Exception.Message)" }
    }
    $script:ownedRoutes = @()
    Restore-Dns

    # Remove only the Wintun device created during this connection.
    if (-not [string]::IsNullOrWhiteSpace($script:createdAdapterPnpId)) {
        try {
            $pnpId = $script:createdAdapterPnpId
            $null = & pnputil.exe /remove-device $pnpId 2>&1
            Write-AppLog "Removed this session's Wintun device: $pnpId"
        } catch { Write-AppLog "Wintun device cleanup: $($_.Exception.Message)" }
    }
    $script:createdAdapterPnpId = $null

    $script:proc = $null
    $script:endpoint = $null
    $script:endpointRoute = $false
    $script:tunnelIfIndex = $null
    $script:splitRoutes = @()
    $script:physicalIfIndex = $null
}

function Start-Tunnel {
    $engine = Join-Path $PSScriptRoot 'usque.exe'
    $dll = Join-Path $PSScriptRoot 'wintun.dll'
    $configPath = Join-Path $PSScriptRoot 'config.json'
    if (-not (Test-Path -LiteralPath $engine)) { throw 'ملف usque.exe غير موجود.' }
    if (-not (Test-Path -LiteralPath $dll)) { throw 'ملف Wintun x64 غير موجود. أضف wintun.dll من الحزمة الرسمية لإصدار AMD64.' }

    # Verify the bundled DLL is AMD64 (PE machine 0x8664), not ARM64.
    $fs = [System.IO.File]::OpenRead($dll)
    try {
        $br = [System.IO.BinaryReader]::new($fs)
        if ($br.ReadUInt16() -ne 0x5A4D) { throw 'ملف wintun.dll غير صالح.' }
        $fs.Position = 0x3C
        $peOffset = $br.ReadInt32()
        $fs.Position = $peOffset
        if ($br.ReadUInt32() -ne 0x00004550) { throw 'ملف wintun.dll ليس PE صالحًا.' }
        $machine = $br.ReadUInt16()
        if ($machine -ne 0x8664) { throw 'معمارية wintun.dll غير متوافقة. المطلوب AMD64 / x64.' }
    } finally { $fs.Dispose() }

    if (-not (Test-Path -LiteralPath $configPath)) {
        Write-AppLog 'No config found; starting usque registration.'
        # Registration is interactive: open its own visible console only after Connect is clicked.
        # Wait for the user to accept the terms; when usque exits, this console closes and
        # the hidden launcher continues into tunnel startup and the WPF app remains visible.
        $reg = Start-Process -FilePath $engine -ArgumentList 'register' `
            -WorkingDirectory $PSScriptRoot -Wait -PassThru -WindowStyle Normal
        if ($reg.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $configPath)) {
            throw "فشل التسجيل (exit code: $($reg.ExitCode)). راجع سجل المحرك."
        }
    }

    $cfg = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    $ip = [string]$cfg.endpoint_v4
    $parsedEndpoint = $null
    if ([string]::IsNullOrWhiteSpace($ip) -or -not [System.Net.IPAddress]::TryParse($ip, [ref]$parsedEndpoint) -or $parsedEndpoint.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
        throw 'عنوان endpoint_v4 غير صالح داخل config.json.'
    }

    $physical = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
        Where-Object { $_.NextHop -and $_.NextHop -ne '0.0.0.0' } |
        Sort-Object RouteMetric, InterfaceMetric | Select-Object -First 1
    if (-not $physical) { throw 'لم يتم العثور على بوابة الإنترنت الحالية.' }
    $script:physicalIfIndex = [int]$physical.InterfaceIndex

    # Pin the MASQUE endpoint to the physical gateway so it cannot recurse into the tunnel.
    $endpointResult = Ensure-Route -Prefix "$ip/32" -IfIndex ([int]$physical.InterfaceIndex) -NextHop ([string]$physical.NextHop) -Metric 1
    if ($endpointResult.Created) { $script:ownedRoutes += $endpointResult.Route }
    $script:endpoint = $ip
    $script:endpointRoute = $endpointResult.Created

    $existingPnpIds = @(
        Get-NetAdapter -ErrorAction SilentlyContinue |
        ForEach-Object { [string]$_.PnpDeviceID } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    Remove-Item -LiteralPath $script:logOut,$script:logErr -Force -ErrorAction SilentlyContinue
    $script:proc = Start-Process -FilePath $engine -ArgumentList @('nativetun','--interface-name',$script:tunnelAdapterName) -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput $script:logOut -RedirectStandardError $script:logErr

    $adapter = $null
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 500
        if ($script:proc.HasExited) {
            $code = $script:proc.ExitCode
            throw "محرك النفق توقف (exit code: $code). راجع usque.stderr.log و usque.stdout.log."
        }
        $adapter = Get-NetAdapter -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Status -eq 'Up' -and
                $_.InterfaceDescription -match 'Wintun|WireGuard' -and
                ([string]$_.PnpDeviceID) -notin $existingPnpIds
            } |
            Select-Object -First 1
        if (-not $adapter) {
            $adapter = Get-NetAdapter -Name $script:tunnelAdapterName -ErrorAction SilentlyContinue |
                Where-Object Status -eq 'Up' | Select-Object -First 1
        }
        if ($adapter) {
            if ([string]$adapter.PnpDeviceID -and ([string]$adapter.PnpDeviceID) -notin $existingPnpIds) {
                $script:createdAdapterPnpId = [string]$adapter.PnpDeviceID
            }
            break
        }
    }
    if (-not $adapter) { throw 'انتهت مهلة انتظار واجهة Portal Play الافتراضية. لم يتم تفعيل الاتصال.' }
    $script:tunnelIfIndex = [int]$adapter.ifIndex

    $script:oldDns = @(Get-DnsClientServerAddress -InterfaceIndex $script:tunnelIfIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        ForEach-Object { $_.ServerAddresses } | Where-Object { $_ })

    $routeA = Ensure-Route -Prefix '0.0.0.0/1' -IfIndex $script:tunnelIfIndex -NextHop '0.0.0.0' -Metric 5
    if ($routeA.Created) { $script:ownedRoutes += $routeA.Route }
    $routeB = Ensure-Route -Prefix '128.0.0.0/1' -IfIndex $script:tunnelIfIndex -NextHop '0.0.0.0' -Metric 5
    if ($routeB.Created) { $script:ownedRoutes += $routeB.Route }
    Set-DnsClientServerAddress -InterfaceIndex $script:tunnelIfIndex -ServerAddresses @('1.1.1.1','1.0.0.1') -ErrorAction Stop

    Start-Sleep -Seconds 2
    $trace = Invoke-WebRequest -Uri 'https://www.cloudflare.com/cdn-cgi/trace' -UseBasicParsing -TimeoutSec 12 -ErrorAction Stop
    if ($trace.StatusCode -ne 200 -or $trace.Content -notmatch '(?m)^warp=on\s*$') {
        throw 'واجهة النفق بدأت، لكن اختبار الخروج عبر النفق لم يؤكد اتصالًا صالحًا.'
    }
    Write-AppLog 'Tunnel connected and trace check passed.'
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Portal Play" Width="360" Height="480" Background="#080A12"
        ResizeMode="CanMinimize" WindowStartupLocation="CenterScreen">
  <StackPanel VerticalAlignment="Center">
    <Grid Name="Orb" Width="280" Height="280" Cursor="Hand" Background="Transparent">
      <Ellipse Name="Ring" Width="180" Height="180" Fill="#141824" Stroke="#323848" StrokeThickness="4">
        <Ellipse.Effect><DropShadowEffect x:Name="Glow" Color="#00C8FF" ShadowDepth="0" BlurRadius="70" Opacity="0"/></Ellipse.Effect>
      </Ellipse>
      <Image Name="Icon" Width="88" Height="88" Opacity="0.35"/>
    </Grid>
    <TextBlock Name="Status" Foreground="White" FontSize="20" HorizontalAlignment="Center" FlowDirection="RightToLeft"/>
  </StackPanel>
</Window>
"@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$orb = $win.FindName('Orb'); $ring = $win.FindName('Ring'); $glow = $win.FindName('Glow')
$icon = $win.FindName('Icon'); $status = $win.FindName('Status')

$color = $null; $grey = $null
$exe = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxPlayerBeta.exe", "${env:ProgramFiles(x86)}\Roblox\Versions\*\RobloxPlayerBeta.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($exe) {
    $robloxIcon = [System.Drawing.Icon]::ExtractAssociatedIcon($exe.FullName)
    $h = $robloxIcon.Handle
    $color = [Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($h, [Windows.Int32Rect]::Empty, [Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
    $grey = New-Object Windows.Media.Imaging.FormatConvertedBitmap($color, [Windows.Media.PixelFormats]::Gray8, $null, 0)
    # Use Roblox's installed application icon in the title bar and Windows taskbar.
    $win.Icon = $color
    $win.TaskbarItemInfo = New-Object System.Windows.Shell.TaskbarItemInfo
    $robloxIcon.Dispose()
}
function Set-State([int]$state) {
    $status.Text = @('اضغط للتشغيل', 'بيتصل…', 'متصل ✓ افتح روبلوكس')[$state]
    $ring.Stroke = [Windows.Media.BrushConverter]::new().ConvertFromString(@('#323848', '#00607A', '#00C8FF')[$state])
    $icon.Source = if ($state -eq 2) { $color } else { $grey }
    $icon.Opacity = if ($state -eq 2) { 1 } else { 0.35 }
    if ($state -eq 2) {
        $pulse = New-Object Windows.Media.Animation.DoubleAnimation(0.45, 1, [Windows.Duration][TimeSpan]::FromSeconds(1.2))
        $pulse.AutoReverse = $true; $pulse.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
        $glow.BeginAnimation([Windows.Media.Effects.DropShadowEffect]::OpacityProperty, $pulse)
    } else { $glow.BeginAnimation([Windows.Media.Effects.DropShadowEffect]::OpacityProperty, $null) }
}
$orb.Add_MouseLeftButtonUp({
    if ($script:proc) { Stop-Tunnel; Set-State 0; return }
    Set-State 1
    $win.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Background)
    try { Start-Tunnel; Set-State 2 }
    catch {
        $msg = $_.Exception.Message
        Write-AppLog "Connect failed: $msg"
        Stop-Tunnel; Set-State 0
        [Windows.MessageBox]::Show($msg, 'Portal Play') | Out-Null
    }
})
$win.Add_Closing({ Stop-Tunnel })
Set-State 0
$win.ShowDialog() | Out-Null
