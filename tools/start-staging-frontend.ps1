param([switch]$ValidateOnly)
$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$environmentPath = Join-Path $projectRoot '.env.staging.local'
if (-not (Test-Path -LiteralPath $environmentPath -PathType Leaf)) {
  throw 'The dedicated .env.staging.local file is missing.'
}

$staging = @{}
foreach ($line in Get-Content -LiteralPath $environmentPath) {
  if ($line -match '^\s*([^#=\s]+)\s*=\s*(.*?)\s*$') {
    $name = $Matches[1]
    $value = $Matches[2]
    if ($value.Length -ge 2 -and (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'")))) {
      $value = $value.Substring(1, $value.Length - 2)
    }
    $staging[$name] = $value
  }
}

$projectRef = [string]$staging['GFLEET_STAGING_PROJECT_REF']
$supabaseUrl = ([string]$staging['SUPABASE_URL']).TrimEnd('/')
try {
  $parsedUrl = [Uri]$supabaseUrl
} catch {
  throw 'The staging Supabase URL is missing or invalid.'
}
if ($staging['GFLEET_ENV'] -ne 'staging' -or
    -not $projectRef -or
    $parsedUrl.Scheme -ne 'https' -or
    $parsedUrl.Host -ne "$projectRef.supabase.co") {
  throw 'The staging environment marker, project ref, and HTTPS Supabase URL must match.'
}

$backendHost = [string]$staging['HOST']
if (-not $backendHost) {
  $backendHost = '127.0.0.1'
}
if ($backendHost -notin @('127.0.0.1', 'localhost')) {
  throw 'The staging backend HOST must be loopback-only.'
}
$backendPort = 4000
if ($staging['PORT']) {
  $parsedPort = 0
  if (-not [int]::TryParse([string]$staging['PORT'], [ref]$parsedPort) -or $parsedPort -lt 1 -or $parsedPort -gt 65535) {
    throw 'The staging backend PORT must be a valid TCP port.'
  }
  $backendPort = $parsedPort
}
$apiTargetHost = if ($backendHost -eq 'localhost') { 'localhost' } else { '127.0.0.1' }
$apiTarget = "http://${apiTargetHost}:$backendPort"

$apiKey = [string]$staging['SUPABASE_PUBLISHABLE_KEY']
if ($apiKey) {
  if (-not $apiKey.StartsWith('sb_publishable_')) {
    throw 'The staging publishable key has an invalid key type.'
  }
} else {
  $apiKey = [string]$staging['SUPABASE_ANON_KEY']
  $parts = $apiKey.Split('.')
  if ($parts.Length -ne 3) {
    throw 'Provide a staging publishable key or legacy anon key.'
  }
  try {
    $payload = $parts[1].Replace('-', '+').Replace('_', '/')
    switch ($payload.Length % 4) {
      2 { $payload += '==' }
      3 { $payload += '=' }
    }
    $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
  } catch {
    throw 'The staging legacy anon key is not a valid JWT.'
  }
  if ($claims.role -ne 'anon') {
    throw 'The staging JWT key must have the anon role; service-role keys are not allowed in browser code.'
  }
}

if ($ValidateOnly) {
  Write-Output "Staging frontend configuration validated for project $projectRef with loopback API target $apiTarget; no secrets were displayed."
  exit 0
}

$env:REACT_APP_SUPABASE_URL = $supabaseUrl
$env:REACT_APP_SUPABASE_ANON_KEY = $apiKey
$env:REACT_APP_DEMO_MODE = 'false'
$env:GFLEET_API_TARGET = $apiTarget
Set-Location -LiteralPath $projectRoot
Write-Output "Starting the frontend against staging project $projectRef (booking mutations remain controlled by the backend flag)."
& npm.cmd start
exit $LASTEXITCODE
