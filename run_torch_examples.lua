-- Runs the examples in ravi-torch7-tutorials and ravi-torch7-demos that work
-- with the libraries in Suravi, and checks their results. The datasets are
-- small synthetic ones, made on the first run.
--
-- Run it from the top folder of Suravi, with the environment set up:
--    lua run_torch_examples.lua [--data=<folder>] [part of a name]
--    ravi run_torch_examples.lua [off|auto|full] [--data=<folder>] [part of a name]
--
-- With Ravi, the first argument is the JIT mode (default: auto). Ends with exit code 1
-- if an example fails.
--
-- With --data, the examples that use MNIST, CIFAR-10 or the house numbers are run
-- on small parts of the real datasets. The folder can have any of these:
--    mnist.t7.tgz                     or the folder mnist.t7
--    cifar10.t7.tgz                   or the folder cifar-10-batches-t7
--    housenumbers/train_32x32.t7, test_32x32.t7 and optionally extra_32x32.t7
--                                     (see convert_housenumbers.lua)
-- Copies of the scripts and the parts of the datasets go into its subfolder
-- suravi-examples, which can be deleted at any time.

local mode, filter, datafolder = 'auto', nil, nil
for i = 1, #arg do
   if arg[i] == 'off' or arg[i] == 'auto' or arg[i] == 'full' then mode = arg[i]
   elseif arg[i]:find('^%-%-data=') then datafolder = arg[i]:sub(8):gsub('\\', '/'):gsub('(.)/+$', '%1')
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

-- 'needs' is a package without which the example is skipped; 'env' sets an environment
-- variable for it (few threads for a model with small tensors).
-- 'dataset' is the dataset used; 'real' and 'realepochs' replace the check and the epochs
-- when it is the real one. The marks are low, as only a small part of it is used.
local examples = {
   {'getting-started', tutorials, '1_getstarted', 'getstarted.lua', {'basic printing'}, picture = true},
   {'slicing', tutorials, '2_supervised', '--batch A_slicing.lua', {'DoubleTensor of size 5x2'}},
   {'svhn-linear', tutorials, '2_supervised', 'doall.lua -size small -model linear', accuracy(90), 2, dataset = 'housenumbers', real = accuracy(12)},
   {'svhn-linear-margin-asgd', tutorials, '2_supervised', 'doall.lua -size small -model linear -loss margin -optimization ASGD', accuracy(80), 2, dataset = 'housenumbers', real = accuracy(12)},
   {'svhn-linear-cg', tutorials, '2_supervised', 'doall.lua -size small -model linear -optimization CG -batchSize 50', accuracy(90), 2, dataset = 'housenumbers', real = accuracy(12)},
   {'svhn-linear-lbfgs', tutorials, '2_supervised', 'doall.lua -size small -model linear -optimization LBFGS -batchSize 50 -learningRate 1', accuracy(90), 2, dataset = 'housenumbers', real = accuracy(12)},
   {'svhn-mlp-mse', tutorials, '2_supervised', 'doall.lua -size small -model mlp -loss mse -learningRate 0.0001', accuracy(80), 2, dataset = 'housenumbers', real = accuracy(12), realepochs = 1},
   {'svhn-convnet', tutorials, '2_supervised', 'doall.lua -size small -model convnet -type float -learningRate 0.02', accuracy(90), 2, dataset = 'housenumbers', real = accuracy(50), realepochs = 1},
   {'dropout-gradient', tutorials, '5_newmodules', '0_test_dropout.lua', {'module OK'}},
   {'dropout', tutorials, '5_newmodules', '1_dropout.lua', {'mse between'}, picture = true},
   {'data-mnist', tutorials, 'A_datasets', 'mnist.lua', {'visualizing data'}, dataset = 'mnist'},
   {'data-cifar', tutorials, 'A_datasets', 'cifar10.lua', {'visualizing data'}, dataset = 'cifar'},
   {'data-svhn', tutorials, 'A_datasets', 'svhn.lua', {'visualizing data'}, dataset = 'extra'},
   {'perceptron', tutorials, 'coursera_neural_nets/assignment1/solution', 'main.lua', {'# of errors:%s+(%d+)', 0, 0}},
   {'next-word', tutorials, 'coursera_neural_nets/assignment2/solution', 'main.lua 150', {'Final Test CE ([%d.]+)', 3, 4.5}},
   {'next-word-nn', tutorials, 'coursera_neural_nets/assignment2/solution_torch_nn', 'main.lua 150', {'training error = ([%d.]+)', 0, 4.8}},
   {'linear-regression', demos, 'linear-regression', 'example-linear-regression.lua', {'current loss = ([%d.]+)', 0, 2}},
   {'logistic-regression', demos, 'logistic-regression', 'example-logistic-regression.lua', {'0%.016 0%.252 0%.732 | 0%.016 0%.252 0%.732'}},
   {'slicing-demo', demos, 'tensors', '--batch slicing.lua', {'DoubleTensor of size 5x2'}},
   {'profile-linear', demos, 'profiling', 'linear-cpu.lua', {'GFLOP/s:%s+([%d.]+)', 0.01, math.huge}},
   {'profile-convolution', demos, 'profiling', 'conv-cpu.lua', {'GFLOP/s:%s+([%d.]+)', 0.01, math.huge}},
   {'mnist-convnet', demos, 'train-a-digit-classifier', 'train-on-mnist.lua --save results/convnet', accuracy(90), 1, '--epochs', dataset = 'mnist', real = accuracy(80)},
   {'mnist-linear', demos, 'train-a-digit-classifier', 'train-on-mnist.lua --save results/linear --model linear', accuracy(90), 1, '--epochs', dataset = 'mnist', real = accuracy(70)},
   {'mnist-linear-lbfgs', demos, 'train-a-digit-classifier', 'train-on-mnist.lua --save results/lbfgs --model linear --optimization LBFGS --batchSize 200', accuracy(90), 1, '--epochs', dataset = 'mnist', real = accuracy(70)},
   {'cifar-convnet', demos, 'train-on-cifar', 'train-on-cifar.lua -save results/convnet -learningRate 0.01', accuracy(80), 2, dataset = 'cifar', real = accuracy(20)},
   {'cifar-linear', demos, 'train-on-cifar', 'train-on-cifar.lua -save results/linear -model linear', accuracy(80), 2, dataset = 'cifar', real = accuracy(15)},
   {'housenumbers', demos, 'train-on-housenumbers', 'train-on-housenumbers.lua -save results -learningRate 0.01', accuracy(80), 2, dataset = 'housenumbers', real = accuracy(50), realepochs = 1},
   {'faces', demos, 'train-face-detector', 'run.lua --save results --learningRate 0.05', accuracy(90), 4, '--epochs'},
   {'char-gpt', demos, 'char-gpt', 'train.lua -sample 0', {'final validation loss: ([%d.]+)', 0, 1.0}, needs = 'autodiff', env = 'OMP_NUM_THREADS=4'},
}

-- 'env' is NAME=value, set for the command only
local function run(folder, script, env)
   local set = ''
   if env then set = windows and ('set ' .. env .. '&& ') or (env .. ' ') end
   local command = (windows and 'cd /d "' or 'cd "') .. folder .. '" && ' .. set .. '"' .. interpreter .. '" ' .. script .. ' 2>&1'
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

-- Makes the folder suravi-examples with copies of the scripts and with parts of
-- the real datasets. Returns the folder and the names of the datasets found.
local function realdata(from)
   require 'torch'
   require 'paths'
   local work = from .. '/suravi-examples'
   local found = {}

   local function copy(folder)
      paths.mkdir(work .. '/' .. folder)
      for name in paths.files(folder) do
         local path = folder .. '/' .. name
         if paths.dirp(path) then
            if name:sub(1, 1) ~= '.' and not name:find('t7$') and name ~= 'housenumbers' and name ~= 'results' then copy(path) end
         elseif name:find('%.lua$') then
            local file = assert(io.open(path, 'rb'))
            local text = file:read('a')
            file:close()
            file = assert(io.open(work .. '/' .. path, 'wb'))
            file:write(text)
            file:close()
         end
      end
   end

   -- saves the first n examples of a file; 'dims' has the dimension of the examples for each field
   local function part(source, targets, n, dims)
      local missing = {}
      for _, target in ipairs(targets) do
         if not paths.filep(work .. '/' .. target) then table.insert(missing, work .. '/' .. target) end
      end
      if #missing == 0 then return end
      local data = torch.load(source, 'ascii')
      for field, dim in pairs(dims) do
         data[field] = data[field]:narrow(dim, 1, math.min(n, data[field]:size(dim))):clone()
      end
      for _, target in ipairs(missing) do
         local dir = paths.dirname(target)
         if not paths.dirp(dir) then paths.mkdir(dir) end
         torch.save(target .. '.tmp', data, 'ascii')
         assert(os.rename(target .. '.tmp', target))
      end
   end

   -- finds a folder, after unpacking the archive if there is only that
   local function find(name, archive)
      if paths.dirp(from .. '/' .. name) then return from .. '/' .. name end
      local unpacked = work .. '/unpacked'
      if not paths.dirp(unpacked .. '/' .. name) then
         if not paths.filep(from .. '/' .. archive) then return nil end
         if not paths.dirp(unpacked) then paths.mkdir(unpacked) end
         local command = (windows and 'cd /d "' or 'cd "') .. unpacked .. '" && tar xzf ../../' .. archive
         if not os.execute(command) then error('cannot unpack ' .. archive) end
      end
      return unpacked .. '/' .. name
   end

   if not paths.dirp(work) then paths.mkdir(work) end
   for _, repo in ipairs{tutorials, demos} do paths.mkdir(work .. '/' .. repo) end
   for _, folder in ipairs{tutorials .. '/suravi', tutorials .. '/2_supervised', tutorials .. '/A_datasets', demos .. '/suravi',
                           demos .. '/train-a-digit-classifier', demos .. '/train-on-cifar', demos .. '/train-on-housenumbers'} do
      copy(folder)
   end

   local source = find('mnist.t7', 'mnist.t7.tgz')
   if source then
      found.mnist = true
      for name, n in pairs{train = 2000, test = 1000} do
         local file = '/mnist.t7/' .. name .. '_32x32.t7'
         part(source .. '/' .. name .. '_32x32.t7',
              {tutorials .. '/A_datasets' .. file, demos .. '/train-a-digit-classifier' .. file}, n, {data = 1, labels = 1})
      end
   end
   source = find('cifar-10-batches-t7', 'cifar10.t7.tgz')
   if source then
      found.cifar = true
      for _, name in ipairs{'data_batch_1', 'data_batch_2', 'data_batch_3', 'data_batch_4', 'data_batch_5', 'test_batch'} do
         local file = '/cifar-10-batches-t7/' .. name .. '.t7'
         part(source .. '/' .. name .. '.t7', {tutorials .. '/A_datasets' .. file, demos .. '/train-on-cifar' .. file},
              name == 'test_batch' and 500 or 200, {data = 2, labels = 2})
      end
   end
   source = from .. '/housenumbers/'
   if paths.filep(source .. 'train_32x32.t7') and paths.filep(source .. 'test_32x32.t7') then
      found.housenumbers = true
      for name, n in pairs{train = 2500, test = 500, extra = 100} do
         local file = name .. '_32x32.t7'
         if paths.filep(source .. file) then
            part(source .. file, {tutorials .. '/A_datasets/housenumbers/' .. file, tutorials .. '/2_supervised/' .. file,
                                  demos .. '/train-on-housenumbers/' .. file}, n, {X = 1, y = 2})
            if name == 'extra' then found.extra = true end
         end
      end
   end
   return work, found
end

local top, found = '', nil
if datafolder then
   local folder
   folder, found = realdata(datafolder)
   top = folder .. '/'
   if not next(found) then
      io.stderr:write('no datasets found in ', datafolder, '\n')
      os.exit(1)
   end
end

for _, repo in ipairs(datafolder and {} or {tutorials, demos}) do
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
   if filter and not name:find(filter, 1, true) or datafolder and not example.dataset then
      -- not selected
   elseif datafolder and not found[example.dataset] then
      count = count + 1
      print(string.format('%-6s %-26s       dataset not found', 'skip', name))
   elseif example.picture and not pictures then
      count = count + 1
      print(string.format('%-6s %-26s       needs JPEG or PNG support in the image package', 'skip', name))
   elseif example.needs and not package.searchpath(example.needs, package.path) then
      count = count + 1
      print(string.format('%-6s %-26s       needs the package %s', 'skip', name, example.needs))
   else
      count = count + 1
      if datafolder then
         test = example.real or test
         epochs = example.realepochs or epochs
      end
      local up = ('../'):rep(select(2, folder:gsub('/', '')) + 1)
      if epochs then script = script .. ' ' .. (option or '-epochs') .. ' ' .. epochs end
      local start = os.time()
      local ok, code, output = run(top .. repo .. '/' .. folder, up .. 'suravi/run.lua --jit=' .. mode .. ' ' .. script, example.env)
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

print(string.format('%s: %d examples, %d failed', ravi and 'JIT ' .. mode or _VERSION, count, failed))
os.exit(failed == 0 and count > 0 and 0 or 1)
