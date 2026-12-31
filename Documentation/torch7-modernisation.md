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
| PyTorch, phase 6 only | the same repository, tags `v0.4.1` and `v1.0.0` | July and December 2018 |
| Upstream Torch7 | `https://github.com/torch/torch7` | `814ea4a` |
| Upstream nn | `https://github.com/torch/nn` | `8726825` (2 Oct 2017) |
| Upstream optim | `https://github.com/torch/optim` | `a5ceed7` (27 Nov 2017) |
| Our torch7 | `ravi-torch7`, branch `ravi-distro-aten` | `9f70204` at the survey; `ec81a9a` after phase 6 |
| Our nn | `ravi-torch7-nn`, branch `ravi-distro` | `a322a4a` at the survey; `a83d96e` after phase 5; `bc70415` after phase 6 |
| Our optim | `ravi-torch7-optim`, branch `ravi-distro` | `0d838a1` at the survey; `93f5f03` after phase 5; `1d37446` after phase 6 |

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
| `x:put(index, src [, accumulate])` | `put` | the reverse of `take`, with the same 1-based positions and the same check; added with the CUDA port (phase 8), on the CPU and the GPU |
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
| 3c (done) | New THNN functions with new Lua modules, tests and docs | medium |
| 4 (done) | Read `torch/legacy/nn` and `legacy/optim` against the Lua for behaviour fixes | medium |
| 5 (done) | New Lua modules from section 6, in order of usefulness; what was left out and why is in the phase 5 details | open ended |
| 6 (done) | Look at v0.4.1 and v1.0 for individual fixes worth taking by hand (see the phase 6 details) | open ended |
| 7 (done) | Add the `rnn` package and `torchx`: port both to Ravi and Lua 5.5, add to Suravi (see the phase 7 details) | medium |
| 8 (in progress) | CUDA backend: `cutorch` and `cunn` with THC and THCUNN from PyTorch v0.4.0. Compiles for Lua 5.5 and Ravi; the test on a GPU is still to do (see the phase 8 details) | large |
| 9 (done) | Add the `graph` and `nngraph` packages: port both to Ravi and Lua 5.5, add to Suravi (see the phase 9 details) | small |
| 10 (planned) | Apply to `cutorch` and `cunn` the CUDA fixes of v0.4.1 and v1.0.0 listed under "CUDA fixes in PyTorch v0.4.1 and v1.0.0", after the first GPU test has passed | medium |
| 11 (done) | A new package `autodiff` (repository `ravi-torch7-autodiff`) with a PyTorch-like interface (tensors with `backward()`, modules, optimizers), and a character-level GPT example in the demos, so that small GPTs can be learned and written in Lua. Gradient rules copied from `autograd`, no dependency on it. Design note: [autodiff-design.md](autodiff-design.md); all design questions settled with the repository owner. All 6 steps are done (the core: Variable, rules, `backward`, gradient check; broadcasting, negative dimensions, `x[k] = v`, `installGlobal`, speed measured; the gradient rules a GPT needs; `ad.functional`, `ad.nn` with layers and `wrap`, `ad.optim`; the `char-gpt` example in the demos; submodule of Suravi with build and test scripts, documentation page [t7autodiff.md](t7autodiff.md)) | medium |

What is open on 30 Dec 2026: phases 8 and 10, both waiting for the test on a GPU. Ideas for further work on
`autodiff`, in a suggested order, are in the section "What could be done next" of
[autodiff-design.md](autodiff-design.md).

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
| 30 Dec 2026 | 3c | The nine THNN layers that are new in v0.4.0, with nine Lua modules, tests and docs (details below). Tested: Debian Lua 5.5 and Ravi (nn 227 tests, also Ravi JIT; image 41; autograd baseline; 28 examples), Windows Lua 5.5 and Ravi (nn 227) | `ravi-torch7-nn` `e27a19a` |
| 30 Dec 2026 | 3 | Level 3 run with `ravi-torch7-nn` `e27a19a`: full Suravi build from scratch and complete test script, 28 synthetic and 15 real data examples, on Debian and Windows, each with Lua 5.5 and with Ravi (examples in JIT auto mode). Results equal the `1.0-Beta9` baseline with nn at 227 tests, 0 failures on all four. One real data example (`cifar-linear`) was reported as failed on Windows with Ravi; it is a fault of the example runner that the baseline has too (see "Known issues of the test tools") | - |
| 30 Dec 2026 | 4 | Behaviour fixes from reading `torch/legacy/nn` and `legacy/optim` against the Lua (details below). Tested: Debian Lua 5.5, Ravi and Ravi JIT (nn 230 tests), optim test scripts give the baseline numbers | `ravi-torch7-nn` `2b867f8`, `ravi-torch7-optim` `93f5f03` |
| 30 Dec 2026 | 5 | New Lua modules from `torch.nn` and `torch.optim` (details below). Tested: Debian Lua 5.5, Ravi and Ravi JIT (nn 239 tests; image 41; autograd baseline; 28 examples; optim `test_lr_scheduler.lua` 9 tests), Windows Lua 5.5 and Ravi (nn 239; optim tests). Suravi's `ravi-torch7-nn` and `ravi-torch7-optim` pointers moved; `run_tests` scripts now run the optim scheduler test | `ravi-torch7-nn` `a83d96e`, `ravi-torch7-optim` `93f5f03`; Suravi: pointers at these |
| 30 Dec 2026 | 7 | `rnn` and `torchx` ported to Ravi and Lua 5.5 and added to Suravi as submodules (details below). Tested: Debian Lua 5.5, Ravi and Ravi JIT (torchx 10 tests, rnn 89 tests three times each, nine rnn examples); Windows Lua 5.5, Ravi and Ravi JIT (torchx 10, rnn 89); then a level 3 run, see the phase 7 details | `ravi-torchx` `8e37433`, `ravi-torch7-rnn` `9dc3e88` (both branch `ravi-distro`), Suravi |
| 30 Dec 2026 | 6 | Fixes taken by hand from PyTorch v0.4.1 and v1.0.0 in TH, THNN, nn and optim, and `torch.erfc` (details below). Tested: Debian and Windows with Lua 5.5, Ravi and Ravi JIT (torch 201 tests, nn 246, rnn 89, optim), then a level 3 run on all four at baseline. Suravi pointers moved | `ravi-torch7` `ec81a9a`, `ravi-torch7-nn` `bc70415`, `ravi-torch7-optim` `1d37446`; Suravi: pointers at these |
| 30 Dec 2026 | 8 | `cutorch` and `cunn`: THC and THCUNN from PyTorch v0.4.0, a generated C binding instead of the ffi, changes for the CUDA 12.4 toolkit (details below). Compiled and linked in Debian for Lua 5.5 and Ravi, no undefined symbols. Not run on a GPU yet | cutorch `4a23322`, `031afae` (take) and `0768061` (put, with ravi-torch7 `a272bf7`), cunn `49d03f7` (branch `ravi-distro`, not Suravi submodules yet) |
| 30 Dec 2026 | 9 | `graph` and `nngraph` ported to Ravi and Lua 5.5 and added to Suravi as submodules (details below). Tested: Debian and Windows, Lua 5.5, Ravi and Ravi JIT (graph 8 tests, nngraph 41 tests). The drawing code has only run against a stand-in for Graphviz | `ravi-torch7-graph` `f2b88b7`, `ravi-torch7-nngraph` `e0f62ce` |
| 30 Dec 2026 | 10 | Comparison only: THC and THCUNN at v0.4.1 and v1.0.0 against v0.4.0. About 14 fixes for `cutorch` and 10 for `cunn` listed with their state (see "CUDA fixes in PyTorch v0.4.1 and v1.0.0"). Nothing applied | this document |
| 30 Dec 2026 | 11 | Design note only for the `autodiff` package; name, own repository and copying from `autograd` decided with the repository owner | [autodiff-design.md](autodiff-design.md) |
| 30 Dec 2026 | 11 | `autodiff` step 1: repository `ravi-torch7-autodiff` branch `ravi-distro` with the build, `NOTICE`, the rules copied from `autograd`, `Variable`, `backward`, `gradcheck`; 21 tests, 226 checks pass on Debian and Windows with Lua 5.5, Ravi and Ravi JIT | [autodiff-design.md](autodiff-design.md), section Progress |
| 30 Dec 2026 | 11 | `autodiff` step 2: broadcasting, negative dimension numbers, recorded `x[k] = v`, in-place error messages, `ad.installGlobal()`; 27 tests, 334 checks pass on Debian and Windows with Lua 5.5, Ravi and Ravi JIT; speed: within 8% of `autograd` direct mode and 13% of `nn` at GPT-like sizes | [autodiff-design.md](autodiff-design.md), section Progress |
| 30 Dec 2026 | 11 | `autodiff` step 3: 24 more gradient rules (`maskedFill`, `erf`, `mm`, `mv`, `dot`, `permute`, `unsqueeze`, `var`, `std`, `norm`, `cumsum`, `tril`, `triu`, `take`, `sort`, `topk` and others), `split` and `chunk`; 35 tests, 439 checks pass on Debian and Windows with Lua 5.5, Ravi and Ravi JIT, among them one head of causal self-attention | [autodiff-design.md](autodiff-design.md), section Progress |
| 30 Dec 2026 | 11 | `autodiff` step 4: `ad.functional` (activations, softmax, losses, linear, embedding, layerNorm, dropout), `ad.nn` (`Module`, `Linear`, `Embedding`, `LayerNorm`, `Dropout`, `Sequential`, `ModuleList`, `wrap` for modules of the `nn` package), `ad.optim` (`SGD`, `Adam`, `AdamW`); 52 tests, 654 checks pass on Debian and Windows with Lua 5.5, Ravi and Ravi JIT | [autodiff-design.md](autodiff-design.md), section Progress |
| 30 Dec 2026 | 11 | `autodiff` step 5: example `char-gpt` in `ravi-torch7-demos` (a small GPT trained on characters, with sampling and saving), entry in `run_torch_examples.lua`; the loss falls from 3.43 to 0.52 in 300 steps, the same on Debian and Windows with Lua 5.5, Ravi and Ravi JIT. Finding: `torch.setnumthreads` does not set the OpenBLAS thread count | [autodiff-design.md](autodiff-design.md), section Progress |
| 30 Dec 2026 | 11 | `autodiff` step 6: submodule `ravi-torch7-autodiff` in Suravi, in all build scripts and `run_tests` scripts; page `t7autodiff.md` with a PyTorch comparison table, index, README table, changelog; `NOTICE` files go into packaged licences. Build and test lines checked against scratch installs on Debian and Windows (52 tests pass); no full Suravi build was run | [autodiff-design.md](autodiff-design.md), section Progress |
| 30 Dec 2026 | - | Seven fixes by the repository owner from the review in [torch7-review.md](torch7-review.md): `put` with shared storage (`ravi-torch7` `a7ab4cf`), `BCEWithLogitsCriterion` precision and `EmbeddingBag` first offset (`ravi-torch7-nn` `282346e`), `autograd.util` comparisons (`ravi-torch7-autograd` `83d1831`), `norm` gradient at zero elements and two `gradcheck` faults (`ravi-torch7-autodiff` `6bf2c9c`). Each has a design note in the `bugs` folder of its repository. Checked: torch 203 tests, nn 248, autodiff 58 pass on Debian and Windows with Lua 5.5, Ravi and Ravi JIT; autograd has only its known failures. Submodule pointers moved | the `bugs` folders |
| 31 Dec 2026 | - | Three more fixes by the repository owner: the `logNormal` test (`ravi-torch7` `c3d31ca`), the `VolumetricFractionalMaxPooling_Ratio` test (`ravi-torch7-nn` `6d70d4f`), and in `char-gpt` clear errors for a text too short for the block size and for a sampling temperature that is not positive and finite, with a test file (`ravi-torch7-demos` `d47ab5b`). Checked on Debian and Windows with Lua 5.5, Ravi and Ravi JIT: torch 203 tests and nn 248 pass; the two reworked tests pass with 40 seeds; the `char-gpt` test passes (2 tests) and the default training run gives the same loss as before (0.5286). Submodule pointers moved | the `bugs` folders |
| 31 Dec 2026 | - | `torch.setnumthreads` also sets the thread count of OpenBLAS (`ravi-torch7` `cdfe761`, note in its `bugs` folder). With 16 threads in the environment the default `char-gpt` step on Debian went from about 1400 ms to 32 ms; on Windows it is 59 ms with the limit of 4 and 94 ms without. `autograd` marked as deprecated with its known issues | `bugs/setnumthreads-openblas.md` in `ravi-torch7` |
| 31 Dec 2026 | - | Release check. Full Suravi build from scratch with the build scripts, the complete `run_tests` script, 29 synthetic and 15 real data examples, on Debian and Windows, Lua 5.5 and Ravi (examples with the JIT in auto mode), with every submodule at the commit Suravi points to. All pass except the known failures: cjson 10 of 105 (14 on Windows), autograd `AutoModuleLoaded`, `test_qr` 4 of 37 on Windows, two Penlight symlink tests on Windows. Test counts: torch 204, nn 248, autodiff 58, rnn 89, image 41, nngraph 28. `char-gpt` now runs as one of the examples (final loss 0.5286 everywhere). `build/package_win64.ps1` run against the fresh installs: both zips are made, with the `NOTICE` of autodiff in `licenses` and the new packages inside. Not run: the macOS and CentOS scripts, the libuv tests (left out of these runs as before) | this row |
| 31 Dec 2026 | - | Release build for `1.0-Beta10` from Suravi `cafd616`: the unchanged batch files, run in a copy of the checkout, installed into empty `c:\Software\lua55` and `c:\Software\ravi` (the Beta9 installs were renamed to `lua55-Beta9` and `ravi-Beta9`). Test script and 29 synthetic examples pass against the installs, with the known failures only. Zips made with `build/package_win64.ps1` in `c:\Software\Suravi-1.0Beta10`. Unpacked elsewhere and run with only that folder and the system folders on the path: torch 204, nn 248, autodiff 58, rnn 89, image 41, torchx 10, graph and nngraph tests pass with Lua 5.5 and Ravi, and `char-gpt` trains to 0.5286. On macOS (x86-64) the repository owner built and ran the tests, without `luv` and without the examples | this row |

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

### Phase 3c details

C library: `TemporalReflectionPadding`, `TemporalReplicationPadding`, `TemporalUpSamplingNearest`,
`TemporalUpSamplingLinear`, `VolumetricAdaptiveAveragePooling`, `VolumetricAdaptiveMaxPooling`,
`VolumetricGridSamplerBilinear`, `Im2Col` and `Col2Im` were copied unchanged. `init.c` and `THNN.h`
are now the v0.4.0 files plus `SpatialDepthWiseConvolution`, which PyTorch dropped and we keep.
`SpatialFullDilatedConvolution.c` is the v0.4.0 file again: its `im2col` helpers come from `Col2Im.c`.
The only differences from v0.4.0 left in `lib/THNN/generic` are `%lld` in error messages, the
kernel size check in the two dilated convolutions and OpenMP off in `FeatureLPPooling`.

Lua modules (all new):

| Module | C functions |
|---|---|
| `nn.TemporalReflectionPadding(padL [, padR])`, `nn.TemporalReplicationPadding(padL [, padR])` | same names |
| `nn.TemporalUpSamplingNearest(scale)`, `nn.TemporalUpSamplingLinear(scale or {owidth=W})` | same names |
| `nn.VolumetricAdaptiveMaxPooling(T, W, H)`, `nn.VolumetricAdaptiveAveragePooling(T, W, H)` | same names |
| `nn.GridSampler([paddingMode])`, input `{input, grid}` | `SpatialGridSamplerBilinear` (4D) and `VolumetricGridSamplerBilinear` (5D) |
| `nn.Unfold(kW, kH [, dW, dH, padW, padH, dilationW, dilationH])` | `Im2Col` |
| `nn.Fold(oW, oH, kW, kH [, ...])` | `Col2Im` |

The four new temporal modules work on the last dimension (`nPlane x width`), as the C code does,
unlike the older temporal modules (`nFrame x frameSize`). The docs say so.

Two faults of the v0.4.0 C code are worked around in Lua, not in C, to keep the C files equal to v0.4.0:

* `Im2Col` and `Col2Im` resize an input without batch dimension in place and do not put it back.
  `nn.Unfold` and `nn.Fold` add a batch dimension of 1 themselves.
* `TemporalUpSamplingNearest_updateGradInput` only accepts a 3D `gradOutput`. The module views a
  2D input as a batch of 1.

New nn tests: `TemporalPadding`, `TemporalUpSampling`, `VolumetricAdaptivePooling`, `GridSampler`, `UnfoldFold`.

### Phase 4 details

All 144 modules of `torch/legacy/nn` and the 11 optimisers of `torch/legacy/optim` at v0.4.0 were read
against the Lua files. Most differences are Python-only plumbing, or bugs in the Python translation
where the Lua is right. What was taken:

| Module | Fix |
|---|---|
| `LeakyReLU` | `nn.LeakyReLU(true)` did not turn on in-place (a `local` shadowed the argument) |
| `View`, `Squeeze`, `Unsqueeze`, `Add`, `DotProduct`, `CosineDistance`, `MV`, `MixtureTable` | `backward` failed on a `gradOutput` that is not contiguous |
| `SpatialFullConvolution`, `VolumetricFullConvolution` | `backward` with a tensor input failed after a call with a table input |
| `VolumetricAveragePooling` | takes `padT, padW, padH`; `ceil()`, `floor()`, `setCountIncludePad()`, `setCountExcludePad()` |
| `PairwiseDistance` | rejects a norm that is not a whole number (its gradient was wrong for it) |
| `LookupTable`, `Normalize`, `NarrowTable` | `type()` without argument returns the type and does not reset state |
| `FlattenTable`, `WeightedEuclidean` | a check of the wrong variable; a buffer that aliased another |
| `optim.cg` | after a failed line search it always stopped: `ls_failed` was the number 0, which is true in Lua. It now retries once with steepest descent, as the original `minimize.m` does |
| `optim.sgd` | error when both `weightDecay` and `weightDecays` are given (the second was ignored) |
| `optim.lbfgs` | no longer writes the global `r` |

Bugs found on the way that Python has too, or that are in Lua-only code:

| Module | Fix |
|---|---|
| `SpatialCrossMapLRN` | an even `size` used fractional indexes. The window is now `size` maps, one more after the map than before it, as in Caffe and the CUDA code. (The Python rounding gives a forward and backward that disagree) |
| `Bilinear`, `Cosine`, `WeightedEuclidean` (1D) | `accGradParameters` ignored `scale` |
| `DepthConcat` | `backward` did not pass `scale` to its modules |
| `Cosine` | 1D `accGradParameters` failed on a new module |
| `CosineEmbeddingCriterion` | `backward` used an undefined variable when `y` is a number |
| `AddConstant` | in place with a tensor constant did not restore a 2D input |
| `Dropout` | with stochastic inference the gradient was not masked in evaluation mode |

Differences seen and deliberately left alone, because changing them would change results for existing Lua code:

* Defaults: `MarginRankingCriterion` margin (1 in Lua, 0 in Python); `Threshold` threshold (1e-6 / 0);
  `SpatialFullConvolution` `padH` (0 / `padW`); `SpatialDilatedConvolution` second dilation (1 / the first).
* `PairwiseDistance` and `L1HingeEmbeddingCriterion` with p = 1: where the inputs are equal Lua picks a
  random sign for the gradient, Python gives 0.
* `BatchNormalization` in training with a batch of one: Lua uses the running statistics (a deliberate guard).
* `optim.lbfgs`: Lua checks the descent direction before the step, Python after it.
* Constructor conveniences Python has (`sizeAverage` as an argument of some criteria, `threshold` of `SoftPlus`):
  the fields can be set after construction.

New nn tests: `NonContiguousGradOutput`, `LegacyFixes`, `VolumetricAveragePooling_padding`.
The optim fixes are tested in `test/test_lr_scheduler.lua` (`Fixes`).

### Phase 5 details

New in `ravi-torch7-nn` (pure Lua, on top of what exists):

| Lua | PyTorch v0.4.0 | Notes |
|---|---|---|
| `nn.SELU([inplace])` | `SELU` | an `ELU` with the two fixed constants |
| `nn.AlphaDropout([p])` | `AlphaDropout` | |
| `nn.GroupNormalization(nGroups, nChannels [, eps, affine])` | `GroupNorm` | any number of dimensions after the channels |
| `nn.InstanceNormalization(nChannels [, eps, affine])` | `InstanceNorm1d/2d/3d` | without running statistics (the PyTorch default) |
| `nn.EmbeddingBag(nIndex, nOutput [, mode])` | `EmbeddingBag` | input `batch x bagSize` or `{indices, offsets}`; offsets count from 1 |
| `nn.BCEWithLogitsCriterion([weights, sizeAverage])` | `BCEWithLogitsLoss` | has `reduce` |
| `nn.PoissonNLLCriterion([logInput, full, sizeAverage, eps])` | `PoissonNLLLoss` | has `reduce` |
| `nn.TripletMarginCriterion([margin, p, eps, swap, sizeAverage])` | `TripletMarginLoss` | input `{anchor, positive, negative}`, no target; has `reduce` |
| `nn.init.*` (file `WeightInit.lua`) | `torch.nn.init` | `uniform`, `normal`, `constant`, `eye`, `dirac`, `xavierUniform`, `xavierNormal`, `kaimingUniform`, `kaimingNormal`, `orthogonal`, `sparse`, `calculateGain`, `calculateFanInAndFanOut` |

New in `ravi-torch7-optim`:

| Lua | PyTorch v0.4.0 |
|---|---|
| `config.amsgrad` of `optim.adam` | `amsgrad` option of `Adam` |
| `optim.lr_scheduler.StepLR`, `MultiStepLR`, `ExponentialLR`, `CosineAnnealingLR`, `LambdaLR`, `ReduceLROnPlateau` | `torch.optim.lr_scheduler` |

A scheduler holds the optimiser's `config` table and sets its `learningRate`.

From the list in section 6, not added, with the reason:

* `Fold` / `Unfold`: done in phase 3c.
* `LayerNorm`: `nn.LayerNormalization` exists (for `batch x size` input).
* `LocalResponseNorm`: `nn.SpatialCrossMapLRN` exists.
* `CosineSimilarity`: `nn.CosineDistance` computes it (despite the name).
* `ConstantPad`: `nn.Padding` pads one dimension with a value; `nn.SpatialZeroPadding` pads with zeros.
* `RNN`, `LSTM`, `GRU`: to come from the `rnn` package (see "Next" below).
* `SparseAdam`: needs sparse tensors, which Torch7 does not have.

New nn tests: `SELU`, `AlphaDropout`, `GroupNormalization`, `InstanceNormalization`, `EmbeddingBag`,
`BCEWithLogitsCriterion`, `PoissonNLLCriterion`, `TripletMarginCriterion`, `WeightInit`.
New optim test file: `test/test_lr_scheduler.lua` (9 tests, uses `torch.Tester`), now run by Suravi's `run_tests` scripts.

### Phase 6 details

PyTorch tags `v0.4.1` (July 2018) and `v1.0.0` (December 2018) were compared with `v0.4.0` by hand:
`aten/src/TH`, `aten/src/THNN`, `torch/legacy` (present up to v0.4.1), `torch/optim`, `torch/nn/init.py`
and the parts of `torch/nn/functional.py` and `torch/nn/modules` that have a Lua counterpart. Most of the
difference is refactoring (C to C++, tensors without dimensions or with empty dimensions, `reduce` flags
turned into an enum, functions moved to ATen); only changes of results or of memory safety were taken.
To repeat the comparison: a shallow clone with the three tags
(`git fetch --depth 1 origin tag v0.4.1 tag v1.0.0`), then `git diff -M -w v0.4.0 v0.4.1 -- aten/src/TH`
and so on. By v1.0.0 `THTensorMath` is split over three files and has to be compared function by function.

**Taken into `ravi-torch7` (TH)**

| What | From | Before |
|---|---|---|
| `normal()` on a contiguous view of 16 or more elements uses the view's storage offset | v1.0.0 | wrote to the start of the storage and left the view untouched |
| `cmax(x, value)` and `cmin(x, value)` keep a nan | v0.4.1 | nan replaced by `value` |
| `norm`, `renorm` with `p = math.huge`; `norm` with `-math.huge` | v0.4.1, v1.0.0 | 1 or nan |
| `dist` with `p` of `math.huge`, `-math.huge` and 0 | v1.0.0 | 1, nan or inf |
| float or double copied to a Byte tensor goes through `int64_t` | v0.4.1 | a negative value is undefined behaviour in C. Also applied to storage copies, which PyTorch did not change |
| `multinomial` rejects infinite and nan probabilities | v0.4.1 | nan in the cumulative distribution |
| `multinomial` without replacement rejects more samples than categories with a probability above zero | v1.0.0 | returned a repeated or zero probability category |
| `arange` rejects bounds that are not finite and sizes that overflow | v1.0.0 | undefined cast, then a resize. Also applied to `range`, which PyTorch did not change |
| `renorm` loop counter is 64 bit; `TH_API` on seven `THLapack` declarations; `conv3Dmv` error text | both | - |
| new `erfc` (`torch.erfc`) | v0.4.1 | - |

**Taken into `ravi-torch7-nn`**

| What | From | Before |
|---|---|---|
| max pooling gives nan for a window with a nan: `SpatialDilatedMaxPooling` (and so `SpatialMaxPooling`), `SpatialAdaptiveMaxPooling`, both volumetric ones | v0.4.1 | nan dropped; a window of only nan gave `-inf` and index -1. Also applied to `TemporalMaxPooling`, which PyTorch did not change |
| `HardShrink` and `HardTanh` pass a nan through | v0.4.1 | 0 and `max_val`. Also applied to the OpenMP branch of `HardTanh`, which PyTorch did not change |
| `Col2Im` (`nn.Fold`) checks that the input has `kH*kW*planes` rows and as many blocks as the output size gives | v0.4.1 | no check; too few blocks read past the end of the input |
| `Im2Col`, `Col2Im` reject a kernel larger than the padded input | v1.0.0 (`div_rtn`) | integer division rounds towards zero, so the size check passed. Done with an explicit check as in phase 3a. Also applied to `TemporalRowConvolution`, which PyTorch did not change |
| linear upsampling (`SpatialUpSamplingBilinear`, `TemporalUpSamplingLinear`, `VolumetricUpSamplingTrilinear`): the same-size shortcut frees the contiguous copy | v0.4.1 | leak |
| linear upsampling computes scale and source position in `accreal` | v0.4.1 | `float`, so double results were only float accurate |
| `MSECriterion` sums in `accreal` | v0.4.1 | float sum: about 1% off for 4 million elements |
| `error_index` initialised in the two max unpooling files | v0.4.1 | compiler warning only |
| `SpatialLPPooling` with `pnorm` other than 2: gradient 0 for a window of zeros | v0.4.1 (`lp_pool2d`) | nan gradient. Done with a `zeroGradAtZero` field on the last `nn.Power`; models saved before keep the old behaviour |

**Taken into `ravi-torch7-optim`**: `lbfgs` returns `x, f_hist, currentFuncEval` also when the starting point
is already optimal (v0.4.1 made its early return consistent in the same way).

**Looked at and not taken**

* `SpatialUpSamplingNearest`, `TemporalUpSamplingNearest`, `VolumetricUpSamplingNearest` rewritten in v0.4.1
  to take an output size (any scale, also downsampling). It is a new interface, drops input without a batch
  dimension, and computes the source index in `float`, which is less exact than our integer division.
  A candidate for a later feature, not a fix.
* `BCECriterion` in v0.4.1 uses `log(x)` with a special case for 0 instead of `log(x + 1e-12)`. The gradient
  was left with the old formula upstream, so loss and gradient would no longer match; not taken.
* The v1.0.0 pooling output size (`pooling_shape.h`) uses integer division and so accepts a kernel larger
  than the input, which our float computation rejects. Ours is kept.
* `linspace` and `logspace` with 0 points, `meanall` of an empty tensor returning nan, `catArray` and
  `indexSelect` changes: all belong to empty tensor support.
* `int` to `int64_t` in `im2col` / `vol2col` and plane counts: only matters above 2^31 elements.
* `gesdd` in place of `gesvd` for SVD (v1.0.0): another algorithm and interface.
* The generator mutex in `randperm`: we have no generator mutex on purpose.
* `multilabel_soft_margin_loss` in v1.0.0 divides the summed loss by the number of classes; with
  `sizeAverage` our result is the same, without it ours stays the plain sum.
* Transposed convolution default initialisation in v1.0.0 uses the output planes as fan in (a side effect
  of moving to `kaiming_uniform_`); ours keeps the input planes.
* `torch/legacy/nn`, `legacy/optim`, `torch/optim` and `torch/nn/init.py` have no other fix that applies:
  the rest is the `reduction` encoding, serialisation of schedulers and Python-only attribute fixes.
* Three upstream mistakes not to copy: `softmin` in v0.4.1 (`-input.softmax(dim)`), `poisson_nll_loss`
  with `reduction='none'` in v1.0.0 (returns the sum), `AlphaDropout` with `p = 1` in v0.4.1.

**Not compared**: the THNN files that v1.0.0 deleted when it moved the layers to ATen native code
(`BatchNormalization`, `LookupTable`, the grid samplers, `PReLU`, `TemporalMaxPooling`, the older
convolutions and others). Fixes hidden in those rewrites were not looked for.

**Small features seen in v0.4.1 / v1.0.0 that would be easy to add later** (none done):
`pos_weight` for `BCEWithLogitsCriterion`, `CELU`, `FeatureAlphaDropout`, `EmbeddingBag` mode `max`,
batch normalisation with a cumulative average, `batchmean` for `DistKLDivCriterion`, `init.ones` / `init.zeros`,
adaptive pooling that keeps one input size, nearest upsampling to any size (C work), grid sampling with
`nearest` mode and reflection padding (C work), per-dimension `all` / `any` for `ByteTensor`.

**New tests**: torch `erfc`, `cmaxcminValueNaN`, `normInfinity`, `copyNegativeToByte`, `multinomialInfinity`,
`normalOnView`, `distSpecialNorms`, `multinomialNotEnoughCategories`, `rangeNotFinite` (192 to 201 tests);
nn `MaxPoolingNaN`, `HardShrinkHardTanhNaN`, `FoldShapeCheck`, `MSECriterionFloatPrecision`,
`UpSamplingLinearPrecision`, `KernelLargerThanInput`, `SpatialLPPoolingZeroWindow` (239 to 246 tests).
The `normal`, `cmax`, `norm`, `dist`, `multinomial`, `MSECriterion`, max pooling and `SpatialLPPooling`
faults were first reproduced on the unchanged `1.0-Beta9` install.

**Results.** Before the push: Debian and Windows, each with Lua 5.5, Ravi and Ravi with the JIT on for
every function: torch 201 tests and nn 246 tests, 0 failures; rnn 89; optim `test_lbfgs`, `test_lbfgs_w_ls`
and `test_cg` give the same numbers as before. Then a level 3 run (full Suravi build from scratch, the
complete test script, 28 synthetic and 15 real data examples) with the three new commits:

| | Debian Lua 5.5 | Debian Ravi | Windows Lua 5.5 | Windows Ravi |
|---|---|---|---|---|
| build, tests, examples return codes | 0 | 0 | 0 | 0 |
| `torch` (201) | pass | pass | flaky `logNormal` failed | pass |
| `nn` (246), `rnn` (89), `torchx` (10), `image` (41), `test_lr_scheduler` (9) | pass | pass | pass | pass |
| `autograd` (71) | 1 known error | 1 known error | 1 known error, flaky `Optimized_LessThan` failed | the same |
| `test_qr` (37) | pass | pass | 4 known failures | 4 known failures |
| cjson (105) | 10 known | 10 known | 14 known | 14 known |
| Penlight | pass | pass | 2 known (`test-app`, `test-dir`) | 2 known |
| synthetic examples | 28/28 | 28/28 | 28/28 | 28/28 |
| real data examples | 15/15 | 15/15 | 15/15 | 15/15 |

`Optimized_LessThan` failing on both Windows runs was checked: 24 more full autograd runs on Windows with
Lua 5.5 had a failure 3 times with the new build and once with the unchanged `1.0-Beta9` install, so it is
the flaky test of the list below and the baseline has it too.

### Phase 7 details

Recurrent layers were the main thing still missing. PyTorch builds them on its autograd, so they cannot be
ported like the other layers. Instead the Torch `rnn` package was added, with `torchx`, which it needs.

Repositories (work is done in the parallel checkouts, branch `ravi-distro` in both; `master` is the
unchanged upstream):

* `C:\github\ravi-torchx`: fork of `nicholas-leonard/torchx`. All Lua. Needs `torch`, `paths`, `sys`.
* `C:\github\ravi-torch7-rnn`: fork of `torch/rnn` (the later version, with the C library `librnn` for
  `StepLSTM`, `StepGRU` and `VariableLength`). Needs `torch`, `nn`, `torchx`, `moses`.

**torchx: what was changed**

* `CMakeLists.txt`: CMake 3.12, includes `TorchConfig.cmake` from the install prefix like `optim`.
* `init.lua`: `ffi = require 'ffi'` stopped the package loading. The library is now optional (it is still
  set as the global `ffi` when it exists).
* `indexdir.lua`: `paths.indexdir` used `ffi.copy` / `ffi.string` and ran the `find`, `wc` and `cut`
  commands. Rewritten in plain Lua with `paths.files` and `paths.dirp`; the paths are copied into the
  `CharTensor` through a `CharStorage`. Same result object (`tensor`, `cachefile`, `filename(i)`, `size()`).
  Differences: works on Windows; files come directory by directory in sorted order; the cache file goes
  to the folder of `os.tmpname()`, or `TEMP` / `TMP` when that gives no folder. Extensions and the ignore
  pattern are matched without regard to case, as `find -iname` did.
* `md5.lua`: with neither `bit` nor `bit32` it fell back to bit operations done with tables and
  `math.mod`, which does not exist. It now uses the integer bit operators (compiled from a string so the
  file still loads in Lua 5.1) and masks results to 32 bits.
* `concat.lua`: `unpack or table.unpack`. `AliasMultinomial:draw` set the globals `J` and `q`; now locals.
* `test/test.lua`: new tests `md5` (the RFC 1321 values), `indexdir`, `Queue`; `torch.TestSuite`; the
  `AliasMultinomial` tolerance is 0.003 (the old 0.001 is only two standard deviations of the frequencies
  it compares). `MultiCudaTensor` skips itself without `cutorch`. 10 tests.
* Not changed: `MultiCudaTensor.lua` (CUDA only), `dkjson.lua`.

**rnn: what was changed**

* `CMakeLists.txt`: CMake 3.12; the CUDA part is removed (CPU only); the GCC-only flags
  (`-pedantic -Werror -Wextra`) are replaced by `-std=c99 -D_GNU_SOURCE -Wall` when the compiler is not
  MSVC; OpenMP as in `image`; links `luaT`, `TH` and `LUALIB`.
* `src/generic/c/VariableLength.c`: two variable length arrays, which the Microsoft compiler does not
  have, are now Lua userdata (so nothing leaks when an error is raised).
* `init.lua`: `librnn` was loaded inside two `pcall`s, which hid a failed load until a module was used.
  It is now a plain `require 'librnn'`.
* `Module.lua`: `sharedClone` identified shared storages by `storage():data()`, a LuaJIT `ffi` pointer.
  It now uses `torch.pointer(storage)`, which is the same for all tensors that share a storage. This was
  the cause of 29 of the first 38 test errors. `math.pow` is replaced by `^`.
* `VRClassReward.lua`, `BinaryClassReward.lua`: the baseline is `batchSize x 1` and the reward
  `batchSize`; `MSECriterion` requires equal shapes since phase 3a, so the reward is viewed as the
  baseline. The two tests that call `MSECriterion` themselves were changed in the same way.
* `test/test.lua`: `SpatialGlimpse` and `SpatialGlimpseRect` each declared about 140 local variables.
  Ravi allows fewer registers in a function than Lua and refused to load the file ("function or
  expression needs too many registers"). Repeated `local x = ...` declarations of the same name in these
  two tests are now assignments. `get_rougeS` needs `string.split`, which comes from `xlua`.
* Tests: 89. Parts that need `nnx`, `nngraph` or `cunn` skip themselves (`nngraph` was added later, in phase 9) (`SpatialGlimpse` needs `nnx`,
  so those two tests do nothing here).
* Examples (`examples/`): the nine "simple training scripts" run unchanged on Lua 5.5, Ravi and Ravi JIT
  (five of them loop until stopped). The five "advanced" ones need the `dataload` package, which is not
  in Suravi, and were not tried.

**Suravi: what was added**

* Submodules `ravi-torchx` and `ravi-torch7-rnn` (`.gitmodules`, `branch = ravi-distro`).
* Build: both names added after `ravi-torch7-image` in `build/linux_build.sh`, `centos_build.sh` and
  `osx_build.sh`; a block for each after the image block in `build/buildmsvc_lua55.bat`,
  `buildmsvc_ravi_nojit_release.bat` and `buildmsvc_ravi_debug.bat`. `build/package_win64.ps1` needs no change: it copies
  the `LICENSE*` files of every `ravi*` folder, which both have.
* Tests: `run_tests.sh`, `run_tests.bat`, `run_tests_lua55.bat` run
  `require 'torchx' torchx.test()` and `require 'rnn' rnn.test()` after the image test.
* Docs: `Documentation/t7rnnrecurrent.md`, `t7rnnsequencer.md`, `t7rnncriterion.md`,
  `t7rnnmiscellaneous.md`, `t7rnnreinforce.md` are copies of `ravi-torch7-rnn/doc/*.md` with the links
  between them renamed, example links pointing at the repository, and the four images copied to
  `Documentation/image/rnn_*.png`. `t7torchx.md` is the torchx README. Both are in the index
  `Documentation/README.md` and in the table of the main `README.md`.
* The code blocks in the rnn and torchx documents were not checked: most are signatures, console
  transcripts or fragments that do not run alone. What these documents say about CUDA, `dataload`, `nnx`
  and `nngraph` does not apply here; the index says so.

**Level 3 run with the two packages** (full Suravi build from scratch and the complete test script):

| | Debian Lua 5.5 | Debian Ravi | Windows Lua 5.5 | Windows Ravi |
| --- | --- | --- | --- | --- |
| build, test script | rc 0, rc 0 | rc 0, rc 0 | rc 0, rc 0 | rc 0, rc 0 |
| `torchx` (10 tests) | pass | pass | pass | pass |
| `rnn` (89 tests) | pass | pass | pass | pass |
| `torch` (192), `nn` (239), `image` (41), optim `test_lr_scheduler` (9) | pass | pass | pass | pass |
| `autograd` (71) | 1 known error, and the flaky `Optimized_LessThan` failed | 1 known error | 1 known error | 1 known error |
| `test_qr` (37) | pass | pass | 4 known failures | 4 known failures |
| cjson | 10/105 known | 10/105 known | 14/105 known | 14/105 known |
| Penlight | pass | pass | 2 known (`test-app`, `test-dir`) | 2 known |
| synthetic examples | 28/28 | 28/28 (JIT auto) | 28/28 | 28/28 (JIT auto) |
| real data examples | 15/15 | 15/15 (JIT auto) | 15/15 | 15/15 (JIT auto) |

Everything that was at baseline before is still at baseline. The `luv` tests are left out of these runs,
as in the earlier level 3 runs.

How to repeat the package tests:

```
lua -e "require 'torchx' torchx.test()"
lua -e "require 'rnn' rnn.test()"
ravi -e "ravi.auto(true,1) require 'rnn' rnn.test()"
```

### Phase 8 details: cutorch and cunn (in progress)

The CUDA backend, `cutorch` (tensors on the GPU) and `cunn` (the `nn` layers on the GPU), was left out of
Suravi so far. The two repositories are `ravi-torch7-cutorch` and `ravi-torch7-cunn`; their `master` is
upstream Torch7 of September 2017, the port is on branch `ravi-distro`.

**State (30 Dec 2026): both compile and link, for Lua 5.5 and for Ravi, in Debian 13 with the CUDA 12.4
toolkit. Nothing has run on a GPU yet**, so the port counts as untested. They are not Suravi submodules and
the Suravi build scripts do not build them; that waits for the GPU test.

**Approach.** The GPU libraries share headers and function signatures with the CPU ones, so they are taken
from the same source as phase 1 to 5: `aten/src/THC` and `aten/src/THCUNN` of PyTorch v0.4.0. The 2017
libraries would not match our `TH` and `THNN`.

**Checks that need no GPU**

| Check | Result |
|---|---|
| `THNN.h` (ours) against the v0.4.0 `THCUNN.h` | every shared function has the same number of arguments, and no tensor argument is optional on the CPU only. CPU only: `HardShrink`, `Linear`, the two convolution maps, `TemporalSubSampling`, `VolumetricConvolutionMM`, legacy `SparseLinear` functions. GPU only: `LookupTableBag`, `SpatialCrossMapLRN`, PyTorch's `SpatialDepthwiseConvolution` |
| 2017 `THCUNN.h` against the v0.4.0 one | nothing that Torch7 had on the GPU is missing; the argument changes are the `reduce` and `dim` ones of phase 5 |
| 1-based indexes (`TH_INDEX_BASE`, which THC takes from our TH) | counted per file in 2017 and v0.4.0: kept everywhere; the two files with fewer uses were restructured, not changed in meaning |
| Undefined symbols (`ldd -r`) in `libTHC`, `libcutorch`, `libTHCUNN`, `libcunn` | none; `libTHCUNN` exports 555 functions, 185 for each of 3 tensor types, as the binding expects |
| `require 'cutorch'` on a machine without an NVIDIA card | stops with "cuda runtime error (100) : no CUDA-capable device is detected", as it should |
| All Lua files | load in Lua 5.5 and Ravi |

**cutorch: what was done**

* `lib/THC` replaced by the v0.4.0 files.
* Heap tracking (`THCHeapUpdate` and its calls in `generic/THCStorage.c` and `.cu`) put back; PyTorch
  removed it, and without it Lua's garbage collector does not know how much GPU memory dead tensors hold.
* `expand`, `newExpand` and `expandNd` are not in the v0.4.0 THC and were not restored: the Lua binding
  does not call them (expanding is done in Lua).
* New `CMakeLists.txt` and `lib/THC/CMakeLists.txt`: CMake 3.18 with the CUDA language and
  `FindCUDAToolkit`; C++14; the per-type source files are generated in the build folder; MAGMA optional.
  `CMAKE_DEPENDS_USE_COMPILER` is off (it must be set before `PROJECT`): nvcc writes wrong paths into its
  dependency files for includes given by a macro (`#include THC_GENERIC_FILE`), and make then recompiled
  every `.cu` file on every run.
* Changes for the current toolkit (the v0.4.0 code was written for CUDA 8 and 9):
  * `THCTensorMathReduce.cuh`: `thrust::make_pair<K, Index>(a, b)` is `thrust::pair<K, Index>(a, b)`.
  * `THCTensorMode.cu`: include `thrust/iterator/constant_iterator.h`.
  * `THCAtomics.cuh`: our `atomicAdd` for half is used only where the toolkit has none (before CUDA 10, or
    for an architecture below 7.0).
  * `init.c`: `cudaPointerAttributes.isManaged` is gone; `type == cudaMemoryTypeManaged` from CUDA 10.
* `TensorMath.lua`:
  * the cwrap of ravi-torch7 has no `short` type: aliased to `int16_t`;
  * new: `log10`, `log2`, `expm1`, `erf`, `erfinv`, `lgamma`, `digamma`, `polygamma`, and `random`
    (`random()`, `random(b)` for 1..b, `random(a, b)` for a..b, as on the CPU), and `take`, which checks
    the index range first so that a bad index is a Lua error and not a failed assert on the device;
  * `put`, exposed at the same time on the CPU (`ravi-torch7`), with the same index check;
  * not wrapped: `geqrf` and `trtrs` (need MAGMA).
* `test/test.lua`: `unpack` and `math.pow` for Lua 5.3 and later.
* The C binding needs no Lua 5.1 changes (luaT covers them). `FFI.lua` does nothing without LuaJIT, so
  `cutorch.createCudaUVATensor`, `toFloatUVATensor` and `toCudaUVATensor`, which need `torch.data`, do not work.

**cunn: what was done**

* `lib/THCUNN` replaced by the v0.4.0 files.
* The Torch7 depthwise convolution, which `nn.SpatialDepthWiseConvolution` uses, is kept as
  `SpatialDepthWiseConvolutionTorch7.cu` (and `generic/`), with its declarations at the end of
  `generic/THCUNN.h`. PyTorch has a different `SpatialDepthwiseConvolution.cu`; the two names differ only
  in the case of one letter, which Windows cannot hold in one folder. Its two `im2col` calls were given the
  output height and width that the v0.4.0 `im2col` wants.
* `THCUNN.lua` used the LuaJIT ffi. Now `lib/THCUNN/THCUNNwrap.lua` reads `generic/THCUNN.h` at build
  time and writes a C module (`libcunn`) with one function per THCUNN function and tensor type
  (`CudaTensor`, `CudaDoubleTensor`, `CudaHalfTensor`); they go into the `THNN` field of the tensor
  metatables, where nn modules look them up. A tensor argument accepts `nil` only where the header
  says `[OPTIONAL]` (the ffi binding accepted `nil` anywhere).
* Changes for the current toolkit:
  * `SparseLinear`: `cusparseScsrmm` and `cusparseDcsrmm` were removed in CUDA 11. From CUDA 11 a helper
    `THNN_csrmm` does the same product with the generic interface (`cusparseCreateCsr`,
    `cusparseCreateDnMat`, `cusparseSpMM`). **This is new code, not a port: test it first on the GPU.**
  * `LookupTable.cu`: include `thrust/iterator/constant_iterator.h`.
* `test.lua`: two unused ffi lines removed. The `threads` package is not in Suravi, so
  `DataParallelTable:threads()` is not available; without it the GPUs are used one after the other.
* New `CMakeLists.txt` files as for cutorch.

**Known gaps to settle on the GPU**

* `take` and `put` (new in v0.4.0): `indexToOffset` in `THCTensorIndex.cu` subtracted `TH_INDEX_BASE`
  from the offset after the strides were applied, which is right only for a contiguous tensor, and its
  assert rejected the last element when indexes are 1-based; PyTorch never ran this with base 1. Fixed
  (the base is taken off the index first, also in `WrapIndexOp` for `put` with accumulate), and
  `test.take` and `test.put` in the cutorch tests cover them. **This is our own change: check these two first on the GPU.**
* Half precision tensors (`CudaHalfTensor`) are compiled in and are part of both test suites.
* MAGMA was not installed, so the linear algebra functions (`gesv`, `gels`, `symeig`, `svd`, `potrf`, `qr`
  and so on) raise "No CUDA implementation of ... Install MAGMA and rebuild cutorch".
* The compile used the default architecture of the toolkit (`sm_52`). A current GPU runs that code.

**How to build**

Needs a Suravi install (`sh build/linux_build.sh <install> lua`, or `ravi`) and the CUDA toolkit. In Debian 13:
add `contrib non-free non-free-firmware` to the components in `/etc/apt/sources.list.d/debian.sources`
(`0000debian.sources` in WSL),
`apt update`, `apt install nvidia-cuda-toolkit` (this gave CUDA 12.4 with g++ 13 as its host compiler).
In WSL the package `nvidia-kernel-dkms` fails to configure, because there are no kernel headers for the
WSL kernel; compiling does not need it.

```
. <install>/bin/lua-env.sh          # ravi-env.sh for Ravi
for r in ravi-torch7-cutorch ravi-torch7-cunn; do
  git clone -b ravi-distro https://github.com/dibyendumajumdar/$r.git
  (cd $r && mkdir build && cd build && cmake -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$RAVI_HOME" .. && make -j8 install) || break
done
```

THC takes about 6 minutes and THCUNN about 3 with 8 jobs; `libTHC.so` is 220 MB and `libTHCUNN.so` 95 MB.

**How to test on a GPU**

A rented VM is enough, for example Azure `Standard_NC4as_T4_v3` (one T4, quota "Standard NCASv3_T4 Family
vCPUs" = 4 in the region), with Ubuntu 24.04 and a 64 GB disk. Choose security type "Standard" when
creating it: with Secure Boot (Trusted Launch) a driver module that is built on the machine does not load.

`build/gpu_test.sh` does the whole job; the comment at its top lists the settings.

```
git clone --recursive https://github.com/dibyendumajumdar/Suravi.git
cd Suravi
bash build/gpu_test.sh setup     # packages, NVIDIA driver, CUDA toolkit (uses sudo); then sudo reboot
nvidia-smi                       # after the reboot: must show the card
LANGS=lua bash build/gpu_test.sh all     # build Suravi, cutorch and cunn for Lua 5.5, run both test suites
bash build/gpu_test.sh all               # the same for Lua 5.5 and Ravi
```

* Everything goes into `~/gpu-test`. The file to keep is `~/gpu-test/gpu-test-logs.tar.gz`: build logs,
  versions, and the test logs.
* The tests are `cutorch.test()` and `nn.testcuda()`, which compare each function and layer with the CPU
  result. If a run dies before its end (a failed assert on the device ends the process), the script runs
  every test again in its own process and lists the ones that fail or crash.
* `TESTS="SparseLinear_forward SparseLinear_backward" SUITES=cunn bash build/gpu_test.sh test` runs chosen tests.
* The setup step was written without a machine to try it on; the build and test steps were tried in
  Debian without a GPU. If the toolkit refuses the default compiler, pass another one:
  `CMAKE_EXTRA=-DCMAKE_CUDA_HOST_COMPILER=g++-12`.
* Stop the VM from the Azure portal ("Stopped (deallocated)") when not using it.

After the tests pass: run the CUDA examples of `ravi-torch7-demos`, add both
repositories to Suravi as submodules that are built only on request, and document them.

### CUDA fixes in PyTorch v0.4.1 and v1.0.0: the comparison (nothing applied yet)

Phase 6 took fixes from v0.4.1 and v1.0.0 for the CPU code only. On 30 Dec 2026 the same comparison was
made for `aten/src/THC` and `aten/src/THCUNN` (about 53,000 diff lines, almost all refactoring: C to C++,
tensors with no or empty dimensions, the `reduction` enum, moves to ATen). The four diffs were each read
by a separate reviewer; for every item in the tables below marked "checked", the changed lines were then
looked up by hand in both PyTorch tags and the old line was found in our `cutorch` / `cunn`. Nothing
was compiled or run, and none of it is applied: the plan is to apply it after the first GPU test of the
v0.4.0 code has passed, so that a failure can be attributed.

To repeat: `git diff -M -w v0.4.0 v0.4.1 -- aten/src/THC` and so on in a clone that has the three tags.
Layers that v1.0.0 deleted from THCUNN were compared with `aten/src/ATen/native/cuda`.

**cutorch (THC): to take**

| What | From | Now in our code | Size | State |
|---|---|---|---|---|
| `rshift` on float and double tensors multiplies by 2^n instead of dividing (`generic/THCTensorMathPairwise.cu`) | v0.4.1 | wrong result for every input | 1 line | checked |
| `cmax(x, value)` and `cmin(x, value)` keep a nan (`TensorMaxValueOp`, `TensorMinValueOp`) | v0.4.1 | nan replaced by `value`; the CPU was fixed in phase 6 | 4 lines | checked |
| `min`, `max` (all and along a dimension, with indexes) return nan when there is one (`ReduceMin`, `ReduceMax`, `MinValuePair`, `MaxValuePair`) | v0.4.1 | result depends on where the nan is | 4 lines, plus `THCNumerics<T>::isnan` and `isinf`, which v0.4.0 does not have | checked |
| `norm` with `p = math.huge` (v0.4.1) and `-math.huge` (v1.0.0); `renorm` with `p = math.huge` (v0.4.1) | both | 1 or nan; the CPU was fixed in phase 6 | one branch per function; upstream wrote it against a refactored reduce, so it has to be rewritten for ours | checked |
| `dist` with `p` of `math.huge`, `-math.huge` and 0 | v1.0.0 | inf, nan or 1; the CPU was fixed in phase 6 | about 20 lines | checked |
| `multinomial` with one sample could return a category of probability 0 (uniform sample of exactly 0, or on a bucket boundary) | v1.0.0 | as described | about 6 lines in `sampleMultinomialOnce` | checked |
| `multinomial`: device asserts for inf and nan probabilities | v0.4.1 | silent | 2 lines | checked |
| `arange` rejects bounds that are not finite and sizes that overflow | v1.0.0 | undefined cast, then a resize | 5 lines; apply to `range` too, as on the CPU (upstream did not) | checked |
| `min` / `max` start from -inf / +inf, not from the largest finite number | v1.0.0 | a tensor of only `-inf` has max `-FLT_MAX` | small | checked |
| float or double copied to a Byte tensor goes through `int64_t` (`CopyOp`) | v1.0.0 | negative value is undefined; the CPU was fixed in phase 6 | 1 line | checked |
| `THCNumerics<double>::abs` uses `fabs` in place of `::abs` | v1.0.0 | can pick the integer `abs` on the host | 1 line | checked |
| `btrifact` with result tensor and 1 x 1 matrices transposes the wrong dimensions | v1.0.0 | wrong shape, one matrix factorised; needs MAGMA | delete 3 lines | lines checked, reasoning is the reviewer's |
| sort comparator of `overlappingIndices` returns only 0 or 1 (used by gather, scatter) | v0.4.1 | invalid for `qsort`; probably harmless in practice | one function | checked |
| new `erfc` | v0.4.1 | CPU has `torch.erfc` since phase 6, GPU not | small | reported |

**cutorch: lower value or doubtful**

* `mean` along a dimension of an integer tensor overflows before the division (v0.4.1). The fix is part of
  the reduce refactoring; a port needs its own path for integer types. Reported, not checked.
* `THC_reduceAll` used a scratch buffer shared per device and stream; v0.4.1 allocates. Only matters
  with several host threads on one state.
* `diag` with `k` outside the matrix (empty result) and `topk` on non-contiguous input: belong to the
  refactoring, not needed on v0.4.0.
* MAGMA: `gesdd` in place of `gesvd`, zero-filled outputs when vectors are not asked for (v1.0.0).
* Two new mistakes in v0.4.1 not to copy: `ScalarInv<half>` tests `__CUDA_ARCH_` (misspelt), and the
  new `collapseDims` resets the stride of an excluded dimension.

**cutorch: CPU fixed in phase 6, GPU has no upstream fix** (to do ourselves if the two are to agree):
`multinomial` without replacement asking for more samples than categories with probability above
zero; `range` with bounds that are not finite. `normal()` on a view needs nothing (THC copies through a
contiguous tensor).

**cunn (THCUNN): to take**

| What | From | Now in our code | Size | State |
|---|---|---|---|---|
| max pooling gives nan for a window with a nan: `SpatialDilatedMaxPooling`, `SpatialAdaptiveMaxPooling`, `VolumetricAdaptiveMaxPooling`, `VolumetricDilatedMaxPooling` | v0.4.1 | nan dropped; a window of only nan gives `-FLT_MAX` and index -1, and the backward of `SpatialAdaptiveMaxPooling` then writes at offset -1 | 1 line each, needs `isnan` from above | checked |
| the same in the second kernel of `VolumetricDilatedMaxPooling` (the template for kernel widths 1 to 7), which **upstream missed** and still has `if (max < val)` at v1.0.0 | ours | as above | 1 line | checked |
| the same in `TemporalMaxPooling` and the two fractional max poolings, which upstream did not touch; our CPU `TemporalMaxPooling` has the nan test | ours | nan dropped | 1 line each | reported |
| `HardTanh` passes a nan through | v0.4.1 | gives `max_val`; the CPU was fixed in phase 6 | 3 lines | checked |
| `Col2Im` (`nn.Fold`) checks the rows and the number of blocks of the input against the output size | v0.4.1 | no check: too few blocks is a read past the end of the input on the GPU | about 15 lines | checked |
| a kernel larger than the padded input is rejected: `Im2Col`, `Col2Im`, `SpatialDilatedConvolution`, `VolumetricDilatedConvolution` | v1.0.0 (`div_rtn`) | accepted when the stride is above 1; the result is computed with extra zero padding | 1 line per dimension; do it with an explicit check as on the CPU (phase 3a, phase 6) | checked |
| leaks: `VolumetricMaxUnpooling_updateOutput` (one reference per call), `MultiLabelMarginCriterion_updateOutput` (`istarget`), `MultiMarginCriterion_updateGradInput` (`gradOutput`) | v0.4.1 | leak on every call | 1 to 6 lines each | checked |
| `SpatialDepthwiseConvolution` accepts non-contiguous input, weight and gradOutput | v0.4.1, v1.0.0 | assertion failure | about 10 lines | checked |
| `__launch_bounds__` on the two kernels of `VolumetricConvolution.cu` (and on `im2col.h`, v0.4.1) | v1.0.0 | a block of 1024 threads may fail to launch with some compilers | 2 lines | checked |
| linear upsampling backward (`SpatialUpSamplingBilinear`, `TemporalUpSamplingLinear`, `VolumetricUpSamplingTrilinear`) wrote into a copy when `gradInput` is not contiguous | v0.4.1 | result lost in that case; our modules do not produce it | delete 2 lines per function | reported |

**cunn: needs a decision or a look on the GPU**

* `Threshold` (and so `ReLU`) with a nan input: v1.0.0 passes the nan through (`x <= threshold ? value : x`);
  before, the nan became `value` with gradient 0. Our CPU code still has the old behaviour too, because
  phase 6 did not compare the layers that v1.0.0 moved to ATen. If taken, take it on both sides.
* `PReLU` gradient of the weight: `input * gradOutput * (input <= 0)` gives nan for an infinite value at a
  positive input; v1.0.0 uses a conditional. Only for values that are not finite.
* `LookupTable` `accGradParameters` kernel was rewritten in v0.4.1 (ballot and leader election in place of
  shuffle and warp divergence; sums in the accumulate type). It is not clear from the code whether this
  fixed wrong results. The old kernel relies on the threads of a warp running in step, which newer GPUs
  do not promise. **Look at the `LookupTable` tests first on the GPU**; if they fail, take the new kernel.

**cunn: looked at and not to take**

* `BCECriterion` `log(x)` with a special case for 0 (v0.4.1): not taken on the CPU either, the gradient
  kept the old formula.
* Pooling output size from `pooling_shape.h` (v1.0.0): accepts a kernel larger than the input; ours rejects.
* Nearest upsampling rewritten for an output size (v0.4.1): a new interface, as on the CPU.
* `int` to `int64_t` in `im2col` and the volumetric kernels: only matters from 2^31 column elements.
* `SoftMax` and `LogSoftMax` left THCUNN in v0.4.1 (moved); the deleted code was not reviewed.
* `BatchNormalization`, the grid samplers and the fused RNN kernels moved to ATen in v1.0.0: compared,
  no fix found (differences in rounding, half tensors and interface only).

**cunn: CPU fixed in phase 6, GPU has no upstream fix**: `MSECriterion` sums a float loss in float on the
GPU (`accreal` is float for `CudaTensor`), and linear upsampling computes positions in float for float
tensors. Both are a matter of precision, not of wrong results.

**Limits of the comparison**: read from diffs, without commit history, so "fix" is judged from the code.
Not read: the deleted `SoftMax` files, part of the new nearest upsampling and grid sampler code, the
host code of the RNN kernels, and most half tensor changes. Items marked "reported" were not looked up
by hand.

### Phase 9 details: graph and nngraph

Asked for by the repository owner on 30 Dec 2026, to make networks that are not a plain chain
(for example the blocks of a transformer) easy to write. Both are submodules on branch `ravi-distro`,
built after `ravi-torch7-image` and before `ravi-torchx`.

**graph** (`ravi-torch7-graph`, upstream `torch/graph` at `37dac07`)

* `Node.lua`, `Edge.lua` and the `Graph` class in `init.lua` needed no change for Lua 5.5 or Ravi.
* `graphviz.lua` was rewritten. Upstream loaded `libgvc` and `libcgraph` through the LuaJIT `ffi`. Now the
  graph is written to a temporary file and the `dot` program is run: `dot -K<algorithm> -T<type> -o out in`.
  `graph.graphvizLayout` asks for the `plain` type and reads the `graph` line (width, height) and the
  `node n<id> x y` lines; `Graph:todot()` names the nodes `n1`, `n2`, ... so the id comes from the name.
  `graph.graphvizFile` takes the type from the file extension.
* New: `graph.graphvizInstalled()` (runs `dot -V` once) and `graph.test()`.
* `graph.dot` without a file name needs `qtsvg`; without it the call is an error that says to give a name.
* On Windows `os.tmpname()` can return a name in the root of the drive; such a name is put under `%TEMP%`.
* Tests: `test/test_graph.lua` (5 tests) and `test/test_graphviz.lua` (3 tests; one new, `files`) are
  installed with the package. The layout test is skipped without Graphviz.

**nngraph** (`ravi-torch7-nngraph`, upstream `torch/nngraph` at `3ed3b9b`)

* The Lua modules needed no change for Lua 5.5 or Ravi. The only `ffi` use was in `nngraph.display`,
  to choose the viewer command; it now looks at `package.config` and `uname`.
* Debug mode (`nngraph.setDebug(true)`) writes the `.dot` file and runs `dot` only if Graphviz is
  installed; otherwise it says that only the `.dot` file was written.
* The tests used the `totem` package, which is not in Suravi. They now use `torch.Tester`; the three
  `totem.nn` checks are in the new `test/testchecks.lua`:
  `checkGradients` (numerical against `backward`, for the input and the parameters, with nested tables),
  `checkSerializable` and `checkTypeCastable`. Checked that `checkGradients` fails for a module whose
  gradient is wrong by 1%.
* New: `nngraph.test()` runs the seven test files (41 tests). `test/test_old.lua` and `test/speed.lua`
  are old scripts and are not installed.
* The examples of the README were run on Lua 5.5 and Ravi with the drawing call replaced by a stub.

**Not tested: real Graphviz.** Graphviz is not installed on the development machine (Debian or
Windows), so `graph.dot`, `graph.graphvizFile` and `graph.graphvizLayout` have only run against a
stand-in script that imitates `dot`. To test them, install Graphviz (`sudo apt install graphviz` in
Debian) and run `lua -e "require 'graph' graph.test()"`: the `layout` and `files` tests then use it.

How to repeat the package tests:

```
lua -e "require 'graph' graph.test()"
lua -e "require 'nngraph' nngraph.test()"
ravi -e "ravi.auto(true,1) require 'nngraph' nngraph.test()"
```

## Known issues of the test tools

`run_torch_examples.lua` on Windows with Ravi now and then reports an example as
"expected result not found" although the example ran correctly. Seen with `cifar-linear` and the real
datasets: 5 of 30 runs with the new build and 7 of 40 with the `1.0-Beta9` install, so it is not caused
by this work. Run directly (`ravi ../suravi/run.lua --jit=auto train-on-cifar.lua ...`) the example passed
30 of 30 times, with the JIT in auto mode and with it off. In a failed run the runner has only about the
first 1.6 KB of the example's output, although the example takes its usual time: one hypothesis is that the
runner (or Ravi's `io.popen` / `read('a')` on Windows) reads the pipe incompletely. Agreed with
the repository owner to look at it later. Until then, rerun an example that fails this way.

A follow-up with Windows Ravi in auto mode and a real CIFAR subset passed 20/20 times with
OMP_NUM_THREADS and OPENBLAS_NUM_THREADS set to 1 and 15/15 with inherited settings.
A temporary copy of the runner measured about 592–598 KB after newline conversion, with
zero bytes left on a second read before closing. The usual failure report prints only
`output:sub(-1500)`. Its length alone cannot establish truncation. The cause remains open.

## Known flaky tests

`nn.test` `LookupTable` fails now and then with "unexpected norm after renorm". The test picks the
norm type with `math.random()`; when that is below about 0.002 the p-norm overflows to `inf` and the
check fails. It happens in roughly 1 run in 500, on any platform and on the `1.0-Beta9` baseline too
(reproduced on Debian with Lua 5.5, 29 Dec 2026). It is a fault of the test, not of the library.
Fixed in `ravi-torch7-nn` `4c5e680` (phase 3a): the random norm type is now between 0.1 and 1.
After the fix the test passed 900 times in a row on Debian.

`torch.test` `logNormal` fails now and then with "mean is wrong": it compares the mean of 100 random
numbers with a tolerance of 0.02, which fails in about 1 run in 400. Same numbers on the `1.0-Beta9` build.
Fixed in `ravi-torch7` `c3d31ca` (31 Dec 2026): the test uses its own seeded generator, fixed parameters
and 4096 samples with a tolerance of 0.01. Repeated with 40 different global seeds on Debian and Windows
with Lua 5.5, Ravi and Ravi JIT, it did not fail.

autograd `Optimized_LessThan` fails now and then with "Incorrect gradient". The comparison returns a
table during differentiation (see below). Run alone (`ravi test.lua LessThan`) it failed
in 30 of 180 runs on the new build and in 35 of 180 on the `1.0-Beta9` build; the check itself gives
identical numbers on both for the same seeds. In the full autograd test it showed up in 6 of 75 runs on the
new build and in none of 75 on `1.0-Beta9`. That difference is not explained; the likely cause is that the
random numbers the test gets depend on what ran before it.
The cause is fixed in `ravi-torch7-autograd` `83d1831` (30 Dec 2026): the comparison helpers return a Lua
boolean, and the test checks the two matrices it is given.

`nn.test` `VolumetricFractionalMaxPooling_Ratio` fails now and then with "error on state" (seen on
Windows with Ravi, 30 Dec 2026). Repeated 60 times on Windows it failed once on the `1.0-Beta9` Ravi
build and not at all on the new builds, so it is not caused by the port. See the nearly tied maxima reproducer below.
Fixed in `ravi-torch7-nn` `6d70d4f` (31 Dec 2026): the test input is a scaled random permutation, so the
maxima are far apart compared with the step of the numerical check. Repeated with 40 seeds on Debian and
Windows with Lua 5.5, Ravi and Ravi JIT, it did not fail.

### Reproducing the three intermittent Torch failures

Run each block separately with the Suravi environment set up. The results below
agree on Windows and Debian (WSL) with Lua 5.5 and Ravi, including Ravi with
`ravi.auto(true,1,1)`. These are small reproductions using installed builds.
They do not establish which revision first exhibited each problem.

#### Autograd returns the wrong value and gradient for LessThan

The failure does not require crossing the jump at 3. With
`s = 9`, both sides of a finite difference stay well above 3. Plain evaluation
returns 9. On the **first call** to each fresh derivative function, direct and
optimized autograd both return 27 and every gradient entry is 3 instead of 1.

```lua
require 'nn'
torch.setnumthreads(1)
local ad = require 'autograd'
ad.protected(true)
local function f(p)
   local s = torch.sum(p.a)
   local b = ad.util.lt(s, 3)
   print('condition', type(b), tostring(b))
   if b then return s * 3 else return s end
end
for _, opt in ipairs{false, true} do
   local p = {a = torch.eye(3) * 3}
   print('plain', f(p))
   local g, y = ad(f, {optimize = opt})(p)
   print('optimized', opt, 'value', y, 'gradient', g.a[1][1])
end
```

In `ravi-torch7-autograd/src/gradfuns.lua`, the overload for the util module
registers `lt` with `zeroGradient(2)`. The comparison in `src/util.lua` returns
a boolean outside tracing. During differentiation its result is a table.
On Windows Ravi the direct node has `value = false` and the optimized node has
`raw = false`. Lua takes the true branch for both tables. No reuse
of a compiled branch is needed. On Windows Ravi, running the existing
gradient checker with `randomizeInput = false` on this input reports an
absolute gradient error of 2 in both modes.

The original test passes two matrices with sums 9 and 0.9, but
`src/gradcheck.lua` overwrites them. In particular, `gradcheckvar` draws
nine entries uniformly from [-1,1]. Most sums are below 3, where the wrong
choice of always taking the first branch is invisible. This explains why
the symptom depends on the draws. The earlier difference between full-suite
failure counts has not been traced to specific seeds.

#### VolumetricFractionalMaxPooling_Ratio and nearly tied maxima

```lua
require 'nn'
torch.setnumthreads(1)
torch.manualSeed(1)
local m = nn.VolumetricFractionalMaxPooling(3,3,3,.6,.6,.6):fixPoolingRegions()
local x = torch.Tensor(1,8,8,8):zero()
m:forward(x)
for _, h in ipairs{1e-6, 1e-7} do
   torch.manualSeed(9299)
   print('step', h, 'error', nn.Jacobian.testJacobian(m,x,nil,nil,h))
end
local y = m:forward(x):clone()
local winners = m:backward(x,y:clone():fill(1)):sign()
print('smallest drop', (y-m:forward(x:add(-1e-6,winners))):min())
```

The first forward fixes the regions. Resetting seed 9299 before each
`nn.Jacobian.testJacobian` gives identical inputs. Lowering all winners by
1e-6 makes one output drop by only 8.83559e-7. A competitor has taken over.
For that winner the central difference is (1e-6 + 8.83559e-7) / 2e-6,
about 0.94178, while backpropagation gives 1. The measured maximum error
is 0.05822027 (tolerance 1e-5). At step 1e-7 the error falls to 5.84e-10.
This reproduces the symptom without changing the pooling implementation.
The seed of the original Windows run is unknown.

#### logNormal sample mean

```lua
require 'torch'
torch.manualSeed(211)
local mean, std = torch.uniform(), 0.1 * torch.uniform()
local t = torch.FloatTensor(10,10):logNormal(mean, std):log()
print('mean error', math.abs(t:mean() - mean), 'standard error', std / 10)
```

The measured error is 0.022132, above the fixed tolerance of 0.02.
With 100 samples and standard deviation 0.09135, this is only 2.42
standard errors from the requested mean. Such a draw is consistent with
a correct generator. The mean check alone cannot distinguish it from a bug.
