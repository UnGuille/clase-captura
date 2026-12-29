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
    @{name='Captura-0.2.0-portable-x64.zip';size=2048;digest=('sha256:'+$hash);browser_download_url='https://github.com/UnGuille/clase-captura/releases/download/v0.2.0/Captura-0.2.0-portable-x64.zip'},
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
$fixture.assets[0].browser_download_url='https://github.com/UnGuille/clase-captura/releases/download/v0.2.0/Captura-0.2.0-portable-x64.zip'
$fixture.assets[0].digest=''
Assert-UpdateReject { Get-CapturaRelease $fixture } 'No instalar sin digest de GitHub'
$fixture.assets[0].digest='sha256:'+$hash
Test-CapturaChecksums ($hash+'  Captura-0.2.0-portable-x64.zip') 'Captura-0.2.0-portable-x64.zip' $hash
Assert-UpdateTest $true 'SHA-256 del manifiesto válido'
Assert-UpdateReject { Test-CapturaChecksums (('b'*64)+'  Captura-0.2.0-portable-x64.zip') 'Captura-0.2.0-portable-x64.zip' $hash } 'SHA-256 diferente'
Assert-UpdateReject { Test-CapturaChecksums (($hash+'  Captura-0.2.0-portable-x64.zip')+"`n"+($hash+'  Captura-0.2.0-portable-x64.zip')) 'Captura-0.2.0-portable-x64.zip' $hash } 'Manifiesto ambiguo'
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
$packageFile=Join-Path $Destino 'Captura-0.2.0-portable-x64.zip'
[IO.File]::WriteAllText($packageFile,'fixture')
$pendingPath=Join-Path $Destino 'pendiente.json'
$pending=@{app='Captura';version='0.2.0';file=[IO.Path]::GetFullPath($packageFile);target=[IO.Path]::GetFullPath($app);sha256=(Get-FileHash -LiteralPath $packageFile).Hash.ToLowerInvariant()}
[IO.File]::WriteAllText($pendingPath,($pending|ConvertTo-Json),[Text.UTF8Encoding]::new($false))
$null=Get-CapturaPending $pendingPath $app
Assert-UpdateTest $true 'Actualización preparada para la misma carpeta'
Assert-UpdateReject { Get-CapturaPending $pendingPath (Join-Path $Destino 'otra-app') } 'No actualizar otra carpeta'
[IO.File]::WriteAllText($packageFile,'contenido alterado')
Assert-UpdateReject { Get-CapturaPending $pendingPath $app } 'Rechazar paquete alterado después de descargar'
# Instalación desde el paquete, con fallos provocados.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
function New-UpdateFixture([string]$Name,[hashtable]$Files) {
    $path=Join-Path $Destino $Name
    $zip=[IO.Compression.ZipFile]::Open($path,'Create')
    try { foreach ($item in $Files.GetEnumerator()) { $writer=[IO.StreamWriter]::new($zip.CreateEntry($item.Key).Open()); $writer.Write($item.Value); $writer.Dispose() } } finally { $zip.Dispose() }
    return $path
}
function Read-UpdateFile([string]$Name) { return [IO.File]::ReadAllText((Join-Path $app $Name)) }
$files=@{'ClaseCaptura.ahk'='nuevo';'Actualizar.ps1'='nuevo';'Iniciar.ps1'='nuevo';'motor.py'='nuevo';'Teclas.ahk'='nuevo';'VERSION'="0.2.0`n";'assets\captura.svg'='nuevo';'docs/images/panel.png'='nuevo'}
foreach ($name in @('motor.py','Iniciar.ps1','Actualizar.ps1')) { [IO.File]::WriteAllText((Join-Path $app $name),'anterior') }
[void][IO.Directory]::CreateDirectory((Join-Path $app '.venv'))
[IO.File]::WriteAllText((Join-Path $app '.venv\conservar.txt'),'entorno')
$good=New-UpdateFixture 'bueno.zip' $files
$work=Join-Path $Destino 'trabajo'
foreach ($bad in @('../fuera.txt','docs/../../fuera.md','.venv/x.py','runtime/AutoHotkey64.exe','programa.exe','assets/programa.exe','C:/fuera.txt','docs/x.md:oculto.md','/fuera.txt')) {
    $extra=$files.Clone(); $extra[$bad]='x'
    $file=New-UpdateFixture ('malo-'+[guid]::NewGuid().ToString('N')+'.zip') $extra
    Assert-UpdateReject { Install-CapturaPackage $file $app $work '0.2.0' } ('No instalar un paquete con '+$bad)
}
Assert-UpdateReject { Install-CapturaPackage $good $app $work '0.3.0' } 'No instalar un paquete de otra versión'
$short=$files.Clone(); $short.Remove('motor.py')
$incomplete=New-UpdateFixture 'incompleto.zip' $short
Assert-UpdateReject { Install-CapturaPackage $incomplete $app $work '0.2.0' } 'No instalar un paquete incompleto'
Assert-UpdateTest ((Read-UpdateFile 'motor.py') -eq 'anterior' -and -not (Test-Path (Join-Path $app 'Teclas.ahk'))) 'Un paquete rechazado no cambia nada'
# Un archivo ocupado a media copia: todo vuelve a como estaba.
$busy=[IO.File]::Open((Join-Path $app 'motor.py'),'Open','Read','Read')
try { Assert-UpdateReject { Install-CapturaPackage $good $app $work '0.2.0' } 'Fallar si un archivo sigue ocupado' } finally { $busy.Dispose() }
Assert-UpdateTest ((Read-UpdateFile 'ClaseCaptura.ahk') -eq 'fixture' -and (Read-UpdateFile 'Iniciar.ps1') -eq 'anterior' -and (Read-UpdateFile 'motor.py') -eq 'anterior' -and (Read-UpdateFile 'VERSION') -eq '0.1.0' -and -not (Test-Path (Join-Path $app 'Teclas.ahk'))) 'Volver a la versión anterior tras un fallo'
Install-CapturaPackage $good $app $work '0.2.0'
Assert-UpdateTest ((Read-UpdateFile 'motor.py') -eq 'nuevo' -and (Read-UpdateFile 'Teclas.ahk') -eq 'nuevo' -and (Read-UpdateFile 'assets\captura.svg') -eq 'nuevo' -and (Read-UpdateFile 'VERSION').Trim() -eq '0.2.0') 'Instalar todos los archivos'
Assert-UpdateTest ((Read-UpdateFile '.venv\conservar.txt') -eq 'entorno' -and -not (Get-ChildItem $app -Recurse -Filter '*.nuevo')) 'Conservar el entorno y no dejar restos'
Write-Output ("ACTUALIZACIONES OK: $script:passed comprobaciones; sin internet, instalaciones ni ventanas.")
