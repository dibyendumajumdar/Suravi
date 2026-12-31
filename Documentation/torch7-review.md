# Torch7 modernization, autodiff and character GPT review

Focused CPU review of the TH tensor wrappers, selected new nn modules, autodiff
and the character GPT. Tested on Debian under WSL using existing Suravi installs.
The installed Ravi autodiff Lua sources matched the workspace. This was not a
fresh build, a review of every ported kernel or a GPU test.

## 1. A numerical gradient check can pass with non-finite values

[gradcheck.lua](../ravi-torch7-autodiff/gradcheck.lua#L89) reduces the relative
error with math.max. A NaN as the second operand can leave the running maximum
unchanged. Even an undefined numerical derivative can report zero error.

```lua
local ad = require 'autodiff'
print(ad.gradcheck(function(x) return x:sqrt() end, {torch.Tensor{0}}))
```

Ravi prints true and 0. The negative perturbation is outside the domain.
A passing check should require finite values on both sides and finite derivatives.
The next example shows this also affects a smooth function.

## 2. Fractional norm backward produces NaN at zero components

```lua
local ad = require 'autodiff'
local x = ad.variable(torch.Tensor{0,1}, {requiresGrad=true})
x:norm(1.5):backward()
print(x.grad[1], x.grad[2])
print(ad.gradcheck(function(v) return v:norm(1.5) end, {torch.Tensor{0,1}}))
```

Expected (0, 1). Actual (NaN, 1). The vector has norm 1 and the derivative
exists. [rules.lua](../ravi-torch7-autodiff/rules.lua#L671) evaluates
0 times 0 raised to -0.5. The dimension-specific rule uses the same expression.
The checker returns true with error about 2.68e-11 on Lua 5.5 and Ravi, including JIT.

## 3. A failed numerical evaluation leaves a parameter perturbed

```lua
local ad = require 'autodiff'
local t = torch.Tensor{1}
local ok = pcall(ad.gradcheck, function(x)
   assert(x.data[1] <= 1)
   return x:sum()
end, {t})
print(ok, t[1])
```

Ravi prints false and 1.000001. [gradcheck.lua](../ravi-torch7-autodiff/gradcheck.lua#L84)
restores the recording flag on error but never reaches the assignment restoring
the input. A caller catching this error can continue training with changed weights.

## 4. Tensor put with overlapping storage

```lua
require 'torch'
local a = torch.Tensor{1,2,3}
a:put(torch.LongTensor{3,2,1}, a)
print(a)
```

The result is (1,2,1). A copy of the original source gives (3,2,1).
[TH put](../ravi-torch7/lib/TH/generic/THTensorMath.c#L453) can reuse a contiguous
source, so an earlier write changes a later read. The overlap contract needs
clarification. Rejecting overlap would also avoid silent corruption. The ordinary
autodiff take backward uses a separate destination.

## 5. EmbeddingBag accepts an invalid first offset and uses stale gradients

```lua
require 'nn'
local e = nn.EmbeddingBag(3,1,'sum')
local i = torch.LongTensor{1,2,3}
for _, start in ipairs{1,2} do
   e:zeroGradParameters()
   local t = {i, torch.LongTensor{start}}
   e:forward(t)
   e:backward(t, torch.ones(1,1))
   print(start, e.gradWeight[1][1])
end
```

Both calls give gradient 1 for the first entry. The second input violates
the documented first-offset requirement. [EmbeddingBag.lua](../ravi-torch7-nn/EmbeddingBag.lua#L33)
accepts it, skips the first row when filling the reused gradient buffer and
passes the entire buffer to LookupTable. This concerns malformed input only.

## 6. BCEWithLogitsCriterion loses the small positive loss

```lua
require 'nn'
local c = nn.BCEWithLogitsCriterion()
print(c:forward(torch.Tensor{40}, torch.Tensor{1}))
print(c:forward(torch.Tensor{-40}, torch.Tensor{0}))
```

The symmetric cases give 0 and 4.24835e-18 in double precision.
[BCEWithLogitsCriterion.lua](../ravi-torch7-nn/BCEWithLogitsCriterion.lua#L50)
adds the tiny log1p term to 40 before subtracting 40. This has small absolute impact.

## Character GPT

On Debian Lua 5.5, Ravi and Ravi JIT auto (thresholds 1,1), the autodiff suite
passed 52 tests and 654 assertions per mode. A separate evaluation-mode model
with two heads, one block, width 4 and vocabulary 5 gave maximum gradient
error 2.49e-10 or less across 288 parameters. Ravi also passed an explicit
finite-gradient check. Changing the last token did not affect earlier logits.
Loading the state into a fresh model gave identical logits and preserved the
shared embedding and output weight. Top-k generation crossed the context limit.

Run from ravi-torch7-demos/char-gpt with a fresh checkpoint path.

```sh
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 ravi train.lua -iters 40 -nLayer 1 -nHead 2 -nEmbd 16 -blockSize 8 -batchSize 8 -evalBatches 5 -sample 0 -float -save model.t7
ravi sample.lua model.t7 -n 16 -topK 3
```

Validation loss went from 3.4396 to 2.9495 on synthetic text. Sampling from
the saved checkpoint worked. This short run checks training and serialization.

Two input errors surface deep in Torch. A 1,020-byte corpus passes text.load
but leaves 102 validation bytes. With blockSize 128, text.batch calls
torch.random with an invalid upper bound. Each split needs at least blockSize + 1
bytes. Sampling with -temperature 0 produces an invalid multinomial distribution.
Both cases were reproduced with Ravi. Neither occurs with the defaults.

## Status on 31 Dec 2026

All six numbered findings are fixed (`ravi-torch7` `a7ab4cf`, `ravi-torch7-nn` `282346e`,
`ravi-torch7-autodiff` `6bf2c9c`), and so are the two input errors of the character GPT
(`ravi-torch7-demos` `d47ab5b`). Each fix has a note in the `bugs` folder of its repository. The
checks made after the fixes are in the progress log of [torch7-modernisation.md](torch7-modernisation.md).
