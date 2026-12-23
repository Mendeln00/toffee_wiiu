# Runs the tests of undecided changes against the plain Toffee release in the current folder and writes
# the changes it does not need any more: the release passes their test without them.
#
# Needs the refs of "stack.sh fetch", the static Qt and Toffee's toolchain.
param(
    # Lines "<change> <test>", from "stack.sh undecided".
    [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Undecided,
    [string]$QtPrefixPath = 'D:\qt-static',
    [string]$BuildPath = (Join-Path ([IO.Path]::GetTempPath()) 'lichii-probe')
)
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path

$tests = [ordered]@{}
foreach ($line in $Undecided | Where-Object { "$_".Trim() }) {
    $change, $test = $line.Trim() -split '\s+', 2
    # The test and what it includes come from the change. It lies outside the checkout.
    $folder = Join-Path $BuildPath "tests\$change"
    New-Item -ItemType Directory -Force $folder | Out-Null
    git archive --format=tar --output="$folder.tar" "refs/stack/$change" (Split-Path -Parent $test)
    if ($LASTEXITCODE -ne 0) { throw "$change has no $test." }
    & "$env:SystemRoot\System32\tar.exe" -xf "$folder.tar" -C $folder
    $source = Join-Path $folder $test
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $source)) { throw "$change has no $test." }
    $tests[$change] = $source -replace '\\', '/'
}
if ($tests.Count -eq 0) { exit 0 }

# Toffee embeds its firmware into the app. The tests need neither, so empty files stand in.
$firmware = Join-Path $BuildPath 'firmware'
New-Item -ItemType Directory -Force $firmware | Out-Null
foreach ($name in 'manifest.json', 'esptool.exe', 'bootloader.bin', 'partition-table.bin', 'firmware.bin', 'esptool-LICENSE.txt') {
    Set-Content -LiteralPath (Join-Path $firmware $name) -Value 'stub'
}

git submodule update --init --depth 1 third_party/drc-x264 third_party/ViGEmClient
if ($LASTEXITCODE -ne 0) { throw 'Could not fetch the submodules.' }
./tools/fetch-nasm.ps1
$toolchain = ./tools/find-toolchain.ps1
$env:PATH = "$($toolchain.MinGWBin);$(Split-Path -Parent $toolchain.Ninja);$env:PATH"
$bin = $toolchain.MinGWBin -replace '\\', '/'

$cmake = $toolchain.CMake
$build = Join-Path $BuildPath 'build'
& $cmake -S $root -B $build -G Ninja -DCMAKE_BUILD_TYPE=Release `
    "-DCMAKE_CXX_COMPILER=$bin/g++.exe" "-DCMAKE_C_COMPILER=$bin/gcc.exe" `
    "-DCMAKE_PREFIX_PATH=$($QtPrefixPath -replace '\\', '/')" `
    "-DTOFFEE_FIRMWARE_BUNDLE_DIR=$($firmware -replace '\\', '/')" `
    "-DCMAKE_PROJECT_toffee_INCLUDE=$("$PSScriptRoot/probes.cmake" -replace '\\', '/')" `
    "-DLICHII_PROBES=$($tests.Values -join ';')" | Out-Host
if ($LASTEXITCODE -ne 0) { throw 'Toffee could not be configured.' }

foreach ($change in $tests.Keys) {
    $name = [IO.Path]::GetFileNameWithoutExtension($tests[$change])
    & $cmake --build $build --target "probe_$name" --parallel | Out-Host
    # A test that no longer builds says nothing about the problem. That needs a person.
    if ($LASTEXITCODE -ne 0) { throw "The test of $change does not build against this release. See README.md, ""When it stops""." }
    & (Join-Path $build "probes\probe_$name.exe") 2>&1 | ForEach-Object { "$_" } | Out-Host
    switch ($LASTEXITCODE) {
        0 { Write-Host "$change is not needed: the release passes its test."; $change }
        1 { Write-Host "$change is still needed: the release fails its test." }
        default { throw "The test of $change ended with $LASTEXITCODE instead of a result." }
    }
}
# GitHub ends a step with the last exit code, and a failing test is an answer here.
exit 0
