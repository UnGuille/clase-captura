[CmdletBinding()]
param([ValidateSet('Check','Apply','Functions')][string]$Action='Check',
    [string]$AppDir, [string]$EstadoDir, [string]$PendingFile,
    [int]$ParentId=0, [switch]$NoReiniciar)
$ErrorActionPreference='Stop'
if (-not $AppDir) { $AppDir=$PSScriptRoot }

function Get-CapturaVersion([string]$Text) {
    $text=$Text.Trim()
    if ($text -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') { throw 'La versión publicada no tiene un formato válido.' }
    return [version]$text
}
function Get-CapturaApiHeaders {
    $headers=@{'User-Agent'='Captura-Updater';'Accept'='application/vnd.github+json'}
    # Sólo el runner utiliza su credencial efímera de lectura. Nunca se guarda
    # en archivos ni se envía a los servidores de descarga del instalador.
    if ($env:CI -eq 'true' -and $env:GITHUB_ACTIONS -eq 'true' -and $env:CAPTURA_CI_GITHUB_TOKEN) {
        $headers['Authorization']='Bearer '+$env:CAPTURA_CI_GITHUB_TOKEN
    }
    return $headers
}
function Get-CapturaRelease($Release) {
    if ($Release.draft -or $Release.prerelease -or $Release.tag_name -cnotmatch '^v\d+\.\d+\.\d+$') { throw 'Sólo se instalan versiones estables de Captura.' }
    $number=$Release.tag_name.Substring(1)
    $null=Get-CapturaVersion $number
    $name="Captura-$number-Setup-x64.exe"
    $setup=@($Release.assets | Where-Object { $_.name -ceq $name })
    $sums=@($Release.assets | Where-Object { $_.name -ceq 'SHA256SUMS.txt' })
    if ($setup.Count -ne 1 -or $sums.Count -ne 1) { throw 'La versión todavía no tiene todos sus archivos de instalación.' }
    $base='https://github.com/UnGuille/clase-captura/releases/download/v' + $number + '/'
    foreach ($asset in @($setup[0],$sums[0])) {
        if ($asset.browser_download_url -cne ($base+$asset.name) -or $asset.digest -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'No se pudo verificar el origen de los archivos de actualización.' }
    }
    if ($setup[0].size -lt 1024 -or $setup[0].size -gt 200MB -or $sums[0].size -gt 64KB) { throw 'El tamaño de la actualización no es válido.' }
    return [pscustomobject]@{version=$number;name=$name;url=$setup[0].browser_download_url;sha256=$setup[0].digest.Substring(7);size=[long]$setup[0].size;sumsUrl=$sums[0].browser_download_url;sumsHash=$sums[0].digest.Substring(7)}
}
function Test-CapturaChecksums([string]$Text,[string]$Name,[string]$Expected) {
    $entries=@([regex]::Matches($Text,'(?m)^([a-fA-F0-9]{64})  (\S+)\r?$') | Where-Object { $_.Groups[2].Value -ceq $Name })
    if ($entries.Count -ne 1 -or $entries[0].Groups[1].Value.ToLowerInvariant() -cne $Expected) { throw 'El SHA-256 publicado no coincide. No se ejecutó la actualización.' }
}
function Assert-CapturaFolder([string]$Folder) {
    $resolved=[IO.Path]::GetFullPath($Folder).TrimEnd('\')
    if (-not (Test-Path -LiteralPath (Join-Path $resolved 'ClaseCaptura.ahk') -PathType Leaf) -or -not (Test-Path -LiteralPath (Join-Path $resolved 'VERSION') -PathType Leaf)) { throw 'No se reconoció la carpeta de instalación de Captura.' }
    $probe=[IO.DirectoryInfo]::new($resolved)
    while ($probe) {
        if (Test-Path -LiteralPath (Join-Path $probe.FullName '.git')) { throw 'Esta copia se administra con Git. Usa el instalador para recibir actualizaciones automáticas.' }
        $probe=$probe.Parent
    }
    return $resolved
}
function Get-CapturaPending([string]$Path,[string]$Folder) {
    $pending=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $number=[string]$pending.version
    $null=Get-CapturaVersion $number
    $expectedName="Captura-$number-Setup-x64.exe"
    if ($pending.app -cne 'Captura' -or $pending.sha256 -cnotmatch '^[a-f0-9]{64}$' -or [IO.Path]::GetFileName([string]$pending.file) -cne $expectedName) { throw 'Los datos de actualización no son válidos.' }
    $directory=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Path))
    $file=[IO.Path]::GetFullPath([string]$pending.file)
    if ([IO.Path]::GetDirectoryName($file) -ne $directory -or [IO.Path]::GetFullPath([string]$pending.target) -ne [IO.Path]::GetFullPath($Folder)) { throw 'La actualización corresponde a otra ubicación.' }
    if ((Get-Item -LiteralPath $file).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'El instalador apunta a otra ubicación.' }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -cne $pending.sha256) { throw 'El instalador cambió después de descargarlo. Vuelve a comprobar las actualizaciones.' }
    return $pending
}
function Publish-CapturaUpdate([string]$State,[string]$Message,[string]$Version='') {
    $text="[estado]`r`nstate=$State`r`nmessage="+($Message -replace '[\r\n]+',' ')+"`r`nversion=$Version`r`ntarget=$AppDir`r`n"
    $path=Join-Path $EstadoDir 'estado.ini'
    $temp=$path+'.tmp'
    for ($attempt=0;$attempt -lt 25;$attempt++) {
        try { [IO.File]::WriteAllText($temp,$text,[Text.Encoding]::Unicode); Move-Item -LiteralPath $temp -Destination $path -Force; return }
        catch { if ($attempt -eq 24) { throw }; Start-Sleep -Milliseconds 80 }
    }
}
function Receive-CapturaUpdate([string]$Url,[string]$Destination) {
    $client=[Net.WebClient]::new()
    $client.Headers['User-Agent']='Captura-Updater'
    try {
        $task=$client.DownloadFileTaskAsync([uri]$Url,$Destination)
        $began=Get-Date
        while (-not $task.IsCompleted) {
            if (((Get-Date)-$began).TotalMinutes -gt 5 -or (Test-Path -LiteralPath (Join-Path $EstadoDir 'cancelar'))) { $client.CancelAsync(); throw 'La descarga no terminó. Puedes volver a intentarlo; Captura sigue disponible.' }
            Start-Sleep -Milliseconds 150
        }
        [void]$task.GetAwaiter().GetResult()
    } finally { $client.Dispose() }
}
function Quote-CapturaArgument([string]$Value) { return '"'+(($Value -replace '(\\*)"','$1$1\"') -replace '(\\+)$','$1$1')+'"' }
function Start-CapturaAfterUpdate([string]$Folder) {
    $launcher=Join-Path $Folder 'Iniciar.ps1'
    if (Test-Path -LiteralPath $launcher) {
        $arguments='-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File '+(Quote-CapturaArgument $launcher)+' -SinActualizar'
        [void](Start-Process -FilePath (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $arguments -WorkingDirectory $Folder -WindowStyle Hidden -PassThru)
    }
}
if ($Action -eq 'Functions') { return }
if (-not $EstadoDir) { $EstadoDir=Join-Path $env:LOCALAPPDATA ('ClaseCaptura\actualizaciones\'+[guid]::NewGuid().ToString('N')) }
[void][IO.Directory]::CreateDirectory($EstadoDir)
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$restart=$false
$updateMutex=$null
$ownsMutex=$false
try {
    $AppDir=Assert-CapturaFolder $AppDir
    if ($Action -eq 'Check') {
        Publish-CapturaUpdate 'checking' 'Buscando una versión nueva…'
        $current=Get-CapturaVersion ([IO.File]::ReadAllText((Join-Path $AppDir 'VERSION')))
        $apiHeaders=Get-CapturaApiHeaders
        $release=Invoke-RestMethod -Uri 'https://api.github.com/repos/UnGuille/clase-captura/releases/latest' -Headers $apiHeaders -TimeoutSec 25
        $package=Get-CapturaRelease $release
        if ((Get-CapturaVersion $package.version) -le $current) { Publish-CapturaUpdate 'current' 'Tienes la versión más reciente.' $current.ToString(3); exit 0 }
        Publish-CapturaUpdate 'downloading' ('Descargando Captura '+$package.version+'…') $package.version
        $sums=Join-Path $EstadoDir 'SHA256SUMS.txt'
        Receive-CapturaUpdate $package.sumsUrl $sums
        if ((Get-FileHash -LiteralPath $sums -Algorithm SHA256).Hash.ToLowerInvariant() -cne $package.sumsHash) { throw 'No se pudo verificar el archivo de sumas SHA-256.' }
        Test-CapturaChecksums ([IO.File]::ReadAllText($sums)) $package.name $package.sha256
        $installerPath=Join-Path $EstadoDir $package.name
        Receive-CapturaUpdate $package.url $installerPath
        if ((Get-Item -LiteralPath $installerPath).Length -ne $package.size -or (Get-FileHash -LiteralPath $installerPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $package.sha256) { throw 'La descarga no coincide con el instalador publicado. No se ejecutó.' }
        $pending=@{app='Captura';version=$package.version;file=$installerPath;sha256=$package.sha256;target=$AppDir}
        [IO.File]::WriteAllText((Join-Path $EstadoDir 'pendiente.json'),($pending | ConvertTo-Json),[Text.UTF8Encoding]::new($false))
        Publish-CapturaUpdate 'ready' ('Captura '+$package.version+' está lista. Se instalará al quedar libre y plegada.') $package.version
    } else {
        if (-not $PendingFile) { throw 'Faltan los datos de la actualización descargada.' }
        $pending=Get-CapturaPending $PendingFile $AppDir
        $hasher=[Security.Cryptography.SHA256]::Create()
        try { $identity=([BitConverter]::ToString($hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($AppDir.ToLowerInvariant())))).Replace('-','') } finally { $hasher.Dispose() }
        $updateMutex=[Threading.Mutex]::new($false,('Local\Captura.Update.'+$identity))
        try { $ownsMutex=$updateMutex.WaitOne(0) }
        catch [Threading.AbandonedMutexException] { $ownsMutex=$true }
        if (-not $ownsMutex) { throw 'Otra actualización está en curso.' }
        Publish-CapturaUpdate 'waiting' 'Esperando a que Captura termine de cerrarse…' $pending.version
        if ($ParentId -gt 0) {
            $parent=Get-Process -Id $ParentId -ErrorAction SilentlyContinue
            if ($parent -and -not $parent.WaitForExit(120000)) { throw 'Captura sigue abierta. No se interrumpió ninguna tarea ni se instaló la actualización.' }
        }
        $restart=$true
        $current=Get-CapturaVersion ([IO.File]::ReadAllText((Join-Path $AppDir 'VERSION')))
        if ((Get-CapturaVersion $pending.version) -le $current) { Publish-CapturaUpdate 'current' 'La instalación ya está actualizada.' $current.ToString(3); exit 0 }
        Publish-CapturaUpdate 'installing' ('Instalando Captura '+$pending.version+'…') $pending.version
        $argsList=@('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-','/NOCLOSEAPPLICATIONS',('/DIR='+$AppDir),('/LOG='+(Join-Path $EstadoDir 'instalador.log')))
        $native=Start-Process -FilePath $pending.file -ArgumentList (($argsList | ForEach-Object { Quote-CapturaArgument $_ }) -join ' ') -WindowStyle Hidden -PassThru
        $null=$native.Handle
        if (-not $native.WaitForExit(300000)) { $restart=$false; throw 'La instalación sigue en curso. Revisa el registro antes de volver a intentarlo.' }
        $native.WaitForExit()
        if ($native.ExitCode -ne 0 -and $native.ExitCode -ne 3010) { throw 'Windows no completó la actualización. Consulta Detalles o instala la nueva versión manualmente.' }
        $installed=Get-CapturaVersion ([IO.File]::ReadAllText((Join-Path $AppDir 'VERSION')))
        if ($installed -ne (Get-CapturaVersion $pending.version)) { throw 'No se confirmó la nueva versión instalada.' }
        Publish-CapturaUpdate 'installed' ('Captura '+$pending.version+' se instaló correctamente.') $pending.version
        # Sólo el instalador ya utilizado; las sesiones y los modelos no se tocan.
        Remove-Item -LiteralPath $pending.file -ErrorAction SilentlyContinue
    }
} catch {
    $_ | Out-String | Set-Content -LiteralPath (Join-Path $EstadoDir 'error.log') -Encoding UTF8
    $httpStatus=[int]$_.Exception.Response.StatusCode
    if ($Action -eq 'Check' -and $httpStatus -in @(403,429)) {
        Publish-CapturaUpdate 'deferred' 'GitHub limitó temporalmente las consultas. Volveremos a intentarlo más tarde; puedes seguir usando Captura.'
        exit 0
    }
    Publish-CapturaUpdate 'error' ('No se pudo actualizar. '+$_.Exception.Message)
    if ($Action -eq 'Apply' -and -not $NoReiniciar -and -not $restart -and $ParentId -gt 0) {
        try {
            $parent=Get-Process -Id $ParentId -ErrorAction SilentlyContinue
            $restart=(-not $parent -or $parent.WaitForExit(10000))
        } catch { $restart=$false }
    }
    exit 1
} finally {
    if ($ownsMutex) { $updateMutex.ReleaseMutex() }
    if ($updateMutex) { $updateMutex.Dispose() }
    if ($restart -and -not $NoReiniciar) { Start-CapturaAfterUpdate $AppDir }
}
