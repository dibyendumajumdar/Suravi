param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('lua53','ravi')][string]$Runtime,
    [string]$SuraviSource = (Join-Path $PSScriptRoot '..'),
    [string]$OutputRoot = (Join-Path $PSScriptRoot '..\..\ravi\build\suravi-interpreters')
)
$ErrorActionPreference = 'Stop'
$OutputRoot = [IO.Path]::GetFullPath($OutputRoot)
$SuraviSource = (Resolve-Path $SuraviSource).Path
$prefix = Join-Path $OutputRoot "install\$Runtime-Debug"
$env:PATH = "$prefix\bin;$env:PATH"
$env:LUA_PATH = "$prefix/share/lua/5.3/?.lua;$prefix/share/lua/5.3/?/init.lua;./?.lua;./?/init.lua"
$env:LUA_CPATH = "$prefix/bin/?.dll"
$env:OMP_NUM_THREADS = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$exe = Join-Path $prefix $(if ($Runtime -eq 'ravi') { 'bin/ravi.exe' } else { 'bin/lua.exe' })
$results = Join-Path $OutputRoot "test-results\$Runtime"
New-Item -ItemType Directory -Force -Path $results | Out-Null
Push-Location $results
$failed = $false
try {
    & $exe -ltorch -e 'torch.manualSeed(12345); t=torch.test(); if t.errors[1] then os.exit(1) end' *> core.log
    Write-Output "core exit=$LASTEXITCODE"
    if ($LASTEXITCODE) { $failed = $true }
    foreach ($test in @('test_qr','test_aliasMultinomial','test_half','test_writeObject','test_Tester')) {
        & $exe -ltorch (Join-Path $SuraviSource "ravi-torch7/test/$test.lua") *> "$test.log"
        Write-Output "$test exit=$LASTEXITCODE"
        if ($LASTEXITCODE) { $failed = $true }
    }
} finally { Pop-Location }
if ($failed) { throw "Torch7 tests failed; see $results" }
