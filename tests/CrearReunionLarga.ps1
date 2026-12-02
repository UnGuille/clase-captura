[CmdletBinding()]
param([string]$Destino = (Join-Path $PSScriptRoot 'artifacts\reunion-larga-voces'))
$ErrorActionPreference = 'Stop'
$Destino = [IO.Path]::GetFullPath($Destino)
if (Test-Path -LiteralPath (Join-Path $Destino 'frases.json')) { throw 'Ya existe esta muestra. Elige otra carpeta.' }
[void][IO.Directory]::CreateDirectory($Destino)
$frases = @(
    'El cliente necesita un sistema para registrar pedidos. Comienza la reunión de requisitos.'
    'Los usuarios podrán buscar productos por nombre y consultar la cantidad disponible.'
    'Cada pedido tendrá un número de seguimiento. La recepción enviará una confirmación.'
    'El administrador podrá agregar productos nuevos y revisar los cambios del catálogo.'
    'El reporte mensual mostrará las ventas y las devoluciones de cada sucursal.'
    'El presupuesto será de veinte mil pesos. Esta cantidad necesita la aprobación del cliente.'
    'La aplicación debe funcionar en computadoras y teléfonos. Primero entregaremos la versión de escritorio.'
    'No guardaremos números de tarjetas. El proveedor de pagos realizará la operación.'
    'El equipo de soporte necesita exportar las incidencias y consultar los problemas abiertos.'
    'La primera entrega será en junio. Después revisaremos las observaciones del cliente.'
    'Queda pendiente confirmar los permisos de cada usuario y el diseño de los reportes.'
    'Este es el requisito final. Los usuarios podrán descargar sus facturas. La reunión termina aquí.'
)
$voice = New-Object -ComObject SAPI.SpVoice
$voices = $voice.GetVoices()
for ($i = 0; $i -lt $voices.Count; $i++) {
    if ($voices.Item($i).GetAttribute('Language') -match '(?i)(40a|80a|c0a|100a|140a|180a|1c0a|200a|240a|280a|2c0a|300a|340a|380a|3c0a|400a|440a|480a|4c0a|500a)') {
        $voice.Voice = $voices.Item($i)
    }
}
$voice.Rate = 0
$index = @()
for ($i = 0; $i -lt $frases.Count; $i++) {
    $archivoVoz = Join-Path $Destino ('voz-{0:d2}.wav' -f $i)
    if (Test-Path -LiteralPath $archivoVoz) { throw ('Ya existe ' + $archivoVoz) }
    $stream = New-Object -ComObject SAPI.SpFileStream
    $stream.Format.Type = 22
    $stream.Open($archivoVoz, 3)
    try {
        $voice.AudioOutputStream = $stream
        [void]$voice.Speak($frases[$i])
    } finally { $stream.Close() }
    $index += [pscustomobject]@{ offset = 2 + $i * 30; file = [IO.Path]::GetFileName($archivoVoz); text = $frases[$i] }
}
[IO.File]::WriteAllText((Join-Path $Destino 'frases.json'), (ConvertTo-Json -InputObject $index -Depth 3), [Text.UTF8Encoding]::new($false))
Write-Output ('Muestra sintética preparada: ' + $Destino)
