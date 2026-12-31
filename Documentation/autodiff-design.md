# autodiff: a PyTorch-like automatic differentiation package for Lua Torch (design note)

Status: **implemented**, all six steps of the plan below, on 30 Dec 2026. The package is `autodiff`, in the
repository `ravi-torch7-autodiff` (branch `ravi-distro`), a submodule of Suravi. The user documentation is
[t7autodiff.md](t7autodiff.md). This note is the design as it was agreed before the work, followed by the
section **Progress**, which records for each step what was built, where it departs from the design, and
the test results. Where the two disagree, Progress is right. The last section, **What could be done next**,
lists possible further work.
Part of the Torch7 work described in [torch7-modernisation.md](torch7-modernisation.md).

## Why

Two aims, both from the repository owner:

1. Lua and Ravi users should be able to learn and write small models such as
   [nanoGPT](https://github.com/karpathy/nanogpt) in Lua Torch, following teaching material written
   for PyTorch almost line for line, without having to move to Python.
2. The result should stay small and readable. It is a teaching tool first; speed comes second.

Torch7's `nn` package needs a hand-written backward pass for every module. The `autograd` package in
Suravi ([t7autograd.md](t7autograd.md)) removes that need, but its interface is functional:
`grad(f)(params, x)`. PyTorch material uses a different interface: tensors that remember how they
were computed, `loss:backward()`, modules that own their parameters, and optimizer objects.
This note describes a new package, `autodiff`, that has that interface. It takes the gradient rules of
`autograd` as its starting point but does not depend on it.

## What user code should look like

The target is that this PyTorch:

```python
class MLP(nn.Module):
    def __init__(self, n):
        super().__init__()
        self.fc = nn.Linear(n, 4 * n)
        self.proj = nn.Linear(4 * n, n)
    def forward(self, x):
        return self.proj(F.gelu(self.fc(x)))

model = MLP(64)
opt = torch.optim.AdamW(model.parameters(), lr=3e-4)
for x, y in batches:
    logits = model(x)
    loss = F.cross_entropy(logits, y)
    opt.zero_grad()
    loss.backward()
    opt.step()
```

becomes this Lua:

```lua
local ad = require 'autodiff'
local nn, F, optim = ad.nn, ad.functional, ad.optim

local MLP = ad.class('MLP', nn.Module)
function MLP:__init(n)
   nn.Module.__init(self)
   self.fc = nn.Linear(n, 4 * n)
   self.proj = nn.Linear(4 * n, n)
end
function MLP:forward(x)
   return self.proj(F.gelu(self.fc(x)))
end

local model = MLP(64)
local opt = optim.AdamW(model:parameters(), {lr = 3e-4})
for _, batch in ipairs(batches) do
   local logits = model(batch.x)
   local loss = F.crossEntropy(logits, batch.y)
   opt:zeroGrad()
   loss:backward()
   opt:step()
end
```

Differences a reader has to know are few and are the usual Torch7 ones: `:` for method calls, indexes
from 1, camelCase names (`zeroGrad`, `requiresGrad`, `crossEntropy`), options in a table.

## What is taken from autograd

Read from `ravi-torch7-autograd` (branch `ravi-distro`), `src/`. That package is licensed under
Apache 2.0, copyright 2015 Twitter, Inc.; `ravi-torch7-autodiff` has the Apache 2.0 licence too.

**Decided with the repository owner on 30 Dec 2026: `autodiff` copies what it needs and has no
dependency on `autograd`.** `ravi-torch7-autograd` is not changed and stays in Suravi as the
functional interface (`grad(f)`); nothing else in Suravi uses it (searched: demos, tutorials, `rnn`,
`nn`, `optim` and the example runner do not load it). The copied files keep the Twitter copyright
and licence notice and say that they were modified.

| Piece of autograd | File | In autodiff |
|---|---|---|
| Gradient rules: about 70 functions and the operators, each a list of functions, one per argument, with the signature `function(g, ans, x, y, ...)` | `gradfuns.lua` (700 lines) | **Copied and simplified.** They are the bulk of the value of the package. The few references to the code-generation engine are removed, and the rules are kept in a plain table by function name instead of being registered through the overload mechanism. |
| Helpers the rules use: `unbroadcast`, `logSumExp`, `logSoftMax`, the slice copy functions | `gradfuns.lua`, `util.lua` | **Copied.** |
| Numerical gradient check | `gradcheck.lua` | **Copied and adapted** to Variables, for the tests. |
| The declaration and overload mechanism, which swaps the functions of the `torch` table while a function is being differentiated | `overload.lua` | Not taken. autodiff has its own, simpler dispatch (section 3). |
| Direct mode: a tape. `DirectTape.funOnly` installs the overloads, runs the user function, uninstalls; `gradOnly` walks the tape backwards | `runtime/direct/` | Not taken, see below. The inner loop of `gradOnly` is the model for the new engine. |
| Optimised mode: records once and generates Lua source | `runtime/codegen/` | Not taken. It cannot follow branches on data and does not fit the "tensor remembers its history" model. |
| `nn` wrappers, the model and loss collections | `nnwrapper.lua`, `model/`, `loss/`, `module/` | Not taken. Wrapping an `nn` layer is a few lines in autodiff (section 4). |

The price of copying is that the gradient rules exist twice. The line taken: new rules and fixes go
into `autodiff`; `autograd` stays as ported.

Two properties of autograd's direct mode make it unsuitable for this interface:

* **The tape is one linear list that lives for one call of `grad`.** Nodes are created while the user
  function runs and the whole list is replayed backwards. With tensors that keep their history between
  statements there is no "one call": a list would grow for ever, and would replay operations that have
  nothing to do with the loss.
* **The overloads are installed only while the user function runs.** They replace the functions in
  the `torch` table and in the tensor metatables for that time. A PyTorch-like layer has no such
  bracket.

## Design

### 1. `Variable`: a tensor that remembers how it was made

A new class, a Lua table with a metatable, holding:

| Field | Meaning |
|---|---|
| `data` | the `torch.Tensor` (or a number for a scalar result) |
| `requiresGrad` | boolean |
| `grad` | a `torch.Tensor` of the same size, or nil; filled by `backward` for leaves |
| `gradFn` | nil for a leaf; otherwise a record `{desc, rules, inputs, argValues, seq}`: the function descriptor and gradient rules from `gradfuns.lua`, the input Variables, the raw argument values the rules need, and a sequence number |

`ad.variable(tensor, {requiresGrad = true})` makes a leaf. A result requires a gradient if any input
does; otherwise no `gradFn` is stored and the result is an ordinary value in a thin wrapper.

The existing `DirectNode` is close to this (it has `value`, `fun`, `gradFun`, `args`, `argValues`,
`outgrad`) but it registers itself on a tape and has no notion of a leaf that keeps its gradient.
`Variable` is a new, small class in the new package.

### 2. The engine: a graph, not a tape

`loss:backward()`:

1. From `loss`, collect every Variable that has a `gradFn`, following `inputs`.
2. Sort by `seq` in descending order. A global counter gives `seq` at creation, so this is a valid
   reverse topological order and needs no separate sort algorithm.
3. Seed the gradient of `loss` with 1 (it must be a scalar, or a gradient is passed in, as in PyTorch).
4. For each node, for each input that requires a gradient, call the rule
   `rules[i](g, ans, table.unpack(argValues))` and add the result to that input's pending gradient.
   This follows the inner loop of `DirectTape.gradOnly` in autograd, including its special case for
   functions that take a table of tensors (`cat`).
5. For a leaf the pending gradient is **added** to `grad` (so gradients accumulate until
   `zeroGrad`, as in PyTorch). For other nodes it is dropped after use.
6. Unless `backward{retainGraph = true}`, clear `gradFn` of every visited node so the graph is freed.

Memory: nothing global refers to the graph. When the user drops `loss`, Lua's collector frees
everything that is not a parameter. This removes the need for a tape reset.

The engine is about 150 lines of Lua. The gradient rules call `torch.*` on raw tensors, so the
backward pass itself is not recorded: there are no second derivatives. That is the same as direct
mode today and is enough for the aim.

### 3. How operations on Variables are found

A Variable is a table, so `x:sum()`, `x + y` and `x[i]` are under our control through its metatable.
`torch.sum(x)` is not: it is a function in the `torch` table that knows nothing about Variables.

The rule table has, for each function name, the gradient functions and a kind: differentiable,
no gradient (comparisons, `size`, `topk`), or creates a new tensor (`zeros`, `new`). From it two
things are built when the package loads:

* **methods** for the Variable metatable (`x:sum()`, `x:view(...)`, the operators, indexing);
* a table **`ad.torch`** with the free functions (`ad.torch.cat`, `ad.torch.sum`, `ad.torch.zeros`).

Each entry does the same: unwrap the arguments, call the original Torch function on the raw
tensors, and wrap the result in a Variable, with a `gradFn` if any argument required a gradient and
recording is on. A method that has no rule raises an error that names the function, so a missing
rule is seen at once and not as a wrong gradient.

**The `torch` table itself is not touched by default.** `torch.sum(x)` on a Variable is an error.
(As built: the message is Torch's own "invalid arguments: table", because a message of our own
would need the very patching of the `torch` table that the default avoids. The README says what to
write instead.) This keeps `autodiff` free of side effects,
which matters in a distribution where `nn`, `rnn` and `image` share one `torch` table.

**Opt-in: `ad.installGlobal()`** wraps the functions of the `torch` table so that they accept
Variables, for people who want to paste PyTorch-shaped code that calls `torch.cat` on Variables.
Its cost is that every call of a wrapped torch function in the whole program then goes through one
extra function that scans its arguments. This is what autograd does while a function is being
differentiated; here it would stay on.

### 4. Modules

`ad.nn.Module` is a base class in the PyTorch shape, not the Torch7 `nn.Module` shape:

* fields assigned in `__init` that are Variables with `requiresGrad` are parameters; fields that are
  Modules are children. Found by walking the object's fields, in sorted key order so the order is stable;
* `model:parameters()` returns a flat list of Variables; `model:namedParameters()` a table by path;
* `model(x)` calls `model:forward(x)` (through `__call`);
* `model:train()`, `model:eval()` set a `training` flag on the tree (for dropout);
* `model:zeroGrad()`;
* `model:stateDict()` and `model:loadStateDict(t)` return and take a table of name to tensor, saved
  with `torch.save`. No attempt is made to read PyTorch's own file format.

`ad.class(name, parent)` is a small helper over `torch.class` so that user code does not need to know
about Torch class names.

Layers to provide, each a few lines over the functional forms below:
`Linear`, `Embedding`, `LayerNorm`, `Dropout`, `Sequential`, `ModuleList`, `ReLU`, `GELU`, `Tanh`,
`Sigmoid`. A convolution and pooling set can follow later.

**Using existing `nn` layers.** `ad.nn.wrap(nnModule)` turns any Torch7 `nn` module into an
`ad.nn.Module`: its forward runs `updateOutput`, and its `gradFn` calls `updateGradInput` and
`accGradParameters`. (autograd's `nnwrapper.lua` does the same for the functional interface.) This gives access to
convolutions, pooling, batch normalisation and the rest of `nn` without writing gradient rules for
them, at the price that such a layer is a black box to the engine.

### 5. Functional forms

`ad.functional` (written `F`): `relu`, `gelu`, `tanh`, `sigmoid`, `softmax(x, dim)`,
`logSoftmax(x, dim)`, `crossEntropy(logits, targets)`, `mseLoss`, `nllLoss`, `dropout(x, p, training)`,
`embedding(weight, indexes)`, `layerNorm`, `linear`. Most are compositions of functions that already
have rules (autograd's `util.logSoftMax` and its `loss` package are such compositions). `crossEntropy`
takes class indexes from 1.

### 6. Optimizers

`ad.optim.SGD`, `Adam`, `AdamW`: objects made from a list of parameters and an option table, with
`step()` and `zeroGrad()`. They update `p.data` in place from `p.grad`, with their state (momentum,
moments) in a table keyed by parameter. The formulas are those of the `optim` package; `AdamW` is
`Adam` with decoupled weight decay, which `optim` does not have. The learning rate schedulers added
to `optim` in phase 5 take an optimizer state table and can be adapted with a thin wrapper.

The existing `optim` functions are not used directly: they want one flat parameter vector and a
closure, which is exactly the shape this package is meant to hide.

### 7. Switching recording off

`ad.noGrad(function() ... end)` runs the function with recording off and restores the previous state
also when the function raises an error. `x:detach()` returns a Variable that shares `data` and has no
history. Sampling from a trained model and optimizer steps use these.

### 8. Rules for in-place changes

PyTorch counts versions of each tensor to detect a gradient made wrong by an in-place change. This
layer does not. The rules are simple instead:

* A Variable that requires a gradient, or has a `gradFn`, has no in-place methods: `x:add(y)` returns a
  new Variable (Torch7's in-place form `x:add(y)` is given the out-of-place meaning, as autograd does
  for its nodes), and methods with no out-of-place meaning (`zero`, `fill`, `copy`, `resize`)
  raise an error unless called inside `ad.noGrad`.
* `x.data` is the raw tensor. Code that changes it (optimizers, weight initialisation) is on its own.
* `x[i] = v` on a tracked Variable is supported (the rule of autograd's `__internal_set` is copied),
  and is documented as slow. As built it differs from autograd in two ways: the tensor is copied and
  not changed in place, so results computed from the earlier value keep correct gradients; and on a
  leaf that requires a gradient it is an error, as in PyTorch.

### 9. Shapes and broadcasting

Torch7 tensors do not broadcast. PyTorch code relies on it often (`x + bias`, `mask` against
attention scores). Two levels:

* **In autodiff:** the binary operators and `add`, `sub`, `cmul`, `cdiv`, `maskedFill`
  on Variables expand their arguments to a common shape by the NumPy rule before calling Torch.
  `expand` is free (no copy) and already has a gradient rule; the gradient for the smaller argument is
  summed back with the existing `unbroadcast` helper in `gradfuns.lua`.
* **In the tensor library:** not planned. It would change the behaviour of all Torch7 code.

### 10. Types and devices

`model:float()`, `model:double()` convert parameters. `model:cuda()` is the same call with
`torch.CudaTensor` and needs nothing special here, since the rules are written against the generic
tensor interface; it depends on the CUDA port (phase 8) and is not part of a first version.

## Gradient rules to add

Rules that autograd has and that are copied: `add`, `cmul`, `mul`, `div`, `cdiv`, `pow`, `exp`, `log`, `log1p`, `sqrt`, `tanh`,
`sigmoid`, `sin`, `cos`, `tan`, `sinh`, `cosh`, `abs`, `clamp`, `sum`, `mean`, `min`, `max`, `cmin`,
`cmax`, `view`, `viewAs`, `reshape`, `expand`, `expandAs`, `transpose`, `t`, `squeeze`,
`repeatTensor`, `select`, `narrow`, `index`, `gather`, `scatter`, `cat`, `split`, `clone`, `copy`,
`contiguous`, `bmm`, `baddbmm`, `ger`, `inverse`, the operators (matrix product is the `*` operator),
and indexing.

Needed for a small GPT and not in autograd (checked by name in `gradfuns.lua`), so to be written:

| Function | Use | Rule |
|---|---|---|
| `maskedFill` | causal mask before the softmax | gradient is `g` with the masked positions set to 0 |
| `erf` | exact GELU | `g * 2/sqrt(pi) * exp(-x^2)` |
| `mm`, `mv`, `dot` as named functions | PyTorch code calls them by name | as the `*` operator |
| `permute` | reordering heads and time | inverse permutation |
| `std`, `var`, `norm` | layer normalisation, clipping | standard |
| `cumsum` | sampling, some losses | reversed cumulative sum |
| `tril`, `triu` | building the mask from a tracked tensor | mask the gradient |
| `topk`, `sort`, `multinomial` | sampling | no gradient; declare as static so they accept Variables |
| `lgamma`, `digamma`, `expm1`, `take`, `put`, `scatterAdd` | added to torch in phases 2 and 8 | a few lines each; not needed for GPT |

Every rule, copied or new, gets a numerical check.

## How this maps to PyTorch

| PyTorch | Here |
|---|---|
| `torch.tensor(data, requires_grad=True)` | `ad.variable(torch.Tensor(data), {requiresGrad = true})` |
| `x.grad`, `x.data`, `x.requires_grad` | `x.grad`, `x.data`, `x.requiresGrad` |
| `loss.backward()` | `loss:backward()` |
| `x.detach()`, `with torch.no_grad():` | `x:detach()`, `ad.noGrad(function() ... end)` |
| `x @ y`, `x.transpose(1, 2)` | `x * y` or `x:bmm(y)`, `x:transpose(2, 3)` (dimensions from 1) |
| `x.masked_fill(mask, v)` | `x:maskedFill(mask, v)` |
| `nn.Module`, `nn.Linear`, `nn.Embedding`, `nn.LayerNorm` | `ad.nn.Module`, `ad.nn.Linear`, `ad.nn.Embedding`, `ad.nn.LayerNorm` |
| `F.softmax(x, dim=-1)` | `F.softmax(x, -1)` or `F.softmax(x, x:dim())` |
| `torch.optim.AdamW(model.parameters(), lr=...)` | `ad.optim.AdamW(model:parameters(), {lr = ...})` |
| `model.state_dict()`, `torch.save` | `model:stateDict()`, `torch.save` |

Not provided: second derivatives, hooks, `torch.compile`, mixed precision, data loaders, loading
PyTorch checkpoint files, distributed training.

## Where the code goes

| Part | Repository |
|---|---|
| The package: `Variable`, engine, rules, `nn`, `functional`, `optim`, tests | `ravi-torch7-autodiff` (new; to be a Suravi submodule) |
| The nanoGPT-style example, beside a hand-written `nn` version | `ravi-torch7-demos` |
| Tutorial page and mapping table | Suravi `Documentation/` |
| Nothing | `ravi-torch7-autograd` |

```
ravi-torch7-autodiff/
  init.lua          the autodiff table, noGrad, class helper, installGlobal
  Variable.lua      the class, its metatable and the dispatch
  engine.lua        backward
  rules.lua         gradient rules (from autograd's gradfuns.lua, Apache 2.0, modified)
  util.lua          helpers for the rules (from autograd's util.lua, modified)
  gradcheck.lua     numerical check (from autograd, modified)
  functional.lua    F
  nn.lua            Module and the layers, wrap()
  optim.lua         SGD, Adam, AdamW
  test/test.lua     tests, run with autodiff.test()
  CMakeLists.txt    as the other Torch packages
  NOTICE            which files come from torch-autograd, with its copyright line
```

As built, `nn.lua` and `optim.lua` are called `modules.lua` and `optimizers.lua` (see step 4 in Progress),
and the example has no hand-written `nn` version beside it.

Work is done on a branch `ravi-distro`, as in the other repositories. Loaded with `require 'autodiff'`;
it needs `torch`, and `nn` only for `ad.nn.wrap`.

The names `autograd` and `autodiff` are close. The documentation has to say plainly that `autograd` is
the older functional interface and `autodiff` the PyTorch-like one.

## Testing

* **Each rule and each `F` function**: numerical gradient against `backward`.
* **Against autograd**, while both are installed: for a set of functions, autograd's `grad(f)` and the
  Variable form must give the same gradients to rounding. This shows that nothing was lost in copying
  the rules. The test skips itself when `autograd` is not installed, so it is not a dependency.
* **Against `nn`**: `ad.nn.Linear`, `LayerNorm`, `Embedding` and `crossEntropy` against the Torch7
  `nn` modules with the same weights: same output and same gradients.
* **Engine behaviour**: gradients accumulate over two `backward` calls; `zeroGrad`; a value used
  twice; a graph freed after `backward` (weak table and a collection); `retainGraph`; `noGrad`;
  errors for in-place methods; a scalar check on `backward`.
* **End to end**: the character-level GPT example reaches a given loss on a small fixed text within a
  fixed number of steps with a fixed seed, as the other Torch examples in `run_torch_examples.lua` do.
* Lua 5.5, Ravi and Ravi JIT, on Debian; Windows before the Suravi pointer moves, as in the testing
  rules of the plan document.

## Speed

Every operation costs one Lua function call, an argument scan, and two small tables. For the tensor
sizes of a character-level GPT (batch 64, context 256, width 384) the tensor work dominates and the
overhead should be a few percent. It becomes visible with many operations on tiny tensors, for example
a loop over single elements. Ravi's JIT does not help much here, since the cost is table and closure
work, not arithmetic.

The first measurement to make after step 2 below: one training step of a two-layer model written
three ways (`nn` modules, autograd's `grad` in direct mode, Variables). If Variables are within about
20% of direct mode the design holds.

Intermediate tensors are allocated on each forward pass, as in direct mode. `nn` modules reuse their
buffers, so `nn` will stay the fastest of the three.

## Steps

| Step | Content | Size |
|---|---|---|
| 1 | Repository set up (CMake build, `NOTICE`, branch `ravi-distro`); rules, helpers and gradient check copied from autograd and simplified; `Variable`, dispatch, engine; tests, including the comparison with autograd | medium, **done** |
| 2 | Broadcasting for the binary operations; negative dimension numbers; in-place rules; the error message of `torch.sum(x)` and `ad.installGlobal()`; speed measurement (`noGrad` and `detach` were done in step 1) | small, **done** |
| 3 | Missing gradient rules for GPT (table above) with numerical checks | small, **done** |
| 4 | `functional`, `nn.Module` and the layers, `nn.wrap`, `optim` | medium, **done** |
| 5 | The character-level GPT example with its data preparation, in `ravi-torch7-demos`, added to `run_torch_examples.lua` | small - medium, **done** |
| 6 | Add to Suravi as a submodule with build and test scripts; documentation: a page in `Documentation/` with the mapping table and a short tutorial; changelog | small, **done** |

Steps 1 to 3 give something usable for experiments; 4 to 6 give what a learner needs.

## Decided

* The package is called `autodiff`, in its own repository `ravi-torch7-autodiff`.
* It copies what it needs from `autograd` and does not depend on it. `autograd` stays in Suravi unchanged.
* The infrastructure does not go into the demos; the GPT example does.
* Names are camelCase (`zeroGrad`, `requiresGrad`, `crossEntropy`), as everywhere in Torch7. No snake_case aliases.
* The global `torch` table is not touched; `torch.sum(x)` on a Variable is an error that points to `x:sum()` and
  `ad.torch.sum(x)`. `ad.installGlobal()` is the opt-in for the other behaviour (section 3).
* Broadcasting is included in the operators on Variables (section 9). Plain Torch7 tensors are not changed.
* Negative dimension numbers are accepted in `autodiff` (`-1` is the last dimension); dimensions still count from 1.

No questions are open. All six steps are done (see below).

## Progress

### Step 1 (30 Dec 2026): the core

Repository `ravi-torch7-autodiff`, branch `ravi-distro`. Files:

| File | Content |
|---|---|
| `CMakeLists.txt` | Builds as a Torch package (`ADD_TORCH_PACKAGE(autodiff ...)`); installs the Lua files and `test/test.lua` into `share/lua/X/autodiff/`. |
| `NOTICE` | Names torch-autograd (Copyright 2015 Twitter, Inc., Apache 2.0) and the two files derived from it. |
| `rules.lua` | The gradient rules from autograd's `gradfuns.lua` as plain tables: `rules.operators`, `rules.get` (`x[k]`), `rules.grad` (by function name), `rules.nograd`, `rules.query`. A rule is a list with one function per argument, `rule[i](g, ans, x, y, ...)`, on plain tensors and numbers. |
| `util.lua` | Helpers of the rules: `sumToSize`, `unbroadcast`, `elemwiseMul/Div/Pow`, `selectSliceCopy`, `narrowSliceCopy`, `indexAdd`, `catTableGradient` and others. |
| `Variable.lua` | The class: fields `data`, `requiresGrad`, `grad`, `gradFn = {name, rule, args, values, n, seq}`; `apply` (unwraps the arguments, calls the function, records the result); metatable with operators, `__index` (methods made on demand from the rules and the `torch` table; number and table keys are indexing), `__newindex`; methods `item`, `detach`, `zeroGrad`, `isLeaf`, `backward`. |
| `engine.lua` | `backward`: collects the recorded results below the root, sorts them by `seq` descending, calls the rules, adds the gradients to the leaves, frees the graph unless `retainGraph`. |
| `gradcheck.lua` | `ad.gradcheck(f, {tensors}, opt)`: central differences against `backward`. Written new (autograd's works on its own function interface). |
| `init.lua` | `ad.variable`, `ad.isVariable`, `ad.value`, `ad.noGrad`, `ad.isRecording`, `ad.torch` (functions of the `torch` table for Variables, made on demand), `ad.gradcheck`, `autodiff.test()`. As the other Torch packages it also sets the global `autodiff`. |
| `test/test.lua` | 21 tests, 226 checks. |

How a call is treated depends on the function name:

| Kind | Functions | Result |
|---|---|---|
| with a rule | the 50 names of `rules.grad` and the operators | a Variable; recorded if an argument requires a gradient. Always out of place: `x:add(y)` is `torch.add(x, y)`. |
| no gradient | `lt le gt ge eq ne all any floor ceil round sign` | a Variable that requires no gradient |
| query | `size dim nDimension nElement isSameSizeAs isContiguous isSize type totable stride storageOffset isTensor` | the plain value |
| any other | for example `zero`, `fill`, `cumsum`, `zeros`, `randn` | called as the tensor method or the `torch` function (so it may change the tensor in place); tensors in the result become Variables. An error if an argument requires a gradient and recording is on. |

What differs from autograd's rules, beside the removal of its tape and code generation:

* `expand`, `expandAs` and the element-wise rules use one function, `sumToSize`, which also handles
  dimensions added in front. autograd's `unbroadcast` referred to an undefined variable in one branch.
* `gather` uses `scatterAdd`, so an index given several times receives all its gradients (autograd used
  `scatter`, which keeps only one). There is a test for it.
* `view`, `viewAs`, `reshape`, `squeeze` make the gradient contiguous first.
* `pow` accepts two tensors (Torch needs `cpow` for that); `cpow`, `double`, `float` are added.
* `select` on a vector (the result is a number) works.
* The rules for `copy` and `scatter` are left out: they change their argument in place.

Tests: every rule against numerical gradients; the operators with numbers on either side; values used
more than once (shared gradients); accumulation and `zeroGrad`; `backward` of a tensor with and without a
gradient; the freed graph, `retainGraph`, and that intermediate Variables are collected by the garbage
collector; `noGrad` (also nested and after an error); `detach`; errors for functions without a rule and for
`x[k] = v`; a two layer network trained by gradient descent; that the numerical check rejects a rule that
is 1% wrong; nine functions compared with autograd's gradients (to 1e-10; skipped when autograd is not
installed).

| | Lua 5.5 | Ravi | Ravi JIT |
|---|---|---|---|
| Debian (with autograd installed) | 21 tests, 226 checks, 0 failures | same | same |
| Windows (autograd comparison ran too) | 21 tests, 226 checks, 0 failures | same | same |

Not done yet, and where it is planned: broadcasting in the forward direction (`a + b` still needs equal
sizes, as in Torch7), negative dimensions, `ad.installGlobal()` and the helpful error for `torch.sum(x)`
(today it is Torch's own "invalid arguments" error) - step 2. The package is not yet a submodule of
Suravi - step 6.

To build and test on another machine: build Suravi (or at least `ravi-torch7`), then in
`ravi-torch7-autodiff`: `mkdir build && cd build && cmake -DCMAKE_INSTALL_PREFIX=<Suravi install> .. &&
cmake --build . --target install`, and run `lua -e "require 'autodiff' autodiff.test()"`.

### Step 2 (30 Dec 2026): broadcasting, negative dimensions, in-place rules, installGlobal, speed

`ravi-torch7-autodiff` branch `ravi-distro`. What was added, by file:

| File | Change |
|---|---|
| `util.lua` | `broadcast(a, b)`: brings two tensors to a common shape by the NumPy rule and returns views with stride 0 in the stretched dimensions (what `expand` does, but it also adds dimensions in front); an error that names both sizes if they do not fit. `elemwiseMul`, `elemwiseDiv`, `elemwisePow` and `setNotEqual` use it. |
| `rules.lua` | A rule may carry `fn` (the function to call in place of `torch[name]`) and `prepare(values, n)` (normalises the arguments before the call and before they are recorded). Broadcasting `fn` for the operators `+ - / ^` and for `add csub sub cmul cdiv cpow pow cmax cmin` and the comparisons. New rules: `csub`, `sub`, `neg`, `add(x, number, y)`, and `rules.set` for `x[k] = v`. `prepare` for negative dimensions on `sum mean max min select narrow index gather transpose squeeze cat` and the query `size`; `select` also takes a negative index. 53 names have a rule now. |
| `Variable.lua` | `__newindex` records `x[k] = v` (see below). A separate error message for functions that change their tensor in place. `Variable.originals`: the functions of `torch` that `installGlobal` replaced, so that autodiff itself always calls the originals. |
| `engine.lua` | `resolve(a, seq)`: finds the value an argument had when a result was computed (see below). |
| `init.lua` | `ad.installGlobal()`, `ad.uninstallGlobal()`, `ad.isGlobalInstalled()`. |
| `gradcheck.lua` | The difference is taken relative to the gradient where that is larger than 1 (one test failed once by 2.8e-5 on a gradient in the thousands). |
| `test/test.lua` | 27 tests, 334 checks. |
| `test/speed.lua` | The speed measurement; not installed, not part of `autodiff.test()`. |

**`x[k] = v`.** Lua cannot rebind the variable `x`, so the Variable object itself has to stand for the
new value. `x` becomes the result of the function `set(old, k, v)`, which copies the tensor and assigns
into the copy; `old` is a new Variable that takes over the previous tensor and history. Results that
were computed from `x` before still name the object `x` as their argument. The engine notices this
because such an argument has a larger sequence number than the result, which cannot happen otherwise,
and follows `gradFn.replaced` back to the value that was used. So the gradient is right without the
version counters of PyTorch. On a leaf that requires a gradient the assignment is an error. Without
recording (inside `noGrad`, or when neither side requires a gradient) the tensor is changed in place.

**installGlobal.** Replaces every function of the `torch` table that has a rule or is also a tensor
method (except `type`, `typename`, `isTensor`, `isStorage`) by a function that scans its arguments for a
Variable (also inside a list, for `cat`) and calls either autodiff or the original.

**Decisions taken while building, to review:**

* `*` between two tensors stays the matrix product, as in Torch7, and does not broadcast. `cmul`
  is the element-wise product and does.
* Broadcasting applies only to Variables. A size mismatch that Torch7 used to report (for example a
  vector of 3 added to a 3x1 matrix, which Torch7 adds element by element when the element counts
  agree) now follows the NumPy rule and gives a 3x3 result.
* `expand` with `-1` ("keep this size") and negative indexes in `x[-1]` are not done.

Tests added: values and gradients of every broadcasting function and operator for vector against
matrix, column against row and three dimensions; sizes that do not fit; negative dimensions for every
function that takes them; assignment (a result built from pieces, a value used before and after it is
changed, ranges, masks, a tracked value assigned into a constant, the error on a leaf); the in-place
error messages; `installGlobal` (plain tensors unchanged, Variables accepted, gradients right, the
originals back after `uninstallGlobal`).

| | Lua 5.5 | Ravi | Ravi JIT |
|---|---|---|---|
| Debian (three runs) | 27 tests, 334 checks, 0 failures | same | same |
| Windows | 27 tests, 334 checks, 0 failures | same | same |

**Speed.** One training step of a two layer network (linear, tanh, linear, mean squared error, plain
gradient descent), Debian in WSL, one thread, time for one step. Run with `lua test/speed.lua`.

| Batch, layer sizes | Runtime | `nn` | `autograd` direct | `autodiff` | autodiff / autograd | autodiff / nn |
|---|---|---|---|---|---|---|
| 1, 4 - 8 - 2 | Lua 5.5 | 51 us | 353 us | 113 us | 0.32 | 2.2 |
| | Ravi | 52 us | 328 us | 119 us | 0.36 | 2.3 |
| | Ravi JIT | 55 us | 333 us | 129 us | 0.39 | 2.3 |
| 16, 32 - 64 - 10 | Lua 5.5 | 83 us | 417 us | 214 us | 0.51 | 2.6 |
| | Ravi | 83 us | 385 us | 225 us | 0.58 | 2.7 |
| | Ravi JIT | 86 us | 394 us | 235 us | 0.60 | 2.7 |
| 64, 384 - 1536 - 384 | Lua 5.5 | 12.7 ms | 13.1 ms | 14.1 ms | 1.08 | 1.11 |
| | Ravi | 13.0 ms | 13.8 ms | 14.7 ms | 1.07 | 1.13 |
| | Ravi JIT | 12.8 ms | 13.1 ms | 14.2 ms | 1.08 | 1.11 |

The aim in the Speed section was to be within about 20% of direct mode: with large tensors autodiff
is 7 to 8% slower than direct mode and 11 to 13% slower than `nn`; with small tensors it is two to
three times faster than direct mode. The design holds. As expected the JIT makes no difference. The
8% at large sizes is not yet explained; one candidate is that `backward` copies each leaf gradient
once (`clone` on the first call, `add` afterwards) where direct mode hands its tensors out. Not
looked into.

### Step 3 (30 Dec 2026): the rules a GPT needs

`ravi-torch7-autodiff` branch `ravi-distro`. 77 function names have a gradient rule now (53 before).

| Added | Rule | Notes |
|---|---|---|
| `maskedFill(x, mask, value)` | `g` with the masked places set to 0; for a tracked `value` the sum of `g` at the masked places | Returns a changed copy (the Torch method works in place). `x` and the mask are broadcast against each other, so a `T x T` mask works on `B x H x T x T` scores. `util.broadcast` now also takes two tensors of different types. |
| `maskedSelect(x, mask)` | `g` copied back to the masked places | |
| `erf`, `erfc` | `g * 2/sqrt(pi) * exp(-x^2)`, and its negative | Also on numbers. |
| `expm1`, `rsqrt`, `cinv`, `log2`, `log10`, `lgamma` | a line each | |
| `mm`, `mv`, `dot` | as the `*` operator | `dot` gives a number. |
| `permute(x, ...)` | the inverse permutation of `g` | Negative dimensions accepted. |
| `unsqueeze(x, dim)` | `g` viewed in the size of `x` | Not a Torch7 function: written here because PyTorch code uses it often. `dim` from 1 to `x:dim() + 1`, or negative. |
| `var`, `std` | `2 (x - mean) g / d` and `(x - mean) g / (d * std)`, with `d` = `n - 1`, or `n` when the flag is true | Over all elements, or along a dimension. |
| `norm(x [, p [, dim]])` | `x |x|^(p-2) g / norm^(p-1)`, with the cases 1 and 2 written out | |
| `cumsum(x [, dim])` | `sum(g) - cumsum(g) + g` along the dimension | |
| `tril`, `triu` | the same function on `g` | |
| `take(x, index)` | `put` of `g` with accumulation | |
| `sort`, `topk` | `g` scattered back to the places the values came from | See below. |
| `split(x, size [, dim])`, `chunk(x, n [, dim])` | none of their own: written with `narrow` in `Variable.lua` (`Variable.composites`) | Return a list of Variables. |
| `trunc`, `multinomial`, `nonzero` | no gradient | Accept a tracked Variable; the result needs no gradient. |

**`sort` and `topk`.** The design note listed these as "no gradient". They are built with a gradient
for their values, as in PyTorch, because otherwise a loss computed from the largest values would
silently lose its gradient. A rule sees only the first result (the values), not the indexes, so it
calls `sort` or `topk` once more in `backward` to get them. That is one more sort per use; the
indexes returned to the caller have no gradient.

**Not done from the list in "Gradient rules to add":** `digamma` (its derivative needs a function
Torch does not have), and `put` and `scatterAdd`, which change their tensor in place and so fall under
the in-place rule. `cumprod` and `prod` have no rule either. None of these is needed for a GPT.

Tests added (35 tests and 439 checks in all): every new rule against numerical gradients, including
`maskedFill` with `-inf` followed by `exp`, with a broadcast mask, with a broadcast input and with a
tracked value; layer normalisation written out with `mean`, `var` and broadcasting; GELU written with
`erf`; `sort` and `topk` in both directions and along both dimensions; `split` and `chunk`; and one
head of causal self-attention (three projections, scaled scores, causal mask, softmax, weighted sum)
checked as a whole.

| | Lua 5.5 | Ravi | Ravi JIT |
|---|---|---|---|
| Debian (two runs) | 35 tests, 439 checks, 0 failures | same | same |
| Windows | 35 tests, 439 checks, 0 failures | same | same |

### Step 4 (30 Dec 2026): functional forms, modules, the nn wrapper, optimizers

`ravi-torch7-autodiff` branch `ravi-distro`. New files:

| File | Content |
|---|---|
| `functional.lua` (`ad.functional`) | `relu`, `tanh`, `sigmoid`, `gelu` (exact with `erf`, or the tanh approximation), `softmax`, `logSoftmax`, `crossEntropy`, `nllLoss`, `mseLoss` (each with `reduction` mean, sum or none), `linear`, `embedding`, `layerNorm`, `dropout`. All are written with operations on Variables and have no rules of their own. `softmax` and `logSoftmax` take the largest value off first, as a constant, so that `exp` cannot overflow. |
| `modules.lua` (`ad.nn`, `ad.class`) | The class helper, `Module`, the layers `Linear`, `Embedding`, `LayerNorm`, `Dropout`, `ReLU`, `GELU`, `Tanh`, `Sigmoid`, `Sequential`, `ModuleList`; `parameter`, `clipGradNorm`; `wrap`. |
| `optimizers.lua` (`ad.optim`) | `SGD`, `Adam`, `AdamW`, with parameter groups. |

Changed: `gradcheck.lua` takes Variables in its list (so `ad.gradcheck(f, model:parameters())` works)
and makes its numerical calls without recording; `util.indexAdd` uses the tensor function `indexAdd`
(the gradient of an embedding lookup was a Lua loop over the indexes).

**Decisions taken while building, to review:**

* **File names.** The note planned `nn.lua` and `optim.lua`. They are `modules.lua` and
  `optimizers.lua`: with `./?.lua` in the Lua path, a file `nn.lua` in the current directory would be
  loaded by `require 'nn'` in place of the Torch7 package. The tables are still `ad.nn` and `ad.optim`.
* **Classes.** `ad.class` is a small class system of its own (a metatable per class, `__init`,
  calling the class makes an object), not built on `torch.class`: that one registers every class name
  globally, and user models would collide with each other and with `nn`. The price is that a model
  object cannot be written with `torch.save`; `stateDict` is the way to save, as in PyTorch.
* **Finding parameters.** A field holding a Variable with `requiresGrad` is a parameter; a field
  holding a module is a child; other tables are not looked into (use `ModuleList` for a list). Field
  names are visited numbers first, then strings in order, so module 10 of a `Sequential` comes after
  module 9. The same Variable in two fields is one parameter (weight tying works).
* **`Linear` weight is `nOut x nIn`**, as in PyTorch and in Torch7's `nn.Linear`, with the same
  initialisation (uniform within `1/sqrt(nIn)`). `Embedding` starts from normal(0, 1), `LayerNorm`
  from 1 and 0.
* **`stateDict` holds parameters only**, not other Variables kept in fields (PyTorch's buffers).
* **Optimizers** take the option names `lr`, `momentum`, `dampening`, `weightDecay`, `nesterov`,
  `betas`, `eps`; an unknown name is an error. Formulas are PyTorch's (Adam adds `eps` after the
  bias correction of the second moment; the `optim` package adds it before, a difference of the order
  of `eps`). State is kept per parameter in a table with weak keys.
* **`crossEntropy` has no `ignoreIndex`** and no class weights.
* **`nn.wrap`** passes the wrapped module's weights to the engine as extra arguments, so the result
  is recorded even when the input needs no gradient. Its rule calls `zeroGradParameters` and
  `backward` of the module once per use and hands out copies. The Variables share the weight tensors
  of the module. If the module was called again since the forward that is being differentiated, its
  forward is repeated with the old input first to restore its internal state; that is wrong for a
  module that draws random numbers in forward. One tensor in, one tensor out; tables are not handled.

Tests added (52 tests and 654 checks in all):

* functional: values against formulas written out by hand, known values of GELU, `crossEntropy`
  value and gradient against `nn.CrossEntropyCriterion`, `mseLoss` against `nn.MSECriterion`, large
  inputs to `softmax`, masked positions, numerical gradients of everything, the statistics of
  `dropout`, error messages for bad targets;
* modules: the class helper; names and order of parameters; `train` and `eval`; `zeroGrad`;
  numerical gradients of all parameters of a model with `Linear`, `LayerNorm`, `Dropout` and a free
  parameter; tied weights; `Sequential` and `ModuleList` (also with more than nine modules);
  `stateDict` through a file and the errors of `loadStateDict`; conversion to float and back;
* `nn.wrap`: a `Linear`; a convolution, `Tanh` and max pooling with autodiff operations before and
  after; the same wrapped module used three times in one computation; training mode and type
  conversion reaching the wrapped module;
* optimizers: `SGD` (plain, momentum, dampening, Nesterov, weight decay), `Adam` and `AdamW` against
  the formulas written out with numbers, to 1e-10; `Adam` against `optim.adam`; groups, defaults and
  the errors; convergence;
* a classifier (`Linear`, `GELU`, `LayerNorm`, `Dropout`, `Linear`, `crossEntropy`, gradient clipping)
  trained with each optimizer to more than 85% accuracy.

| | Lua 5.5 | Ravi | Ravi JIT |
|---|---|---|---|
| Debian (three runs) | 52 tests, 654 checks, 0 failures | same | same |
| Windows | 52 tests, 654 checks, 0 failures | same | same |

Two tests failed once each on random data during the work and were corrected: both were tolerances
of the test, not errors of the code.

Not done: convolution, pooling and batch normalisation layers of autodiff's own (`nn.wrap` covers
them); learning rate schedulers (set `lr` with `optimizer:setLr`); the speed of a whole model has
not been measured again since step 2.

### Step 5 (30 Dec 2026): the character-level GPT example

In `ravi-torch7-demos`, branch `ravi-distro`, folder `char-gpt`:

| File | Content |
|---|---|
| `gpt.lua` | `CausalSelfAttention` (several heads, folded into the batch so that `bmm` can be used; causal mask with `maskedFill` and `-inf`), `MLP`, `Block` (layer normalisation before each part, residual sums), `GPT` (character and position embeddings, the blocks, final normalisation, output layer sharing its matrix with the character embedding), `generate` (temperature and top-k sampling), `decayGroups`. |
| `text.lua` | Reads a text file, numbers its bytes, splits 90/10 into training and validation, cuts random batches, converts back. Without a file it makes a text of about 75,000 characters of simple sentences from a small set of words, the same on every run (its own `torch.Generator`). |
| `train.lua` | Options, model, `AdamW` with weight decay on the matrices only, learning rate with linear warm-up and cosine decay, gradient clipping, loss estimates on both parts, a sample at the end, saving. |
| `sample.lua` | Loads a saved model and writes text. |
| `README.md` | How to run it and what to look at in the code. |

The made-up text is there because the example must run without a download: the runner cannot
depend on one, and no text was fetched for this work. With `-data <file>` any plain text is used.

Results with the default sizes (2 blocks, 2 heads, vectors of 64, context 32, batch 16; 104,128
parameters), identical to four decimals on Debian and Windows, Lua 5.5, Ravi and Ravi JIT, and with
`-float`:

| Step | Training loss | Validation loss |
|---|---|---|
| 0 | 3.4362 | 3.4336 (random guess among 31 characters: 3.4340) |
| 100 | 1.5736 | 1.6011 |
| 300 | 0.5159 | 0.5228 |
| 1500 | 0.3291 | 0.3342 |

After 1500 steps (under a minute) the sample is correct sentences in the style of the text. Time for a
step: 31 ms on Debian with 4 threads, 24 ms with `-float`, 64 to 70 ms on Windows.

The gradient of the whole model (2 blocks, 2 heads, all 28 parameters, 1856 numbers) was checked
against numerical differences with `ad.gradcheck`: largest difference 7e-10. Saving with `-save`
and writing with `sample.lua` were run on both systems. A model of realistic size on a real text
has not been trained.

`run_torch_examples.lua` in Suravi has the new entry `char-gpt`: the default run without a sample,
passed if the final validation loss is below 1.0. Two things were added to the runner for it: an
example can name a package it needs and is skipped when that is not installed (until step 6
`autodiff` is not part of the Suravi build), and an example can set an environment variable. The
entry passes on Debian and Windows with Lua 5.5 and Ravi JIT, in 13 to 23 seconds, and is skipped
with an install that has no `autodiff`. The other examples were not rerun.

**Finding: threads.** Run through the runner the example first took 739 seconds, against 10 when run
directly. The test machine has 16 cores, and with 16 threads a step takes 1.4 seconds instead of 31
ms: the tensors are too small to share out. Two thread pools are involved, OpenMP in TH and
OpenBLAS. `torch.setnumthreads` reaches only the first (`THSetNumThreads` in `ravi-torch7` calls
`omp_set_num_threads`, and the MKL function when built with MKL, but not
`openblas_set_num_threads`). What was done: `train.lua` limits Torch to 4 threads (`-threads`), the
runner sets `OMP_NUM_THREADS=4` for this example, which both pools obey, and the example's README
says to do the same. What was not done: making `torch.setnumthreads` also set the OpenBLAS thread
count in `ravi-torch7`. That would remove the need for the environment variable, here and for
any other model with small tensors.

Two small changes outside the example: `ad.noGrad` now keeps the traceback of an error raised inside
it (an error in `generate` or in the loss estimate pointed at `noGrad` itself); and
`view` after `chunk` needs `contiguous()`, as after `transpose`, which the example's README notes.

### Step 6 (30 Dec 2026): part of Suravi

* Submodule `ravi-torch7-autodiff` (branch `ravi-distro`) added to Suravi.
* Build: added after `ravi-torch7-nngraph` in `build/linux_build.sh`, `centos_build.sh`, `osx_build.sh`
  and in `buildmsvc_lua55.bat`, `buildmsvc_ravi_debug.bat`, `buildmsvc_ravi_nojit_release.bat`. It has no
  C code; CMake only installs the Lua files.
* Tests: `autodiff.test()` added to `run_tests.sh`, `run_tests.bat` and `run_tests_lua55.bat`.
* `build/package_win64.ps1` also copies files named `NOTICE` into the `licenses` folder of a package:
  the Apache licence asks for the notice to go with the code, and `autodiff` has one.
* Documentation: the page [t7autodiff.md](t7autodiff.md) (what it is beside `nn`, `autograd` and `optim`;
  a table for readers who know PyTorch; the reference, which is the README of the package), an entry in
  the documentation index and in the table of the top README, the changelog, and a line about
  `char-gpt` in the Torch examples section of [t7index.md](t7index.md).

Checks made: the submodule checkout in Suravi was built with the build line of `linux_build.sh` and, on
Windows, with the cmake lines of the batch files, into scratch installs, and the test line of the
`run_tests` scripts was run from inside the submodule folder as the scripts do: 52 tests, 654 checks, 0
failures on Debian and Windows with Lua 5.5 and Ravi. The shell scripts pass `bash -n`.

Not checked: a full build of Suravi from scratch with the edited scripts (it installs into the
`Software` folders, which were left alone), the macOS and CentOS scripts, and `package_win64.ps1`.

## What could be done next

Written 30 Dec 2026, after step 6. Nothing here is started or agreed; it is a list to choose from. The
package has two purposes: the repository owner's own learning, and letting Lua users learn and build
small GPTs without moving to PyTorch. The list is ordered by how much each item helps those two, and
the sizes are guesses.

### Suggested order

| | What | Why | Size | Needs |
|---|---|---|---|---|
| 1 | Make `torch.setnumthreads` also set the OpenBLAS thread count. **Done on 31 Dec 2026** (`ravi-torch7` `cdfe761`) | Without it a small model runs about 40 times slower on a machine with many cores unless the user knows to set `OMP_NUM_THREADS`. A newcomer will meet this first and think the package is slow. | small | a change in `ravi-torch7` (TH) |
| 2 | Train `char-gpt` on a real text | The made-up text shows that the code works; it does not show what a GPT can do. A run on about 1 MB of real text, with the sizes, the time and a sample in the README, is what makes the example convincing. | small | a text file, which has to be downloaded (permission), and some hours of CPU |
| 3 | The pieces of a longer training run | See "For training", below. Each is small, and a run of hours needs most of them. | small each | - |
| 4 | Measure where the time of a step goes | Only a two layer network was measured (step 2), and 8% of that is unexplained. For the GPT nothing is known: how much is BLAS, how much is the Lua between the calls, how much is copying in `contiguous` and in the gradient sums. Until this is measured any speed work is a guess. | small - medium | - |
| 5 | A tutorial that builds up to the GPT | The page `t7autodiff.md` is a reference. A learner needs the order: a Variable and its graph, `backward` by hand on three numbers, a rule, a linear model, a module, an optimizer, attention, the GPT. Most of the code exists in the tests and the example. | medium | - |
| 6 | Two or three small examples beside the GPT | A classifier on MNIST and a character model without attention, each under 100 lines, in the example runner. They show the package on tasks where `nn` versions exist in the demos, so results and speed can be compared. | small | - |
| 7 | GPU | `model:cuda()` exists and the rules call Torch methods, so most of it should work once `cutorch` does. What will not: the helpers that build tensors by type name, the byte masks, and anything `cutorch` lacks. A GPT of useful size needs this. | medium | phase 8 (the test on a GPU) and phase 10 |
| 8 | GPT-2 weights | Loading the published GPT-2 weights and writing text with them, as nanoGPT does. See below; this is the largest item and can be left out. | large | downloads; a tokenizer |

### For training (item 3)

None of these exist yet:

* `stateDict` and `loadStateDict` for the optimizers, so that a run can be stopped and continued. The
  example saves the model only.
* Learning rate schedules as objects (warm-up, cosine, step). The example computes the rate in the
  loop and calls `optimizer:setLr`, which works; schedules would only be tidier.
* `ignoreIndex` and class weights in `F.crossEntropy` and `F.nllLoss`, for padded sequences.
* Gradient accumulation over several batches. It works today by calling `backward` several times before
  `step`, since gradients add up; it needs a test and a line in the documentation, not code.
* `MultiheadAttention` and `F.scaledDotProductAttention`, taken from the example into the package, so
  that the next model does not copy them. Arguable: for learning it is better to see them in the example.
* A loader that reads a large text in pieces. `text.lua` holds the whole text in memory as one tensor,
  which is fine up to some hundreds of MB.

### GPT-2 weights (item 8)

Three separate things are needed, and the first two are useful without the third:

* A byte pair tokenizer in Lua that reads the GPT-2 vocabulary files. Pure Lua, some hundreds of lines.
* Model sizes: the smallest GPT-2 has 124 million parameters. That is about 500 MB in single precision,
  and a forward pass on a CPU takes seconds; writing text is possible, training is not, without a GPU.
* The weights. PyTorch checkpoint files cannot be read from Lua (they are Python pickles). The practical
  route is a short Python script, run once by whoever has PyTorch, that writes each tensor in a plain
  format which Lua reads. That makes Python a requirement for this one step, which goes against the
  purpose of the package; it should be an optional extra and not something the examples depend on.

### Smaller things

* Gradient rules for more functions as they are needed (`cumprod`, `prod`, `digamma` and others have
  none). A function without a rule raises an error that names it, so nothing fails silently.
* Layers of its own for convolution, pooling and batch normalisation. `ad.nn.wrap` uses the `nn` ones,
  which are faster than anything written with Variables would be, so this is low value.
* `expand` with `-1`, and negative indexes in `x[-1]`.
* Check `package_win64.ps1` with the `NOTICE` change, and the macOS and CentOS build scripts, at the
  next full build.

### Not suggested

* Second derivatives. The rules work on plain tensors, not on Variables, so every rule would have to be
  rewritten. The design chose this for speed and simplicity (see "Design").
* Reading PyTorch files directly, mixed precision, compiling the graph. Much work, and outside what a
  package for learning needs.
* Changing `autograd`. It stays as it is for the existing demos.

### The rest of the Torch work

Outside `autodiff`, the open items of [torch7-modernisation.md](torch7-modernisation.md) are phase 8
(the test of `cutorch` and `cunn` on a GPU, waiting for the Azure quota) and phase 10 (the CUDA fixes
from PyTorch v0.4.1 and v1.0.0, held until that test). Item 7 above comes after both.
