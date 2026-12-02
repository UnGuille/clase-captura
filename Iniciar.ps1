[CmdletBinding()]
param([switch]$SinInterfaz, [switch]$PrepararSolo, [switch]$ForzarRuntimeLocal, [switch]$SinActualizar)
$ErrorActionPreference = 'Stop'
$progressForm = $null
$progressLabel = $null
$launcherData = if ($env:CLASE_CAPTURA_DATA) { $env:CLASE_CAPTURA_DATA } else { Join-Path $env:LOCALAPPDATA 'ClaseCaptura' }
[void][IO.Directory]::CreateDirectory($launcherData)
function Show-Progress([string]$Text) {
    if ($SinInterfaz) { Write-Output $Text; return }
    if (-not $script:progressForm) {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $script:progressForm = [Windows.Forms.Form]::new()
        $script:progressForm.Text = 'Preparando Captura'
        $script:progressForm.ClientSize = [Drawing.Size]::new(420,130)
        $script:progressForm.FormBorderStyle = 'FixedDialog'
        $script:progressForm.StartPosition = 'CenterScreen'
        $script:progressForm.MaximizeBox = $false
        $script:progressForm.BackColor = [Drawing.Color]::FromArgb(15,15,15)
        $script:progressForm.ForeColor = [Drawing.Color]::WhiteSmoke
        $script:progressForm.Font = [Drawing.Font]::new('Segoe UI',11)
        $script:progressLabel = [Windows.Forms.Label]::new()
        $script:progressLabel.SetBounds(22,20,376,70)
        $script:progressForm.Controls.Add($script:progressLabel)
        $bar = [Windows.Forms.ProgressBar]::new()
        $bar.SetBounds(22,104,376,4)
        $bar.Style = 'Marquee'
        $script:progressForm.Controls.Add($bar)
        $script:progressForm.Show()
    }
    $script:progressLabel.Text = $Text
    [Windows.Forms.Application]::DoEvents()
    if ($script:progressForm.IsDisposed) { throw [OperationCanceledException]::new('Inicio cancelado. Puedes volver a abrir Captura.') }
}
function Test-Engine([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    try { return ([version]([Diagnostics.FileVersionInfo]::GetVersionInfo($Path).FileVersion) -ge [version]$runtime.minimum) } catch { return $false }
}
try {
    if (-not [Environment]::Is64BitOperatingSystem -or ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -and $env:PROCESSOR_ARCHITEW6432 -ne 'AMD64')) {
        throw 'Esta versión de Captura necesita Windows 10 u 11 con procesador Intel o AMD de 64 bits.'
    }
    $runtime = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'runtime.json') -Raw | ConvertFrom-Json
    $engine = Join-Path $PSScriptRoot 'runtime\AutoHotkey64.exe'
    if (-not (Test-Engine $engine) -and -not $ForzarRuntimeLocal) {
        foreach ($candidate in @((Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'),(Join-Path $env:LOCALAPPDATA 'Programs\AutoHotkey\v2\AutoHotkey64.exe'))) {
            if (Test-Engine $candidate) { $engine = $candidate; break }
        }
    }
    if (-not (Test-Engine $engine)) {
        Show-Progress 'Preparando el micrófono flotante. La primera vez necesita internet…'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $runtimeFolder = Join-Path $PSScriptRoot 'runtime'
        [void][IO.Directory]::CreateDirectory($runtimeFolder)
        $archive = Join-Path $runtimeFolder ('descarga-' + [guid]::NewGuid().ToString('N') + '.zip')
        $client = [Net.WebClient]::new()
        try {
            $download = $client.DownloadFileTaskAsync([uri]$runtime.url,$archive)
            $downloadStart = Get-Date
            while (-not $download.IsCompleted) {
                if (((Get-Date)-$downloadStart).TotalMinutes -gt 5) { $client.CancelAsync(); throw 'La descarga tardó demasiado. Comprueba internet y vuelve a abrir Captura.' }
                Show-Progress 'Descargando el componente oficial para abrir Captura…'
                Start-Sleep -Milliseconds 150
            }
            [void]$download.GetAwaiter().GetResult()
        } finally { $client.Dispose() }
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $runtime.sha256) {
            throw 'La descarga no coincide con su SHA-256 verificado. No se ejecutó. Vuelve a intentarlo.'
        }
        Show-Progress 'Descarga verificada. Abriendo Captura…'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($archive)
        try {
            $entry = $zip.GetEntry('AutoHotkey64.exe')
            if (-not $entry) { throw 'El archivo oficial no contiene el componente esperado.' }
            $engine = Join-Path $runtimeFolder 'AutoHotkey64.exe'
            $tempEngine = $engine + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$tempEngine,$false)
            Move-Item -LiteralPath $tempEngine -Destination $engine -Force
            foreach ($entry in $zip.Entries) {
                if ($entry.FullName -match '^(license|licence)\.txt$') {
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $runtimeFolder 'LICENSE-AutoHotkey.txt'),$true)
                }
            }
        } finally { $zip.Dispose() }
        if (-not (Test-Engine $engine)) { throw 'El componente descargado no es compatible con esta versión.' }
    }
    if ($PrepararSolo) { Write-Output $engine; exit 0 }
    $launch = [Diagnostics.ProcessStartInfo]::new()
    $launch.FileName = $engine
    $launch.Arguments = '"' + (Join-Path $PSScriptRoot 'ClaseCaptura.ahk') + '"'
    $launch.WorkingDirectory = $PSScriptRoot
    $launch.UseShellExecute = $false
    if ($SinActualizar) { $launch.EnvironmentVariables['CLASE_CAPTURA_SKIP_UPDATE_ONCE']='1' }
    [void][Diagnostics.Process]::Start($launch)
} catch {
    $errorMessage = $_.Exception.Message
    $_ | Out-String | Set-Content -LiteralPath (Join-Path $launcherData 'lanzador-error.log') -Encoding UTF8
    if ($SinInterfaz) { Write-Error $errorMessage -ErrorAction Continue }
    else {
        Add-Type -AssemblyName System.Windows.Forms
        [void][Windows.Forms.MessageBox]::Show(($errorMessage + "`n`nDetalles: " + (Join-Path $launcherData 'lanzador-error.log')),'No se pudo abrir Captura','OK','Warning')
    }
    exit 1
} finally {
    if ($archive -and (Test-Path -LiteralPath $archive)) { Remove-Item -LiteralPath $archive -ErrorAction SilentlyContinue }
    if ($progressForm) { $progressForm.Dispose() }
}
