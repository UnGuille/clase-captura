[CmdletBinding()]
param([string]$Destino = (Join-Path $PSScriptRoot 'artifacts\voz.wav'), [switch]$Ingles)
$ErrorActionPreference = 'Stop'
$Destino = [IO.Path]::GetFullPath($Destino)
if (Test-Path -LiteralPath $Destino) { throw 'El archivo de destino ya existe. Elige otra ruta para conservarlo.' }
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Destino))
$voice = New-Object -ComObject SAPI.SpVoice
$voices = $voice.GetVoices()
for ($i = 0; $i -lt $voices.Count; $i++) {
    $language = $voices.Item($i).GetAttribute('Language')
    if (($Ingles -and $language -match '(?i)409') -or (-not $Ingles -and $language -match '(?i)(40a|80a|c0a|100a|140a|180a|1c0a|200a|240a|280a|2c0a|300a|340a|380a|3c0a|400a|440a|480a|4c0a|500a)')) {
        $voice.Voice = $voices.Item($i)
    }
}
$stream = New-Object -ComObject SAPI.SpFileStream
$stream.Format.Type = 22
$stream.Open($Destino, 3)
try {
    $voice.AudioOutputStream = $stream
    $voice.Rate = -1
    $text = if ($Ingles) { 'This is a test recording for a project meeting. The client needs a website to manage invoices. We agreed to review the budget next Friday. This is the final sentence of the meeting.' } else { 'Esta es una prueba de grabación y transcripción. En la clase de matemáticas, dos más dos son cuatro. La capital de México es la Ciudad de México. El ejercicio termina aquí.' }
    [void]$voice.Speak($text)
} finally { $stream.Close() }
Write-Output ('Archivo sintético: ' + $Destino)
Write-Output ('Voz instalada utilizada: ' + $voice.Voice.GetDescription())
