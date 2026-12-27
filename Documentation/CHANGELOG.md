# Change Log

## December 2026

The aim of this work was to test the Suravi libraries with Ravi, both interpreted and JIT
compiled, and to bring the forked libraries up to date.

### Lua and Ravi

* Lua is now 5.3.6. It includes the Ravi `defer` statement patch, updated for
  [ravi issue 298](https://github.com/dibyendumajumdar/ravi/issues/298).
* Ravi is updated to the latest `master` (`98cd0b0c`), including the fix for
  [ravi issue 330](https://github.com/dibyendumajumdar/ravi/issues/330).

### Libraries updated from upstream

| Library | Old version | New version |
|---|---|---|
| `ravi-external-libs` (libuv for Windows) | 1.42.1 | 1.53.0 |
| `ravi-libuv-luv` | July 2021 | 1.53.0 |
| `ravi-filesystem` | 1.8.0 | 1.9.0 |
| `ravi-lpeglabel` | 1.5.0 | 1.6.2 |
| `ravi-luasocket` | 3.0-rc1 | 3.1.0 and later upstream fixes |
| `ravi-protobuf` | older snapshot | 0.6.0 |

Points to note:

* `ravi-luasocket`: `getsockname` now returns the port as a number instead of a string. We keep
  our own names for the C modules, `socket_core` and `mime_core`.
* `ravi-protobuf`: `luaopen_pb` is now exported on Windows. The descriptor string in `protoc.lua`
  is built in two halves, because Ravi allows only 125 registers in a function.

Not updated:

* `ravi-penlight` and `ravi-moses` are behind upstream. We decided to skip these.
* `ravi-cjson` is behind only by documentation changes.
* `ravi-simplex` and `ravi-torch-cephes` have nothing new upstream.

### Torch libraries

* `ravi-torch7`: the square QR test now actually runs.
* `ravi-torch7-nn`: a test allows for rounding error when `AddConstant` restores its input.
* `ravi-torch7-autograd`: fixed the gradients of `RepeatTensor`.
* `ravi-torch7-optim`: FISTA temporary buffers keep the type of the input tensor.

### Build

* The minimum CMake version is raised to 3.12 where it was older, so that the libraries build
  with CMake 4.

## Status at 27 December 2026

Ravi, Lua 5.3 and all the libraries build on Windows x64 from the submodules in this repository
(commit `3082591`).

### Windows test results

The tests were run with Lua 5.3, and with Ravi in three modes: JIT off, `ravi.auto(true)`, and
`ravi.auto(true, 1)`, which compiles every function it can.

| Library | Result |
|---|---|
| `ravi-libuv-luv` | All 176 tests pass in every mode |
| `ravi-luasocket` | Pass in every mode; the FTP, mail and web server tests were not run |
| `ravi-protobuf` | All 77 tests pass in every mode; 12 tests that upstream marks as known issues were left out |
| `ravi-filesystem`, `ravi-penlight` | Pass in every mode |
| `ravi-lpeglabel` | Passes with Ravi; `test.lua` overflows the default 1 MB C stack with Lua 5.3 |
| `ravi-torch7` | Passes, except 4 of 37 tests in `test_qr.lua` and 1 of 12 in `test_writeObject.lua`, in every mode |
| `ravi-torch7-nn` | All 212 tests pass in every mode; see the timeout below |
| `ravi-torch7-optim` | Passes, except `test_fista.lua`, which needs the `unsup` package |
| `ravi-torch7-autograd` | Passes with Lua 5.3; see the known issues below for Ravi |
| `ravi-torch-cephes` | 7 of 10 test files fail, in every mode |
| `ravi-cjson` | 13 of 105 tests fail, in every mode |
| `ravi-moses` | 1 test fails in every mode; a test that depends on timing sometimes fails with the JIT on |
| `ravi-simplex` | Passes with Ravi; it needs `ravi.compile`, so it does not run with Lua 5.3 |

### Linux test results

`ravi-libuv-luv`, `ravi-luasocket`, `ravi-protobuf` and `ravi-lpeglabel` pass on Linux. With
Lua 5.3 they were run under the address sanitizer, which found no errors. The `ravi-luasocket`
client/server test was run only on Windows. The torch libraries have not been tested on Linux.

### Known issues

* **Nested JIT calls:** Ravi allows about 120 nested calls between JIT compiled functions, and tail
  calls count towards this limit. The `autograd` GRU and LSTM tests, and sometimes the basic
  recurrent network test, fail with "stack overflow" when the JIT is on. They pass with it off.
* **`AutoModuleLoaded` in `autograd`** fails with Ravi, with or without the JIT, because its data
  files contain standard Lua bytecode.
* **`LessThan` in `autograd`** fails for about 4% of random seeds, with Lua 5.3 as well as Ravi. It
  is not a JIT problem.
* **`VolumetricFullConvolution` in `nn`** timed out once with Lua 5.3. Six repeat runs passed. The
  cause is not confirmed.

### Still to do

* Look at supporting tail calls in the JIT backends.
* Bring over fixes from the PyTorch C code
  ([issue 14](https://github.com/dibyendumajumdar/Suravi/issues/14)).
* Run the torch tests on Linux.
* Test the libraries with the new Ravi compiler.
