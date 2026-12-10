$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
function Require-Hash([string]$Path, [string]$Expected) {
    $h = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($h -ne $Expected) { throw "SHA-256 mismatch: $Path expected=$Expected actual=$h" }
}
$projectZip = Join-Path $root 'inputs/project.zip'
$rtlZip = Join-Path $root 'inputs/qr50-ci.zip'
Require-Hash $projectZip '53f8b7a92a9987239a9d832030da8a1191ee48e796116050d8fa069d7403d395'
Require-Hash $rtlZip 'f5b647729974f0e01543da05f627db30849aa9e7b64b7aec0ba9bf4c30de8796'
$stage = Join-Path $root ('stage-' + $env:GITHUB_RUN_ID + '-' + $env:GITHUB_RUN_ATTEMPT)
if (Test-Path -LiteralPath $stage) { throw 'Refusing to reuse an existing staging directory' }
New-Item -ItemType Directory -Path $stage | Out-Null
$out = Join-Path $stage 'reports'
New-Item -ItemType Directory -Path $out | Out-Null
Expand-Archive -LiteralPath $projectZip -DestinationPath $stage
Expand-Archive -LiteralPath $rtlZip -DestinationPath (Join-Path $stage 'ci')
$tierZip = Join-Path $stage 'single-tier.zip'
[IO.File]::WriteAllBytes($tierZip, [Convert]::FromBase64String((Get-Content -LiteralPath (Join-Path $root 'inputs/single-tier.zip.b64') -Raw)))
Require-Hash $tierZip 'fef388fb23d6000360a85ed88eac528dacc40f0b4046b66988950ce166c20aa9'
Expand-Archive -LiteralPath $tierZip -DestinationPath (Join-Path $stage 'rtl-exact')
$project = Join-Path $stage 'candidate'
$rtlInput = Join-Path $stage 'rtl-exact/rhythm_fit_qr50_single_tier.vhd'
$rtlDest = Join-Path $project 'rtl/rhythm_fit.vhd'
$rtlHash = '6c0f298540d825b4cfff3b3523b2f0b120aad5f1c0418f05e7eda006f4c45e9f'
Require-Hash $rtlInput $rtlHash
Copy-Item -LiteralPath $rtlInput -Destination $rtlDest -Force
Require-Hash $rtlDest $rtlHash
$topArchive = Join-Path $root 'inputs/display-adapter.zip'
Require-Hash $topArchive '1fa73d3a2c41b126bed76e147c8e40bd1f10408d042ba7cef9e2f1c71c5668ee'
Expand-Archive -LiteralPath $topArchive -DestinationPath (Join-Path $stage 'top-exact')
$topInput = Join-Path $stage 'top-exact/display-adapter-lab5_top.vhd'
$topDest = Join-Path $project 'rtl/lab5_top.vhd'
$topHash = 'ff83ff3a802dc7d536b7c965ecdcc0e280f0153e814df53600bea2313c722a74'
Require-Hash $topInput $topHash
Copy-Item -LiteralPath $topInput -Destination $topDest -Force
Require-Hash $topDest $topHash
if ((Get-Content -LiteralPath (Join-Path $project 'build/lab5.ldf') -Raw) -notmatch 'LCMXO2-4000HC-4MG132C') { throw 'Unexpected target device' }
if ((Get-Content -LiteralPath (Join-Path $project 'constraints/lab5.lpf') -Raw) -notmatch 'FREQUENCY\s+PORT\s+"clk"\s+12\.0+\s+MHz') { throw 'Missing 12 MHz constraint' }
$build = Join-Path $project 'build'
$impl = Join-Path $build 'impl1'
if (Test-Path -LiteralPath $impl) { throw 'Project input unexpectedly contains build outputs' }
@("Target: LCMXO2-4000HC-4MG132C","RTL SHA-256: $rtlHash","Source commit: $env:GITHUB_SHA","GHDL gate: six benches in the preceding job of this exact workflow run","Top RTL SHA-256: $topHash", "Board: not programmed or tested") | Set-Content (Join-Path $out 'build-inputs.txt')
$err = $null
try {
    & (Join-Path $project 'tools/build.ps1') -DiamondRoot 'C:/lscc/diamond/3.14'
} catch { $err = $_ }
foreach ($f in @((Join-Path $build 'build_latest.log'),(Join-Path $impl 'lab5_impl1.mrp'),(Join-Path $impl 'lab5_impl1.twr'),(Join-Path $impl 'lab5_impl1.par'),(Join-Path $impl 'lab5_impl1.srp'))) {
    if (Test-Path -LiteralPath $f) { Copy-Item -LiteralPath $f -Destination $out }
}
if ($err) { $err | Out-String | Set-Content (Join-Path $out 'first-error.txt'); throw $err }
$mrp = Get-Content -LiteralPath (Join-Path $impl 'lab5_impl1.mrp') -Raw
$lut = [regex]::Match($mrp,'Number of LUT4s:\s*(\d+)\s+out of\s+(\d+)')
$ebr = [regex]::Match($mrp,'Number of block RAMs:\s*(\d+)\s+out of\s+(\d+)')
if (-not $lut.Success -or -not $ebr.Success) { throw 'Could not verify LUT4 and EBR from map report' }
if ([int]$lut.Groups[1].Value -gt 4320 -or [int]$ebr.Groups[1].Value -gt 10) { throw 'Resource budget exceeded' }
if (-not (Select-String -LiteralPath (Join-Path $impl 'lab5_impl1.twr') -SimpleMatch 'Timing errors: 0 (setup), 0 (hold)')) { throw 'Timing verification failed' }
Require-Hash $rtlDest $rtlHash
Require-Hash $topDest $topHash
$jed = Join-Path $impl 'lab5_impl1.jed'
$jedHash = (Get-FileHash -LiteralPath $jed -Algorithm SHA256).Hash.ToLowerInvariant()
@("LUT4: $($lut.Groups[1].Value)/4320","EBR: $($ebr.Groups[1].Value)/10","Timing: 12 MHz; zero setup and hold errors","JEDEC SHA-256: $jedHash","Six GHDL benches including directed and seeded single-tier regression passed in the preceding job","Physical board: not tested") | Tee-Object -FilePath (Join-Path $out 'build-result.txt')
Copy-Item -LiteralPath $jed -Destination $out
