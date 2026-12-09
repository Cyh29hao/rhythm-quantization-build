$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $repoRoot 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

function Find-DiamondCli {
    if ($env:DIAMOND_ROOT) {
        $root = $env:DIAMOND_ROOT
        $direct = @(
            (Join-Path $root 'bin\nt64\pnmainc.exe'),
            (Join-Path $root 'bin\nt\pnmainc.exe')
        )
        foreach ($candidate in $direct) {
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                return (Get-Item -LiteralPath $candidate)
            }
        }
        throw "DIAMOND_ROOT is set to '$root', but pnmainc.exe was not found under bin\nt64 or bin\nt."
    }

    $known = @(
        'C:\lscc\diamond\3.14\bin\nt64\pnmainc.exe',
        'C:\lscc\diamond\3.14\bin\nt\pnmainc.exe',
        'C:\lscc\diamond\3.14_x64\bin\nt64\pnmainc.exe',
        'C:\Program Files\Lattice Semiconductor\Diamond\3.14\bin\nt64\pnmainc.exe',
        'C:\Program Files (x86)\Lattice Semiconductor\Diamond\3.14\bin\nt\pnmainc.exe'
    )
    foreach ($candidate in $known) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Get-Item -LiteralPath $candidate)
        }
    }

    $searchRoots = @(
        'C:\lscc\diamond',
        'C:\Program Files\Lattice Semiconductor',
        'C:\Program Files (x86)\Lattice Semiconductor'
    ) | Where-Object { Test-Path -LiteralPath $_ -PathType Container }

    foreach ($root in $searchRoots) {
        $found = Get-ChildItem -LiteralPath $root -Filter 'pnmainc.exe' -File -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($found) { return $found }
    }

    throw 'Could not find Diamond pnmainc.exe. Install Lattice Diamond 3.14 or set DIAMOND_ROOT to its installation directory.'
}

$pnmainc = Find-DiamondCli
# pnmainc.exe is normally <DiamondRoot>\bin\<platform>\pnmainc.exe.
$platformDir = Split-Path -Parent $pnmainc.FullName
$binDir = Split-Path -Parent $platformDir
$diamondRoot = Split-Path -Parent $binDir
$foundry = Join-Path $diamondRoot 'ispFPGA'

if (-not (Test-Path -LiteralPath $foundry -PathType Container)) {
    throw "Diamond was found at '$($pnmainc.FullName)', but expected Foundry directory '$foundry' is missing."
}

$env:LSC_INI_PATH = ''
$env:LSC_DIAMOND = 'true'
$env:FOUNDRY = $foundry

$tclLibRoot = Join-Path $diamondRoot 'tcltk\lib'
if (Test-Path -LiteralPath $tclLibRoot -PathType Container) {
    $tclLib = Get-ChildItem -LiteralPath $tclLibRoot -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending |
        Select-Object -First 1
    if ($tclLib) { $env:TCL_LIBRARY = $tclLib.FullName }
}

$toolPaths = @(
    (Join-Path $foundry 'bin\nt64'),
    (Join-Path $foundry 'bin\nt'),
    (Join-Path $binDir 'nt64'),
    (Join-Path $binDir 'nt')
) | Where-Object { Test-Path -LiteralPath $_ -PathType Container }
$env:PATH = (($toolPaths + @($env:PATH)) -join ';')

$workDir = Join-Path $env:RUNNER_TEMP 'diamond-smoke'
New-Item -ItemType Directory -Force -Path $workDir | Out-Null
$tclScript = Join-Path $PSScriptRoot 'diamond-smoke.tcl'
$logPath = Join-Path $logDir 'diamond-smoke.log'

Write-Host "Diamond CLI: $($pnmainc.FullName)"
Write-Host "Diamond root: $diamondRoot"
Write-Host "Foundry: $foundry"
Write-Host "Tcl library: $env:TCL_LIBRARY"
Write-Host 'Running the minimal Tcl startup test (no project is opened; no FPGA build is performed).'

Push-Location $workDir
try {
    & $pnmainc.FullName $tclScript 2>&1 | Tee-Object -FilePath $logPath
    $diamondExitCode = $LASTEXITCODE
}
finally {
    Pop-Location
}

if ($diamondExitCode -ne 0) {
    throw "Diamond Tcl shell returned exit code $diamondExitCode. See logs/diamond-smoke.log."
}

$logText = Get-Content -LiteralPath $logPath -Raw
if ($logText -notmatch 'DIAMOND_TCL_SCRIPT_EXECUTED') {
    throw 'Diamond process exited without the expected Tcl marker. The CLI startup test is inconclusive; inspect logs/diamond-smoke.log.'
}

Write-Host 'DIAMOND_CLI_SMOKE_PASS'
