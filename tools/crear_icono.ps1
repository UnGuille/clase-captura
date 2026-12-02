param([string]$Destino = (Join-Path (Split-Path -Parent $PSScriptRoot) 'assets\captura.ico'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bitmap = [Drawing.Bitmap]::new(256,256)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$graphics.SmoothingMode = 'AntiAlias'
$graphics.Clear([Drawing.Color]::Transparent)
$path = [Drawing.Drawing2D.GraphicsPath]::new()
foreach ($arc in @(@(0,0,128,128,180,90),@(128,0,128,128,270,90),@(128,128,128,128,0,90),@(0,128,128,128,90,90))) {
    $path.AddArc($arc[0],$arc[1],$arc[2],$arc[3],$arc[4],$arc[5])
}
$path.CloseFigure()
$dark = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(15,15,15))
$red = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255,0,51))
$pen = [Drawing.Pen]::new([Drawing.Color]::FromArgb(241,241,241),12)
$pen.StartCap = 'Round'; $pen.EndCap = 'Round'
$graphics.FillPath($dark,$path)
$graphics.FillEllipse($red,100,48,56,56)
$graphics.FillRectangle($red,100,76,56,48)
$graphics.FillEllipse($red,100,100,56,56)
$graphics.DrawArc($pen,76,76,104,104,0,180)
$graphics.DrawLine($pen,76,119,76,128)
$graphics.DrawLine($pen,180,119,180,128)
$graphics.DrawLine($pen,128,181,128,208)
$graphics.DrawLine($pen,100,208,156,208)
$png = [IO.MemoryStream]::new()
$bitmap.Save($png,[Drawing.Imaging.ImageFormat]::Png)
$file = [IO.File]::Create($Destino)
$writer = [IO.BinaryWriter]::new($file)
try {
    $writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]1)
    $writer.Write([byte]0); $writer.Write([byte]0); $writer.Write([byte]0); $writer.Write([byte]0)
    $writer.Write([uint16]1); $writer.Write([uint16]32)
    $writer.Write([uint32]$png.Length); $writer.Write([uint32]22)
    $writer.Write($png.ToArray())
} finally {
    $writer.Dispose(); $png.Dispose(); $graphics.Dispose(); $bitmap.Dispose()
    $path.Dispose(); $dark.Dispose(); $red.Dispose(); $pen.Dispose()
}
