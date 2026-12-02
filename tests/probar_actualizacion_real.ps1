[CmdletBinding()]
param([string]$Destino)
$ErrorActionPreference='Stop'
if ($env:CI -ne 'true' -or -not $env:RUNNER_TEMP) { throw 'La instalación real del actualizador sólo se prueba en un runner desechable.' }
if (-not $Destino) { $Destino=Join-Path $env:RUNNER_TEMP ('actualizar-'+[guid]::NewGuid().ToString('N')) }
if (Test-Path -LiteralPath $Destino) { throw 'El destino de prueba debe ser nuevo.' }
$app=Join-Path $Destino 'app'
$state=Join-Path $Destino 'estado'
[void][IO.Directory]::CreateDirectory((Join-Path $app '.venv'))
[IO.File]::WriteAllText((Join-Path $app 'ClaseCaptura.ahk'),'fixture previa; no se ejecuta')
[IO.File]::WriteAllText((Join-Path $app 'VERSION'),'0.0.0')
[IO.File]::WriteAllText((Join-Path $app '.venv\conservar.txt'),'entorno del usuario')
$dataFile=Join-Path $Destino 'sesion-usuario.txt'
[IO.File]::WriteAllText($dataFile,'Transcripción ficticia que debe conservarse.')
$before=(Get-FileHash -LiteralPath $dataFile).Hash
$shell=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$script=Join-Path (Split-Path -Parent $PSScriptRoot) 'Actualizar.ps1'
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -Action Check -AppDir $app -EstadoDir $state
if ($LASTEXITCODE -ne 0) { Get-Content -LiteralPath (Join-Path $state 'error.log'); throw 'No se descargó la actualización real verificada.' }
$pending=Join-Path $state 'pendiente.json'
$metadata=Get-Content -LiteralPath $pending -Raw | ConvertFrom-Json
$parentScript=Join-Path $Destino 'cerrar-padre.ps1'
$marker=Join-Path $Destino 'padre-cerrado.txt'
[IO.File]::WriteAllText($parentScript,('Start-Sleep -Seconds 2' + "`r`n" + '[IO.File]::WriteAllText('''+$marker.Replace("'","''")+''',''cerrado'')'))
$parent=Start-Process -FilePath $shell -ArgumentList ('-NoProfile -File "'+$parentScript+'"') -WindowStyle Hidden -PassThru
$null=$parent.Handle
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -Action Apply -AppDir $app -EstadoDir $state -PendingFile $pending -ParentId $parent.Id -NoReiniciar
if ($LASTEXITCODE -ne 0) { Get-Content -LiteralPath (Join-Path $state 'error.log'); throw 'Falló la actualización mediante el instalador publicado.' }
if (-not (Test-Path -LiteralPath $marker)) { throw 'El actualizador no esperó al cierre del proceso padre.' }
if ((Get-Content -LiteralPath (Join-Path $app 'VERSION') -Raw).Trim() -ne $metadata.version) { throw 'La versión instalada no coincide.' }
if (-not (Test-Path -LiteralPath (Join-Path $app '.venv\conservar.txt')) -or (Get-FileHash -LiteralPath $dataFile).Hash -ne $before) { throw 'La actualización modificó datos ajenos a la aplicación.' }
$report=Join-Path $PSScriptRoot 'artifacts\actualizacion-real'
[void][IO.Directory]::CreateDirectory($report)
[IO.File]::WriteAllText((Join-Path $report 'resultado.json'),(@{installed=$metadata.version;parent_closed=$true;data_preserved=$true;download_hash_verified=$true}|ConvertTo-Json))
Write-Output ('ACTUALIZACIÓN REAL OK: versión '+$metadata.version+', proceso cerrado antes de instalar y datos conservados.')
