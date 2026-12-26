local torch = require 'torch'
torch.setnumthreads(1)
torch.manualSeed(12345)
math.randomseed(12345)
local originalRun = torch.Tester.run
local failed = false
torch.Tester.run = function(self, names)
  local ok, result = pcall(originalRun, self, names)
  if not ok then
    failed = true
    print('SUITE FAILED: ' .. tostring(result))
  end
  return 0
end
local source = assert(os.getenv('AUTOGRAD_TEST_SOURCE'))
arg = {}
dofile(source)
if failed then os.exit(1) end
