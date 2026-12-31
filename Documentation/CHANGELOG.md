# Change Log

## After 1.0-Beta10

### Test runner and continuous integration

* New `run_tests.lua`: runs the tests of all libraries with the interpreter it is started with, compares the
  results with a list of known failures, prints a summary and ends with exit code 1 on anything unexpected (a new
  failure, or a listed failure that now passes). See [test-runner-and-ci.md](test-runner-and-ci.md).
* It also runs tests that the `run_tests` scripts never ran: the remaining `torch` and `optim` test files, and the
  `cephes`, filesystem, protobuf, luasocket and simplex tests; `luv` with `--with=luv`.
* The `run_tests.sh`, `run_tests.bat` and `run_tests_lua55.bat` scripts are unchanged for now.
* New GitHub workflow `.github/workflows/build.yml`: on every push, builds Suravi on Linux and macOS arm64 (not blocking yet) with Lua 5.5 and with Ravi,
  runs `run_tests.lua` and the 29 Torch examples on synthetic data.

## 1.0-Beta10 (December 2026)

### Torch7 brought closer to PyTorch v0.4.0

The plan and progress are in [torch7-modernisation.md](torch7-modernisation.md).

* New functions: `torch.log10`, `log2`, `expm1`, `erf`, `erfinv`, `lgamma`, `digamma`, `trigamma`, `polygamma`,
  `zerosLike`, `onesLike`, `arange`, `take`, `put`, `scatterAdd`, `standardGamma`, `btrifact`, `btrisolve`, and
  `torch.normal` with a tensor of means and/or standard deviations.
* Fixed: `remainder` and `cremainder` of integer tensors gave the wrong sign for large divisors.
* Fixed: `scatter` with an index smaller than the destination read beyond the end of the index.
* `norm` along a dimension is faster for p = 1, 2 and 3.
* nn: a convolution with a kernel larger than the padded input, and a `SpatialReflectionPadding` with padding
  as large as the input, now raise an error instead of reading outside the input.
* nn: `SpatialFractionalMaxPooling` accepts an output size that fits exactly.
* nn: `VolumetricConvolution` uses OpenMP when unfolding.
* nn: the loss criterions have a `reduce` field; set to `false` they return the loss of each element or sample.
  `backward` takes an optional `gradOutput`. `SpatialClassNLLCriterion` takes an `ignoreIndex`.
* nn: `SoftMax`, `LogSoftMax` and `SoftMin` take the dimension to normalise over.
* nn: `ELU` has a `scale` field; `SpatialUpSamplingBilinear` and `UpSampling` have an `alignCorners` field.
* nn: new modules for the layers that are new in the PyTorch v0.4.0 C library: `TemporalReflectionPadding`,
  `TemporalReplicationPadding`, `TemporalUpSamplingNearest`, `TemporalUpSamplingLinear`,
  `VolumetricAdaptiveMaxPooling`, `VolumetricAdaptiveAveragePooling`, `GridSampler` (2D and 3D), `Unfold` and `Fold`.
* nn: new modules written in Lua after `torch.nn`: `SELU`, `AlphaDropout`, `GroupNormalization`,
  `InstanceNormalization`, `EmbeddingBag`, `BCEWithLogitsCriterion`, `PoissonNLLCriterion`,
  `TripletMarginCriterion`, and the weight initialisation functions `nn.init`.
* nn: `VolumetricAveragePooling` takes padding and has `ceil()`, `floor()`, `setCountIncludePad()` and `setCountExcludePad()`.
* nn fixes, found by reading PyTorch's `torch/legacy/nn`:
  * `nn.LeakyReLU(true)` now works in place.
  * `View`, `Squeeze`, `Unsqueeze`, `Add`, `DotProduct`, `CosineDistance`, `MV` and `MixtureTable` accept a
    `gradOutput` that is not contiguous.
  * `SpatialFullConvolution` and `VolumetricFullConvolution` accept a tensor input after a table input.
  * `SpatialCrossMapLRN` works with an even size.
  * `accGradParameters` honours `scale` in `Bilinear`, `Cosine` and `WeightedEuclidean`; `DepthConcat:backward` passes it on.
  * `AddConstant` in place with a tensor constant restores a 2D input; `Dropout` with stochastic inference masks
    the gradient in evaluation mode; `PairwiseDistance` rejects a norm that is not a whole number.
  * `type()` without argument on `LookupTable`, `Normalize` and `NarrowTable` returns the type.
* optim: `optim.lr_scheduler` has the learning rate schedulers `StepLR`, `MultiStepLR`, `ExponentialLR`,
  `CosineAnnealingLR`, `LambdaLR` and `ReduceLROnPlateau`; `optim.adam` has the `amsgrad` option.
* optim fixes: `optim.cg` retries once after a failed line search instead of stopping; `optim.sgd` raises an
  error when both `weightDecay` and `weightDecays` are given; `optim.lbfgs` no longer writes a global variable.
* `run_tests` scripts run the new optim test `test_lr_scheduler.lua`.

### Fixes taken from PyTorch v0.4.1 and v1.0

What was looked at, taken and left out is in the phase 6 details of [torch7-modernisation.md](torch7-modernisation.md).

* New function `torch.erfc`.
* `norm`, `dist` and `renorm` accept `math.huge` as `p` (largest absolute value); `norm` and `dist` also
  accept `-math.huge` (smallest), and `dist` accepts 0. Before, these gave 1 or nan.
* Fixed: `x:normal()` on a contiguous view of 16 or more elements that does not start at the beginning of its
  storage wrote to the start of the storage and left the view untouched.
* Fixed: `torch.cmax(x, value)` and `torch.cmin(x, value)` replaced a nan in `x` by `value`.
* Fixed: copying negative floating point values to a `ByteTensor` or `ByteStorage` depended on the compiler;
  the values now wrap (-1 becomes 255) everywhere.
* `torch.multinomial` rejects probabilities that are infinite or nan, and, without replacement, a request for
  more samples than there are categories with a probability above zero (this used to return a wrong sample without an error).
* `torch.range` and `torch.arange` reject bounds that are not finite and sizes that overflow.
* nn fixed: max pooling (`SpatialMaxPooling`, `SpatialDilatedMaxPooling`, `SpatialAdaptiveMaxPooling`, the
  volumetric ones and `TemporalMaxPooling`) dropped a nan in the pooling window; the nan is now the result.
  `HardShrink` and `HardTanh` pass a nan through.
* nn fixed: `Fold` did not check the number of blocks of its input against the output size and could read
  past the end of the input. `Unfold`, `Fold` and `TemporalRowConvolution` accepted a kernel larger than the
  padded input.
* nn fixed: `SpatialLPPooling` with `pnorm` other than 2 gave a nan gradient for a pooling window of zeros.
* nn fixed: `SpatialUpSamplingBilinear`, `TemporalUpSamplingLinear` and trilinear `UpSampling` leaked the
  input when the output size equals the input size and the input is not contiguous. They compute the
  source positions in double precision, so `DoubleTensor` results are no longer limited to float accuracy.
* nn: `MSECriterion` adds up a `FloatTensor` loss in double precision.
* optim: `lbfgs` returns the same three values when it stops at the starting point.
* Fixed: `torch.setnumthreads` now also sets the thread count of OpenBLAS. Before, code with small tensors
  ran many times slower on a machine with many cores, whatever count was asked for. A program with small
  tensors should call `torch.setnumthreads` with a small number.
* Fixed: `put` gave wrong results when the source shares storage with the destination (as in
  `x:put(index, x)`); the source is now read as it was before the call.
* nn fixed: `BCEWithLogitsCriterion` returned 0 instead of a small positive loss for a large positive input
  with target 1.
* nn fixed: `EmbeddingBag` accepted a first offset other than 1 and then added stale gradients; it is now
  an error.
* autograd fixed: `autograd.util.lt`, `le`, `gt`, `ge` and `eq` return a Lua boolean while a function is
  being differentiated. They returned a table, which is always true, so the first branch was always taken.

### New package: autodiff

* `ravi-torch7-autodiff` is a new package, written for Suravi: automatic differentiation for Torch with a
  PyTorch-like interface. A tensor wrapped in a Variable remembers how it was computed, and
  `loss:backward()` fills the `grad` of the parameters. See [t7autodiff.md](t7autodiff.md), which has a
  table for readers who know PyTorch.
* It has gradient rules for 77 Torch functions (those of `autograd`, from which they were taken, and 24
  more, among them `maskedFill`, `erf`, `permute`, `var`, `std`, `norm`, `sort` and `topk`), the operators,
  indexing and assignment. Element-wise operations broadcast and negative dimension numbers count from
  the end, on Variables only: plain Torch tensors behave as before.
* `ad.nn` has `Module` and the layers `Linear`, `Embedding`, `LayerNorm`, `Dropout`, `Sequential`,
  `ModuleList` and the activations; `ad.functional` has `softmax`, `crossEntropy`, `gelu` and others;
  `ad.optim` has `SGD`, `Adam` and `AdamW`. `ad.nn.wrap` makes a module of the `nn` package usable inside.
* It changes nothing outside itself unless `ad.installGlobal()` is called.
* New example `char-gpt` in `ravi-torch7-demos`: a small GPT that learns to write text character by
  character. `run_torch_examples.lua` runs it.
* It is built by the build scripts and its tests are run by the `run_tests` scripts (58 tests).
* Fixed after the first version: the gradient of `norm` with p between 1 and 2 was nan where an element
  is zero; `ad.gradcheck` could pass when a gradient was nan or infinite, and left an input changed when
  the function raised an error.
* The Windows package script also copies `NOTICE` files into the `licenses` folder.

### autograd is deprecated

* `ravi-torch7-autograd` is deprecated in favour of `autodiff`. It stays in the build and its tests are
  still run, but it gets no new features. Its known issues are listed at the top of
  [t7autograd.md](t7autograd.md); the main one is that a derivative made with `optimize = true` keeps the
  branch of its first call when an `if` depends on a computed value.

### New packages: graph and nngraph

* `ravi-torch7-nngraph` is the Torch `nngraph` package: `nn` networks written as graphs, with several inputs
  and outputs, branches and skip connections. See [t7nngraph.md](t7nngraph.md).
* `ravi-torch7-graph` is the `graph` package, which `nngraph` needs. See [t7graph.md](t7graph.md).
* Neither needs the LuaJIT `ffi` library. Pictures are made by running the `dot` program of Graphviz, which
  also works on Windows; without Graphviz everything except the pictures works. `graph.dot` needs a file
  name, as there is no qt window.
* Both are built by the build scripts and their tests are run by the `run_tests` scripts (graph 8 tests,
  nngraph 41 tests).

### New packages: rnn and torchx

* `ravi-torch7-rnn` is the Torch `rnn` package (recurrent networks: RNN, LSTM, GRU, sequencers, REINFORCE),
  ported to Ravi and Lua 5.5. The build is for the CPU only. Documentation is in
  [the documentation index](README.md#rnn.dok).
* `ravi-torchx` is the `torchx` package, which `rnn` needs. It no longer needs the LuaJIT `ffi` library;
  `paths.indexdir` is written in plain Lua and also works on Windows. See [t7torchx.md](t7torchx.md).
* Both are built by the build scripts and their tests are run by the `run_tests` scripts (torchx 10 tests,
  rnn 89 tests).

## December 2026

The aim of this work was to test the Suravi libraries with Ravi, both interpreted and JIT
compiled, to bring the forked libraries up to date, and to make the libraries work with Lua 5.5.

### Lua and Ravi

* Lua is now 5.5.1, instead of 5.3. It includes the Ravi `defer` statement patch, updated for
  [ravi issue 298](https://github.com/dibyendumajumdar/ravi/issues/298). Lua 5.3.6 is still available, in the `lua53`
  branch of the Lua repository. The Lua 5.5 version does not have the `bit` library, the Lua 5.1 and 5.2
  compatibility flags or the support for Ravi type annotations that the Lua 5.3 version has.
* Ravi is updated to the latest `master` (`4d3483aa`), including the fix for
  [ravi issue 330](https://github.com/dibyendumajumdar/ravi/issues/330).

### New submodules

* `ravi-torch7-tutorials` and `ravi-torch7-demos` have example programs for the Torch libraries. The script
  `run_torch_examples.lua` makes 28 test runs of them with synthetic datasets. All pass on Windows and Linux,
  with the JIT off, in auto mode and in full mode. The other examples need packages that Suravi does not have.
  With the option `--data`, 15 of the runs use parts of the real MNIST, CIFAR-10 and house numbers datasets, if you have them.
  The script `convert_housenumbers.lua` converts the house numbers from MATLAB files.

### New library

* `ravi-torch7-image` is the Torch `image` package, ported to Ravi and Lua 5.3. On Windows it read 64-bit tensor strides
  as 32-bit numbers, so vertical flips were wrong or crashed; this is fixed. JPEG and PNG files are supported if
  `libjpeg` and `libpng` are found. For Windows, `ravi-external-libs` now has static builds of libjpeg-turbo 3.2.2,
  libpng 1.6.59 and zlib 1.4. `image.display` needs `qt` and only prints a warning without it.

### Libraries updated from upstream

| Library | Old version | New version |
|---|---|---|
| `ravi-external-libs` (libuv for Windows) | 1.42.1 | 1.53.0 |
| `ravi-libuv-luv` | July 2021 | 1.53.0 |
| `ravi-filesystem` | 1.8.0 | 1.9.0 |
| `ravi-lpeglabel` | 1.5.0 | 1.6.2 |
| `ravi-luasocket` | 3.0-rc1 | 3.1.0 and later upstream fixes |
| `ravi-penlight` | September 2017 snapshot | 1.15.0 |
| `ravi-protobuf` | older snapshot | 0.6.0 |

Points to note:

* `ravi-luasocket`: `getsockname` now returns the port as a number instead of a string. We keep
  our own names for the C modules, `socket_core` and `mime_core`.
* `ravi-protobuf`: `luaopen_pb` is now exported on Windows. The descriptor string in `protoc.lua`
  is built in two halves, because Ravi allows only 125 registers in a function.
* `ravi-penlight`: `pl.pretty` now detects integer support by looking for `math.type`. Upstream
  checks for Lua 5.3 and 5.4 by name, so with Lua 5.5 and Ravi it wrote `1.0` as `1`. Upstream has
  later fixes that are not in a release yet and are not included here. One of them stops
  `dir.rmtree` deleting files inside linked folders.

Not updated:

* `ravi-moses` is behind upstream. We decided to skip this.
* `ravi-cjson` is behind only by documentation changes.
* `ravi-simplex` and `ravi-torch-cephes` have nothing new upstream.

### Lua 5.5 support

All the libraries except `ravi-simplex`, which is written for Ravi, now work with Lua 5.5 as well
as Lua 5.3 and Ravi. The same source is used for all of them.

These changes in Lua 5.5 affected the libraries:

* Loop variables are read-only. Fixed in `ravi-torch7`, `ravi-torch7-xlua` and the `ravi-cjson`
  benchmark. Penlight 1.15.0 has its own fixes.
* `math.pow`, `math.sinh`, `math.cosh`, `math.tanh` and the global `unpack` are not available by
  default. Fixed in `ravi-torch7`, `ravi-torch7-nn`, `ravi-torch7-optim`, `ravi-torch7-image`, `ravi-torch-cephes` and
  the `ravi-torch7-autograd` tests.
* `math.randomseed` does not accept fractional numbers. Fixed in the `ravi-torch7-nn` tests.
* The C macros `LUA_QL` and `LUA_QS` were removed. Fixed in `ravi-torch-paths`.
* The length of a table that contains nils can differ. Fixed in the `ravi-cjson` test helper.

`ravi-libuv-luv`, `ravi-luasocket`, `ravi-protobuf`, `ravi-filesystem`, `ravi-lpeglabel` and
`ravi-moses` needed no changes.

### Torch libraries

* `ravi-torch7`: the square QR test now actually runs. These problems are also fixed:
  * It did not compile on Linux with GCC 14. The mutex in the random generator, which could be left
    locked after an error, is removed.
  * Tensor index tables, and the `File` read and write functions, accept whole numbers held as floating
    point. Fractional numbers passed as integer arguments are truncated instead of becoming 0.
  * Memory used by tensors triggers garbage collection again.
  * `torch.setenv()` and `torch.getenv()` work for functions.
  * Errors are raised in the coroutine that is running, so `pcall()` inside a coroutine catches them. Error
    messages that contain `%` are safe.
  * `LongTensor:random()` uses all 63 bits on Windows.
* `ravi-torch7-nn`: a test allows for rounding error when `AddConstant` restores its input.
* `ravi-torch7-autograd`: fixed the gradients of `RepeatTensor`.
* `ravi-torch7-xlua`: fixed `xlua.installed`, which always raised an error.
* `ravi-torch7-optim`: FISTA temporary buffers keep the type of the input tensor.

### Build

* The build scripts for Linux, CentOS and Mac OSX, and `run_tests.sh`, now use Lua 5.5 by default. Add `ravi` to use
  Ravi, as before: `sh build/linux_build.sh <path> ravi`. They stop at the first library that fails to build.
* `build/buildmsvc_lua55.bat` and `run_tests_lua55.bat` replace the Lua 5.3 scripts for Windows.
* `build/package_win64.ps1` makes the Windows zip files for a release, one for Lua 5.5 and one for Ravi.
* `run_torch_examples.lua` and `convert_housenumbers.lua` run with Lua as well as Ravi.
* The minimum CMake version is raised to 3.12 where it was older, so that the libraries build
  with CMake 4.

## Status at 27 December 2026

Ravi, Lua 5.3 and all the libraries build on Windows x64 from the submodules in this repository
(commit `62b0df4`). The libraries also build with Lua 5.5.1.

On 29 December 2026 `ravi` (`4d3483aa`) and `ravi-torch7` (`9f70204`) were updated. All the libraries were
then built again, and tested with Ravi on Windows and Linux. After Lua was changed to 5.5.1, all the libraries were
built again with the Lua build scripts, and tested with Lua 5.5 on Windows and Linux. The Lua 5.3 tests were repeated only for
`ravi-torch7-nn` and `ravi-torch7-image`.

### Windows test results

The tests were run with Lua 5.3, Lua 5.5, and Ravi in three modes: JIT off, `ravi.auto(true)`, and
`ravi.auto(true, 1)`, which compiles every function it can. "Everywhere" below means all five.

| Library | Result |
|---|---|
| `ravi-libuv-luv` | All 176 tests pass everywhere |
| `ravi-luasocket` | Pass everywhere; the FTP, mail and web server tests were not run |
| `ravi-protobuf` | All 77 tests pass everywhere; 12 tests that upstream marks as known issues were left out |
| `ravi-filesystem` | Passes everywhere |
| `ravi-penlight` | 49 of 51 test and example files pass everywhere; the other 2 need permission to create symbolic links |
| `ravi-lpeglabel` | Passes with Lua 5.5 and Ravi; `test.lua` overflows the default 1 MB C stack with Lua 5.3 |
| `ravi-torch7` | Passes, except 4 of 37 tests in `test_qr.lua`, everywhere |
| `ravi-torch7-nn` | All 212 tests pass everywhere; see the timeout below |
| `ravi-torch7-optim` | Passes, except `test_fista.lua`, which needs the `unsup` package |
| `ravi-torch7-autograd` | Passes with Lua 5.3; see the known issues below for Lua 5.5 and Ravi |
| `ravi-torch7-image` | All 41 tests pass everywhere |
| `ravi-torch-cephes` | 7 of 10 test files fail, everywhere; most of them need the LuaJIT `ffi` library |
| `ravi-cjson` | 13 of 105 tests fail, everywhere |
| `ravi-moses` | 1 test fails everywhere; a test that depends on timing often fails with `ravi.auto(true)` |
| `ravi-simplex` | Passes with Ravi; it needs `ravi.compile`, so it does not run with Lua 5.3 or 5.5 |

### Linux test results

`ravi-libuv-luv`, `ravi-luasocket`, `ravi-protobuf` and `ravi-lpeglabel` pass on Linux. With
Lua 5.3 they were run under the address sanitizer, which found no errors. The `ravi-luasocket`
client/server test was run only on Windows with Lua 5.3.

The build script `build/linux_build.sh` and all the libraries were tested on 29 December 2026 with Ravi, on
Debian with GCC 14.2, OpenBLAS and LAPACK, in the same three modes as on Windows. The results are the same in
all three modes, except where stated.

| Library | Result |
|---|---|
| `ravi-libuv-luv` | All 178 tests pass; 3 are skipped |
| `ravi-luasocket` | Passes, including the client/server test |
| `ravi-protobuf`, `ravi-filesystem`, `ravi-lpeglabel`, `ravi-simplex` | Pass |
| `ravi-penlight` | All 47 test and example files that were run pass |
| `ravi-torch7` | Passes, including all 37 tests in `test_qr.lua` |
| `ravi-torch7-nn` | All 212 tests pass; see the known issue below |
| `ravi-torch7-optim` | Passes, except `test_fista.lua`, which needs the `unsup` package |
| `ravi-torch7-autograd` | Passes, except for the known issues below |
| `ravi-torch7-image` | All 41 tests pass |
| `ravi-torch-cephes` | 7 of 10 test files fail, as on Windows |
| `ravi-cjson` | 9 of 105 tests fail |
| `ravi-moses` | 1 test fails, and a test that depends on timing also failed with `ravi.auto(true)`, as on Windows |

The results with Lua 5.5 on Linux are the same, except that `ravi-simplex` needs Ravi. The Torch examples also pass with Lua 5.5 on
Windows and Linux: all 28 with the synthetic datasets, and all 15 that can use real datasets.

### Known issues

* **`VolumetricDilatedMaxPooling` in `nn`** failed once on Linux with an earlier build. It passed
  in 194 repeat runs. The cause is not confirmed; the test uses random input.
* **Nested JIT calls:** Ravi allows about 120 nested calls between JIT compiled functions, and tail
  calls count towards this limit. The `autograd` GRU and LSTM tests, and sometimes the basic
  recurrent network test, fail with "stack overflow" when the JIT is on. They pass with it off.
* **`AutoModuleLoaded` in `autograd`** fails with Ravi, with or without the JIT, and with Lua 5.5,
  because its data files contain Lua 5.3 bytecode.
* **`LessThan` in `autograd`** fails for about 4% of random seeds, with Lua 5.3 as well as Ravi. It
  is not a JIT problem.
* **`VolumetricFullConvolution` in `nn`** timed out once with Lua 5.3. Six repeat runs passed. The
  cause is not confirmed.

### Still to do

* Look at supporting tail calls in the JIT backends.
* Bring over fixes from the PyTorch C code
  ([issue 14](https://github.com/dibyendumajumdar/Suravi/issues/14)).
* Test the libraries with the new Ravi compiler.
