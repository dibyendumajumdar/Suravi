# A PyTorch-like API for autograd: design note

Status: **design only, nothing implemented.** Written 30 Dec 2026.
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
This note describes a layer that gives autograd that interface.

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
local ag = require 'autograd.variable'
local nn, F, optim = ag.nn, ag.functional, ag.optim

local MLP = ag.class('MLP', nn.Module)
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

## What autograd has today

Read from `ravi-torch7-autograd` (branch `ravi-distro`), `src/`:

| Piece | File | Use for this design |
|---|---|---|
| Gradient rules: about 70 functions and the operators, each declared as `module.gradient("name", {fn for arg 1, fn for arg 2, ...})` with the signature `function(g, ans, x, y, ...)` | `gradfuns.lua` | **Reused as they are.** They are the bulk of the value of the package and do not depend on the interface. |
| The declaration mechanism: for each torch function it builds a descriptor (`name`, `fn`, `differentiable`, `unsupported`) and a wrapper that calls an "apply" function, which is passed in from outside | `overload.lua` | **Reused.** The apply function is already a parameter (`overload.install(nodeApply)`), so a second engine can be plugged in. |
| Direct mode: a tape. `DirectTape.funOnly` installs the overloads, runs the user function, uninstalls; `gradOnly` walks the tape backwards | `runtime/direct/` | Not reused, see below. |
| Optimised mode: records once and generates Lua source | `runtime/codegen/` | Not used. It cannot follow branches on data and does not fit the "tensor remembers its history" model. |
| `nn` wrappers, losses, `util` (`logSoftMax`, `logSumExp`, `dropout`, `oneHot`), numerical `gradcheck` | `nnwrapper.lua`, `loss/`, `util.lua`, `gradcheck.lua` | Reused for wrapping existing `nn` layers and for the tests. |

Two properties of the direct mode make it unsuitable as it stands:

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

`ag.variable(tensor, {requiresGrad = true})` makes a leaf. A result requires a gradient if any input
does; otherwise no `gradFn` is stored and the result is an ordinary value in a thin wrapper.

The existing `DirectNode` is close to this (it has `value`, `fun`, `gradFun`, `args`, `argValues`,
`outgrad`) but it registers itself on a tape and has no notion of a leaf that keeps its gradient.
`Variable` is a new, small class and `DirectNode` and the functional `grad` are left untouched, so
everything that works today keeps working.

### 2. The engine: a graph, not a tape

`loss:backward()`:

1. From `loss`, collect every Variable that has a `gradFn`, following `inputs`.
2. Sort by `seq` in descending order. A global counter gives `seq` at creation, so this is a valid
   reverse topological order and needs no separate sort algorithm.
3. Seed the gradient of `loss` with 1 (it must be a scalar, or a gradient is passed in, as in PyTorch).
4. For each node, for each input that requires a gradient, call the rule
   `rules[i](g, ans, table.unpack(argValues))` and add the result to that input's pending gradient.
   This is the inner loop of `DirectTape.gradOnly`, kept as it is, including its special case for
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

This is the main design choice. A Variable is a table, so `x:sum()`, `x + y` and `x[i]` are under our
control through its metatable. `torch.sum(x)` is not: it is a function in the `torch` table that
knows nothing about Variables.

**Option A: keep autograd's overloads installed for good.** Call `overload.install(apply)` once when
the layer is loaded, with an apply function that builds Variables. Then `torch.sum(x)`, `torch.cat{...}`
and every tensor method work on Variables.
Cost: every call of an overloaded torch function in the whole program, also in `nn`, `image` and
user code that never uses Variables, goes through one extra function that scans its arguments.
`defaultUnsupported` only raises an error when a Variable is passed, so plain code keeps working, but
it is a global change made by a `require`.

**Option B: no global change; our own namespace.** Build two tables from the same declarations:
methods for the Variable metatable (`x:sum()`, `x:view(...)`, the operators) and a table `ag.torch`
with the free functions (`ag.torch.cat`, `ag.torch.sum`). `torch.sum(x)` on a Variable is then an
error with a message that points to `x:sum()`.
Cost: `overload.lua` keeps its list of declarations in a local variable; it needs a small accessor
(about 10 lines) so a second consumer can read the descriptors and rules without installing them.

**Recommendation: B, with A available as an opt-in** (`ag.installGlobal()`), for people who want to
paste PyTorch-shaped code that calls `torch.cat` on Variables. B keeps the layer free of side
effects, which matters in a distribution where `nn`, `rnn` and `image` share one `torch` table. Method
style (`x:sum()`) is also the form most PyTorch teaching code uses.

In both options the dispatch does the same thing as `nodeApply` in `DirectTape.lua`: unwrap the
arguments, call the original function, and wrap the result in a Variable with a `gradFn` if any
argument required a gradient and recording is on.

### 4. Modules

`ag.nn.Module` is a base class in the PyTorch shape, not the Torch7 `nn.Module` shape:

* fields assigned in `__init` that are Variables with `requiresGrad` are parameters; fields that are
  Modules are children. Found by walking the object's fields, in sorted key order so the order is stable;
* `model:parameters()` returns a flat list of Variables; `model:namedParameters()` a table by path;
* `model(x)` calls `model:forward(x)` (through `__call`);
* `model:train()`, `model:eval()` set a `training` flag on the tree (for dropout);
* `model:zeroGrad()`;
* `model:stateDict()` and `model:loadStateDict(t)` return and take a table of name to tensor, saved
  with `torch.save`. No attempt is made to read PyTorch's own file format.

`ag.class(name, parent)` is a small helper over `torch.class` so that user code does not need to know
about Torch class names.

Layers to provide, each a few lines over the functional forms below:
`Linear`, `Embedding`, `LayerNorm`, `Dropout`, `Sequential`, `ModuleList`, `ReLU`, `GELU`, `Tanh`,
`Sigmoid`. A convolution and pooling set can follow later.

**Using existing `nn` layers.** `ag.nn.wrap(nnModule)` turns any Torch7 `nn` module into an
`ag.nn.Module`: its forward runs `updateOutput`, and its `gradFn` calls `updateGradInput` and
`accGradParameters`. `nnwrapper.lua` already does this for the functional API. This gives access to
convolutions, pooling, batch normalisation and the rest of `nn` without writing gradient rules for
them, at the price that such a layer is a black box to the engine.

### 5. Functional forms

`ag.functional` (written `F`): `relu`, `gelu`, `tanh`, `sigmoid`, `softmax(x, dim)`,
`logSoftmax(x, dim)`, `crossEntropy(logits, targets)`, `mseLoss`, `nllLoss`, `dropout(x, p, training)`,
`embedding(weight, indexes)`, `layerNorm`, `linear`. Most are compositions of functions that already
have rules (`util.logSoftMax` and the `loss` package are such compositions today). `crossEntropy`
takes class indexes from 1.

### 6. Optimizers

`ag.optim.SGD`, `Adam`, `AdamW`: objects made from a list of parameters and an option table, with
`step()` and `zeroGrad()`. They update `p.data` in place from `p.grad`, with their state (momentum,
moments) in a table keyed by parameter. The formulas are those of the `optim` package; `AdamW` is
`Adam` with decoupled weight decay, which `optim` does not have. The learning rate schedulers added
to `optim` in phase 5 take an optimizer state table and can be adapted with a thin wrapper.

The existing `optim` functions are not used directly: they want one flat parameter vector and a
closure, which is exactly the shape this layer is meant to hide.

### 7. Switching recording off

`ag.noGrad(function() ... end)` runs the function with recording off and restores the previous state
also when the function raises an error. `x:detach()` returns a Variable that shares `data` and has no
history. Sampling from a trained model and optimizer steps use these.

### 8. Rules for in-place changes

PyTorch counts versions of each tensor to detect a gradient made wrong by an in-place change. This
layer does not. The rules are simple instead:

* A Variable that requires a gradient, or has a `gradFn`, has no in-place methods: `x:add(y)` returns a
  new Variable (Torch7's in-place form `x:add(y)` is given the out-of-place meaning, as autograd does
  today for its nodes), and methods with no out-of-place meaning (`zero`, `fill`, `copy`, `resize`)
  raise an error unless called inside `ag.noGrad`.
* `x.data` is the raw tensor. Code that changes it (optimizers, weight initialisation) is on its own.
* `x[i] = v` on a tracked Variable is supported as autograd supports it now (`__internal_set`
  has a rule), and is documented as slow.

### 9. Shapes and broadcasting

Torch7 tensors do not broadcast. PyTorch code relies on it often (`x + bias`, `mask` against
attention scores). Two levels:

* **In this layer (planned):** the binary operators and `add`, `sub`, `cmul`, `cdiv`, `maskedFill`
  on Variables expand their arguments to a common shape by the NumPy rule before calling Torch.
  `expand` is free (no copy) and already has a gradient rule; the gradient for the smaller argument is
  summed back with the existing `unbroadcast` helper in `gradfuns.lua`.
* **In the tensor library:** not planned. It would change the behaviour of all Torch7 code.

### 10. Types and devices

`model:float()`, `model:double()` convert parameters. `model:cuda()` is the same call with
`torch.CudaTensor` and needs nothing special here, since the rules are written against the generic
tensor interface; it depends on the CUDA port (phase 8) and is not part of a first version.

## Gradient rules to add

Rules exist for: `add`, `cmul`, `mul`, `div`, `cdiv`, `pow`, `exp`, `log`, `log1p`, `sqrt`, `tanh`,
`sigmoid`, `sin`, `cos`, `tan`, `sinh`, `cosh`, `abs`, `clamp`, `sum`, `mean`, `min`, `max`, `cmin`,
`cmax`, `view`, `viewAs`, `reshape`, `expand`, `expandAs`, `transpose`, `t`, `squeeze`,
`repeatTensor`, `select`, `narrow`, `index`, `gather`, `scatter`, `cat`, `split`, `clone`, `copy`,
`contiguous`, `bmm`, `baddbmm`, `ger`, `inverse`, the operators (matrix product is the `*` operator),
and indexing.

Needed for a small GPT and missing (checked by name in `gradfuns.lua`):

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

Each new rule gets a numerical check with the existing `gradcheck`.

## How this maps to PyTorch

| PyTorch | Here |
|---|---|
| `torch.tensor(data, requires_grad=True)` | `ag.variable(torch.Tensor(data), {requiresGrad = true})` |
| `x.grad`, `x.data`, `x.requires_grad` | `x.grad`, `x.data`, `x.requiresGrad` |
| `loss.backward()` | `loss:backward()` |
| `x.detach()`, `with torch.no_grad():` | `x:detach()`, `ag.noGrad(function() ... end)` |
| `x @ y`, `x.transpose(1, 2)` | `x * y` or `x:bmm(y)`, `x:transpose(2, 3)` (dimensions from 1) |
| `x.masked_fill(mask, v)` | `x:maskedFill(mask, v)` |
| `nn.Module`, `nn.Linear`, `nn.Embedding`, `nn.LayerNorm` | `ag.nn.Module`, `ag.nn.Linear`, `ag.nn.Embedding`, `ag.nn.LayerNorm` |
| `F.softmax(x, dim=-1)` | `F.softmax(x, x:dim())`; negative dimensions are accepted as a convenience |
| `torch.optim.AdamW(model.parameters(), lr=...)` | `ag.optim.AdamW(model:parameters(), {lr = ...})` |
| `model.state_dict()`, `torch.save` | `model:stateDict()`, `torch.save` |

Not provided: second derivatives, hooks, `torch.compile`, mixed precision, data loaders, loading
PyTorch checkpoint files, distributed training.

## Where the code goes

In `ravi-torch7-autograd`, as new files next to the existing ones, so one `require` away and with no
new package to install:

```
src/variable/init.lua        ag table, noGrad, class helper
src/variable/Variable.lua    the class and its metatable, dispatch
src/variable/engine.lua      backward
src/variable/functional.lua  F
src/variable/nn.lua          Module and the layers, wrap()
src/variable/optim.lua       SGD, Adam, AdamW
src/overload.lua             one accessor added
src/gradfuns.lua             new rules
test/test_variable.lua       tests
examples/gpt-char.lua        the nanoGPT-style example
```

Loaded with `require 'autograd.variable'`. The existing `require 'autograd'` and its `grad` function
do not change.

## Testing

* **Each rule and each `F` function**: numerical gradient against `backward`, using `gradcheck`.
* **Against the functional API**: for a set of functions, `grad(f)` and the Variable form must give
  the same gradients to rounding. This ties the new engine to the one the existing test suite covers.
* **Against `nn`**: `ag.nn.Linear`, `LayerNorm`, `Embedding` and `crossEntropy` against the Torch7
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
three ways (`nn` modules, functional `grad` in direct mode, Variables). If Variables are within about
20% of direct mode the design holds.

Intermediate tensors are allocated on each forward pass, as in direct mode. `nn` modules reuse their
buffers, so `nn` will stay the fastest of the three.

## Steps

| Step | Content | Size |
|---|---|---|
| 1 | Accessor in `overload.lua`; `Variable`, dispatch (option B), engine; tests against the functional API | small - medium |
| 2 | `noGrad`, `detach`, in-place rules, broadcasting for the binary operations; speed measurement | small |
| 3 | Missing gradient rules for GPT (table above) with numerical checks | small |
| 4 | `functional`, `nn.Module` and the layers, `nn.wrap`, `optim` | medium |
| 5 | The character-level GPT example with its data preparation, added to `run_torch_examples.lua` | small - medium |
| 6 | Documentation: a page in `Documentation/` with the mapping table and a short tutorial; changelog | small |

Steps 1 to 3 give something usable for experiments; 4 to 6 give what a learner needs.

## Open questions for the repository owner

1. **Option A or B** for free functions (section 3). The note recommends B with A as an opt-in.
2. **Names**: camelCase as in Torch7 (`zeroGrad`, `requiresGrad`, `crossEntropy`), or PyTorch's own
   snake_case (`zero_grad`) so that code can be copied with fewer edits? The note assumes camelCase.
   Both could be offered through aliases, at the price of two ways to write everything.
3. **Broadcasting** in the Variable operators (section 9): include it, or keep Torch7's strict shapes
   and ask for explicit `expand`? The note assumes it is included.
4. **Dimension numbers**: dimensions count from 1 as everywhere in Torch7. Should negative numbers
   (`-1` for the last) be accepted? The note assumes yes, in the new layer only.
5. **Where the GPT example lives**: in `ravi-torch7-autograd/examples`, or in `ravi-torch7-demos` beside
   the other examples and the planned hand-written `nn` version.
