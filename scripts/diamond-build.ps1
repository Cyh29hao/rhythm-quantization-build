param(
    [Parameter(Mandatory = $true)][string]$ProjectRoot,
    [string]$DiamondRoot = $env:DIAMOND_ROOT
)

$ErrorActionPreference = 'Stop'
$workspace = $env:GITHUB_WORKSPACE
if (-not $workspace) { $workspace = (Get-Location).Path }
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
$logDir = Join-Path $workspace 'logs'
$outDir = Join-Path $workspace 'out'
$reportDir = Join-Path $outDir 'reports'
New-Item -ItemType Directory -Force -Path $logDir, $outDir, $reportDir | Out-Null

function Find-DiamondCli {
    if ($DiamondRoot) {
        $root = $DiamondRoot
        foreach ($candidate in @(
            (Join-Path $root 'bin\nt64\pnmainc.exe'),
            (Join-Path $root 'bin\nt\pnmainc.exe')
        )) {
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return Get-Item -LiteralPath $candidate }
        }
        throw "DiamondRoot is '$root', but pnmainc.exe was not found."
    }

    foreach ($candidate in @(
        'C:\lscc\diamond\3.14\bin\nt64\pnmainc.exe',
        'C:\lscc\diamond\3.14\bin\nt\pnmainc.exe',
        'C:\lscc\diamond\3.14_x64\bin\nt64\pnmainc.exe',
        'C:\Program Files\Lattice Semiconductor\Diamond\3.14\bin\nt64\pnmainc.exe',
        'C:\Program Files (x86)\Lattice Semiconductor\Diamond\3.14\bin\nt\pnmainc.exe'
    )) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return Get-Item -LiteralPath $candidate }
    }

    foreach ($root in @('C:\lscc\diamond', 'C:\Program Files\Lattice Semiconductor',
                        'C:\Program Files (x86)\Lattice Semiconductor')) {
        if (Test-Path -LiteralPath $root -PathType Container) {
            $found = Get-ChildItem -LiteralPath $root -Filter 'pnmainc.exe' -File -Recurse -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if ($found) { return $found }
        }
    }
    throw 'Could not locate Lattice Diamond pnmainc.exe.'
}

$rtlPath = Join-Path $ProjectRoot 'rtl\rhythm_fit.vhd'
$hashPath = Join-Path $ProjectRoot 'build\qr50-rtl.sha256'
if (-not (Test-Path -LiteralPath $rtlPath)) { throw "QR50 RTL missing: $rtlPath" }
if (-not (Test-Path -LiteralPath $hashPath)) { throw "QR50 hash manifest missing: $hashPath" }
$expectedHash = (Get-Content -LiteralPath $hashPath -Raw).Trim()
if ($expectedHash -notmatch '^[0-9a-fA-F]{64}$') { throw "Invalid QR50 hash manifest: $hashPath" }
$actualHash = (Get-FileHash -LiteralPath $rtlPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualHash -ne $expectedHash.ToLowerInvariant()) {
    throw "QR50 RTL hash mismatch. Expected $expectedHash; got $actualHash"
}

$ldfText = Get-Content -LiteralPath (Join-Path $ProjectRoot 'build\lab5.ldf') -Raw
if ($ldfText -notmatch 'LCMXO2-4000HC-4MG132C') {
    throw 'Refusing to build: project target is not LCMXO2-4000HC-4MG132C.'
}

$pnmainc = Find-DiamondCli
$platformDir = Split-Path -Parent $pnmainc.FullName
$binDir = Split-Path -Parent $platformDir
$diamondRootFound = Split-Path -Parent $binDir
$foundry = Join-Path $diamondRootFound 'ispFPGA'
if (-not (Test-Path -LiteralPath $foundry -PathType Container)) {
    throw "Diamond Foundry directory missing: $foundry"
}

$env:DIAMOND_ROOT = $diamondRootFound
$env:PROJECT_ROOT = $ProjectRoot
$env:LSC_INI_PATH = ''
$env:LSC_DIAMOND = 'true'
$env:FOUNDRY = $foundry
$tclLibRoot = Join-Path $diamondRootFound 'tcltk\lib'
$tclLib = Join-Path $tclLibRoot 'tcl8.5'
$tkLib = Join-Path $tclLibRoot 'tk8.5'
if (Test-Path -LiteralPath $tclLib -PathType Container) { $env:TCL_LIBRARY = $tclLib }
if (Test-Path -LiteralPath $tkLib -PathType Container) { $env:TK_LIBRARY = $tkLib }
$toolPaths = @(
    (Join-Path $foundry 'bin\nt64'),
    (Join-Path $foundry 'bin\nt'),
    (Join-Path $binDir 'nt64'),
    (Join-Path $binDir 'nt')
) | Where-Object { Test-Path -LiteralPath $_ -PathType Container }
$env:PATH = (($toolPaths + @($env:PATH)) -join ';')

$implDir = Join-Path $ProjectRoot 'build\impl1'
if (Test-Path -LiteralPath $implDir) {
    Remove-Item -LiteralPath $implDir -Recurse -Force
}
$buildTcl = Join-Path $PSScriptRoot 'diamond-build.tcl'
$buildLog = Join-Path $logDir 'diamond-build.log'
Write-Host "Diamond CLI: $($pnmainc.FullName)"
Write-Host "Diamond root: $diamondRootFound"
Write-Host "Project: $ProjectRoot"
Write-Host "QR50 RTL SHA-256: $actualHash"
Write-Host 'Starting Synthesis -> Translate -> Map -> PAR -> PARTrace -> JEDEC export.'

$exitCode = -1
Push-Location $ProjectRoot
try {
    & $pnmainc.FullName $buildTcl 2>&1 | Tee-Object -FilePath $buildLog
    $exitCode = $LASTEXITCODE
}
finally {
    Pop-Location
}

$summary = New-Object System.Collections.Generic.List[string]
$summary.Add('SW3 QR50 Diamond build attempt')
$summary.Add("Project: $ProjectRoot")
$summary.Add('Device: LCMXO2-4000HC-4MG132C')
$summary.Add("Candidate RTL SHA-256: $actualHash")
$summary.Add("pnmainc exit code: $exitCode")

$logText = ''
if (Test-Path -LiteralPath $buildLog) {
    $logText = Get-Content -LiteralPath $buildLog -Raw
    Copy-Item -LiteralPath $buildLog -Destination (Join-Path $reportDir 'diamond-build.log') -Force
}
foreach ($marker in @(
    'DIAMOND_STAGE_SYNTHESIS_DONE',
    'DIAMOND_STAGE_TRANSLATE_DONE',
    'DIAMOND_STAGE_MAP_DONE',
    'DIAMOND_STAGE_PAR_DONE',
    'DIAMOND_STAGE_PARTRACE_DONE',
    'DIAMOND_STAGE_JEDEC_DONE',
    'DIAMOND_BUILD_END'
)) {
    if ($logText -notmatch [regex]::Escape($marker)) { $summary.Add("Missing Tcl marker: $marker") }
}

$mrpPath = Join-Path $ProjectRoot 'build\impl1\lab5_impl1.mrp'
$twrPath = Join-Path $ProjectRoot 'build\impl1\lab5_impl1.twr'
$jedPath = Join-Path $ProjectRoot 'build\impl1\lab5_impl1.jed'
$resources = $null

if (Test-Path -LiteralPath $mrpPath) {
    Copy-Item -LiteralPath $mrpPath -Destination (Join-Path $reportDir 'lab5_impl1.mrp') -Force
    $mrp = Get-Content -LiteralPath $mrpPath -Raw
    $lut = [regex]::Match($mrp, 'Number of LUT4s:\s*(\d+)\s+out of\s+(\d+)')
    $ebr = [regex]::Match($mrp, 'Number of block RAMs:\s*(\d+)\s+out of\s+(\d+)')
    $reg = [regex]::Match($mrp, 'Number of registers:\s*(\d+)\s+out of\s+(\d+)')
    $slice = [regex]::Match($mrp, 'Number of SLICEs:\s*(\d+)\s+out of\s+(\d+)')
    if ($lut.Success -and $ebr.Success) {
        $resources = [pscustomobject]@{
            LutUsed = [int]$lut.Groups[1].Value
            LutLimit = [int]$lut.Groups[2].Value
            EbrUsed = [int]$ebr.Groups[1].Value
            EbrLimit = [int]$ebr.Groups[2].Value
            Registers = if ($reg.Success) { [int]$reg.Groups[1].Value } else { $null }
            RegisterLimit = if ($reg.Success) { [int]$reg.Groups[2].Value } else { $null }
            Slices = if ($slice.Success) { [int]$slice.Groups[1].Value } else { $null }
            SliceLimit = if ($slice.Success) { [int]$slice.Groups[2].Value } else { $null }
        }
        $summary.Add(("LUT4: {0}/{1}" -f $resources.LutUsed, $resources.LutLimit))
        $summary.Add(("EBR: {0}/{1}" -f $resources.EbrUsed, $resources.EbrLimit))
        $summary.Add(("Registers: {0}/{1}" -f $resources.Registers, $resources.RegisterLimit))
        $summary.Add(("SLICE: {0}/{1}" -f $resources.Slices, $resources.SliceLimit))
    } else {
        $summary.Add('MRP exists but LUT4/EBR resource counts could not be parsed.')
    }
} else {
    $summary.Add('No MRP report was generated.')
}

$timingPassed = $false
if (Test-Path -LiteralPath $twrPath) {
    Copy-Item -LiteralPath $twrPath -Destination (Join-Path $reportDir 'lab5_impl1.twr') -Force
    $timing = Get-Content -LiteralPath $twrPath -Raw
    $timingPassed = $timing -match 'Timing errors:\s*0\s*\(setup\),\s*0\s*\(hold\)'
    $summary.Add("12 MHz timing zero setup/hold errors: $timingPassed")
} else {
    $summary.Add('No TWR timing report was generated.')
}

$summary.Add("JEDEC exists: $(Test-Path -LiteralPath $jedPath)")
$failures = New-Object System.Collections.Generic.List[string]
if ($exitCode -ne 0) { $failures.Add("Diamond Tcl process exited with code $exitCode") }
if (-not $resources) { $failures.Add('LUT4/EBR mapping resource counts unavailable') }
elseif ($resources.LutUsed -gt 4320 -or $resources.EbrUsed -gt 10) {
    $failures.Add("Resource limit exceeded: LUT4 $($resources.LutUsed)/4320, EBR $($resources.EbrUsed)/10")
}
if (-not $timingPassed) { $failures.Add('12 MHz setup/hold timing did not pass') }
if (-not (Test-Path -LiteralPath $jedPath -PathType Leaf)) { $failures.Add('Fresh JEDEC output is missing') }
if ($logText -notmatch 'DIAMOND_BUILD_END') { $failures.Add('Diamond Tcl flow did not reach its completion marker') }

if ($failures.Count -gt 0) {
    $summary.Add('RESULT: FAIL')
    foreach ($failure in $failures) { $summary.Add($failure) }
    $summaryPath = Join-Path $outDir 'diamond-summary.txt'
    [System.IO.File]::WriteAllLines($summaryPath, $summary, [System.Text.Encoding]::UTF8)
    throw ($failures -join '; ')
}

$jedHash = (Get-FileHash -LiteralPath $jedPath -Algorithm SHA256).Hash.ToLowerInvariant()
$releaseJed = Join-Path $outDir 'lab5_qr50.jed'
Copy-Item -LiteralPath $jedPath -Destination $releaseJed -Force
$summary.Add('RESULT: DIAMOND_PASS')
$summary.Add("JEDEC SHA-256: $jedHash")
$summary.Add('Physical board: NOT TESTED; no programming was attempted.')
$summaryPath = Join-Path $outDir 'diamond-acceptance.txt'
[System.IO.File]::WriteAllLines($summaryPath, $summary, [System.Text.Encoding]::UTF8)

Compress-Archive -Path (Join-Path $ProjectRoot '*') -DestinationPath (Join-Path $outDir 'qr50-project.zip') -Force
$projectZipHash = (Get-FileHash -LiteralPath (Join-Path $outDir 'qr50-project.zip') -Algorithm SHA256).Hash.ToLowerInvariant()
$jedHashLine = "$jedHash  lab5_qr50.jed"
$rtlHashLine = "$actualHash  rtl/rhythm_fit.vhd"
$zipHashLine = "$projectZipHash  qr50-project.zip"
[System.IO.File]::WriteAllLines((Join-Path $outDir 'SHA256SUMS'), @($jedHashLine, $rtlHashLine, $zipHashLine), [System.Text.Encoding]::ASCII)

Write-Host ''
Write-Host 'DIAMOND_RESOURCE_TIMING_PASS' -ForegroundColor Green
Write-Host "JEDEC SHA-256: $jedHash"
Write-Host 'No board programming was attempted.'
