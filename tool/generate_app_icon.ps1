$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$projectRoot = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $projectRoot 'assets/images/branding/ciber_max_logo.jpg'
$targetPath = Join-Path $projectRoot 'assets/images/branding/app_icon.png'
$source = [System.Drawing.Image]::FromFile($sourcePath)
$canvas = New-Object System.Drawing.Bitmap(1024, 1024)
$graphics = [System.Drawing.Graphics]::FromImage($canvas)
try {
    if ($source.Width -ne 2816 -or $source.Height -ne 1536) {
        throw 'La imagen original cambió de tamaño. Revisa el recorte del símbolo antes de regenerar el ícono.'
    }
    $graphics.Clear([System.Drawing.Color]::White)
    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    # Keep the original CM mark, without the small wordmark or excess margins.
    $crop = New-Object System.Drawing.Rectangle(980, 290, 850, 700)
    $width = 840
    $height = [int][Math]::Round($width * $crop.Height / $crop.Width)
    $target = New-Object System.Drawing.Rectangle(([int]((1024 - $width) / 2)), ([int]((1024 - $height) / 2)), $width, $height)
    $graphics.DrawImage($source, $target, $crop, [System.Drawing.GraphicsUnit]::Pixel)
    $canvas.Save($targetPath, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Output $targetPath
}
finally {
    $graphics.Dispose()
    $canvas.Dispose()
    $source.Dispose()
}
