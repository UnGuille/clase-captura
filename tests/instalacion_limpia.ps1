[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Instalador)
$ErrorActionPreference = 'Stop'
if ($env:CI -ne 'true' -or -not $env:RUNNER_TEMP) { throw 'Esta prueba abre ventanas sólo en el runner desechable de GitHub.' }
$repository = Split-Path -Parent $PSScriptRoot
$testRoot = Join-Path $env:RUNNER_TEMP ('captura-' + [guid]::NewGuid().ToString('N').Substring(0,8))
$appFolder = Join-Path $testRoot 'aplicacion'
$setup = Start-Process -FilePath $Instalador -ArgumentList ('/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR="' + $appFolder + '"') -WindowStyle Hidden -PassThru -Wait
if ($setup.ExitCode -ne 0) { throw 'El instalador no terminó correctamente.' }
foreach ($name in @('ClaseCaptura.ahk','Diseno.ahk','Sesiones.ahk','Grabacion.ahk','Actualizaciones.ahk','Recursos.ahk','Cola.ahk','Teclas.ahk','Carpetas.ahk','Actualizar.ps1','historial.py','Iniciar.ps1','assets\captura.ico')) {
    if (-not (Test-Path -LiteralPath (Join-Path $appFolder $name))) { throw ('Falta en el paquete: ' + $name) }
}
$env:CLASE_CAPTURA_DATA = Join-Path $testRoot 'datos'
$env:CLASE_CAPTURA_MODELS = Join-Path $testRoot 'modelos'
$env:LOCALAPPDATA = Join-Path $testRoot 'usuario'
[void][IO.Directory]::CreateDirectory($env:LOCALAPPDATA)
$shell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
& $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $appFolder 'Iniciar.ps1') -SinInterfaz -PrepararSolo -ForzarRuntimeLocal
if ($LASTEXITCODE -ne 0) { throw 'Falló la descarga verificada del runtime de AutoHotkey.' }
# Ocultar los Python del runner; no se desinstala ni se cambia su configuración.
$previousPath = $env:PATH
$env:PATH = (Join-Path $env:WINDIR 'System32') + ';' + $env:WINDIR
try {
    & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $appFolder 'Instalar.ps1') -PermitirInstalarPython -Modelo tiny -ModelosDir $env:CLASE_CAPTURA_MODELS -EstadoDir (Join-Path $testRoot 'preparacion')
    if ($LASTEXITCODE -ne 0) {
        Get-Content -LiteralPath (Join-Path $testRoot 'preparacion\error.log') -ErrorAction SilentlyContinue
        throw 'Falló la preparación desde cero (Python, dependencias y voz).'
    }
} finally { $env:PATH = $previousPath }
$python = Join-Path $appFolder '.venv\Scripts\python.exe'
& $python (Join-Path $PSScriptRoot 'smoke_motor.py') --app $appFolder --work (Join-Path $testRoot 'medios') --models $env:CLASE_CAPTURA_MODELS
if ($LASTEXITCODE -ne 0) { throw 'Falló la importación y transcripción real con el paquete instalado.' }
& $python (Join-Path $PSScriptRoot 'smoke_pantalla.py') --app $appFolder --work (Join-Path $testRoot 'pantalla') --models $env:CLASE_CAPTURA_MODELS --voice (Join-Path $testRoot 'medios\voz.wav')
if ($LASTEXITCODE -ne 0) { throw 'Falló la captura de la tarjeta propia y la mezcla de audio sintético.' }
& $python (Join-Path $PSScriptRoot 'crear_historial_demo.py') $env:CLASE_CAPTURA_DATA
if ($LASTEXITCODE -ne 0) { throw 'No se pudieron generar las sesiones ficticias.' }
# El smoke incluye la copia instalada, nunca un script ajeno al paquete.
$uiScript = Join-Path $appFolder '__smoke_ui.ahk'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'smoke_ui.ahk') -Destination $uiScript
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'capturar_ventana_ci.ps1') -Destination (Join-Path $appFolder '__capturar_ci.ps1')
$engine = Join-Path $appFolder 'runtime\AutoHotkey64.exe'
$ui = Start-Process -FilePath $engine -ArgumentList ('/ErrorStdOut "' + $uiScript + '"') -WorkingDirectory $appFolder -WindowStyle Hidden -PassThru -RedirectStandardError (Join-Path $testRoot 'ahk-error.txt') -RedirectStandardOutput (Join-Path $testRoot 'ahk-salida.txt')
$null = $ui.Handle
if (-not $ui.WaitForExit(120000)) { Stop-Process -Id $ui.Id; throw 'La prueba de interfaz superó dos minutos.' }
$ui.WaitForExit()
$reportFolder = Join-Path $repository 'tests\artifacts\instalacion'
[void][IO.Directory]::CreateDirectory($reportFolder)
foreach ($name in @('panel.png','historial.png','grabacion.png','actualizaciones.png','panel-fila.png','fila.png','recursos.png','teclas.png','carpetas.png','carpeta.png','smoke-ok.txt','smoke-error.txt')) {
    $report = Join-Path $env:CLASE_CAPTURA_DATA $name
    if (Test-Path -LiteralPath $report) { Copy-Item -LiteralPath $report -Destination $reportFolder }
}
if ($ui.ExitCode -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $env:CLASE_CAPTURA_DATA 'smoke-ok.txt'))) {
    Write-Output ('Salida de AutoHotkey: ' + $ui.ExitCode + ' · informe OK: ' + (Test-Path -LiteralPath (Join-Path $env:CLASE_CAPTURA_DATA 'smoke-ok.txt')))
    foreach ($path in @((Join-Path $testRoot 'ahk-error.txt'),(Join-Path $testRoot 'ahk-salida.txt'),(Join-Path $env:CLASE_CAPTURA_DATA 'smoke-error.txt'))) {
        if (Test-Path -LiteralPath $path) { Get-Content -LiteralPath $path -TotalCount 60 }
    }
    $historyLogs = Join-Path $env:CLASE_CAPTURA_DATA 'historial-trabajos'
    if (Test-Path -LiteralPath $historyLogs) {
        Get-ChildItem -LiteralPath $historyLogs -Recurse -File | Where-Object { $_.Name -in @('estado.ini','error.log','peticion.ini') } | ForEach-Object { Get-Content -LiteralPath $_.FullName -TotalCount 45 }
    }
    throw 'Falló la prueba de interfaz de AutoHotkey.'
}
Write-Output ('INSTALACIÓN LIMPIA OK: ' + $testRoot)
# Sólo artefactos de la muestra sintética. Nada del perfil real del runner.
$reportFolder = Join-Path $repository 'tests\artifacts\instalacion'
[void][IO.Directory]::CreateDirectory($reportFolder)
Copy-Item -LiteralPath (Join-Path $env:CLASE_CAPTURA_DATA 'smoke-ok.txt') -Destination $reportFolder
Copy-Item -LiteralPath (Join-Path $testRoot 'medios\resultado.json') -Destination $reportFolder
Copy-Item -LiteralPath (Join-Path $testRoot 'pantalla\resultado.json') -Destination (Join-Path $reportFolder 'pantalla-resultado.json')
foreach ($name in @('panel.png','historial.png','grabacion.png','actualizaciones.png','panel-fila.png','fila.png','recursos.png','teclas.png','carpetas.png','carpeta.png')) { Copy-Item -LiteralPath (Join-Path $env:CLASE_CAPTURA_DATA $name) -Destination $reportFolder }
