param(
    [Parameter(Mandatory=$true)][ValidateSet('lua53','ravi')][string]$Runtime,
    [string]$SuraviSource = (Join-Path $PSScriptRoot '..'),
    [string]$OutputRoot = (Join-Path $PSScriptRoot '..\..\ravi\build\suravi-interpreters')
)
$ErrorActionPreference = 'Stop'
$OutputRoot = [IO.Path]::GetFullPath($OutputRoot)
$prefix = Join-Path $OutputRoot "install\$Runtime-Debug"
$env:PATH = "$prefix\bin;$env:PATH"
$env:LUA_PATH = "$prefix/share/lua/5.3/?.lua;$prefix/share/lua/5.3/?/init.lua;./?.lua;./?/init.lua"
$env:LUA_CPATH = "$prefix/bin/?.dll"
$env:OMP_NUM_THREADS = '1'
$env:OPENBLAS_NUM_THREADS = '1'
$env:AUTOGRAD_TEST_SOURCE = (Resolve-Path (Join-Path $SuraviSource 'ravi-torch7-autograd/test/test.lua')).Path
$exe = Join-Path $prefix $(if ($Runtime -eq 'ravi') { 'bin/ravi.exe' } else { 'bin/lua.exe' })
$results = Join-Path $OutputRoot "test-results\$Runtime\autograd"
New-Item -ItemType Directory -Force $results | Out-Null
Push-Location $results
try {
    & $exe (Join-Path $PSScriptRoot 'autograd-runner.lua') *> full.log
    $result = $LASTEXITCODE
    Write-Output "$Runtime autograd exit=$result"
} finally { Pop-Location }
exit $result
