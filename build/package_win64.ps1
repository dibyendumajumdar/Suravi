# Makes the zip files of a Windows release from the installed folders, one for Lua and one for Ravi.
#
# Build and install first, preferably into empty folders, with buildmsvc_lua55.bat and
# buildmsvc_ravi_nojit_release.bat. Then, from the top folder of Suravi:
#
#    powershell -ExecutionPolicy Bypass -File build\package_win64.ps1 -Version 1.0Beta9 -Output c:\temp
#
# The installed folders are not changed. OpenSSL is left out, as none of the libraries use it.

param(
    [Parameter(Mandatory = $true)][string]$Version,
    [Parameter(Mandatory = $true)][string]$Output,
    [string]$LuaFolder = 'c:\Software\lua55',
    [string]$RaviFolder = 'c:\Software\ravi'
)

$ErrorActionPreference = 'Stop'
$top = Split-Path -Parent $PSScriptRoot

# The Visual C++ runtime, with the OpenMP library that Torch uses
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -property installationPath
$redist = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64" | Where-Object { Test-Path "$($_.FullName)\Microsoft.VC*.CRT" } |
    Sort-Object { [version]$_.Parent.Name } | Select-Object -Last 1
if (-not $redist) { throw 'The Visual C++ runtime files were not found' }
$runtime = foreach ($name in 'CRT\vcruntime140.dll', 'CRT\vcruntime140_1.dll', 'OpenMP\vcomp140.dll') {
    (Get-Item "$($redist.FullName)\Microsoft.VC*.$name").FullName
}

function Get-LeadingComment([string]$file, [string]$from) {
    # the text of the C comment that contains $from
    $text = [IO.File]::ReadAllText($file)
    $at = $text.IndexOf($from)
    if ($at -lt 0) { throw "No licence found in $file" }
    $start = $text.LastIndexOf('/*', $at)
    $end = $text.IndexOf('*/', $at)
    ($text.Substring($start + 2, $end - $start - 2) -replace '(?m)^ ?\*+ ?', '').Trim() + "`n"
}

function New-Package([string]$folder, [string]$name, [string]$title, [string]$language, [string]$libraries) {
    if (-not (Test-Path "$folder\bin\$language-env.bat")) { throw "$folder has no installed $title" }
    $installed = (Select-String -Path "$folder\bin\$language-env.bat" -Pattern '^set RAVI_HOME=(.*)').Matches[0].Groups[1].Value.Trim()
    if ($installed -replace '/', '\' -ne "c:\Software\$name") {
        Write-Warning "$title was built for $installed, not c:\Software\$name"
    }
    $zip = Join-Path $Output "Suravi-$Version-$($title -replace ' ', '')-x64-Windows.zip"
    if (Test-Path $zip) { throw "$zip already exists" }

    $work = Join-Path ([IO.Path]::GetTempPath()) "suravi-$([guid]::NewGuid())"
    $target = "$work\$name"
    New-Item -ItemType Directory $work | Out-Null
    try {
        Copy-Item -Recurse $folder $target
        foreach ($file in 'bin\libeay32.dll', 'bin\ssleay32.dll', 'lib\libeay32.lib', 'lib\ssleay32.lib', 'include\openssl') {
            if (Test-Path "$target\$file") { Remove-Item -Recurse -Force "$target\$file" }
        }
        Copy-Item $runtime "$target\bin"

        $licenses = "$target\licenses"
        New-Item -ItemType Directory $licenses | Out-Null
        Get-ChildItem $top -Directory | Where-Object { $_.Name -like 'ravi*' } | ForEach-Object {
            $module = $_.Name
            if (($module -eq 'ravi' -or $module -eq 'ravi-simplex') -and $language -ne 'ravi') { return }
            if ($module -in 'ravi-torch7-demos', 'ravi-torch7-tutorials') { return }
            Get-ChildItem $_.FullName -File | Where-Object { $_.Name -match '^(LICENSE|COPYRIGHT|NOTICE)' } |
                ForEach-Object { Copy-Item $_.FullName "$licenses\${module}_$($_.Name)" }
        }
        Get-ChildItem "$top\ravi-external-libs\licenses" -File | Where-Object { $_.Name -notlike 'openssl*' } |
            ForEach-Object { Copy-Item $_.FullName $licenses }
        [IO.File]::WriteAllText("$licenses\lua_license.txt", (Get-LeadingComment "$top\lua\lua.h" 'Permission is hereby granted'))
        $external = "$top\ravi-external-libs\include\win64"
        [IO.File]::WriteAllText("$licenses\libuv_license.txt", (Get-LeadingComment "$external\libuv\uv.h" 'Copyright Joyent'))

        $readme = @"
Suravi $Version - $title for Windows x64

https://github.com/dibyendumajumdar/Suravi

1. Unzip this into c:\Software, so that you have the folder c:\Software\$name.
2. Open a Command Prompt and run:

       c:\Software\$name\bin\$language-env.bat

3. Start $title with:

       $language

If you put the folder somewhere else, change the path in these files:

       bin\$language-env.bat
       share\lua\$libraries\torch\paths.lua

and, to build other libraries with it, in the files in cmake and share\cmake\torch.

The documentation is at https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation.
The licences of the libraries are in the folder licenses.
"@
        [IO.File]::WriteAllText("$target\README.txt", ($readme -replace "`r?`n", "`r`n") + "`r`n")

        # Compress-Archive in PowerShell 5 can write paths with backslashes; the tar in Windows does not
        & "$env:SystemRoot\System32\tar.exe" -a -c -f $zip -C $work $name
        if ($LASTEXITCODE -ne 0) { throw "Could not make $zip" }
    } finally {
        Remove-Item -Recurse -Force $work
    }
    Get-Item $zip | Select-Object Name, @{ n = 'MB'; e = { [math]::Round($_.Length / 1MB, 1) } }
}

New-Item -ItemType Directory -Force $Output | Out-Null
$Output = (Resolve-Path $Output).Path
New-Package $LuaFolder 'lua55' 'Lua 5.5' 'lua' '5.5'
New-Package $RaviFolder 'ravi' 'Ravi' 'ravi' '5.3'
