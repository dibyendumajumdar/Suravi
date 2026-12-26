# Optim test results

Lua 5.3 and no-JIT Ravi Debug, 11 September 2026. Existing installed optim used;
seed 12345, one OpenMP/OpenBLAS thread. Logs are under
`C:\Users\dylan\git\ravi\build\suravi-interpreters\test-results\{lua53,ravi}\optim`.

13 of 14 original scripts exit 0 on each runtime. FISTA's example cannot load
unsup; Logger exits 0 but skips gnuplot plotting. Most examples print numerical
results without assertions. Optimizer outputs inspected show finite convergence;
this does not establish complete API compatibility.

Supplemental standalone `test/test_fista_types.lua` exposed default-type scratch
allocation in fista.lua on both runtimes. After replacing the three allocations
with xinit.new(), all eight known-solution cases pass on each runtime.
See pending-fixes.md for source files and transfer instructions.