<#
.SYNOPSIS
    One-shot setup for Smart Restaurant: dependencies, .env, database, seed.

.DESCRIPTION
    Runs the whole manual setup in one command and is safe to re-run.
    Skips work that is already done, so it also works as a health check.

.PARAMETER Database
    sqlite (default) - no server needed, file at backend/prisma/dev.db
    postgres         - needs a running PostgreSQL and -DatabaseUrl

.PARAMETER DatabaseUrl
    DATABASE_URL to write into .env. Implied by -Database postgres.

.PARAMETER Reset
    Delete the SQLite database and rebuild it from migrations + seed.

.PARAMETER Force
    Reinstall node_modules even when they already exist.

.PARAMETER SkipSeed
    Create the schema but leave the tables empty.

.EXAMPLE
    .\scripts\setup.ps1

.EXAMPLE
    .\scripts\setup.ps1 -DatabaseUrl "postgresql://postgres:secret@localhost:5432/smart_restaurant"
#>
[CmdletBinding()]
param(
    [ValidateSet('sqlite', 'postgres')]
    [string]$Database = 'sqlite',
    [string]$DatabaseUrl,
    [switch]$Reset,
    [switch]$Force,
    [switch]$SkipSeed
)

$ErrorActionPreference = 'Stop'
# One clean error line instead of a PowerShell stack trace.
trap { Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
$root = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $root '.env'
$dbFile = Join-Path $root 'backend/prisma/dev.db'

function Write-Step([string]$text) { Write-Host "`n==> $text" -ForegroundColor Cyan }
function Write-Ok([string]$text) { Write-Host "    $text" -ForegroundColor Green }
function Write-Warn([string]$text) { Write-Host "    ! $text" -ForegroundColor Yellow }

function Invoke-Native([string]$what, [scriptblock]$block) {
    & $block
    if ($LASTEXITCODE -ne 0) {
        throw "$what failed (exit code $LASTEXITCODE). Scroll up for the first error."
    }
}

# Fail before any install when the database choice is incomplete.
if ($DatabaseUrl) {
    if ($DatabaseUrl -match '^postgres') { $Database = 'postgres' }
} elseif ($Database -eq 'postgres') {
    throw '-Database postgres needs -DatabaseUrl "postgresql://user:pass@host:5432/db".'
}

# ---------- 1. Toolchain ----------
Write-Step 'Checking Node.js and npm'
if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw 'Node.js is not installed. Install the LTS build from https://nodejs.org and re-run.'
}
if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
    throw 'npm is not on PATH. Reinstall Node.js (npm ships with it) and re-run.'
}
$nodeVersion = (node --version).TrimStart('v')
$nodeMajor = [int]($nodeVersion.Split('.')[0])
if ($nodeMajor -lt 20) {
    throw "Node $nodeVersion is too old. This project needs Node 20 or newer."
}
Write-Ok "Node $nodeVersion / npm $((npm --version).Trim())"

if (-not (Get-Command cloudflared -ErrorAction SilentlyContinue)) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Step 'Installing cloudflared (for mobile HTTPS tunnel)'
        winget install --id Cloudflare.cloudflared --accept-package-agreements --accept-source-agreements -e
    } else {
        Write-Warn 'cloudflared not found and winget unavailable; install Cloudflare.cloudflared manually for mobile tunnel.'
    }
} else {
    Write-Ok 'cloudflared: already installed'
}

# ---------- 2. Dependencies ----------
Write-Step 'Installing dependencies (root, backend, frontend)'
$projects = @(
    @{ Name = 'root'; Path = $root },
    @{ Name = 'backend'; Path = (Join-Path $root 'backend') },
    @{ Name = 'frontend'; Path = (Join-Path $root 'frontend') }
)
foreach ($project in $projects) {
    $modules = Join-Path $project.Path 'node_modules'
    $lock = Join-Path $project.Path 'package-lock.json'
    if ((Test-Path $modules) -and -not $Force) {
        Write-Ok "$($project.Name): already installed (use -Force to reinstall)"
        continue
    }
    $command = if (Test-Path $lock) { 'ci' } else { 'install' }
    Push-Location $project.Path
    try {
        Invoke-Native "npm $command in $($project.Name)" { npm $command --no-audit --no-fund }
    }
    finally { Pop-Location }
    Write-Ok "$($project.Name): npm $command done"
}

# ---------- 3. Environment file ----------
Write-Step 'Configuring .env'
$absoluteDbPath = $dbFile.Replace('\', '/')
$defaultUrl = "file:$absoluteDbPath"
$resolvedUrl = if ($DatabaseUrl) { $DatabaseUrl } else { $defaultUrl }

$localIp = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object {
        $_.IPAddress -ne '127.0.0.1' -and
        $_.IPAddress -notlike '169.254.*' -and
        $_.PrefixOrigin -ne 'WellKnown'
    } |
    Sort-Object -Property InterfaceMetric |
    Select-Object -First 1 -ExpandProperty IPAddress)
if (-not $localIp) { $localIp = 'localhost' }
$frontendUrl = "http://${localIp}:5173"

if (Test-Path $envFile) {
    $existing = Get-Content $envFile -Raw
    $hasDb = $existing -match '(?m)^\s*DATABASE_URL\s*='
    $hasJwt = $existing -match '(?m)^\s*JWT_SECRET\s*=\s*\S'
    $hasFrontendUrl = $existing -match '(?m)^\s*FRONTEND_URL\s*='
    if (-not $hasDb) {
        Add-Content $envFile "`nDATABASE_URL=`"$resolvedUrl`""
        Write-Ok 'Added missing DATABASE_URL'
    }
    elseif (-not $DatabaseUrl) {
        $currentDb = ([regex]::Match($existing, '(?m)^\s*DATABASE_URL\s*=\s*"?([^"\r\n]*)"?')).Groups[1].Value
        if ($currentDb -match '^file:' -and $currentDb -notmatch [regex]::Escape($root)) {
            Write-Warn "existing .env DATABASE_URL points elsewhere: $currentDb"
            Write-Warn "if the database looks empty, set DATABASE_URL=`"$resolvedUrl`" or run with -Reset"
        }
    }
    if (-not $hasJwt) {
        $secret = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 48 | ForEach-Object { [char]$_ })
        Add-Content $envFile "JWT_SECRET=`"$secret`""
        Write-Ok 'Added missing JWT_SECRET'
    }
    if (-not $hasFrontendUrl) {
        Add-Content $envFile "FRONTEND_URL=`"$frontendUrl`""
        Write-Ok "Added missing FRONTEND_URL ($frontendUrl)"
    }
    elseif ($localIp -ne 'localhost' -and $existing -match '(?m)^\s*FRONTEND_URL\s*=\s*"?(http://localhost:5173|)"?\s*$') {
        $updated = [regex]::Replace($existing, '(?m)^\s*FRONTEND_URL\s*=.*$', "FRONTEND_URL=`"$frontendUrl`"")
        [System.IO.File]::WriteAllText($envFile, $updated, (New-Object System.Text.UTF8Encoding($false)))
        Write-Ok "Updated FRONTEND_URL to $frontendUrl"
    }
    Write-Ok '.env kept (existing values left untouched)'
}
else {
    $secret = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 48 | ForEach-Object { [char]$_ })
    $content = @"
# Generated by scripts/setup.ps1 - safe to edit, gitignored.
PORT=5000
NODE_ENV=development

# Absolute path on purpose: the Prisma CLI (schema dir) and the running
# server (project root) resolve relative file: paths differently.
DATABASE_URL="$resolvedUrl"

JWT_SECRET="$secret"
JWT_EXPIRES_IN="8h"

FRONTEND_URL="$frontendUrl"

# Optional - only needed for menu image uploads (admin). Leave empty to disable.
CLOUDINARY_CLOUD_NAME=
CLOUDINARY_API_KEY=
CLOUDINARY_API_SECRET=
"@
    # .env is gitignored. Write UTF-8 without BOM so the first key parses on every Node version.
    [System.IO.File]::WriteAllText($envFile, $content, (New-Object System.Text.UTF8Encoding($false)))
    Write-Ok "Created .env (DATABASE_URL=$resolvedUrl)"
}

# Prisma and the server both read this; setting it here beats any stale file value.
$env:DATABASE_URL = $resolvedUrl
$env:PORT = '5000'

# ---------- 3b. Windows Firewall (for mobile QR / LAN access) ----------
Write-Step 'Checking Windows Firewall rules (ports 5000, 5173)'
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($isAdmin) {
    foreach ($port in @(5000, 5173)) {
        $ruleName = "SmartRestaurant-Port-$port"
        if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
            New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -LocalPort $port -Protocol TCP -Action Allow | Out-Null
            Write-Ok "Added firewall rule for port $port"
        } else {
            Write-Ok "Firewall rule for port $port already exists"
        }
    }
} else {
    $missing = @(5000, 5173) | Where-Object { -not (Get-NetFirewallRule -DisplayName "SmartRestaurant-Port-$_" -ErrorAction SilentlyContinue) }
    if ($missing.Count -gt 0) {
        Write-Step 'Requesting Administrator permission (UAC) to allow ports 5000 and 5173 in Windows Firewall...'
        $fwCmd = ($missing | ForEach-Object { "New-NetFirewallRule -DisplayName 'SmartRestaurant-Port-$_' -Direction Inbound -LocalPort $_ -Protocol TCP -Action Allow | Out-Null" }) -join '; '
        try {
            Start-Process powershell -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"$fwCmd`""
            Write-Ok 'Firewall rules added for ports 5000 and 5173'
        } catch {
            Write-Warn 'UAC was cancelled - skipped firewall rules.'
        }
    } else {
        Write-Ok 'Firewall rules for ports 5000 and 5173 already exist'
    }
}

# ---------- 4. Database ----------
Push-Location (Join-Path $root 'backend')
try {
    if ($Reset -and $Database -eq 'sqlite') {
        Write-Step 'Resetting SQLite database'
        foreach ($stale in @($dbFile, "$dbFile-journal")) {
            if (Test-Path $stale) { Remove-Item $stale -Force }
        }
        Write-Ok 'dev.db removed'
    }

    Write-Step 'Generating Prisma client'
    Invoke-Native 'prisma generate' { npx prisma generate }
    Write-Ok 'client generated'

    Write-Step 'Creating / updating the schema'
    if ($Database -eq 'postgres') {
        # The bundled migrations are SQLite-flavoured, so push the schema instead.
        Invoke-Native 'prisma db push' { npx prisma db push --skip-generate }
        Write-Ok 'schema pushed to PostgreSQL'
    }
    else {
        Invoke-Native 'prisma migrate deploy' { npx prisma migrate deploy }
        Write-Ok 'migrations applied'
    }

    if (-not $SkipSeed) {
        Write-Step 'Seeding demo data (skipped when data already exists)'
        $check = @'
import { PrismaClient } from '@prisma/client';
const prisma = new PrismaClient();
try {
  const users = await prisma.user.count();
  console.log(users > 0 ? 'HAS_DATA' : 'EMPTY');
} finally {
  await prisma.$disconnect();
}
'@
        $probe = (& node --input-type=module -e $check 2>&1) -join "`n"
        if ($probe -match 'EMPTY') {
            Invoke-Native 'prisma db seed' { npx prisma db seed }
            Write-Ok 'demo data seeded'
        }
        elseif ($probe -match 'HAS_DATA') {
            Write-Ok 'database already has data, seed skipped'
        }
        else {
            Write-Warn 'could not read the database - run: npm run db:seed'
            Write-Warn ($probe -split "`n" | Select-Object -First 3)
        }
    }
}
finally { Pop-Location }

# ---------- 5. Done ----------
Write-Host "`nSetup complete." -ForegroundColor Green
Write-Host @"

  Start everything:   npm run dev
  Backend:            http://localhost:5000/api/v1
  Frontend:           http://localhost:5173
  Admin login:        admin@restaurant.com / admin123

  Re-run any time - completed steps are skipped.
  Need a clean database?  .\scripts\setup.ps1 -Reset
  Tests:                  npm test --prefix backend
"@
