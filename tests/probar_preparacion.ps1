[CmdletBinding()]
param([string]$ModelosDir=(Join-Path $env:LOCALAPPDATA 'ClaseCaptura\modelos'),
    [string]$Destino=(Join-Path $PSScriptRoot ('artifacts\preparacion-' + [guid]::NewGuid().ToString('N'))))
$ErrorActionPreference='Stop'
$app=Split-Path -Parent $PSScriptRoot
$Destino=[IO.Path]::GetFullPath($Destino)
[void][IO.Directory]::CreateDirectory($Destino)
$shell=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$script=Join-Path $app 'Instalar.ps1'
function Assert-Status([string]$Folder,[string]$Expected) {
    $text=[IO.File]::ReadAllText((Join-Path $Folder 'estado.ini'),[Text.Encoding]::Unicode)
    if ($text -notmatch ('(?m)^state=' + [regex]::Escape($Expected) + '\r?$')) { throw ('Estado inesperado: ' + $text) }
}
$ready=Join-Path $Destino 'listo'
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -Comprobar -EstadoDir $ready -Modelo small -ModelosDir $ModelosDir
Assert-Status $ready 'ready'
$missing=Join-Path $Destino 'voz-faltante'
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -Comprobar -EstadoDir $missing -Modelo small -ModelosDir (Join-Path $Destino 'cache-vacia')
Assert-Status $missing 'needs_model'
$emptyApp=Join-Path $Destino 'app sin entorno'
[void][IO.Directory]::CreateDirectory($emptyApp)
Copy-Item -LiteralPath $script -Destination (Join-Path $emptyApp 'Instalar.ps1')
$empty=Join-Path $Destino 'entorno-faltante'
& $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $emptyApp 'Instalar.ps1') -Comprobar -EstadoDir $empty
Assert-Status $empty 'needs_install'
$cancel=Join-Path $Destino 'cancelado'
[void][IO.Directory]::CreateDirectory($cancel)
[IO.File]::WriteAllText((Join-Path $cancel 'cancelar'),'')
& $shell -NoProfile -ExecutionPolicy Bypass -File $script -Comprobar -EstadoDir $cancel -Modelo small -ModelosDir $ModelosDir
Assert-Status $cancel 'cancelled'
Write-Output 'PREPARACIÓN OK: entorno listo, voz faltante, entorno faltante y cancelación. Sin descargas ni instalaciones.'
