[CmdletBinding()]
param([string]$Version, [string]$Compiler, [switch]$SoloZip)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $Version) { $Version = (Get-Content -LiteralPath (Join-Path $projectRoot 'VERSION') -Raw).Trim() }
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'La versión debe ser número.número.número.' }
$stage = Join-Path $projectRoot ('build\paquete-' + [guid]::NewGuid().ToString('N'))
$distribution = Join-Path $projectRoot 'dist'
[void][IO.Directory]::CreateDirectory($stage)
[void][IO.Directory]::CreateDirectory($distribution)
& (Join-Path $PSScriptRoot 'crear_icono.ps1')
# Lista explícita: nunca empaquetar un checkout completo ni sus datos locales.
$allowedFiles = @('ClaseCaptura.ahk','Diseno.ahk','Sesiones.ahk','Grabacion.ahk','Actualizaciones.ahk','Recursos.ahk','Cola.ahk','Teclas.ahk','Carpetas.ahk','Actualizar.ps1','motor.py','historial.py','preparar.py','Instalar.ps1','Iniciar.ps1','Iniciar.cmd','runtime.json','requirements.txt','VERSION','README.md','LICENSE','THIRD_PARTY_NOTICES.md')
foreach ($name in $allowedFiles) { Copy-Item -LiteralPath (Join-Path $projectRoot $name) -Destination (Join-Path $stage $name) }
foreach ($name in @('assets','docs')) { Copy-Item -LiteralPath (Join-Path $projectRoot $name) -Destination (Join-Path $stage $name) -Recurse }
$zipPath = Join-Path $distribution ("Captura-$Version-portable-x64.zip")
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zipPath -Force
$releaseFiles = @($zipPath)
if (-not $SoloZip) {
    if (-not $Compiler) {
        $Compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
        if (-not (Test-Path -LiteralPath $Compiler)) { $Compiler = (Get-Command ISCC.exe -ErrorAction Stop).Source }
    }
    & $Compiler ("/DMyAppVersion=$Version") ("/DPackageRoot=$stage") ("/DOutputPath=$distribution") (Join-Path $projectRoot 'packaging\Captura.iss')
    if ($LASTEXITCODE -ne 0) { throw 'Falló la compilación del instalador.' }
    $releaseFiles += Join-Path $distribution ("Captura-$Version-Setup-x64.exe")
    $stableInstaller=Join-Path $distribution 'Captura-Setup-x64.exe'
    Copy-Item -LiteralPath (Join-Path $distribution ("Captura-$Version-Setup-x64.exe")) -Destination $stableInstaller -Force
    $releaseFiles += $stableInstaller
}
$lines = foreach ($file in $releaseFiles) { (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + [IO.Path]::GetFileName($file) }
[IO.File]::WriteAllLines((Join-Path $distribution 'SHA256SUMS.txt'),$lines,[Text.UTF8Encoding]::new($false))
Write-Output $releaseFiles
