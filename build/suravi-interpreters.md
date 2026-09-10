# Suravi interpreter comparison builds (Windows)

Run from the Suravi checkout in PowerShell, one runtime at a time:

```powershell
.\build\build-suravi-interpreter.ps1 -Runtime ravi
.\build\build-suravi-interpreter.ps1 -Runtime lua53
```

Requires CMake and Visual Studio 2022 with the x64 C++ tools and Windows SDK.
Ravi defaults to the sibling `..\ravi` checkout (on this machine,
`C:\Users\dylan\git\ravi`); Lua uses this Suravi checkout's `lua` directory
(Lua 5.3.6, including Suravi's modifications). Override `-RaviSource` or
`-SuraviSource` if needed. Defaults resolve relative to the script location,
so the script can also be invoked from another working directory.

The default configuration is Debug. Ravi explicitly disables JIT, RaviComp,
address sanitizer, computed goto, and the internal ltests harness. Both runtimes
build shared libraries so native Suravi modules can link against them.

Paths below are relative to the selected Ravi checkout, preserving the existing
builds and installations when using the default source paths.
Build directories are `build\suravi-interpreters\<runtime>-<configuration>`.
Install prefixes are `build\suravi-interpreters\install\<runtime>-<configuration>`.
Override `-OutputRoot` or `-Configuration` as needed. Existing build directories
are reused without deletion. No external libraries or Suravi modules are built.

Use the installed `bin\ravi.exe` and `bin\lua.exe` explicitly. Before testing
modules, use the matching installed `bin\ravi-env.bat` or `bin\lua-env.bat`
within the same cmd session as the tests, to select that runtime's module paths.
Build native modules separately for each runtime and install them into its prefix.
