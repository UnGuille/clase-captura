[CmdletBinding()]
param([string]$Destino)
$ErrorActionPreference='Stop'
if (-not $Destino) { $Destino=Join-Path ([IO.Path]::GetTempPath()) ('captura-actualizaciones-'+[guid]::NewGuid().ToString('N')) }
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'Actualizar.ps1') -Action Functions
if (Test-Path -LiteralPath $Destino) { throw 'El destino de pruebas ya existe. Elige una carpeta nueva.' }
[void][IO.Directory]::CreateDirectory($Destino)
$script:passed=0
function Assert-UpdateTest([bool]$Condition,[string]$Name) {
    if (-not $Condition) { throw ('Falló: '+$Name) }
    $script:passed++
}
function Assert-UpdateReject([scriptblock]$Operation,[string]$Name) {
    $rejected=$false
    try { & $Operation } catch { $rejected=$true }
    Assert-UpdateTest $rejected $Name
}
$hash='a'*64
$fixture=@{draft=$false;prerelease=$false;tag_name='v0.2.0';assets=@(
    @{name='Captura-0.2.0-Setup-x64.exe';size=2048;digest=('sha256:'+$hash);browser_download_url='https://github.com/UnGuille/clase-captura/releases/download/v0.2.0/Captura-0.2.0-Setup-x64.exe'},
    @{name='SHA256SUMS.txt';size=193;digest=('sha256:'+$hash);browser_download_url='https://github.com/UnGuille/clase-captura/releases/download/v0.2.0/SHA256SUMS.txt'})}
$validated=Get-CapturaRelease $fixture
Assert-UpdateTest ($validated.version -eq '0.2.0') 'Release estable con origen y digest válidos'
Assert-UpdateTest ((Get-CapturaVersion '0.10.0') -gt (Get-CapturaVersion '0.9.9')) 'Comparación numérica de versiones'
$savedCI=$env:CI
$savedActions=$env:GITHUB_ACTIONS
$savedToken=$env:CAPTURA_CI_GITHUB_TOKEN
try {
    $env:CI='true'
    $env:GITHUB_ACTIONS=$null
    $env:CAPTURA_CI_GITHUB_TOKEN='fixture-token-no-real'
    Assert-UpdateTest (-not (Get-CapturaApiHeaders).ContainsKey('Authorization')) 'La aplicación normal no utiliza credenciales'
    $env:GITHUB_ACTIONS='true'
    Assert-UpdateTest ((Get-CapturaApiHeaders)['Authorization'] -eq 'Bearer fixture-token-no-real') 'CI usa su credencial sólo en la consulta de metadatos'
} finally {
    $env:CI=$savedCI
    $env:GITHUB_ACTIONS=$savedActions
    $env:CAPTURA_CI_GITHUB_TOKEN=$savedToken
}
foreach ($value in @('../1','1.2','1.2.3.4','v1.2.3','01.2.3')) {
    Assert-UpdateReject { Get-CapturaVersion $value } ('Versión inválida '+$value)
}
$fixture.prerelease=$true
Assert-UpdateReject { Get-CapturaRelease $fixture } 'No instalar una versión preliminar'
$fixture.prerelease=$false
$fixture.assets[0].browser_download_url='https://example.com/programa.exe'
Assert-UpdateReject { Get-CapturaRelease $fixture } 'No descargar desde otro sitio'
$fixture.assets[0].browser_download_url='https://github.com/UnGuille/clase-captura/releases/download/v0.2.0/Captura-0.2.0-Setup-x64.exe'
$fixture.assets[0].digest=''
Assert-UpdateReject { Get-CapturaRelease $fixture } 'No instalar sin digest de GitHub'
$fixture.assets[0].digest='sha256:'+$hash
Test-CapturaChecksums ($hash+'  Captura-0.2.0-Setup-x64.exe') 'Captura-0.2.0-Setup-x64.exe' $hash
Assert-UpdateTest $true 'SHA-256 del manifiesto válido'
Assert-UpdateReject { Test-CapturaChecksums (('b'*64)+'  Captura-0.2.0-Setup-x64.exe') 'Captura-0.2.0-Setup-x64.exe' $hash } 'SHA-256 diferente'
Assert-UpdateReject { Test-CapturaChecksums (($hash+'  Captura-0.2.0-Setup-x64.exe')+"`n"+($hash+'  Captura-0.2.0-Setup-x64.exe')) 'Captura-0.2.0-Setup-x64.exe' $hash } 'Manifiesto ambiguo'
$app=Join-Path $Destino 'app'
[void][IO.Directory]::CreateDirectory($app)
[IO.File]::WriteAllText((Join-Path $app 'ClaseCaptura.ahk'),'fixture')
[IO.File]::WriteAllText((Join-Path $app 'VERSION'),'0.1.0')
$null=Assert-CapturaFolder $app
Assert-UpdateTest $true 'Identificación de instalación válida'
[void][IO.Directory]::CreateDirectory((Join-Path $app '.git'))
Assert-UpdateReject { Assert-CapturaFolder $app } 'Conservar la copia de desarrollo con Git'
# Quitar sólo la carpeta vacía creada por esta prueba; nunca una .git real.
[IO.Directory]::Delete((Join-Path $app '.git'))
[void][IO.Directory]::CreateDirectory((Join-Path $Destino '.git'))
Assert-UpdateReject { Assert-CapturaFolder $app } 'Conservar también los proyectos dentro de un repositorio padre'
[IO.Directory]::Delete((Join-Path $Destino '.git'))
$installerFile=Join-Path $Destino 'Captura-0.2.0-Setup-x64.exe'
[IO.File]::WriteAllText($installerFile,'MZ-fixture-no-ejecutable')
$pendingPath=Join-Path $Destino 'pendiente.json'
$pending=@{app='Captura';version='0.2.0';file=[IO.Path]::GetFullPath($installerFile);target=[IO.Path]::GetFullPath($app);sha256=(Get-FileHash -LiteralPath $installerFile).Hash.ToLowerInvariant()}
[IO.File]::WriteAllText($pendingPath,($pending|ConvertTo-Json),[Text.UTF8Encoding]::new($false))
$null=Get-CapturaPending $pendingPath $app
Assert-UpdateTest $true 'Actualización preparada para la misma carpeta'
Assert-UpdateReject { Get-CapturaPending $pendingPath (Join-Path $Destino 'otra-app') } 'No actualizar otra carpeta'
[IO.File]::WriteAllText($installerFile,'contenido alterado')
Assert-UpdateReject { Get-CapturaPending $pendingPath $app } 'Rechazar instalador alterado después de descargar'
Write-Output ("ACTUALIZACIONES OK: $script:passed comprobaciones; sin internet, instalaciones ni ventanas.")
