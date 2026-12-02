[CmdletBinding()]
param([string]$Python)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (-not $Python) {
    $candidate = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe'
    if (Test-Path -LiteralPath $candidate) { $Python = $candidate }
    else { throw 'Instala Python 3.12 de 64 bits desde python.org o indica su ruta: .\Instalar.ps1 -Python "C:\ruta\python.exe"' }
}
if (-not (Test-Path -LiteralPath $Python)) { throw 'No existe el ejecutable de Python indicado.' }
& $Python -c "import sys,struct; assert (3,11) <= sys.version_info[:2] <= (3,12) and struct.calcsize('P')==8, 'Se necesita Python 3.11 o 3.12 de 64 bits'"
if ($LASTEXITCODE -ne 0) { throw 'Python no es compatible.' }
$venv = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $venv)) {
    & $Python -m venv (Join-Path $PSScriptRoot '.venv')
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo crear el entorno de Python.' }
}
& $venv -m pip install --upgrade pip
if ($LASTEXITCODE -ne 0) { throw 'No se pudo actualizar pip.' }
& $venv -m pip install -r (Join-Path $PSScriptRoot 'requirements.txt')
if ($LASTEXITCODE -ne 0) { throw 'No se completó la instalación. Revisa tu conexión y los mensajes de pip.' }
& $venv -m pip check
if ($LASTEXITCODE -ne 0) { throw 'Hay dependencias incompatibles en el entorno. Revisa los mensajes anteriores.' }
& $venv -c "import av, imageio_ffmpeg, numpy, soundcard, soundfile, docx, faster_whisper; print('Motor disponible. FFmpeg: ' + imageio_ffmpeg.get_ffmpeg_exe())"
if ($LASTEXITCODE -ne 0) { throw 'Una dependencia no pudo cargarse. Revisa el error anterior; no se iniciaron capturas.' }
Write-Output 'Dependencias instaladas. Abre ClaseCaptura.ahk y descarga el modelo de voz desde Ajustes.'
Write-Output 'No se iniciaron grabaciones ni se descargaron modelos de voz. NVIDIA requiere CUDA 12 y cuDNN 9 compatibles; CPU funciona sin ellos.'
