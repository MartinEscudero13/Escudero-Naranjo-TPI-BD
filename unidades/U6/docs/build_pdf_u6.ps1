# Genera informe_u6.pdf a partir de informe_u6.md.
# Requiere pandoc y Chrome o Edge (headless).
#   powershell -ExecutionPolicy Bypass -File .\build_pdf_u6.ps1

$ErrorActionPreference = 'Stop'
$doc = Split-Path -Parent $MyInvocation.MyCommand.Path

$pandoc = (Get-Command pandoc -ErrorAction SilentlyContinue).Source
if (-not $pandoc) { $pandoc = "$env:LOCALAPPDATA\Pandoc\pandoc.exe" }
if (-not (Test-Path $pandoc)) { throw 'No se encontró pandoc.' }

& $pandoc "$doc\informe_u6.md" -f markdown -t html5 -s `
    --css informe_u6.css --metadata lang=es -o "$doc\informe_u6.html"

$browsers = @(
    'C:\Program Files\Google\Chrome\Application\chrome.exe',
    'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
    'C:\Program Files\Microsoft\Edge\Application\msedge.exe'
)
$browser = $browsers | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { throw 'No se encontró Chrome ni Edge.' }

$url = 'file:///' + ($doc -replace '\\', '/') + '/informe_u6.html'
& $browser --headless=new --disable-gpu --no-pdf-header-footer `
    --print-to-pdf="$doc\informe_u6.pdf" $url

Write-Host "Generado: $doc\informe_u6.pdf"
