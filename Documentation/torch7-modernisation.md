# Bringing Torch7 up to date

This document is the working record of the effort to port improvements from PyTorch back to the
Lua Torch7 libraries in Suravi. It holds the survey, the plan, the testing rules and a progress log,
so that the work can be resumed on any machine.

## Goal

Lua Torch7 stopped being developed in 2017 when work moved to PyTorch. For a while PyTorch kept the
same C libraries (`TH` for tensors, `THNN` for neural network layers) and went on fixing and
extending them. We want to bring those fixes and additions back to Lua, as far as that is practical.

## Sources compared

| What | Where | Version |
|---|---|---|
| PyTorch | `https://github.com/pytorch/pytorch`, tag `v0.4.0` | commit `3749c581` (April 2018) |
| Upstream Torch7 | `https://github.com/torch/torch7` | `814ea4a` |
| Upstream nn | `https://github.com/torch/nn` | `8726825` (2 Oct 2017) |
| Upstream optim | `https://github.com/torch/optim` | `a5ceed7` (27 Nov 2017) |
| Our torch7 | `ravi-torch7`, branch `ravi-distro-aten` | `9f70204` |
| Our nn | `ravi-torch7-nn`, branch `ravi-distro` | `a322a4a` |
| Our optim | `ravi-torch7-optim`, branch `ravi-distro` | `0d838a1` |

v0.4.0 is the chosen target because it is about the last PyTorch release where `TH` and `THNN` still
have the Torch7 layout (`generic/` files and macros) and can be compared file by file. After it,
THNN was rewritten piece by piece inside ATen.

In PyTorch v0.4.0 the relevant folders are:

* `aten/src/TH` - tensor library
* `aten/src/THNN` - neural network C library
* `torch/legacy/nn`, `torch/legacy/optim` - Python translations of the Lua `nn` and `optim`
* `torch/nn/modules`, `torch/optim` - the new Python modules

## Survey results (29 Dec 2026)

### 1. Our forks against upstream Torch7: nothing missing

* torch7: our fork starts from upstream `89ede3b` (Sep 2017). Upstream has four commits after
  that; they change only the README and `FindARM.cmake`.
* nn: our fork starts from the last upstream commit.
* optim: our fork starts from the last upstream commit.

### 2. TH: already merged from PyTorch in March 2018; the gap to v0.4.0 is small

Our `lib/TH` was merged from PyTorch/ATen in commits `e097a3a`, `fce441e` and `316db2d`
(Feb - Mar 2018). Against v0.4.0, 21 source files differ, by about 1,400 lines in total, and
much of that is our own later fixes.

To take from v0.4.0:

| Item | File | Kind |
|---|---|---|
| `log10`, `log2` | `THTensorMath`, `THVector` | new functions |
| `digamma` rewritten using Cephes; right answers at 0 and negative integers | `THMath.h` | fix |
| integer `remainder` / `cremainder`: sign test `a*b < 0` can overflow, replaced by `modulo_wrap` | `THTensorMath.c` | fix |
| `norm` along a dimension: direct paths for p = 1, 2, 3; `normall` for p = 3 | `THTensorMath.c` | speed |
| `scatterAdd` uses the scatter size check | `THTensorMath.c` | fix |
| `take`: the out of range error reports the right index when run in parallel | `THTensorMath.c` | fix |
| `bitor` error message said `bitxor` | `THTensorMath.c` | fix |
| `clampedRandom` casts through `int64_t` | `THTensorRandom.cpp` | fix |
| `THTensor_fastGet5d` / `fastSet5d` macros (needed later by THNN) | `THTensorMacros.h` | new |
| shared memory on Windows: `UnmapViewOfFile` was given the wrong address in the reference counted allocator | `THAllocator.c` | fix |

Not to take, because PyTorch moved the feature into ATen or Python, or because we changed it on purpose:

* removal of `expand`, `newExpand`, `expandNd` (PyTorch does this in ATen; Lua needs them in TH)
* removal of argument checks in `indexSelect`, `cat` and of the integer division by zero checks
* the mutex in the random generator (we removed it; Lua states are single threaded)
* `LONG_MAX` in `LongTensor:random()` (we use `INT64_MAX` so Windows gets 63 bits)
* the `THGeneratorState` struct moving out of `THRandom.h`
* `gels` result size: PyTorch returns max(m, n) rows, Torch7 returns the n rows of the solution;
  we keep the Torch7 behaviour
* heap tracking in `THGeneral.c` (PyTorch removed it; Lua needs it so that tensor memory triggers the GC)
* `THLog2` / `THLog10` helper functions for old compilers (we call `log2` and `log10` directly)

Left for later, as they are optional:

* `sigmoid` through `THVector` with an AVX2 version for float tensors (speed only, and it
  changes results slightly because it uses an approximate `exp`)
* the Windows event object that keeps a shared memory mapping alive between processes (`THAllocator.c`)

### 3. TH functions that exist in C but Lua could not call (done in phase 2)

These came in with the 2018 merge but were never added to `TensorMath.lua`. Now exposed, with
tests in `test/test.lua` and documentation:

| Lua function | TH function | Notes |
|---|---|---|
| `torch.expm1`, `erf`, `erfinv`, `lgamma`, `digamma`, `trigamma` | same names | float and double tensors, and numbers |
| `torch.polygamma(n, x)` | `polygamma` | only n = 0 and n = 1 are implemented in TH |
| `torch.zerosLike`, `torch.onesLike` | same names | all tensor types |
| `torch.arange(x, y [, step])` | `arange` | like `range` but `y` is not included |
| `torch.take(x, index)` | `take` | positions are 1 to `nElement`; a small C wrapper checks the index and converts it without changing it |
| `x:scatterAdd(dim, index, src)` | `scatterAdd` | |
| `torch.normal` with tensors | `normal_means`, `normal_stddevs`, `normal_means_stddevs` | with a tensor of means and a number for the deviation the result must be given, since `torch.normal(x, mean)` already means "fill x" |
| `torch.standardGamma(alpha)` | `standard_gamma` | |
| `torch.btrifact`, `torch.btrisolve` | same names | batched LU; always with pivoting, as TH has no other |

Not exposed, with the reason:

* `stdall`, `varall`, `logicalall`, `logicalany`: were already reachable as `std()`, `var()`, `all()`, `any()`
* `medianall`: `torch.median(x)` without a dimension already means "along the last dimension"
* `clampedRandom`, `cappedRandom`: `x:random(a, b)` does this in Lua, with 1-based inclusive bounds
* `bernoulli_Tensor`: `bernoulli` already accepts a `FloatTensor` or `DoubleTensor` of probabilities
* `gesvd2`, `add_scaled`, `sub_scaled`, `dirichlet_grad`: helpers for other code (PyTorch autograd), not useful alone

Bug found on the way: `scatter` (since the 2018 merge) and `scatterAdd` accepted an index smaller than
the destination in the dimensions other than `dim`, and then read beyond the end of the index.
PyTorch v0.4.0 has the same flaw. Fixed by narrowing the destination and the source to the size of the
index before the loop, so a smaller index now works as described.

### 4. THNN: still at Oct 2017; this is the largest piece

Against v0.4.0, 36 of our 77 `generic/*.c` files differ, about 5,700 lines in total
(of which `THNN.h` is 384).

New in v0.4.0 (need a C file, a binding and a new Lua module each):

* `TemporalReflectionPadding`, `TemporalReplicationPadding`
* `TemporalUpSamplingNearest`, `TemporalUpSamplingLinear`
* `VolumetricAdaptiveAveragePooling`, `VolumetricAdaptiveMaxPooling`
* `VolumetricGridSamplerBilinear`
* `Im2Col`, `Col2Im` (PyTorch `Unfold` / `Fold`)

Changed signatures (C, binding and the Lua module must change together):

* loss functions gained a `reduce` flag, to return a loss per element instead of a sum or average:
  `AbsCriterion`, `BCECriterion`, `ClassNLLCriterion`, `DistKLDivCriterion`, `MSECriterion`,
  `MultiLabelMarginCriterion`, `MultiMarginCriterion`, `SmoothL1Criterion`, `SoftMarginCriterion`,
  `SpatialClassNLLCriterion`
* `SoftMax` and `LogSoftMax` gained a `dim` argument
* `ELU`, `PReLU`, `SpatialUpSamplingBilinear`, `VolumetricUpSamplingTrilinear` and the
  adaptive pooling files have smaller changes to review

Changed bodies only (fixes and rewrites, same interface, to review file by file):
`BatchNormalization`, `FeatureLPPooling`, `SpatialAveragePooling`, `SpatialConvolutionMM`,
`SpatialDilatedConvolution`, `SpatialFullDilatedConvolution`, `SpatialFractionalMaxPooling`,
`SpatialGridSamplerBilinear`, `SpatialReflectionPadding`, `SpatialSubSampling`,
`VolumetricConvolutionMM`, `VolumetricDilatedConvolution`, `VolumetricFullConvolution`,
`VolumetricFullDilatedConvolution`, `Sigmoid`, `Tanh`, `Threshold`.

Only in ours, to keep: `SpatialDepthWiseConvolution` (PyTorch removed it).

The binding is `lib/THNN/THNNwrap.lua`, whose `wrap()` calls were generated from `THNN.h` by
`lib/THNN/tools/extract.lua` and then edited by hand (optional arguments, index tensors).

### 5. `torch/legacy`: a guide, not a source of new features

`torch/legacy/nn` has 145 modules; every one has a Lua file in our nn, and our nn has 199.
`torch/legacy/optim` has 11 methods; our optim has all of them and more.

Its use: at v0.4.0 the legacy Python calls THNN with the v0.4.0 signatures. So for each Lua
module whose C function changed, the matching `.py` file shows what the Lua side must pass.
A module by module read of legacy Python against Lua for behaviour fixes has not been done yet.

### 6. New things in `torch.nn` and `torch.optim` at v0.4.0 that Lua nn does not have

These have no Lua code to update; they would be new Lua modules written on top of what exists.

* layers: `SELU`, `AlphaDropout`, `LayerNorm`, `GroupNorm`, `InstanceNorm`, `LocalResponseNorm`,
  `EmbeddingBag`, `Fold` / `Unfold`, `ConstantPad`, `CosineSimilarity`
* losses: `BCEWithLogitsLoss`, `PoissonNLLLoss`, `TripletMarginLoss`
* recurrent: `RNN`, `LSTM`, `GRU` and their cells (PyTorch builds these on autograd; in Lua the
  usual answer was the separate `rnn` package)
* optim: `lr_scheduler`, `SparseAdam`, the `amsgrad` option of Adam
* `nn.init` weight initialisation functions

### 7. What cannot be ported

* tape based autograd on tensors (we have `torch-autograd`)
* broadcasting, zero dimension tensors, advanced indexing: these are in ATen and the Python
  layer and change Torch7 semantics
* anything after about v0.4.1, where the C libraries stop being comparable

## Plan

Each phase is a set of small commits in the library's own repository (`C:\github\ravi-torch7*`),
never in the Suravi submodule folders. Suravi's submodule pointers move at the end of a phase.

| Phase | Work | Size |
|---|---|---|
| 1 (done) | TH fixes and `log10` / `log2` from section 2 | small |
| 2 (done) | Expose the TH functions of section 3 to Lua, with tests and docs | small - medium |
| 3a (done) | THNN files with unchanged interface: review and take the fixes | medium |
| 3b (done) | THNN signature changes (`reduce`, `dim`) with binding and Lua modules; old Lua calls keep working through defaults | medium |
| 3c | New THNN functions with new Lua modules, tests and docs | medium |
| 4 | Read `torch/legacy/nn` and `legacy/optim` against the Lua for behaviour fixes | medium |
| 5 | New Lua modules from section 6, in order of usefulness | open ended |
| 6 | Look at v0.4.1 and v1.0 for individual fixes worth taking by hand | open ended |

Rules for the port:

* Lua behaviour stays backward compatible: new arguments are optional and default to the old behaviour.
* Indexes stay 1-based on the Lua side.
* Every fix or new function comes with a test in the library's own test file.
* New functions are documented in `Documentation/` in the same commit series.
* Licence notices that come with ported code (for example Cephes in `digamma`) are kept.

## Testing rules

The aim is to test often but cheaply, and to run the expensive combinations only at milestones.

**Level 1 - every change (Debian in WSL, Lua 5.5, a minute or two)**

* rebuild and install only the library that changed
* run that library's own tests: `torch.test()` for torch7, `nn.test()` for nn (212 tests),
  the optim tests for optim
* for a new or fixed function, the new test must fail before the change and pass after

**Level 2 - before each push (Debian, about ten minutes, parts run side by side)**

* torch7, nn, optim, autograd and image tests on Lua 5.5
* the 28 synthetic Torch examples (`run_torch_examples.lua`)
* the same on Ravi with the interpreter and with `ravi.auto(true)`, when the change touches
  C code or bindings (Lua only changes: interpreter is enough)

**Level 3 - end of each phase, before moving Suravi's submodule pointers**

* full Suravi build and test on Debian, for both Lua 5.5 and Ravi
* full Suravi build and test on Windows (MSVC), for both Lua 5.5 and Ravi
* the real data examples (MNIST, CIFAR, house numbers)
* compare with the known failures listed below; anything new is a regression

**Level 4 - before a release**

* everything in level 3 from a fresh clone
* the Windows zips, unpacked in another folder

Known failures at the starting point (Suravi `1.0-Beta9`), not to be counted as regressions:
cjson 13-14 of 105 (9-10 on Linux), cephes, autograd `AutoModuleLoaded`, `test_qr` 4 of 37 on
Windows, two Penlight symlink tests, optim fista, moses 1. Starting results for the Torch
libraries: nn 212/212, image 41/41, 28/28 synthetic examples, 15/15 real data runs.

Windows is tested less often, so changes that are likely to behave differently there get a
Windows build straight away: anything using `long`, new uses of C99 maths functions, OpenMP
pragmas, and new exported symbols.

## Progress log

| Date | Phase | What | Commits |
|---|---|---|---|
| 29 Dec 2026 | - | Survey and plan written | this document |
| 29 Dec 2026 | 1 | TH fixes, `torch.log10`, `torch.log2`. Tested: Debian Lua 5.5 (torch 177 tests, nn 212, image 41, 28 examples, optim, autograd: baseline results), Debian Ravi interpreter and JIT (torch, nn), Windows Lua 5.5 (torch, nn). `digamma` checked in C against known values. Suravi's `ravi-torch7` submodule pointer not moved yet | `ravi-torch7` `b74d493` |
| 29 Dec 2026 | 2 | New Lua functions (section 3) and the `scatter` / `scatterAdd` small index fix. Tested: Debian Lua 5.5 (torch 192 tests, nn 212, image 41, 28 examples, optim, autograd: baseline results), Debian Ravi interpreter (torch, nn) and JIT (torch; nn passed except the flaky `LookupTable` test, see below), Windows Lua 5.5 (torch 192, nn 212). Suravi's `ravi-torch7` submodule pointer not moved yet | `ravi-torch7` `2fc7921` |
| 30 Dec 2026 | 1 + 2 | Level 3 run: full Suravi build from scratch and complete test script, 28 synthetic and 15 real data examples, on Debian and Windows, each with Lua 5.5 and with Ravi (examples in JIT auto mode). All results equal the `1.0-Beta9` baseline; the only extra failures were single runs of the flaky tests listed below. The luv tests were not run (luv does not use torch). Suravi's `ravi-torch7` pointer moved | Suravi: `ravi-torch7` at `2fc7921` |
| 30 Dec 2026 | 3a | THNN fixes for the 17 files listed as "changed bodies only" (details below). Tested: Debian Lua 5.5 and Ravi (nn 216 tests, also Ravi JIT; image 41; autograd baseline; 28 examples), Windows Lua 5.5 and Ravi (nn 216). The new tests fail on the `1.0-Beta9` library, as intended. Suravi's `ravi-torch7-nn` pointer is not moved yet; that follows the next full run | ravi-torch7-nn `4c5e680` |
| 30 Dec 2026 | 3b | THNN signature changes with binding, Lua modules, tests and docs (details below). Tested: Debian Lua 5.5 and Ravi (nn 222 tests, also Ravi JIT; image 41; autograd baseline; 28 examples), Windows Lua 5.5 and Ravi (nn 222). Suravi's `ravi-torch7-nn` pointer is not moved yet | ravi-torch7-nn `3a17403` |

### Phase 3a details

Taken whole from v0.4.0: `SpatialConvolutionMM`, `SpatialDilatedConvolution`, `SpatialFullDilatedConvolution`,
`VolumetricDilatedConvolution`, `SpatialFractionalMaxPooling`, `SpatialReflectionPadding`,
`BatchNormalization`, `Threshold`, `SpatialAveragePooling`, `SpatialSubSampling`.
What that brings:

* `SpatialConvolutionMM`, `VolumetricConvolutionMM`: a kernel larger than the padded input is refused.
  Integer division rounds towards zero, so (2 - 3) / 2 + 1 gave an output size of 1 and the layer read
  beyond the input.
* `SpatialReflectionPadding`: padding as large as the input is refused (it read outside the input).
* `SpatialFractionalMaxPooling`: an output that fits exactly (output + pool - 1 = input) is accepted.
* `BatchNormalization`: `gradInput` is resized before the parallel loop instead of inside it;
  `save_mean` and `save_std` are sized in C; `running_mean` and `running_var` may be NULL.
* Dilated convolutions: buffers are checked to be contiguous; `gradWeight` or `gradBias` may be NULL
  (PyTorch needs that, Lua nn never passes NULL); `im2col` / `vol2col` are given the output size.
* `VolumetricConvolutionMM`: the unfold code is rewritten and uses OpenMP.

Differences from v0.4.0, on purpose:

* `im2col` and `col2im` stay at the top of `SpatialFullDilatedConvolution.c`. In v0.4.0 they are in
  `Col2Im.c`, a new layer that comes in phase 3c; move them then.
* The same kernel size check is added to `SpatialDilatedConvolution` and `VolumetricDilatedConvolution`.
  v0.4.0 does not have it there, and they had the same fault.
* The new error messages use `%lld` with `(long long)` casts. v0.4.0 uses `%ld` with `int64_t`
  and `int` arguments, which is wrong on 64-bit Windows.
* `VolumetricConvolutionMM` has the v0.4.0 body but keeps our arguments (v0.4.0 adds an unused
  `fgradInput` to `updateOutput` and `accGradParameters`).
* `VolumetricFullDilatedConvolution` keeps our code, with only the `vol2col` change and the
  contiguity check; `VolumetricFullConvolution` is unchanged. v0.4.0 adds `kT, kW, kH` arguments to both.
* `Sigmoid` and `Tanh` are unchanged: v0.4.0 only drops the unused `input` argument.
* `FeatureLPPooling`: only a cast is taken. OpenMP stays off there, because our copy notes that it
  crashes on 64-bit Windows.

So three signature changes move to phase 3b: the `fgradInput` argument of `VolumetricConvolutionMM`,
the kernel size arguments of the two volumetric full convolutions, and the `input` argument of
`Sigmoid` / `Tanh`.

New nn tests: `ConvolutionKernelLargerThanInput`, `SpatialReflectionPadding_paddingTooLarge`,
`SpatialFractionalMaxPooling_exactFit`, `BatchNormalization_buffers`.

Test set-up note: building one library into a copy of an install does not work, because the
torch CMake files inside the copy still hold the original prefix. Build into the install itself.
### Phase 3b details

`lib/THNN/generic` now equals v0.4.0 for every file that both have, apart from the differences
listed under phase 3a (`%lld`, the dilated kernel check, the `im2col` helpers, OpenMP off in
`FeatureLPPooling`). `THNN.h` is the v0.4.0 header without the declarations of the nine new layers
(phase 3c) and with `SpatialDepthWiseConvolution` kept. `linear_upsampling.c` is new (a helper).

Binding: `lib/THNN/THNNwrap.lua` entries were regenerated for the 43 functions whose argument types
changed. `reduce` (true), `align_corners` (true) and `padding_mode` (0) are given defaults, so a
direct THNN call without them still works. Direct calls of functions whose arguments changed in the
middle of the list (`gradOutput` of the criteria, `dim` of SoftMax, `ELU`, `PReLU`, `Sigmoid`,
`Tanh`, the volumetric convolutions) must use the new list. In Suravi only nn itself calls THNN.

Lua modules: every module gives the same result as before when used as before. New options:

| Module | New | Default |
|---|---|---|
| the 10 criteria with `reduce` | field `reduce`; `backward(input, target, gradOutput)` | one number, as before |
| `SpatialClassNLLCriterion` | third constructor argument `ignoreIndex` | -100: nothing ignored |
| `SoftMax`, `LogSoftMax`, `SoftMin` | constructor argument `dim` (counted from 1) | dimension 1 for 1D and 3D input, else 2 |
| `ELU` | field `scale` | 1 |
| `SpatialUpSamplingBilinear`, `UpSampling` | field `alignCorners` | true |

The helpers for `reduce` are `Criterion:lossOutput` and `Criterion:lossGradOutput` in `Criterion.lua`.
The C code always wants a `gradOutput`, so the modules pass a one element tensor holding 1 when
the caller gives none.

Behaviour notes:

* `ELU` with `inplace` no longer computes the gradient in place (v0.4.0 dropped that from the C code);
  the output is still in place. Results are the same.
* `PReLU` no longer uses `gradWeightBuf` and `gradWeightBuf2`; the field `nOutputPlane` stays but
  the C code reads the number of planes from the weight.
* `SoftMax` and `LogSoftMax` accept input of any number of dimensions (it was 1 to 4).
* There is no Lua module for `SpatialGridSamplerBilinear` or `VolumetricFullDilatedConvolution`;
  only the binding changed for those.

New nn tests: `Criterion_reduceFalse_elementwise`, `Criterion_reduceFalse_perSample`,
`SpatialClassNLLCriterion_reduceAndIgnoreIndex`, `SoftMax_dim`, `ELU_scale`, `UpSampling_alignCorners`.

## Known flaky tests

`nn.test` `LookupTable` fails now and then with "unexpected norm after renorm". The test picks the
norm type with `math.random()`; when that is below about 0.002 the p-norm overflows to `inf` and the
check fails. It happens in roughly 1 run in 500, on any platform and on the `1.0-Beta9` baseline too
(reproduced on Debian with Lua 5.5, 29 Dec 2026). It is a fault of the test, not of the library.
Fixed in `ravi-torch7-nn` `4c5e680` (phase 3a): the random norm type is now between 0.1 and 1.
After the fix the test passed 900 times in a row on Debian.

`torch.test` `logNormal` fails now and then with "mean is wrong": it compares the mean of 100 random
numbers with a tolerance of 0.02, which fails in about 1 run in 400. Same numbers on the `1.0-Beta9` build.

autograd `Optimized_LessThan` fails now and then with "Incorrect gradient". The function under test has a
jump (at sum = 3), and the gradient check uses random input. Run alone (`ravi test.lua LessThan`) it failed
in 30 of 180 runs on the new build and in 35 of 180 on the `1.0-Beta9` build; the check itself gives
identical numbers on both for the same seeds. In the full autograd test it showed up in 6 of 75 runs on the
new build and in none of 75 on `1.0-Beta9`. That difference is not explained; the likely cause is that the
random numbers the test gets depend on what ran before it.

`nn.test` `VolumetricFractionalMaxPooling_Ratio` fails now and then with "error on state" (seen on
Windows with Ravi, 30 Dec 2026). Repeated 60 times on Windows it failed once on the `1.0-Beta9` Ravi
build and not at all on the new builds, so it is not caused by the port. Cause not looked into.
