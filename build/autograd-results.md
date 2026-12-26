# Autograd comparison — 2026-09-11

CPU tests on separate Lua 5.3.6 and no-JIT Ravi 5.3.5 Debug x64 installations.
Installed LuaFileSystem, Penlight, xlua, optim, and Autograd, using the existing
Torch7 and nn installations. One OpenMP/OpenBLAS thread; seed 12345.

| Runtime/mode | Tests | Assertions | Failures | Errors |
| --- | --- | --- | --- | --- |
| Lua, optimized | 71 | 294 | 0 | 1 |
| Ravi, optimized | 71 | 289 | 0 | 2 |
| Lua, direct | 65 | 242 | 0 | 1 |
| Ravi, direct | 65 | 237 | 0 | 2 |

All modes report one test-framework warning. "Optimized" means Autograd's
generated Lua code, not Ravi JIT. The wrapper catches each suite's final failure
so the direct suite still runs, then exits nonzero if either suite failed.
It does not alter the test cases or assertions.

## Findings

`RepeatTensor` errors on both interpreters in both modes. The first gradient
check at `test/test.lua:1728` fails with "invalid dimension 2" in tensor
concatenation; direct mode points to `src/util.lua:234`. This shared issue is
not yet fixed.

`AutoModuleLoaded` additionally errors on Ravi in both modes. The test selects
the `.53` serialized fixtures using `_VERSION`. Their saved functions contain
Lua bytecode; Ravi uses the signature `\x1bRavi`, while Lua uses `\x1bLua`.
An isolated fixture load reports "binary string: not a precompiled chunk".
Torch's `File.lua` then continues with a nil function and errors in
`debug.setupvalue`. This is a fixture compatibility issue, not evidence of
incorrect gradient evaluation. A Ravi-native fixture or runtime-generated
serialization test is needed for equivalent coverage. Fixtures were not edited.

Other tests pass in these runs. No Ravi interpreter execution defect was
demonstrated. Both previously uncommitted test changes remain untouched.

## Reproduce

From Suravi, in separate PowerShell 7 processes:

```powershell
pwsh -NoProfile -File .\build\build-autograd.ps1 -Runtime lua53
pwsh -NoProfile -File .\build\build-autograd.ps1 -Runtime ravi
pwsh -NoProfile -File .\build\run-autograd.ps1 -Runtime lua53
pwsh -NoProfile -File .\build\run-autograd.ps1 -Runtime ravi
```

Both scripts accept `-SuraviSource` and `-OutputRoot`. The default output root
is the sibling Ravi checkout's `build\suravi-interpreters` directory. Logs:
`test-results\<runtime>\autograd\full.log` (overwritten on rerun).
Initial build logs: `build-autograd-lua53.log` and `build-autograd-ravi.log`.
The Autograd source checkout was not modified.
