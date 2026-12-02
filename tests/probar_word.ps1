[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Documento)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName WindowsBase
$package=[IO.Packaging.Package]::Open([IO.Path]::GetFullPath($Documento),[IO.FileMode]::Open,[IO.FileAccess]::Read)
try {
    $links=@($package.GetRelationshipsByType('http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument'))
    if ($links.Count -ne 1 -or $links[0].TargetMode -ne [IO.Packaging.TargetMode]::Internal) { throw 'Falta la relación al documento principal.' }
    $part=$package.GetPart([uri]::new('/'+$links[0].TargetUri.OriginalString.TrimStart('/'),[UriKind]::Relative))
    if ($part.ContentType -ne 'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml') { throw 'El tipo de documento no es válido.' }
    $reader=[IO.StreamReader]::new($part.GetStream())
    try { $xml=[xml]$reader.ReadToEnd() } finally { $reader.Dispose() }
    $text=($xml.SelectNodes('//*[local-name()="t"]') | ForEach-Object { $_.InnerText }) -join ' '
    if ($text -notlike '*Transcripción completa*') { throw 'No se encontró la transcripción.' }
    foreach ($item in $package.GetParts()) {
        if ($item.ContentType -like '*xml*') {
            $reader=[IO.StreamReader]::new($item.GetStream())
            try { [void]([xml]$reader.ReadToEnd()) } finally { $reader.Dispose() }
        }
    }
    Write-Output 'WORD OOXML OK: partes y transcripción legibles con el lector de paquetes de Windows.'
} finally { $package.Close() }
