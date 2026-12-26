param(
    [Parameter(Mandatory=$true)][ValidateSet('lua53','ravi')][string]$Runtime,
    [string]$Test,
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
$exe = Join-Path $prefix $(if ($Runtime -eq 'ravi') { 'bin/ravi.exe' } else { 'bin/lua.exe' })
$results = Join-Path $OutputRoot "test-results\$Runtime\nn"
New-Item -ItemType Directory -Force -Path $results | Out-Null
$env:NN_TEST = $Test
$log = if ($Test) { ($Test -replace '[^a-zA-Z0-9_.-]', '_') + '.log' } else { 'full.log' }
Push-Location $results
try {
    & $exe -lnn -e 'local name=os.getenv("NN_TEST"); nn.test(name and name~="" and {name} or nil,12345)' *> $log
    $result = $LASTEXITCODE
    Write-Output "$Runtime nn $Test exit=$result log=$results/$log"
} finally { Pop-Location }
exit $result
