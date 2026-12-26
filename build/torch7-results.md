# Torch7 interpreter comparison — 2026-09-11

Built `ravi-torch7` and its dependencies (`ravi-external-libs`,
`ravi-torch-paths`, `ravi-torch7-sys`) separately for Lua 5.3.6 and Ravi 5.3.5.
Both use Debug x64 builds, MSVC 19.40, the bundled BLAS/LAPACK libraries, and
separate interpreter installation prefixes. Ravi has `NO_JIT=ON`.
Tests use one OpenMP/OpenBLAS thread.

| Suite | Lua 5.3 | Ravi (no JIT) |
| --- | --- | --- |
| Core `torch.test()` | 164 tests passed; 1,159 assertions | 164 tests passed; 1,211 assertions |
| QR | 37 tests; 4 failures, 0 errors | 37 tests; 4 failures, 0 errors |
| Alias multinomial | 1 test, 7 assertions passed | 1 test, 7 assertions passed |
| Half tensors | 3 tests, 14 assertions passed | 3 tests, 14 assertions passed |
| Object serialization | 12 tests; 0 failures, 1 error | 12 tests; 0 failures, 1 error |
| Tester | 33 tests/930 assertions and 2 tests/2 assertions passed | Same |

No Ravi-only failure was reproduced in these runs. Core tests randomize their
inputs and iteration order, so the assertion totals differ; this is not an
exhaustive proof of equivalent behavior.

The QR failures affect the four `randomMediumQR_*_torch.FloatTensor` variants.
Reconstruction differences reach approximately 1.07e-5 against a 1e-5 tolerance
on both runtimes. The serialization error is `test_warning_msg`, which calls
the unavailable `Tensor:cdata()` method at `test/test_writeObject.lua:112`.
These shared issues have not been changed.

## Reproduce

From Suravi, after building the interpreters, run each script in a separate
PowerShell 7 process to keep its runtime environment isolated:

```powershell
pwsh -NoProfile -File .\build\build-torch7.ps1 -Runtime lua53
pwsh -NoProfile -File .\build\build-torch7.ps1 -Runtime ravi
pwsh -NoProfile -File .\build\run-torch7.ps1 -Runtime lua53
pwsh -NoProfile -File .\build\run-torch7.ps1 -Runtime ravi
```

Both scripts accept `-SuraviSource` and `-OutputRoot`. The default output root
is the sibling Ravi checkout's `build\suravi-interpreters` directory.
Builds reuse `modules\<runtime>-Debug\<module>` and install into the existing
`install\<runtime>-Debug` prefixes. Test logs and temporary files go to
`test-results\<runtime>`. Test scripts continue through all suites and report
failure at the end if any suite failed. Existing logs are overwritten on rerun.

Initial build logs are `build-torch7-lua53.log` and `build-torch7-ravi.log` in
the output root. No runtime or Torch7 source was modified for this comparison.
