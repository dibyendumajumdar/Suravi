# Test runner and continuous integration

Status: **step 1 and the first half of step 2 are done (31 Dec 2026): `run_tests.lua` with its list of known
failures. The GitHub workflow (step 3) runs on Linux and on macOS arm64 (not blocking until a run has passed there in full); Windows is not started.**

## Why

Every full check so far was run by hand on each system. The `run_tests` scripts are not good enough
to automate:

* They give no result: the exit status is that of the last command, there is no summary, and only
  the `torch` line checks for errors.
* There are three copies (`run_tests.sh`, `run_tests.bat`, `run_tests_lua55.bat`) kept in step by hand.
* The install paths are fixed (`~/Software/lua55`, `c:\Software\lua55`, and the same for `ravi`).
* They do not run the tests of luasocket, filesystem, protobuf, moses, cephes or simplex, nor the
  other `optim` test files. Those were run by hand for the `1.0-Beta9` release.

## Step 1: `run_tests.lua` (done)

One runner written in Lua, on the pattern of `run_torch_examples.lua`. Run it from the top folder of
Suravi with the environment of the installation set (`bin/lua-env` or `bin/ravi-env`):

```
lua run_tests.lua                  every suite
lua run_tests.lua nn torch         the suites with nn or torch in their name
lua run_tests.lua --list           the suites
lua run_tests.lua --with=luv       also the luv tests, which are left out by default
ravi run_tests.lua auto            with Ravi: off, auto or full sets the JIT mode of the tests
```

* The suites are one table at the top of the file: name, folder, command, how the result is read, the
  package it needs, and its known failures.
* Each suite runs as its own process. There is one line for each suite, then a summary; the exit
  code is 1 on anything unexpected. The whole output of each suite goes to `test-logs/<suite>.log`
  (`--logs=<folder>` changes the place).
* A suite is skipped when its package is not installed, so a partial build can be tested.
* The install location comes from the environment; nothing is fixed in the runner.
* On Linux and macOS a suite is stopped after 30 minutes (`--timeout=<seconds>`).

How results are read:

| Kind | Used for | A unit is | Failed when |
|---|---|---|---|
| `tester` | everything that uses `torch.Tester` | one test | the tester's report names it; also when no report appears at all |
| `files` | folders of test files | one file | its exit code is not 0 |
| `cjson` | the cjson test program | one numbered test | it prints FAIL; also when the summary is missing |
| `command` | the Lua 5.3 test suite of Ravi, luv | the run | exit code not 0, or the expected text is missing |

It runs everything the three old scripts ran, and in addition: the other `torch` test files, all
`optim` test files, the `cephes`, filesystem, protobuf and luasocket tests (those that need no server),
`testrelabelparser.lua` of lpeglabel, the simplex test (Ravi only) and optionally `luv`. Not covered:
moses (its tests need the telescope test tool) and the luasocket client and server tests.

The three old scripts (`run_tests.sh`, `run_tests.bat`, `run_tests_lua55.bat`) are still there,
unchanged. They are to be removed, or made to call the runner, once the runner has been in use for a
while.

The risk named in the plan, that on Windows with Ravi a runner built like `run_torch_examples.lua`
could read only part of the output, did not show in any run so far.

### Results on 31 Dec 2026

Installs and sources of the release check for `1.0-Beta10`.

| System | Runtime | Suites | Tests and files | Known failures | Unexpected |
|---|---|---|---|---|---|
| Debian 13 | Lua 5.5 | 21 | 1010 | 20 | 0 |
| Debian 13 | Ravi | 24 | 1014 | 20 | 0 |
| Debian 13 | Ravi, JIT full | 24 | 1014 | 22 | 0 |
| Windows 10 | Lua 5.5 | 21 | 1010 | 30 | 0 |
| Windows 10 | Ravi | 24 | 1014 | 30 | 0 |
| Windows 10 | Ravi, JIT auto | 24 | 1014 | 32 | 0 or 1, see below |

A whole run takes about 2 minutes. `luv`, run on its own with Lua 5.5, passes on both systems; this
is its first test since `1.0-Beta9`.

The checks of the runner itself, made with changed copies: a known failure taken off the list is
reported as failed; a passing test put on the list is reported as "listed as a known failure, but
passed"; a suite that stops without a report, a missing test file, a name that matches no suite and
an unknown option all give exit code 1.

## Step 2: known failures (list done, clean-up open)

The list is in the runner, next to each suite, in two forms:

* `known`: the unit must fail where the condition holds. If it passes, that is an error, so the list
  cannot go stale.
* `flaky`: the unit may fail where the condition holds. For failures that do not happen every time.

A condition is a list of words that must all hold: `all`, `windows`, `unix`, `linux`, `macos`, `lua`,
`ravi`, `jit`.

| Failure | Listed as | Cause | Intended handling |
|---|---|---|---|
| autograd `Optimized_AutoModuleLoaded` | known, all | its data files hold Lua 5.3 bytecode | skip in the test with a message |
| autograd `Optimized_Models_Recurrent*` | flaky, Ravi JIT | "stack overflow": Ravi's limit on nested calls between compiled functions | open, with the JIT issues |
| nn `VolumetricMaxPooling` | flaky, all | the Jacobian check fails for about 1 seed in 300 (seen with Ravi; none of 300 with Lua 5.5) | investigate |
| rnn `rnnlm` | flaky, Ravi JIT | "C stack overflow" while saving a model. New: seen in 3 of 4 runs on Windows with JIT auto, not on Debian with JIT full | open, with the JIT issues |
| Penlight `test-dir.lua`, `test-app.lua` | flaky, Windows | making a symbolic link needs a privilege | skip when the link cannot be made |
| cjson 93 to 100 and 103 | known, all | a wrong argument is expected to raise an error and does not | investigate |
| cjson 80 | flaky, all | needs `utf8.dat`, which `tests/genutf8.pl` makes | make the file in the test, or skip |
| cjson 65 to 68 | known, Windows | `encode_invalid_numbers(true)` is refused there: "Infinity, NaN, and/or hexadecimal numbers are not supported" | investigate |
| `test_qr.lua`, the four `randomMediumQR` tests for `FloatTensor` | known, Windows; flaky, macOS | not investigated. They fail with OpenBLAS on Windows and with Accelerate on macOS arm64, and pass with OpenBLAS on Linux. macOS x86-64 is not checked, hence flaky there | investigate |
| optim `test_fista.lua` | known, all | needs the package `unsup`, which Suravi does not have | leave out |
| cephes, 8 of 11 test files | known, all | they use the LuaJIT `ffi` library; the 3 files written without it pass | port the tests, or leave out |

Left out of the runner, as they can never run here: `test_timer.lua`, `test_sharedmem.lua` and
`test_Multinomial.lua` of torch (LuaJIT `ffi`), and `dicttest.lua` of luasocket (`socket.dict` is not
installed). `protoc_test.lua` is run with `-x known_issue`, as its authors do.

macOS arm64 was checked by the workflow (runs 5 and 6): the list holds there with the `test_qr.lua`
entry above and nothing else. macOS x86-64 has not been run with this runner.

## Step 3: GitHub workflow in Suravi (Linux done)

`.github/workflows/build.yml`, named "build and test". It runs on every push to `master`, on pull
requests, and by hand from the Actions page; not for changes that touch only `Documentation` or
Markdown files. A newer push cancels a run still going for the same branch.

Two jobs for Linux, one for Lua 5.5 and one for Ravi, on `ubuntu-24.04`. Each one:

1. checks out Suravi with its submodules;
2. installs `cmake g++ make libopenblas-dev libreadline-dev libuv1-dev libjpeg-dev libpng-dev`;
3. builds with `build/linux_build.sh` into `~/suravi`;
4. runs `run_tests.lua` (Ravi as it starts, which is the interpreter);
5. runs `run_torch_examples.lua`, the 29 examples on synthetic data (Ravi with the JIT mode auto,
   which is that runner's default). This step runs even when a test failed;
6. keeps `test-logs`, `tests.out` and `examples.out` as an artifact of the run.

The output of both runners is also on the summary page of the run, and each problem is an
annotation, so a failure can be read without opening the log.

Runs on 31 Dec 2026:

| Run | Commit | Lua 5.5 | Ravi |
|---|---|---|---|
| 1 | `3f48cb0` | build and 29 examples pass; tests: nngraph `connectivity` failed | build and 29 examples pass; tests: nngraph `connectivity` and nn `VolumetricMaxPooling` failed |
| 2 | `aa845ac` | all pass, 16 min 18 s | all pass, 13 min 46 s |

That is about twice the 8 to 9 minutes measured on Debian. The time of each step can be seen on the
run's page after signing in; it was not looked at.

What the first run found:

* **nngraph `connectivity` fails when the install path has a hyphen.** The test builds a Lua pattern
  from the path of its own file without escaping it. The first run installed into `suravi-install`;
  repeated on Debian through a link named `i-lua-x`. The workflow now uses a path without one.
  Corrected in `ravi-torch7-nngraph` (the path is escaped in `connectivity` and in `splitUnused` of
  `test_debug.lua`, which had the same fault): on Debian all 41 tests pass with Lua 5.5 and Ravi from
  install folders with and without a hyphen. Pushed as `bd9829c`.
* **nn `VolumetricMaxPooling` fails now and then.** It failed in the Ravi job (Jacobian check, "error
  on state"). On Debian, 1 of 300 seeds fails with Ravi (`nn.test({'VolumetricMaxPooling'}, 117)`) and
  none of 300 with Lua 5.5. It is listed as `flaky` in the runner; the cause is open.

### macOS on arm64 (added 31 Dec 2026; builds and runs, see run 6 below)

Two more jobs, Lua 5.5 and Ravi, on `macos-15` (Apple Silicon), built with `build/osx_build.sh`.
They are marked `continue-on-error`: a failure there shows on the job but does not fail the run,
until arm64 has passed once. Suravi has not been built on arm64 before; the macOS test for
`1.0-Beta10` was on x86-64.

* Packages from Homebrew: `libuv jpeg-turbo libpng`; `CMAKE_PREFIX_PATH` is set to the Homebrew folders.
* No OpenMP (Apple's compiler has none without `libomp`), so Torch is single threaded there.
* BLAS and LAPACK are expected to be Apple's Accelerate, not OpenBLAS.
* `build/osx_build.sh` sets `OPENSSL_ROOT_DIR` to the Homebrew folder of Intel Macs; nothing that the
  script builds uses OpenSSL.
* Things to watch in the first runs: `DYLD_LIBRARY_PATH` is not passed on by `/bin/sh` on macOS, and both
  runners start each suite through it; the NEON code of the Torch C library and the Ravi JIT on arm64
  have not run here before; `run_tests.lua` has no known failures listed for macOS.
* The runs are not watched from here: the repository owner looks at a run when it has ended.

Run 4 (`62f4951`), the first with macOS: Linux passed. On macOS arm64 both builds stopped at
`ravi-torch7` with "Configuring incomplete, errors occurred!"; all libraries before it built (Lua and
Ravi, cjson, filesystem, lpeglabel, luasocket, moses, Penlight, paths, sys). The log shows that
Accelerate was found for BLAS and LAPACK and that the configuration ran to its end, so the error was
not a fatal check; the error lines themselves were not seen. The likely cause is the macOS branch of
`lib/TH/cmake/FindARM.cmake`, which read the sysctl `machdep.cpu.features`: that exists only on Intel
Macs. Changed in `ravi-torch7` to decide from the processor name (arm64 sets `ASIMD_FOUND`, which
defines `__NEON__`); the Linux configuration is unchanged (checked on Debian). Pushed as `3da2ab9`;
confirmed by run 5.

Run 5 (`2b5c64d`), macOS arm64 with Lua 5.5 only: the build passed (3 min 41 s), the 29 examples
passed (1 min 40 s), and the library tests (2 min 5 s) failed in one suite only, `torch-qr`: the four
`randomMediumQR_*_torch.FloatTensor` tests (`returned`, `manualReturned`, `inPlace`,
`manualInPlace`). These are the same four that fail on Windows, so the cause is not the OpenBLAS of
the Windows build, as the comment in `run_tests.lua` says; macOS uses Accelerate. Not looked into
yet, and not yet listed as known for macOS. One lead: CMake reports that Accelerate "uses the F2C
return conventions" for single precision. Whole job: 8 min 25 s.

While macOS is made to work, the workflow runs only the macOS jobs (marked TEMPORARY in the file),
so that a try does not also build Linux: first with Lua 5.5 only (run 5), then with Ravi added (run
6). The Build step now also reports the lines after each `CMake Error` or compiler error as
annotations, and keeps `build.out` with the logs.

Run 6 (`cdb3062`), macOS arm64 with Lua 5.5 and Ravi, 12 min 3 s in all (Ravi job 7 min 36 s): both
builds passed, and in both jobs the library tests failed only in the same four `torch-qr` tests. So
Ravi builds on arm64 and passes its own suites there (language tests, Lua 5.3 tests, simplex). The
examples step, which runs Ravi with the JIT mode auto, reported no error in either job; this is read
from the annotations (one failed step per job), as the logs need a sign-in.

After run 6: the four tests are listed in `run_tests.lua` for macOS, and the workflow is back to four
jobs (Linux and macOS arm64, each with Lua 5.5 and Ravi). macOS stays `continue-on-error` until a
run has passed there in full. Run 3 (`2087304`, Linux only) is shown as failed on the Actions page
and was never read; run 4 passed on Linux right after it.

Not in the workflow:

* Windows: next. It needs the MIR patch for the Ravi JIT, OpenBLAS, and the batch files
  have fixed install paths.
* The real data examples (they need the datasets) and the GPU packages.
* The `luv` tests. `luv` is built, as the runner has libuv, but its tests need `--with=luv`. They are
  to be added later as a separate job that does not block: they use timers, signals, processes and
  sockets. `luv` was left out of the full runs of December 2026 and first retested with the new
  runner (it passes on Debian and Windows).
* Ravi with the JIT on for the library tests.
* Workflows in the library repositories: they do not build alone. A change in a library is tested
  when the Suravi pointer moves.
* Caching. If the runs become too slow, the built Lua or Ravi and the Torch C libraries could be cached.

On Windows, the first run of the luasocket or `luv` tests from a new install folder brings up a
Windows Firewall prompt for `lua.exe` or `ravi.exe`. The tests only connect to the local machine and
pass whatever the answer.
