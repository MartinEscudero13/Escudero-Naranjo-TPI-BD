# Genera informe.pdf a partir de informe.md.
# Requiere pandoc y Chrome o Edge (headless). Ejecutar desde cualquier ruta:
#   powershell -ExecutionPolicy Bypass -File .\build_pdf.ps1

$ErrorActionPreference = 'Stop'
$doc = Split-Path -Parent $MyInvocation.MyCommand.Path

$pandoc = (Get-Command pandoc -ErrorAction SilentlyContinue).Source
if (-not $pandoc) { $pandoc = "$env:LOCALAPPDATA\Pandoc\pandoc.exe" }
if (-not (Test-Path $pandoc)) { throw 'No se encontró pandoc.' }

& $pandoc "$doc\informe.md" -f markdown -t html5 -s `
    --css informe.css --metadata lang=es -o "$doc\informe.html"

$browsers = @(
    'C:\Program Files\Google\Chrome\Application\chrome.exe',
    'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
    'C:\Program Files\Microsoft\Edge\Application\msedge.exe'
)
$browser = $browsers | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { throw 'No se encontró Chrome ni Edge.' }

$url = 'file:///' + ($doc -replace '\\', '/') + '/informe.html'
& $browser --headless=new --disable-gpu --no-pdf-header-footer `
    --print-to-pdf="$doc\informe.pdf" $url

Write-Host "Generado: $doc\informe.pdf"
