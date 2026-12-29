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
    # en archivos ni se envía a los servidores de descarga.
    if ($env:CI -eq 'true' -and $env:GITHUB_ACTIONS -eq 'true' -and $env:CAPTURA_CI_GITHUB_TOKEN) {
        $headers['Authorization']='Bearer '+$env:CAPTURA_CI_GITHUB_TOKEN
    }
    return $headers
}
function Get-CapturaRelease($Release) {
    if ($Release.draft -or $Release.prerelease -or $Release.tag_name -cnotmatch '^v\d+\.\d+\.\d+$') { throw 'Sólo se instalan versiones estables de Captura.' }
    $number=$Release.tag_name.Substring(1)
    $null=Get-CapturaVersion $number
    # El ZIP oficial, no el instalador: Windows puede impedir que se abra un programa sin firma.
    $name="Captura-$number-portable-x64.zip"
    $archive=@($Release.assets | Where-Object { $_.name -ceq $name })
    $sums=@($Release.assets | Where-Object { $_.name -ceq 'SHA256SUMS.txt' })
    if ($archive.Count -ne 1 -or $sums.Count -ne 1) { throw 'La versión todavía no tiene todos sus archivos.' }
    $base='https://github.com/UnGuille/clase-captura/releases/download/v' + $number + '/'
    foreach ($asset in @($archive[0],$sums[0])) {
        if ($asset.browser_download_url -cne ($base+$asset.name) -or $asset.digest -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'No se pudo verificar el origen de los archivos de actualización.' }
    }
    if ($archive[0].size -lt 1024 -or $archive[0].size -gt 200MB -or $sums[0].size -gt 64KB) { throw 'El tamaño de la actualización no es válido.' }
    return [pscustomobject]@{version=$number;name=$name;url=$archive[0].browser_download_url;sha256=$archive[0].digest.Substring(7);size=[long]$archive[0].size;sumsUrl=$sums[0].browser_download_url;sumsHash=$sums[0].digest.Substring(7)}
}
function Test-CapturaChecksums([string]$Text,[string]$Name,[string]$Expected) {
    $entries=@([regex]::Matches($Text,'(?m)^([a-fA-F0-9]{64})  (\S+)\r?$') | Where-Object { $_.Groups[2].Value -ceq $Name })
    if ($entries.Count -ne 1 -or $entries[0].Groups[1].Value.ToLowerInvariant() -cne $Expected) { throw 'El SHA-256 publicado no coincide. No se instaló la actualización.' }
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
    $expectedName="Captura-$number-portable-x64.zip"
    if ($pending.app -cne 'Captura' -or $pending.sha256 -cnotmatch '^[a-f0-9]{64}$' -or [IO.Path]::GetFileName([string]$pending.file) -cne $expectedName) { throw 'Los datos de actualización no son válidos.' }
    $directory=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Path))
    $file=[IO.Path]::GetFullPath([string]$pending.file)
    if ([IO.Path]::GetDirectoryName($file) -ne $directory -or [IO.Path]::GetFullPath([string]$pending.target) -ne [IO.Path]::GetFullPath($Folder)) { throw 'La actualización corresponde a otra ubicación.' }
    if ((Get-Item -LiteralPath $file).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'El paquete apunta a otra ubicación.' }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -cne $pending.sha256) { throw 'El paquete cambió después de descargarlo. Vuelve a comprobar las actualizaciones.' }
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
# Sólo lo que forma parte de Captura; nunca el entorno, los datos ni un ejecutable.
function Test-CapturaEntry([string]$Name) {
    if ($Name -match '[:*?"<>|\x00-\x1f]' -or $Name -match '(^|/)\.\.?(/|$)' -or $Name -match '//|[. ](/|$)') { return $false }
    if ($Name -match '^(assets|docs)/') { return $Name -match '\.(ico|svg|png|jpg|md|txt)$' }
    return $Name -cin @('VERSION','LICENSE') -or $Name -match '^[A-Za-z0-9_-]+\.(ahk|ps1|py|cmd|json|txt|md)$'
}
function Expand-CapturaPackage([string]$File,[string]$Destination,[string]$Version) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Recurse -Force }
    [void][IO.Directory]::CreateDirectory($Destination)
    $names=@(); $total=0L
    $zip=[IO.Compression.ZipFile]::OpenRead($File)
    try {
        # Primero se revisa todo; no se extrae nada si algo no corresponde.
        $entries=@($zip.Entries | Where-Object { $_.FullName -notmatch '[\\/]$' })
        foreach ($entry in $entries) {
            $name=$entry.FullName.Replace('\','/')
            if (-not (Test-CapturaEntry $name) -or $names -contains $name) { throw 'El paquete contiene archivos que no son de Captura. No se instaló.' }
            $names+=$name; $total+=$entry.Length
        }
        if ($names.Count -gt 500 -or $total -gt 200MB) { throw 'El tamaño del paquete no es válido.' }
        foreach ($required in @('ClaseCaptura.ahk','Actualizar.ps1','Iniciar.ps1','motor.py','VERSION')) { if ($names -cnotcontains $required) { throw 'El paquete está incompleto. No se instaló.' } }
        foreach ($entry in $entries) {
            $path=Join-Path $Destination $entry.FullName.Replace('/','\')
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path,$false)
        }
    } finally { $zip.Dispose() }
    if ([IO.File]::ReadAllText((Join-Path $Destination 'VERSION')).Trim() -cne $Version) { throw 'El paquete corresponde a otra versión. No se instaló.' }
    # VERSION al final: si se va la luz a medias, la app sabe que aún debe actualizarse.
    return @($names | Where-Object { $_ -cne 'VERSION' })+'VERSION'
}
function Copy-CapturaFile([string]$From,[string]$To) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($To))
    $temp=$To+'.nuevo'
    for ($attempt=0;;$attempt++) {
        try { Copy-Item -LiteralPath $From -Destination $temp -Force; Move-Item -LiteralPath $temp -Destination $To -Force; return }
        catch { if ($attempt -ge 20) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue; throw }; Start-Sleep -Milliseconds 150 }
    }
}
function Install-CapturaPackage([string]$File,[string]$Folder,[string]$Work,[string]$Version) {
    $fresh=Join-Path $Work 'nuevo'
    $previous=Join-Path $Work 'anterior'
    $names=Expand-CapturaPackage $File $fresh $Version
    foreach ($name in @('assets','docs')) {
        $item=Get-Item -LiteralPath (Join-Path $Folder $name) -ErrorAction SilentlyContinue
        if ($item.LinkType) { throw 'Una carpeta de Captura apunta a otra ubicación. No se instaló.' }
    }
    if (Test-Path -LiteralPath $previous) { Remove-Item -LiteralPath $previous -Recurse -Force }
    foreach ($name in $names) {
        $path=Join-Path $Folder $name
        if (Test-Path -LiteralPath $path -PathType Leaf) { Copy-CapturaFile $path (Join-Path $previous $name) }
    }
    $touched=@()
    try {
        foreach ($name in $names) { $touched+=$name; Copy-CapturaFile (Join-Path $fresh $name) (Join-Path $Folder $name) }
    } catch {
        $reason=$_.Exception.Message
        $pendingRestore=0
        foreach ($name in $touched) {
            try {
                $saved=Join-Path $previous $name
                if (Test-Path -LiteralPath $saved) {
                    # Lo que no llegó a cambiar no se vuelve a escribir: podría seguir ocupado.
                    if ((Get-FileHash -LiteralPath $saved).Hash -ne (Get-FileHash -LiteralPath (Join-Path $Folder $name)).Hash) { Copy-CapturaFile $saved (Join-Path $Folder $name) }
                } elseif (Test-Path -LiteralPath (Join-Path $Folder $name)) { Remove-Item -LiteralPath (Join-Path $Folder $name) -Force }
            } catch { $pendingRestore++ }
        }
        if ($pendingRestore) { throw ('No se pudo completar ni deshacer el cambio. Tus sesiones están intactas; descarga Captura de nuevo. '+$reason) }
        throw ('Se conservó la versión anterior. '+$reason)
    }
}
function Update-CapturaUninstallEntry([string]$Folder,[string]$Version) {
    # Sólo para que «Aplicaciones instaladas» muestre la versión correcta.
    try {
        $key='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{05831DB1-0C7F-4113-82D9-DBACBA88E1BB}_is1'
        $entry=Get-ItemProperty -LiteralPath $key -ErrorAction Stop
        if ($entry.InstallLocation.TrimEnd('\') -ne $Folder) { return }
        Set-ItemProperty -LiteralPath $key -Name DisplayVersion -Value $Version
        Set-ItemProperty -LiteralPath $key -Name DisplayName -Value ($entry.DisplayName -replace '\d+\.\d+\.\d+',$Version)
    } catch { }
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
        $packagePath=Join-Path $EstadoDir $package.name
        Receive-CapturaUpdate $package.url $packagePath
        if ((Get-Item -LiteralPath $packagePath).Length -ne $package.size -or (Get-FileHash -LiteralPath $packagePath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $package.sha256) { throw 'La descarga no coincide con la versión publicada. No se instaló.' }
        $pending=@{app='Captura';version=$package.version;file=$packagePath;sha256=$package.sha256;target=$AppDir}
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
        Install-CapturaPackage $pending.file $AppDir $EstadoDir $pending.version
        $installed=Get-CapturaVersion ([IO.File]::ReadAllText((Join-Path $AppDir 'VERSION')))
        if ($installed -ne (Get-CapturaVersion $pending.version)) { throw 'No se confirmó la nueva versión instalada.' }
        Publish-CapturaUpdate 'installed' ('Captura '+$pending.version+' se instaló correctamente.') $pending.version
        Update-CapturaUninstallEntry $AppDir $pending.version
        # Sólo lo descargado y su copia de trabajo; las sesiones y los modelos no se tocan.
        foreach ($used in @($pending.file,(Join-Path $EstadoDir 'nuevo'),(Join-Path $EstadoDir 'anterior'))) { Remove-Item -LiteralPath $used -Recurse -Force -ErrorAction SilentlyContinue }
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
