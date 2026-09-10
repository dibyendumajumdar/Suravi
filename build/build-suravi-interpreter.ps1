param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('ravi', 'lua53')]
    [string]$Runtime,
    [ValidateSet('Debug', 'Release', 'RelWithDebInfo')]
    [string]$Configuration = 'Debug',
    [string]$SuraviSource = (Join-Path $PSScriptRoot '..'),
    [string]$RaviSource = (Join-Path $PSScriptRoot '..\..\ravi'),
    [string]$OutputRoot = (Join-Path $RaviSource 'build\suravi-interpreters')
)

$ErrorActionPreference = 'Stop'

function Invoke-CMake {
    & cmake @args
    if ($LASTEXITCODE -ne 0) {
        throw "CMake failed with exit code $LASTEXITCODE"
    }
}

$source = if ($Runtime -eq 'ravi') { $RaviSource } else { Join-Path $SuraviSource 'lua' }
$source = (Resolve-Path $source).Path
if (-not (Test-Path (Join-Path $source 'CMakeLists.txt'))) {
    throw "No CMakeLists.txt found in $source"
}
$output = [IO.Path]::GetFullPath($OutputRoot)
$build = Join-Path $output "$Runtime-$Configuration"
$prefix = Join-Path $output "install\$Runtime-$Configuration"
$options = @('-DSTATIC_BUILD=OFF', '-DLTESTS=OFF')
if ($Runtime -eq 'ravi') {
    # Interpreter-only baseline: no JIT or optional ahead-of-time compiler.
    $options += @('-DNO_JIT=ON', '-DRAVICOMP=OFF', '-DASAN=OFF', '-DCOMPUTED_GOTO=OFF')
}

Invoke-CMake -S $source -B $build -G 'Visual Studio 17 2022' -A x64 "-DCMAKE_INSTALL_PREFIX=$prefix" @options
Invoke-CMake --build $build --config $Configuration --parallel
Invoke-CMake --install $build --config $Configuration

$executable = Join-Path $prefix ('bin\' + $(if ($Runtime -eq 'ravi') { 'ravi.exe' } else { 'lua.exe' }))
& $executable -v
if ($LASTEXITCODE -ne 0) { throw "$executable failed to start" }
Write-Host "Installed $Runtime to $prefix"
