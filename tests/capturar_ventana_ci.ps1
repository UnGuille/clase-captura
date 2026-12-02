param([long]$Handle, [string]$Destino)
$ErrorActionPreference = 'Stop'
if ($env:CI -ne 'true' -or -not $env:CLASE_CAPTURA_DATA) { throw 'Sólo se capturan ventanas propias en el runner desechable.' }
$target = [IO.Path]::GetFullPath($Destino)
$bounds = [IO.Path]::GetFullPath($env:CLASE_CAPTURA_DATA).TrimEnd('\') + '\'
if (-not $target.StartsWith($bounds,[StringComparison]::OrdinalIgnoreCase)) { throw 'La imagen debe quedar dentro de los datos de prueba.' }
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class CapturaWindowImage {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left,Top,Right,Bottom; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out Rect r);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
    [DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr h, out uint p);
}
'@
$processId = [uint32]0
[void][CapturaWindowImage]::GetWindowThreadProcessId([IntPtr]$Handle,[ref]$processId)
$process = Get-Process -Id $processId
if ($process.Path -notlike '*\aplicacion\runtime\AutoHotkey64.exe') { throw 'La ventana no pertenece al runtime de la aplicación de prueba.' }
$rectangle = [CapturaWindowImage+Rect]::new()
if (-not [CapturaWindowImage]::GetWindowRect([IntPtr]$Handle,[ref]$rectangle)) { throw 'No se pudo medir la ventana.' }
$bitmap = [Drawing.Bitmap]::new($rectangle.Right-$rectangle.Left,$rectangle.Bottom-$rectangle.Top)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$dc = $graphics.GetHdc()
try {
    if (-not [CapturaWindowImage]::PrintWindow([IntPtr]$Handle,$dc,2)) { throw 'Windows no pudo dibujar la ventana de prueba.' }
} finally { $graphics.ReleaseHdc($dc) }
try { $bitmap.Save($target,[Drawing.Imaging.ImageFormat]::Png) }
finally { $graphics.Dispose(); $bitmap.Dispose() }
