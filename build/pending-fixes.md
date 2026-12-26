# Suravi fixes to transfer and commit

Verified against the working trees on 11 September 2026. **Four fixes, six
files, across four repositories. All remain uncommitted.** No Ravi interpreter
source fix was required.

Suravi records submodule commit IDs rather than their individual file changes.
Commit each fix in its owning repository, then update Suravi's submodule
references. If using separate checkouts, transfer the files listed below to the
same repository-relative paths, reviewing any existing changes there first.

## 1. Torch7: make the square QR test actually execute

Repository: [dibyendumajumdar/ravi-torch7](https://github.com/dibyendumajumdar/ravi-torch7)

Current checkout: `C:\Users\dylan\git\Suravi\ravi-torch7`

Changed file: [test/test_qr.lua](C:/Users/dylan/git/Suravi/ravi-torch7/test/test_qr.lua:165)

- Status: modified tracked file.
- The `qrSquare` callback returned another function without calling it. Its
  expected-factor, reconstruction and orthogonality assertions never ran.
- Removed the redundant inner function and unindented its body.
- Validation: all four square-QR variants execute; 36 assertions pass on both
  Lua 5.3 and no-JIT Ravi.
- Suggested commit title: `Fix qrSquare test callback so assertions execute`.

This does **not** change QR numerical tolerances or the QR implementation.

## 2. NN: allow rounding error when restoring AddConstant input

Repository: [dibyendumajumdar/ravi-torch7-nn](https://github.com/dibyendumajumdar/ravi-torch7-nn)

Current checkout: `C:\Users\dylan\git\Suravi\ravi-torch7-nn`

Changed file: [test.lua](C:/Users/dylan/git/Suravi/ravi-torch7-nn/test.lua:6145)

- Status: modified tracked file.
- `AddConstant` required exact restoration after adding and subtracting a
  floating-point constant. Both runtimes can leave rounding errors near 1e-16.
- Replaced `mytester:asserteq(err, 0, ...)` with
  `mytester:assertlt(err, precision, ...)`, using the suite's existing 1e-5
  tolerance, and added a comment explaining rounding.
- Validation: seeds 1, 12345 and 67890 pass on both runtimes: 42 assertions total.
- Suggested commit title: `Allow floating-point rounding in AddConstant restoration test`.

The NN implementation is unchanged. Different random generators explained the
different original residuals; replaying identical random choices produced
byte-for-byte identical inputs, outputs and restored tensors on both runtimes.

## 3. Autograd: repair RepeatTensor gradient for Suravi's Torch

Repository: [dibyendumajumdar/ravi-torch7-autograd](https://github.com/dibyendumajumdar/ravi-torch7-autograd)

Current checkout: `C:\Users\dylan\git\Suravi\ravi-torch7-autograd`

Files to transfer **together**:

| Repository-relative path | Status | Purpose |
| --- | --- | --- |
| [src/gradfuns.lua](C:/Users/dylan/git/Suravi/ravi-torch7-autograd/src/gradfuns.lua:512) | Modified tracked file | RepeatTensor gradient implementation |
| [test/test_repeatTensor.lua](C:/Users/dylan/git/Suravi/ravi-torch7-autograd/test/test_repeatTensor.lua) | **New, untracked file** | Focused regression tests |

The old gradient concatenated repeated blocks along an additional dimension,
then summed and squeezed them. Suravi's imported PyTorch/ATen `cat` rejects
that extra dimension. The fix sums matching blocks directly, preserves
singleton dimensions, reduces added leading dimensions, and reshapes the
gradient to the original input shape.

The new tests exercise direct and optimized Autograd modes, FloatTensor and
DoubleTensor, singleton dimensions, added leading dimensions, repeat counts
of one, and non-contiguous inputs.

Validation:

- Existing RepeatTensor gradient checks pass on both runtimes in both modes.
- New regression file: 48 assertions in four tests pass on each runtime.
- Full Lua Autograd suite: 71 optimized tests / 299 assertions and 65 direct
  tests / 247 assertions; zero failures or errors.
- Full Ravi suite: RepeatTensor errors eliminated. One `AutoModuleLoaded`
  error remains in each mode because fixtures contain incompatible Lua bytecode.
- Suggested commit title: `Fix RepeatTensor gradients without concatenating a new dimension`.

The standalone regression test is **not automatically included** by the
existing main suite. Run it with the selected runtime's environment configured:

```powershell
ravi test/test_repeatTensor.lua
# or
lua test/test_repeatTensor.lua
```

Use the intended installed executable explicitly if multiple runtimes are on
PATH. This fix changes Autograd, **not** Torch's `cat` behavior. Restoring old
`cat` semantics was discussed but not implemented; the decision was to retain
this narrower Autograd fix.

## 4. Optim: preserve input tensor type in FISTA workspace

Current checkout: `C:\Users\dylan\git\Suravi\ravi-torch7-optim`

Files to transfer together:

- `fista.lua`: three temporary allocations now use `xinit.new()` instead of
  `torch.Tensor()`, following the input type rather than the global default.
- `test/test_fista_types.lua`: new standalone regression; include this untracked file.

The original implementation fails at `resizeAs` when input and default tensor
 types differ. Reproduced on Lua 5.3 and no-JIT Ravi. Existing caller-supplied
workspace buffers retain their existing behavior.

Validation: eight known-solution cases pass on each runtime, covering Float and
Double inputs with the opposite default type, ISTA/FISTA, and zero/nonzero L1
penalties. The analytic solution is soft-thresholding a quadratic's target.
Coordinate tolerances are 5e-4 for Float and 1e-5 for Double: objective rounding
can trigger convergence before all coordinate error disappears.

Run `lua test/test_fista_types.lua` or `ravi test/test_fista_types.lua` with the
appropriate installed environment. Suggested commit title:
`Preserve input tensor type in FISTA temporary buffers`.

Existing optim examples: 13 of 14 scripts exit successfully on each runtime.
The original FISTA example requires unavailable `unsup` (and plotting/helper
 dependencies); Logger skips plots without `gnuplot`. Most existing examples
print results rather than asserting accuracy, so this is limited coverage.
No Ravi interpreter fix was needed.

## Commit checklist

1. Review/copy each fix into the corresponding repository checkout.
2. Include the new Autograd and Optim regression files: an ordinary `git diff` omits the new untracked
   regression file.
3. Commit and, when appropriate, push in each owning repository.
4. Point Suravi's submodules to those commits and commit the updated references
   in Suravi.

No commits or pushes were performed by the assistant.

## Separate Suravi build/test artifacts

These are supporting files in the **Suravi parent repository**, not library
fixes. They were untracked when this document was prepared:

- `build/build-torch7.ps1`, `build/run-torch7.ps1`, `build/torch7-results.md`
- `build/build-nn.ps1`, `build/run-nn.ps1`, `build/nn-results.md`
- `build/build-autograd.ps1`, `build/run-autograd.ps1`,
  `build/autograd-runner.lua`, `build/autograd-results.md`

The earlier interpreter build script and instructions were already committed
according to the session and are not in this untracked list. This handoff
document is an additional parent-repository artifact.

The results documents describe the initial baseline and may still list errors
subsequently fixed above. For the current fix validation, use this document and
the logs under `C:\Users\dylan\git\ravi\build\suravi-interpreters\test-results`.
Build/install outputs and diagnostic scratch files under Ravi's ignored `build`
directory are not source changes to transfer.

## Issues deliberately left unresolved

- Torch7 QR FloatTensor tolerance failures: reproduced with direct LAPACK too;
  no tolerance or numerical implementation change applied.
- Torch7 serialization test calling unavailable `Tensor:cdata()`.
- Autograd's `AutoModuleLoaded` Lua-bytecode fixtures on Ravi.
- Broader Torch7 compatibility differences introduced by the PyTorch/ATen
  import: initial investigation only; no native tensor implementation changed.
- JIT testing on Windows was deferred. Validation above uses no-JIT Ravi.
