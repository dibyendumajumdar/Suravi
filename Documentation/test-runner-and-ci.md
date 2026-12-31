# Test runner and continuous integration (plan)

Status: **agreed on 31 Dec 2026, to be done after the next release. Nothing is implemented.**

## Why

Every full check so far was run by hand on each system. The `run_tests` scripts are not good enough
to automate:

* They give no result: the exit status is that of the last command, there is no summary, and only
  the `torch` line checks for errors.
* There are three copies (`run_tests.sh`, `run_tests.bat`, `run_tests_lua55.bat`) kept in step by hand.
* The install paths are fixed (`~/Software/lua55`, `c:\Software\lua55`, and the same for `ravi`).
* They do not run the tests of luasocket, filesystem, protobuf, moses, cephes or simplex, nor the
  other `optim` test files. Those were run by hand for the `1.0-Beta9` release.

## Step 1: `run_tests.lua`

One runner written in Lua, on the pattern of `run_torch_examples.lua`:

* one table of suites: name, folder, command, how to read the result, the package it needs, and its
  known failures for each system;
* each suite runs as its own process; one line of output for each suite, a summary, and exit code 1
  on anything unexpected;
* a name filter to run one suite;
* the install location comes from the environment;
* the three old scripts are removed or become wrappers.

Risk: on Windows with Ravi, `run_torch_examples.lua` once read only part of an example's output (see
"Known issues of the test tools" in [torch7-modernisation.md](torch7-modernisation.md)); the cause is
open, and a runner built the same way could meet it.

## Step 2: known failures

First an allowed-failures list in the runner, checked both ways: a new failure is an error, and so is
a listed test that passes, so that the list cannot go stale. Then make the list shorter in the library
repositories:

| Failure | Kind | Intended handling |
|---|---|---|
| autograd `AutoModuleLoaded` | cannot pass: its data files hold Lua 5.3 bytecode | skip in the test with a message |
| Penlight `test-dir.lua`, `test-app.lua` on Windows | making a symbolic link needs a privilege | skip when the link cannot be made |
| cjson, 10 of 105 (14 on Windows) | one is a missing data file (`utf8.dat`); the rest not looked at | investigate |
| `test_qr.lua`, 4 of 37 on Windows | not investigated | investigate |

## Step 3: GitHub workflow in Suravi

* Runs on push, on pull request and by hand. Linux first, then macOS and Windows.
* Lua 5.5 and Ravi on each system, using the existing build scripts, then `run_tests.lua`, then the
  synthetic examples (`run_torch_examples.lua`).
* Kept in: the synthetic examples. On Debian they take 1 to 2 minutes of an 8 to 9 minute run for one
  runtime (build 5 minutes, tests 2); the build is what takes the time.
* Left out: the real data examples (they need the datasets), the GPU packages, and at first the `luv`
  tests. `luv` is to be added later as a separate job that does not block: its tests use timers,
  signals, processes and sockets, and it needs libuv on the runner. Note that `luv` has not been
  retested since `1.0-Beta9`: it was left out of the full runs of December 2026 too.
* No workflows in the library repositories: they do not build alone. A change in a library is tested
  when the Suravi pointer moves.
* If the runs are too slow, cache the built Lua or Ravi and the Torch C libraries.
