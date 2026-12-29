-- Runs the examples in ravi-torch7-tutorials and ravi-torch7-demos that work
-- with the libraries in Suravi, and checks their results. The datasets are
-- small synthetic ones, made on the first run.
--
-- Run it from the top folder of Suravi, with the environment set up:
--    ravi run_torch_examples.lua [off|auto|full] [part of a name]
--
-- The first argument is the JIT mode (default: auto). Ends with exit code 1
-- if an example fails.

local mode, filter = 'auto', nil
for i = 1, #arg do
   if arg[i] == 'off' or arg[i] == 'auto' or arg[i] == 'full' then mode = arg[i]
   else filter = arg[i] end
end

local windows = package.config:sub(1, 1) == '\\'
local i = -1
while arg[i - 1] do i = i - 1 end
local interpreter = arg[i]

local tutorials, demos = 'ravi-torch7-tutorials', 'ravi-torch7-demos'

-- Checks: the last value captured by the pattern must be in the given range,
-- or, without a range, the pattern must be found.
local function accuracy(min) return {'global correct: ([%d.]+)%%', min, 100} end

local examples = {
   {'getting-started', tutorials, '1_getstarted', 'getstarted.lua', {'basic printing'}, picture = true},
   {'slicing', tutorials, '2_supervised', '--batch A_slicing.lua', {'DoubleTensor of size 5x2'}},
   {'svhn-linear', tutorials, '2_supervised', 'doall.lua -size small -model linear', accuracy(90), 2},
   {'svhn-linear-margin-asgd', tutorials, '2_supervised', 'doall.lua -size small -model linear -loss margin -optimization ASGD', accuracy(80), 2},
   {'svhn-linear-cg', tutorials, '2_supervised', 'doall.lua -size small -model linear -optimization CG -batchSize 50', accuracy(90), 2},
   {'svhn-linear-lbfgs', tutorials, '2_supervised', 'doall.lua -size small -model linear -optimization LBFGS -batchSize 50 -learningRate 1', accuracy(90), 2},
   {'svhn-mlp-mse', tutorials, '2_supervised', 'doall.lua -size small -model mlp -loss mse -learningRate 0.0001', accuracy(80), 2},
   {'svhn-convnet', tutorials, '2_supervised', 'doall.lua -size small -model convnet -type float -learningRate 0.02', accuracy(90), 2},
   {'dropout-gradient', tutorials, '5_newmodules', '0_test_dropout.lua', {'module OK'}},
   {'dropout', tutorials, '5_newmodules', '1_dropout.lua', {'mse between'}, picture = true},
   {'data-mnist', tutorials, 'A_datasets', 'mnist.lua', {'visualizing data'}},
   {'data-cifar', tutorials, 'A_datasets', 'cifar10.lua', {'visualizing data'}},
   {'data-svhn', tutorials, 'A_datasets', 'svhn.lua', {'visualizing data'}},
   {'perceptron', tutorials, 'coursera_neural_nets/assignment1/solution', 'main.lua', {'# of errors:%s+(%d+)', 0, 0}},
   {'next-word', tutorials, 'coursera_neural_nets/assignment2/solution', 'main.lua 150', {'Final Test CE ([%d.]+)', 3, 4.5}},
   {'next-word-nn', tutorials, 'coursera_neural_nets/assignment2/solution_torch_nn', 'main.lua 150', {'training error = ([%d.]+)', 0, 4.8}},
   {'linear-regression', demos, 'linear-regression', 'example-linear-regression.lua', {'current loss = ([%d.]+)', 0, 2}},
   {'logistic-regression', demos, 'logistic-regression', 'example-logistic-regression.lua', {'0%.016 0%.252 0%.732 | 0%.016 0%.252 0%.732'}},
   {'slicing-demo', demos, 'tensors', '--batch slicing.lua', {'DoubleTensor of size 5x2'}},
   {'profile-linear', demos, 'profiling', 'linear-cpu.lua', {'GFLOP/s:%s+([%d.]+)', 0.01, math.huge}},
   {'profile-convolution', demos, 'profiling', 'conv-cpu.lua', {'GFLOP/s:%s+([%d.]+)', 0.01, math.huge}},
   {'mnist-convnet', demos, 'train-a-digit-classifier', 'train-on-mnist.lua --save results/convnet', accuracy(90), 1, '--epochs'},
   {'mnist-linear', demos, 'train-a-digit-classifier', 'train-on-mnist.lua --save results/linear --model linear', accuracy(90), 1, '--epochs'},
   {'mnist-linear-lbfgs', demos, 'train-a-digit-classifier', 'train-on-mnist.lua --save results/lbfgs --model linear --optimization LBFGS --batchSize 200', accuracy(90), 1, '--epochs'},
   {'cifar-convnet', demos, 'train-on-cifar', 'train-on-cifar.lua -save results/convnet -learningRate 0.01', accuracy(80), 2},
   {'cifar-linear', demos, 'train-on-cifar', 'train-on-cifar.lua -save results/linear -model linear', accuracy(80), 2},
   {'housenumbers', demos, 'train-on-housenumbers', 'train-on-housenumbers.lua -save results -learningRate 0.01', accuracy(80), 2},
   {'faces', demos, 'train-face-detector', 'run.lua --save results --learningRate 0.05', accuracy(90), 4, '--epochs'},
}

local function run(folder, script)
   local command = (windows and 'cd /d "' or 'cd "') .. folder .. '" && "' .. interpreter .. '" ' .. script .. ' 2>&1'
   local pipe = assert(io.popen(command))
   local output = pipe:read('a'):gsub('\r', '\n')
   local ok, _, code = pipe:close()
   return ok, code, output
end

local function check(output, test)
   local value
   for capture in output:gmatch(test[1]) do value = capture end
   if not value then return false, 'expected result not found' end
   if not test[2] then return true, '' end
   local number = tonumber(value)
   return number ~= nil and number >= test[2] and number <= test[3], value
end

if not interpreter:find('[/\\]') then
   interpreter = interpreter -- found through PATH
elseif not (interpreter:find('^[/\\]') or interpreter:find('^%a:')) then
   io.stderr:write('run this with an interpreter from PATH or with its full path\n')
   os.exit(1)
end

for _, repo in ipairs{tutorials, demos} do
   local ok, _, output = run(repo, 'suravi/gendata.lua')
   if not ok then
      io.stderr:write(output, '\ncannot make the datasets in ', repo, '\n')
      os.exit(1)
   end
end

-- image.lena() needs JPEG or PNG support in the image package
local pictures = package.searchpath('libjpeg', package.cpath) or package.searchpath('liblua_png', package.cpath)

local count, failed = 0, 0
for _, example in ipairs(examples) do
   local name, repo, folder, script, test, epochs, option = table.unpack(example, 1, 7)
   if filter and not name:find(filter, 1, true) then
      -- not selected
   elseif example.picture and not pictures then
      count = count + 1
      print(string.format('%-6s %-26s       needs JPEG or PNG support in the image package', 'skip', name))
   else
      count = count + 1
      local up = ('../'):rep(select(2, folder:gsub('/', '')) + 1)
      if epochs then script = script .. ' ' .. (option or '-epochs') .. ' ' .. epochs end
      local start = os.time()
      local ok, code, output = run(repo .. '/' .. folder, up .. 'suravi/run.lua --jit=' .. mode .. ' ' .. script)
      local passed, result = check(output, test)
      if not ok then passed, result = false, 'exit code ' .. tostring(code) end
      print(string.format('%-6s %-26s %3ds  %s', passed and 'ok' or 'FAILED', name, os.time() - start, result))
      if not passed then
         failed = failed + 1
         print(output:sub(-1500))
      end
      io.stdout:flush()
   end
end

print(string.format('JIT %s: %d examples, %d failed', mode, count, failed))
os.exit(failed == 0 and count > 0 and 0 or 1)
