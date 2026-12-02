[CmdletBinding()]
param([string]$Python, [string]$EstadoDir, [string]$Modelo = '',
    [string]$ModelosDir = (Join-Path $env:LOCALAPPDATA 'ClaseCaptura\modelos'),
    [switch]$Comprobar, [switch]$PermitirInstalarPython, [switch]$NotasIA)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (-not $EstadoDir) { $EstadoDir = Join-Path $env:LOCALAPPDATA ('ClaseCaptura\preparacion\' + [guid]::NewGuid().ToString('N')) }
$EstadoDir = [IO.Path]::GetFullPath($EstadoDir)
[void][IO.Directory]::CreateDirectory($EstadoDir)
$script:step = 0

function Publish-State([string]$State, [string]$Code, [string]$Message, [int]$Progress = -1, [bool]$CoreReady = $false, [bool]$ModelReady = $false) {
    $text = "[estado]`r`nstate=$State`r`ncode=$Code`r`nmessage=" + ($Message -replace '[\r\n]+', ' ') + "`r`nprogress=$Progress`r`ncore_ready=$([int]$CoreReady)`r`nmodel_ready=$([int]$ModelReady)`r`n"
    $temp = Join-Path $EstadoDir 'estado.nuevo.ini'
    for ($attempt=0; $attempt -lt 25; $attempt++) {
        try { [IO.File]::WriteAllText($temp,$text,[Text.Encoding]::Unicode); Move-Item -LiteralPath $temp -Destination (Join-Path $EstadoDir 'estado.ini') -Force; return }
        catch { if ($attempt -eq 24) { throw }; Start-Sleep -Milliseconds 80 }
    }
}
function Test-Cancel {
    if (Test-Path -LiteralPath (Join-Path $EstadoDir 'cancelar')) { return $true }
    $heartbeat = Join-Path $EstadoDir 'latido'
    return ((Test-Path -LiteralPath $heartbeat) -and ((Get-Date)-(Get-Item -LiteralPath $heartbeat).LastWriteTime).TotalSeconds -gt 90)
}
function Assert-Continue { if (Test-Cancel) { throw [OperationCanceledException]::new('Preparación cancelada. Puedes continuarla después.') } }
function Quote-Argument([string]$Value) { return '"' + (($Value -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"' }
function Invoke-Native([string]$Executable, [string[]]$Arguments, [int]$TimeoutSec = 1200, [bool]$Cancelable = $false) {
    Assert-Continue
    $script:step++
    $outFile = Join-Path $EstadoDir ("paso-$script:step.out.log")
    $errFile = Join-Path $EstadoDir ("paso-$script:step.error.log")
    $argumentString = ($Arguments | ForEach-Object { Quote-Argument $_ }) -join ' '
    $child = Start-Process -FilePath $Executable -ArgumentList $argumentString -WindowStyle Hidden -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $null = $child.Handle
    $began = Get-Date
    while (-not $child.HasExited) {
        if (((Get-Date)-$began).TotalSeconds -gt $TimeoutSec) { Stop-Process -Id $child.Id -ErrorAction SilentlyContinue; throw 'La operación tardó demasiado. Comprueba internet y vuelve a intentarlo.' }
        if (($Comprobar -or $Cancelable) -and (Test-Cancel)) { Stop-Process -Id $child.Id -ErrorAction SilentlyContinue; Assert-Continue }
        Start-Sleep -Milliseconds 150
        $child.Refresh()
    }
    $child.WaitForExit()
    Assert-Continue
    return [pscustomobject]@{ ExitCode=$child.ExitCode; Output=[IO.File]::ReadAllText($outFile); Error=[IO.File]::ReadAllText($errFile) }
}
function Find-Python {
    $candidates = @($Python,(Join-Path $PSScriptRoot '.venv\Scripts\python.exe'),(Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe'),(Join-Path $env:LOCALAPPDATA 'Programs\Python\Python311\python.exe'))
    $command = Get-Command python.exe -ErrorAction SilentlyContinue
    if ($command -and $command.Source -notlike '*\WindowsApps\*') { $candidates += $command.Source }
    foreach ($candidate in ($candidates | Select-Object -Unique)) {
        if (-not $candidate -or -not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        try {
            $test = Invoke-Native $candidate @('-c','import sys,struct;sys.exit(0 if (3,11)<=sys.version_info[:2]<=(3,12) and struct.calcsize("P")==8 else 1)') 30
            if ($test.ExitCode -eq 0) { return $candidate }
        } catch [OperationCanceledException] { throw } catch { }
    }
    return $null
}
function Download-Signed([string]$Url,[string]$Name,[string]$Publisher) {
    Assert-Continue
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $destination = Join-Path $EstadoDir $Name
    $client = [Net.WebClient]::new()
    try {
        $task = $client.DownloadFileTaskAsync([uri]$Url,$destination)
        $started = Get-Date
        while (-not $task.IsCompleted) {
            if ((Test-Cancel) -or ((Get-Date)-$started).TotalMinutes -gt 20) { $client.CancelAsync(); Assert-Continue; throw 'No se pudo terminar la descarga. Comprueba internet e inténtalo de nuevo.' }
            Start-Sleep -Milliseconds 200
        }
        # Algunas versiones de .NET emiten un resultado vacío a la salida de
        # PowerShell. No debe convertirse en otro elemento de la ruta devuelta.
        [void]$task.GetAwaiter().GetResult()
    } finally { $client.Dispose() }
    Assert-Continue
    $signature = Get-AuthenticodeSignature -LiteralPath $destination
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch $Publisher) { throw 'No se pudo verificar la firma del instalador oficial. No se ejecutó. Consulta los detalles.' }
    return $destination
}
function Get-Report([string]$Venv) {
    $result = Invoke-Native $Venv @((Join-Path $PSScriptRoot 'preparar.py'),'--model',$Modelo,'--models',$ModelosDir) 60
    if ($result.ExitCode -ne 0) { throw 'Windows no pudo cargar un componente. Pulsa Reintentar o consulta Detalles para ver el motivo.' }
    $report = $result.Output | ConvertFrom-Json
    [IO.File]::WriteAllText((Join-Path $EstadoDir 'comprobacion.json'),($report | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
    return $report
}
function Get-LocalModels {
    $request=[Net.HttpWebRequest]::Create('http://127.0.0.1:11434/api/tags')
    $request.Proxy=$null; $request.Timeout=1500; $request.ReadWriteTimeout=1500; $request.AllowAutoRedirect=$false
    $response=$null; $reader=$null
    try {
        $response=$request.GetResponse(); $reader=[IO.StreamReader]::new($response.GetResponseStream())
        $data=$reader.ReadToEnd() | ConvertFrom-Json
        return @($data.models | Where-Object { -not $_.remote_host -and -not $_.remote_model -and $_.name -notlike '*cloud*' })
    } catch { return @() } finally { if ($reader) { $reader.Dispose() }; if ($response) { $response.Dispose() } }
}
try {
    Publish-State 'working' 'checking' 'Comprobando lo necesario…' 5
    if ($NotasIA) {
        $ollama = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'
        if (-not (Test-Path -LiteralPath $ollama)) {
            if ($Comprobar) { Publish-State 'needs_install' 'ollama_missing' 'Las notas con IA son opcionales. Puedes prepararlas cuando quieras.' 0; exit 0 }
            Publish-State 'working' 'downloading_ollama' 'Descargando la aplicación oficial para notas privadas…' 15
            $signedSetupPath=Download-Signed 'https://ollama.com/download/OllamaSetup.exe' 'OllamaSetup.exe' 'O=Ollama Inc\.'
            Publish-State 'working' 'installing_ollama' 'Instalando las notas con IA…' 35
            $result=Invoke-Native $signedSetupPath @('/VERYSILENT','/NORESTART','/SUPPRESSMSGBOXES')
            if ($result.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $ollama)) { throw 'No se pudo terminar la instalación de las notas. Puedes seguir grabando y transcribiendo.' }
            if ($signedSetupPath -and (Test-Path -LiteralPath $signedSetupPath -PathType Leaf)) { Remove-Item -LiteralPath $signedSetupPath -ErrorAction SilentlyContinue }
        }
        if ($Comprobar) { Publish-State 'ready' 'ollama_installed' 'La aplicación de notas está instalada.' 100; exit 0 }
        Publish-State 'working' 'starting_ollama' 'Abriendo las notas con IA…' 45
        $localModels=@(Get-LocalModels)
        if (-not $localModels.Count) {
            $app=Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama app.exe'
            if (Test-Path -LiteralPath $app) { [void](Start-Process -FilePath $app -WindowStyle Hidden -PassThru) }
            for ($i=0; $i -lt 40; $i++) { Assert-Continue; Start-Sleep -Milliseconds 500; $localModels=@(Get-LocalModels); if ($localModels.Count) { break } }
        }
        if (-not $localModels.Count) {
            Publish-State 'working' 'downloading_notes' 'Descargando el modelo de notas. Puede ocupar varios GB…' 60
            $env:OLLAMA_HOST='127.0.0.1:11434'
            $result=Invoke-Native $ollama @('pull','qwen3.5:4b') 3600 $true
            if ($result.ExitCode -ne 0) { throw 'No se pudo descargar el modelo de notas. Abre Ollama y vuelve a intentarlo con internet.' }
        }
        Publish-State 'ready' 'notes_ready' 'Notas con IA listas. Ya puedes crear resúmenes y acuerdos.' 100
        exit 0
    }
    $venv=Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
    if ($Comprobar) {
        if (-not (Test-Path -LiteralPath $venv)) { Publish-State 'needs_install' 'environment_missing' 'Prepararemos los componentes para grabar y transcribir.' 0; exit 0 }
        $report=Get-Report $venv
        $state=if (-not $report.core_ready) { 'needs_install' } elseif (-not $report.model_ready) { 'needs_model' } else { 'ready' }
        Publish-State $state $report.code $report.message 100 $report.core_ready $report.model_ready
        exit 0
    }
    $pythonExe=Find-Python
    if (-not $pythonExe) {
        if (-not $PermitirInstalarPython) { throw 'No se encontró Python compatible. Usa Preparar desde la aplicación o indica -Python con su ruta.' }
        Publish-State 'working' 'downloading_python' 'Descargando Python desde su sitio oficial…' 10
        $signedSetupPath=Download-Signed 'https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe' 'PythonSetup.exe' 'O=Python Software Foundation'
        Publish-State 'working' 'installing_python' 'Instalando Python sólo para tu usuario…' 20
        $pythonTarget = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312'
        $result=Invoke-Native $signedSetupPath @('/quiet','InstallAllUsers=0',('TargetDir=' + $pythonTarget),'Include_launcher=0','Include_test=0','PrependPath=0','Shortcuts=0')
        if ($result.ExitCode -ne 0 -and $result.ExitCode -ne 3010) { throw 'No se pudo instalar Python. Revisa los detalles o elige una instalación que ya tengas.' }
        if ($signedSetupPath -and (Test-Path -LiteralPath $signedSetupPath -PathType Leaf)) { Remove-Item -LiteralPath $signedSetupPath -ErrorAction SilentlyContinue }
        $pythonExe=Find-Python
        if (-not $pythonExe) { throw 'No se encontró Python después de instalarlo. Puedes elegirlo manualmente.' }
    }
    if (-not (Test-Path -LiteralPath $venv)) {
        Publish-State 'working' 'creating_environment' 'Preparando el espacio de la aplicación…' 30
        $result=Invoke-Native $pythonExe @('-m','venv',(Join-Path $PSScriptRoot '.venv'))
        if ($result.ExitCode -ne 0) { throw 'No se pudo preparar esta carpeta. Comprueba que puedes escribir en ella.' }
    }
    $report=Get-Report $venv
    if (-not $report.core_ready) {
        Publish-State 'working' 'installing_dependencies' 'Instalando los componentes de audio y transcripción…' 45
        $result=Invoke-Native $venv @('-m','pip','install','--disable-pip-version-check','--only-binary=:all:','-r',(Join-Path $PSScriptRoot 'requirements.txt'))
        if ($result.ExitCode -ne 0) { throw 'No se completó la instalación. Comprueba internet y el espacio disponible; después pulsa Reintentar.' }
        $report=Get-Report $venv
        if (-not $report.core_ready) { throw 'Windows todavía no puede cargar un componente. Consulta Detalles; no se cambió la seguridad del equipo.' }
    }
    if ($Modelo -and -not $report.model_ready) {
        Publish-State 'working' 'downloading_voice' 'Descargando la voz para reconocer tus grabaciones…' 70 $true $false
        $result=Invoke-Native $venv @((Join-Path $PSScriptRoot 'preparar.py'),'--download','--model',$Modelo,'--models',$ModelosDir) 3600 $true
        if ($result.ExitCode -ne 0) { throw 'No se pudo completar la descarga de voz. Comprueba internet y el espacio; puedes reintentarlo.' }
        $report=Get-Report $venv
    }
    if (-not $report.core_ready -or -not $report.model_ready) { throw 'La preparación no quedó completa. Revisa los detalles y vuelve a intentarlo.' }
    Publish-State 'ready' 'ready' 'Todo listo para grabar y transcribir.' 100 $true $true
    Write-Output 'Preparación completada. Puedes volver a Captura.'
} catch [OperationCanceledException] {
    Publish-State 'cancelled' 'cancelled' 'Preparación cancelada. Puedes continuarla después.' 0
    exit 2
} catch {
    $_ | Out-String | Set-Content -LiteralPath (Join-Path $EstadoDir 'error.log') -Encoding UTF8
    $message=$_.Exception.Message
    $detail=$_ | Out-String
    if ($detail -match '(?i)WebException|HttpRequest|SocketException|GetResult|DownloadFileTask|SSL|TLS') {
        $message='No se pudo conectar para descargar. Comprueba internet y vuelve a intentarlo. Si usas una red administrada, consulta Detalles.'
    } elseif ($detail -match '(?i)UnauthorizedAccessException|acceso.*denegado|access.*denied') {
        $message='No se pudo escribir en esta carpeta. Comprueba sus permisos y el espacio disponible; después vuelve a intentarlo.'
    }
    Publish-State 'error' 'setup_failed' $message 0
    Write-Error $message -ErrorAction Continue
    exit 1
}
