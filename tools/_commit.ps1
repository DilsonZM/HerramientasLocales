Set-Location "C:\Users\dzuleta2\Documents\Agentes\WorkTrack"

# El pager `less` no existe en Windows: forzar que no lo use
$env:GIT_PAGER = "cat"
$env:PAGER = "cat"

git add -A
Write-Host "--- staged ---"
git status --short

$mensaje = "Dejar el entorno solo con Node y Git: retirar el proxy de compresion"
git commit -m $mensaje

Write-Host ""
Write-Host "--- log ---"
git --no-pager log --oneline -3
