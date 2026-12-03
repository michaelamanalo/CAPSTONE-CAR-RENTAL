$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$environmentPath = Join-Path $projectRoot '.env.staging.local'
if (-not (Test-Path -LiteralPath $environmentPath -PathType Leaf)) {
  throw 'The dedicated .env.staging.local file is missing.'
}

$env:GFLEET_ENV = 'staging'
Set-Location -LiteralPath $projectRoot
Write-Output 'Starting the API with the isolated staging environment; booking mutations remain controlled by the backend flag.'
& node server.js
exit $LASTEXITCODE
