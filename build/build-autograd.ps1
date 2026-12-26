param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('lua53','ravi')][string]$Runtime,
    [string]$SuraviSource = (Join-Path $PSScriptRoot '..'),
    [string]$OutputRoot = (Join-Path $PSScriptRoot '..\..\ravi\build\suravi-interpreters')
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($OutputRoot)
$prefix = Join-Path $root "install\$Runtime-Debug"
$env:PATH = "$prefix\bin;$env:PATH"
$env:LIB = "$prefix\lib;$env:LIB"
$env:LUA_PATH = "$prefix/share/lua/5.3/?.lua;$prefix/share/lua/5.3/?/init.lua;./?.lua;./?/init.lua"
$env:LUA_CPATH = "$prefix/bin/?.dll"
foreach ($module in @('ravi-filesystem','ravi-penlight','ravi-torch7-xlua','ravi-torch7-optim','ravi-torch7-autograd')) {
    $build = Join-Path $root "modules\$Runtime-Debug\$module"
    $source = Join-Path $SuraviSource $module
    $options = @("-DCMAKE_INSTALL_PREFIX=$prefix", "-DCMAKE_PREFIX_PATH=$prefix")
    if ($module -ne 'ravi-external-libs') {
        $exe = if ($Runtime -eq 'ravi') { 'ravi.exe' } else { 'lua.exe' }
        $lib = if ($Runtime -eq 'ravi') { 'libravi.lib' } else { 'lua53.lib' }
        $inc = if ($Runtime -eq 'ravi') { "$prefix/include/ravi" } else { "$prefix/include" }
        $lua53 = if ($Runtime -eq 'lua53') { 'ON' } else { 'OFF' }
        $options += @("-DUSE_LUA53=$lua53", "-DLUA_EXE=$prefix/bin/$exe", "-DLUA_LIBRARIES=$prefix/lib/$lib", "-DLUA_INCLUDE_DIR=$inc")
    }
    & cmake -S $source -B $build -G 'Visual Studio 17 2022' -A x64 @options
    if ($LASTEXITCODE) { throw "Configure failed: $module" }
    & cmake --build $build --config Debug --parallel
    if ($LASTEXITCODE) { throw "Build failed: $module" }
    & cmake --install $build --config Debug
    if ($LASTEXITCODE) { throw "Install failed: $module" }
}
