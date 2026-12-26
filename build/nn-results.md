# NN interpreter comparison — 2026-09-11

Built `ravi-torch7-nn` and its Moses test dependency separately against the
existing Lua 5.3.6 and no-JIT Ravi 5.3.5 Debug x64 installations. Used
`nn.test(nil, 12345)` with one OpenMP/OpenBLAS thread. This is a CPU comparison;
CUDA-dependent coverage is not established by this run.

| Runtime | Tests | Assertions | Failures | Errors |
| --- | --- | --- | --- | --- |
| Lua 5.3.6 | 212 | 164,413 | 1 | 0 |
| Ravi, NO_JIT=ON | 212 | 150,397 | 1 | 0 |

Both failures are `AddConstant`, at `ravi-torch7-nn/test.lua:6145`.
The test expects input restoration after an in-place addition followed by
subtraction to be exactly equal to the original input. Maximum differences
were 2.22e-16 on Lua and 1.11e-16 on Ravi. All other tests passed.

Isolated `nn.test({'AddConstant'}, 12345)` reruns also fail on both runtimes:
7 assertions, one failure, zero errors; differences are 2.22e-16 (Lua) and
4.44e-16 (Ravi). This supports a shared floating-point equality test issue,
not a Ravi-only failure. The test has not been modified.

The fixed seed does not guarantee identical inputs across runtimes: test
iteration order and the runtime's math.random implementation may differ.
Randomized dimensions account for variable assertion counts. No Ravi-specific
failure was reproduced; this is not exhaustive coverage of nn behavior.

## Reproduce

Run each command in a separate PowerShell 7 process from Suravi:

```powershell
pwsh -NoProfile -File .\build\build-nn.ps1 -Runtime lua53
pwsh -NoProfile -File .\build\build-nn.ps1 -Runtime ravi
pwsh -NoProfile -File .\build\run-nn.ps1 -Runtime lua53
pwsh -NoProfile -File .\build\run-nn.ps1 -Runtime ravi
pwsh -NoProfile -File .\build\run-nn.ps1 -Runtime lua53 -Test AddConstant
pwsh -NoProfile -File .\build\run-nn.ps1 -Runtime ravi -Test AddConstant
```

Builds require the matching interpreter and Torch7 installations. Scripts accept
`-OutputRoot`, defaulting to the sibling Ravi checkout's
`build\suravi-interpreters`. The build script also accepts `-SuraviSource`.
Logs are `test-results\<runtime>\nn\full.log` and `AddConstant.log` beneath
the output root; reruns overwrite the corresponding log. Failure exits are
expected until the shared test issue is resolved.

Initial build logs are `build-nn-lua53.log` and `build-nn-ravi.log` in the
output root. The NN source checkout remains clean, and the uncommitted Torch7
QR fix remains unchanged (SHA256
`6ED2CF633B88112B364CB4FDC82EDBEF2CD9C47188B1BAA4972259D1F8095FFB`).
