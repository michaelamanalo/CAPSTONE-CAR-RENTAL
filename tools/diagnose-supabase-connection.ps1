[CmdletBinding()]
param(
  [ValidateSet('Staging', 'Production', 'Both')]
  [string]$Environment = 'Both',
  [string]$PoolerHost = 'aws-0-ap-southeast-1.pooler.supabase.com',
  [ValidateRange(1, 15)]
  [int]$TimeoutSeconds = 5,
  [switch]$TestAuthentication
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$results = New-Object 'System.Collections.Generic.List[object]'

function Add-Result {
  param([string]$EnvironmentName, [string]$Stage, [string]$Status, [string]$Detail)
  $results.Add([pscustomobject]@{
    Environment = $EnvironmentName
    Stage = $Stage
    Status = $Status
    Detail = $Detail
  }) | Out-Null
  Write-Output ('[{0}] {1}: {2} - {3}' -f $EnvironmentName.ToUpperInvariant(), $Stage, $Status, $Detail)
}

function Read-EnvironmentFile {
  param([string]$Path)
  $values = @{}
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
    return $values
  }
  foreach ($line in Get-Content -LiteralPath $Path) {
    if ($line -match '^\s*([^#=\s]+)\s*=\s*(.*?)\s*$') {
      $name = $Matches[1]
      $value = $Matches[2]
      if ($value.Length -ge 2 -and (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'")))) {
        $value = $value.Substring(1, $value.Length - 2)
      }
      $values[$name] = $value
    }
  }
  return $values
}

function Find-PostgresTool {
  param([string]$Name)
  $command = Get-Command $Name -ErrorAction SilentlyContinue
  if ($command) {
    return $command.Source
  }
  foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
    if ($base) {
      $installRoot = Join-Path $base 'PostgreSQL'
      if (Test-Path -LiteralPath $installRoot -PathType Container) {
        $candidates = Get-ChildItem -LiteralPath $installRoot -Directory -ErrorAction SilentlyContinue |
          Sort-Object Name -Descending
        foreach ($candidate in $candidates) {
          $toolPath = Join-Path (Join-Path $candidate.FullName 'bin') ($Name + '.exe')
          if (Test-Path -LiteralPath $toolPath -PathType Leaf) {
            return $toolPath
          }
        }
      }
    }
  }
  return $null
}

function Get-ResolvedAddresses {
  param([string]$HostName)
  try {
    $lookup = [System.Net.Dns]::GetHostAddressesAsync($HostName)
    if (-not $lookup.Wait($TimeoutSeconds * 1000)) {
      return ,@()
    }
    $addresses = $lookup.GetAwaiter().GetResult() |
      ForEach-Object { $_.IPAddressToString } |
      Sort-Object -Unique
    return ,@($addresses)
  } catch {
    return ,@()
  }
}

function Test-TcpPort {
  param([string]$HostName, [int]$Port)
  $client = New-Object System.Net.Sockets.TcpClient
  try {
    $connect = $client.ConnectAsync($HostName, $Port)
    if (-not $connect.Wait($TimeoutSeconds * 1000)) {
      return $false
    }
    return $client.Connected
  } catch {
    return $false
  } finally {
    $client.Dispose()
  }
}

function Get-NetworkInt32Bytes {
  param([int]$Value)
  $bytes = [BitConverter]::GetBytes($Value)
  if ([BitConverter]::IsLittleEndian) {
    [Array]::Reverse($bytes)
  }
  return ,$bytes
}

function Read-ExactBytes {
  param([System.IO.Stream]$Stream, [int]$Count)
  $buffer = New-Object byte[] $Count
  $offset = 0
  while ($offset -lt $Count) {
    $read = $Stream.Read($buffer, $offset, $Count - $offset)
    if ($read -le 0) {
      throw 'The server closed the connection during PostgreSQL negotiation.'
    }
    $offset += $read
  }
  return ,$buffer
}

function Test-PostgresStartup {
  param([string]$HostName, [int]$Port, [string]$ProjectRef)
  $client = New-Object System.Net.Sockets.TcpClient
  $ssl = $null
  $stage = 'TCP'
  try {
    $connect = $client.ConnectAsync($HostName, $Port)
    if (-not $connect.Wait($TimeoutSeconds * 1000)) {
      return [pscustomobject]@{ Tls = 'INCONCLUSIVE'; Startup = 'INCONCLUSIVE'; Detail = 'connection timed out' }
    }
    $client.ReceiveTimeout = $TimeoutSeconds * 1000
    $client.SendTimeout = $TimeoutSeconds * 1000
    $stream = $client.GetStream()
    $sslRequest = [byte[]](0, 0, 0, 8, 4, 210, 22, 47)
    $stream.Write($sslRequest, 0, $sslRequest.Length)
    $stream.Flush()
    $sslReply = Read-ExactBytes -Stream $stream -Count 1
    if ($sslReply[0] -ne [byte][char]'S') {
      return [pscustomobject]@{ Tls = 'FAIL'; Startup = 'INCONCLUSIVE'; Detail = 'server did not accept PostgreSQL SSL negotiation' }
    }

    $stage = 'TLS'
    $ssl = New-Object System.Net.Security.SslStream($stream, $true)
    $ssl.AuthenticateAsClient($HostName)

    $stage = 'PostgreSQL startup'
    $body = New-Object 'System.Collections.Generic.List[byte]'
    $body.AddRange((Get-NetworkInt32Bytes 196608))
    foreach ($pair in @(@('user', ('postgres.' + $ProjectRef)), @('database', 'postgres'), @('client_encoding', 'UTF8'))) {
      $body.AddRange([Text.Encoding]::ASCII.GetBytes([string]$pair[0]))
      $body.Add(0)
      $body.AddRange([Text.Encoding]::ASCII.GetBytes([string]$pair[1]))
      $body.Add(0)
    }
    $body.Add(0)
    $frame = New-Object 'System.Collections.Generic.List[byte]'
    $frame.AddRange((Get-NetworkInt32Bytes ($body.Count + 4)))
    $frame.AddRange($body)
    $frameBytes = $frame.ToArray()
    $ssl.Write($frameBytes, 0, $frameBytes.Length)
    $ssl.Flush()

    for ($index = 0; $index -lt 8; $index++) {
      $messageType = [char](Read-ExactBytes -Stream $ssl -Count 1)[0]
      $lengthBytes = Read-ExactBytes -Stream $ssl -Count 4
      if ([BitConverter]::IsLittleEndian) {
        [Array]::Reverse($lengthBytes)
      }
      $messageLength = [BitConverter]::ToInt32($lengthBytes, 0)
      if ($messageLength -lt 4 -or $messageLength -gt 65536) {
        throw 'The server returned an invalid PostgreSQL startup frame.'
      }
      $messageBody = Read-ExactBytes -Stream $ssl -Count ($messageLength - 4)
      if ($messageType -eq 'R') {
        $authCode = [BitConverter]::ToInt32([byte[]]@($messageBody[0], $messageBody[1], $messageBody[2], $messageBody[3]), 0)
        if ([BitConverter]::IsLittleEndian) {
          $authCodeBytes = [byte[]]@($messageBody[0], $messageBody[1], $messageBody[2], $messageBody[3])
          [Array]::Reverse($authCodeBytes)
          $authCode = [BitConverter]::ToInt32($authCodeBytes, 0)
        }
        return [pscustomobject]@{ Tls = 'PASS'; Startup = 'PASS'; Detail = "PostgreSQL requested authentication method $authCode (credentials not sent)" }
      }
      if ($messageType -eq 'E') {
        return [pscustomobject]@{ Tls = 'PASS'; Startup = 'FAIL'; Detail = 'PostgreSQL rejected the startup parameters; verify the project-specific username and database in Supabase' }
      }
      if ($messageType -eq 'Z') {
        return [pscustomobject]@{ Tls = 'PASS'; Startup = 'PASS'; Detail = 'PostgreSQL startup completed without an authentication challenge' }
      }
    }
    return [pscustomobject]@{ Tls = 'PASS'; Startup = 'INCONCLUSIVE'; Detail = 'PostgreSQL responded but did not reach an authentication or ready message within the bounded probe' }
  } catch {
    if ($stage -eq 'TLS') {
      return [pscustomobject]@{ Tls = 'FAIL'; Startup = 'INCONCLUSIVE'; Detail = 'TLS handshake failed or timed out' }
    }
    if ($stage -eq 'PostgreSQL startup') {
      return [pscustomobject]@{ Tls = 'PASS'; Startup = 'INCONCLUSIVE'; Detail = 'TLS succeeded; PostgreSQL startup did not complete within the bounded probe' }
    }
    return [pscustomobject]@{ Tls = 'INCONCLUSIVE'; Startup = 'INCONCLUSIVE'; Detail = 'PostgreSQL SSL negotiation failed or timed out' }
  } finally {
    if ($ssl) {
      $ssl.Dispose()
    }
    $client.Dispose()
  }
}

function Invoke-ReadOnlyAuthenticationTest {
  param([string]$EnvironmentName, [string]$HostName, [int]$Port, [string]$PsqlPath)
  $username = Read-Host "Database username for $EnvironmentName (blank skips authentication)"
  if (-not $username) {
    Add-Result $EnvironmentName "PostgreSQL authentication :$Port" 'INCONCLUSIVE' 'no username supplied'
    return
  }
  $database = Read-Host "Database name for $EnvironmentName (blank uses postgres)"
  if (-not $database) {
    $database = 'postgres'
  }
  $securePassword = Read-Host "Database password for $EnvironmentName (hidden input; blank cancels)" -AsSecureString
  if (-not $securePassword -or $securePassword.Length -eq 0) {
    Add-Result $EnvironmentName "PostgreSQL authentication :$Port" 'INCONCLUSIVE' 'no password supplied'
    return
  }

  $pointer = [IntPtr]::Zero
  try {
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
    $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    $env:PGSSLMODE = 'require'
    $env:PGCONNECT_TIMEOUT = [string]([Math]::Max(2, $TimeoutSeconds))
    $output = & $PsqlPath -X -w -v ON_ERROR_STOP=1 -h $HostName -p $Port -U $username -d $database -c 'SELECT 1 AS connection_ok;' 2>&1
    if ($LASTEXITCODE -eq 0) {
      Add-Result $EnvironmentName "PostgreSQL authentication :$Port" 'PASS' 'read-only SELECT 1 succeeded'
    } else {
      Add-Result $EnvironmentName "PostgreSQL authentication :$Port" 'FAIL' "psql exited with code $LASTEXITCODE; inspect the local psql error without sharing credentials"
    }
  } finally {
    if ($pointer -ne [IntPtr]::Zero) {
      [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    }
    Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    Remove-Item Env:PGSSLMODE -ErrorAction SilentlyContinue
    Remove-Item Env:PGCONNECT_TIMEOUT -ErrorAction SilentlyContinue
    $securePassword.Dispose()
  }
}

$psqlPath = Find-PostgresTool -Name 'psql'
$pgDumpPath = Find-PostgresTool -Name 'pg_dump'
foreach ($tool in @(@{ Name = 'psql'; Path = $psqlPath }, @{ Name = 'pg_dump'; Path = $pgDumpPath })) {
  if ($tool.Path) {
    $version = (& $tool.Path --version 2>$null | Out-String).Trim()
    Write-Output ("{0}: {1}" -f $tool.Name, $version)
  } else {
    Write-Output ("{0}: NOT FOUND in PATH or standard PostgreSQL install directories" -f $tool.Name)
  }
}

$targets = @()
if ($Environment -in @('Staging', 'Both')) {
  $targets += @{ Name = 'Staging'; File = '.env.staging.local' }
}
if ($Environment -in @('Production', 'Both')) {
  $targets += @{ Name = 'Production'; File = '.env.server' }
}

foreach ($target in $targets) {
  $values = Read-EnvironmentFile -Path (Join-Path $projectRoot $target.File)
  $urlText = [string]$values['SUPABASE_URL']
  $projectRef = [string]$values['GFLEET_STAGING_PROJECT_REF']
  $apiHost = $null
  try {
    $apiUri = [Uri]$urlText
    if ($apiUri.Scheme -eq 'https') {
      $apiHost = $apiUri.Host
    }
  } catch {
    $apiHost = $null
  }
  if ($target.Name -eq 'Staging' -and (-not $projectRef -or -not $apiHost -or $apiHost -ne "$projectRef.supabase.co")) {
    Add-Result $target.Name 'Configuration' 'FAIL' 'staging API host and GFLEET_STAGING_PROJECT_REF are missing or do not match'
    continue
  }
  if (-not $apiHost) {
    Add-Result $target.Name 'Configuration' 'FAIL' 'missing or invalid HTTPS SUPABASE_URL in the selected environment file'
    continue
  }
  if (-not $projectRef) {
    $projectRef = $apiHost.Split('.')[0]
  }
  if (-not $values['SUPABASE_PUBLISHABLE_KEY'] -and -not $values['SUPABASE_ANON_KEY']) {
    Add-Result $target.Name 'Configuration' 'INCONCLUSIVE' 'public API key is not configured in the selected file; no key value is displayed'
  } else {
    Add-Result $target.Name 'Configuration' 'PASS' "selected $($target.File); API host and key presence checked without displaying key material"
  }

  foreach ($hostName in @(@{ Name = 'Supabase API DNS'; Host = $apiHost }, @{ Name = 'Pooler DNS'; Host = $PoolerHost })) {
    $addresses = Get-ResolvedAddresses -HostName $hostName.Host
    if ($addresses.Count -gt 0) {
      Add-Result $target.Name $hostName.Name 'PASS' ("{0} resolved to {1}" -f $hostName.Host, ($addresses -join ', '))
    } else {
      Add-Result $target.Name $hostName.Name 'FAIL' ("{0} did not resolve using the system resolver" -f $hostName.Host)
    }
  }

  foreach ($port in @(5432, 6543)) {
    if (-not (Test-TcpPort -HostName $PoolerHost -Port $port)) {
      Add-Result $target.Name "TCP :$Port" 'FAIL' "no TCP connection within $TimeoutSeconds seconds; this does not establish a password or PostgreSQL authentication problem"
      continue
    }
    Add-Result $target.Name "TCP :$Port" 'PASS' 'socket opened only; PostgreSQL startup is not yet verified'

    $postgres = Test-PostgresStartup -HostName $PoolerHost -Port $port -ProjectRef $projectRef
    Add-Result $target.Name "TLS :$Port" $postgres.Tls $postgres.Detail
    Add-Result $target.Name "PostgreSQL startup :$Port" $postgres.Startup $postgres.Detail

    if ($TestAuthentication) {
      if ($psqlPath) {
        Invoke-ReadOnlyAuthenticationTest -EnvironmentName $target.Name -HostName $PoolerHost -Port $port -PsqlPath $psqlPath
      } else {
        Add-Result $target.Name "PostgreSQL authentication :$Port" 'INCONCLUSIVE' 'psql is unavailable; no credentials were requested'
      }
    }
  }

  try {
    $authUri = "https://$apiHost/auth/v1/settings"
    $response = Invoke-WebRequest -Uri $authUri -Method Get -TimeoutSec $TimeoutSeconds -UseBasicParsing
    Add-Result $target.Name 'Supabase Auth HTTP' 'PASS' ("endpoint returned HTTP {0} without credentials" -f [int]$response.StatusCode)
  } catch {
    $statusCode = $null
    if ($_.Exception.Response) {
      try { $statusCode = [int]$_.Exception.Response.StatusCode } catch { $statusCode = $null }
    }
    if ($statusCode) {
      if ($statusCode -eq 401) {
        Add-Result $target.Name 'Supabase Auth HTTP' 'PASS' 'endpoint responded HTTP 401 without credentials; gateway is reachable, user authentication was not tested'
      } else {
        Add-Result $target.Name 'Supabase Auth HTTP' 'INCONCLUSIVE' ("endpoint responded HTTP {0}; no credentials were sent" -f $statusCode)
      }
    } else {
      Add-Result $target.Name 'Supabase Auth HTTP' 'FAIL' 'endpoint could not be reached; check DNS, routing, TLS, and Supabase project status'
    }
  }
}

Write-Output ''
Write-Output 'Diagnostic summary (TCP PASS is not proof of PostgreSQL connectivity):'
$results | Format-Table -AutoSize Environment, Stage, Status, Detail | Out-String | Write-Output
$failed = @($results | Where-Object { $_.Status -eq 'FAIL' }).Count
$inconclusive = @($results | Where-Object { $_.Status -eq 'INCONCLUSIVE' }).Count
Write-Output ("Totals: {0} PASS, {1} FAIL, {2} INCONCLUSIVE" -f @($results | Where-Object { $_.Status -eq 'PASS' }).Count, $failed, $inconclusive)
