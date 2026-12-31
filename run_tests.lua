-- Runs the tests of the libraries in Suravi and checks the results against the
-- list of known failures. Ends with exit code 1 if anything unexpected happened:
-- a test that fails and is not listed, or a listed one that passes.
--
-- Run it from the top folder of Suravi, with the environment set up
-- (bin/lua-env or bin/ravi-env of the installation):
--    lua run_tests.lua [options] [part of a suite name ...]
--    ravi run_tests.lua [off|auto|full] [options] [part of a suite name ...]
--
-- With Ravi, off, auto or full sets the JIT mode of the tests; without it the
-- tests run as Ravi starts (the interpreter).
--
-- Options:
--    --list          prints the suites and stops
--    --with=<name>   also runs a suite that is left out by default (luv)
--    --logs=<folder> where the output of each suite goes (default: test-logs)
--    --timeout=<s>   on Linux and macOS, stops a suite after so many seconds
--                    (default 1800; needs the timeout program)
--
-- The output of every suite is kept in the logs folder, one file for each.
--
-- A suite is made of units: the tests of a torch.Tester, the test files of a
-- folder, or the suite as a whole. Known failures are listed by unit:
--    known = { [unit] = condition }   must fail where the condition holds
--    flaky = { [unit] = condition }   may fail where the condition holds
-- A condition is a list of words that must all hold: all, windows, unix,
-- linux, macos, lua, ravi, jit (Ravi with the JIT mode auto or full).

local mode, filters, with, logs, listOnly, timeout = nil, {}, {}, 'test-logs', false, 1800
for i = 1, #arg do
   local a = arg[i]
   if a == 'off' or a == 'auto' or a == 'full' then mode = a
   elseif a == '--list' then listOnly = true
   elseif a:find('^%-%-with=') then with[a:sub(8)] = true
   elseif a:find('^%-%-logs=') then logs = a:sub(8):gsub('\\', '/'):gsub('(.)/+$', '%1')
   elseif a:find('^%-%-timeout=') then timeout = assert(tonumber(a:sub(11)), 'bad --timeout')
   elseif a:find('^%-%-') then io.stderr:write('unknown option ' .. a .. '\n') os.exit(1)
   else filters[#filters + 1] = a end
end

local windows = package.config:sub(1, 1) == '\\'
local isRavi = rawget(_G, 'ravi') ~= nil
if mode and not isRavi then io.stderr:write('off, auto and full are for Ravi\n') os.exit(1) end

local first = -1
while arg[first - 1] do first = first - 1 end
local interpreter = arg[first]
if interpreter:find('[/\\]') and not (interpreter:find('^[/\\]') or interpreter:find('^%a:')) then
   io.stderr:write('run this with an interpreter from PATH or with its full path\n')
   os.exit(1)
end

local lfs = require 'lfs'

local system = 'windows'
if not windows then
   local pipe = io.popen('uname -s 2>/dev/null')
   local name = pipe and pipe:read('l') or ''
   if pipe then pipe:close() end
   system = name == 'Darwin' and 'macos' or 'linux'
end
local facts = {
   all = true, windows = false, linux = false, macos = false, [system] = true, unix = not windows,
   ravi = isRavi, lua = not isRavi,
   jit = isRavi and (mode == 'auto' or mode == 'full'),
}
local function holds(condition)
   for word in condition:gmatch('%S+') do
      if facts[word] == nil then error('unknown word in a condition: ' .. word) end
      if not facts[word] then return false end
   end
   return true
end

local jitInit = { off = 'ravi.jit(false)', auto = 'ravi.auto(true)', full = 'ravi.auto(true,1)' }

------------------------------------------------------------------------------
-- The suites.
--   tester   one command that runs a torch.Tester; units are its tests
--   files    every file is run on its own; units are the files
--   cjson    the cjson test program; units are its numbered tests
--   command  one command; the unit is 'run'; 'expect' must be in its output
-- A file of a 'files' suite may be followed by arguments.
-- 'args' is what follows the interpreter. 'needs' is a package without which
-- the suite is skipped; 'only' is a condition for running it at all;
-- 'optional' suites run only with --with=<name> or when named.
------------------------------------------------------------------------------
local symlinks = 'windows'   -- making a symbolic link needs a privilege there

local suites = {
   { name = 'cjson', kind = 'cjson', folder = 'ravi-cjson/tests', args = 'test.lua', needs = 'cjson',
     known = {
        -- the next ten expect an error from a wrong argument and get none
        ['93 Set encode_number_precision(0) [throw error]'] = 'all',
        ['94 Set encode_number_precision("five") [throw error]'] = 'all',
        ['95 Set encode_keep_buffer(nil, true) [throw error]'] = 'all',
        ['96 Set encode_max_depth("wrong") [throw error]'] = 'all',
        ['97 Set decode_max_depth(0) [throw error]'] = 'all',
        ['98 Set encode_invalid_numbers(-2) [throw error]'] = 'all',
        ['99 Set decode_invalid_numbers(true, false) [throw error]'] = 'all',
        ['100 Set encode_sparse_array("not quite on") [throw error]'] = 'all',
        ['103 Encode (safe) argument validation [throw error]'] = 'all',
        -- the Windows build of cjson answers that NaN and infinity are not supported
        ['65 Set encode_invalid_numbers(true)'] = 'windows',
        ['66 Encode NaN'] = 'windows',
        ['67 Encode +Infinity'] = 'windows',
        ['68 Encode -Infinity'] = 'windows',
     },
     flaky = {
        -- needs utf8.dat, which tests/genutf8.pl makes
        ['80 Decode all UTF-16 escapes (including surrogate combinations)'] = 'all',
     } },

   { name = 'ravi-language', kind = 'files', folder = 'ravi/tests/language', only = 'ravi',
     files = { 'ravi_tests1.ravi', 'defer_tests.ravi' } },
   { name = 'ravi-lua53', kind = 'command', folder = 'ravi/tests/lua53', only = 'ravi',
     args = '-e"_port=1" all.lua', expect = 'final OK' },

   { name = 'torch', kind = 'tester', folder = 'ravi-torch7/test', needs = 'torch',
     args = '-e "require [[torch]] torch.test()"' },
   { name = 'torch-qr', kind = 'tester', folder = 'ravi-torch7/test', needs = 'torch',
     args = '-e "require [[torch]]" test_qr.lua',
     -- Single precision QR. The same four fail on Windows (OpenBLAS) and on macOS arm64
     -- (Accelerate), and pass on Linux (OpenBLAS); the cause is not known.
     known = {
        ['randomMediumQR_inPlace_torch.FloatTensor'] = 'windows',
        ['randomMediumQR_manualInPlace_torch.FloatTensor'] = 'windows',
        ['randomMediumQR_manualReturned_torch.FloatTensor'] = 'windows',
        ['randomMediumQR_returned_torch.FloatTensor'] = 'windows',
     },
     -- 'flaky' and not 'known' on macOS: they fail on arm64, and x86-64 has not been checked
     flaky = {
        ['randomMediumQR_inPlace_torch.FloatTensor'] = 'macos',
        ['randomMediumQR_manualInPlace_torch.FloatTensor'] = 'macos',
        ['randomMediumQR_manualReturned_torch.FloatTensor'] = 'macos',
        ['randomMediumQR_returned_torch.FloatTensor'] = 'macos',
     } },
   { name = 'torch-files', kind = 'files', folder = 'ravi-torch7/test', needs = 'torch', init = 'require [[torch]]',
     -- test_timer.lua, test_sharedmem.lua and test_Multinomial.lua need the LuaJIT ffi library and are left out
     files = { 'test_aliasMultinomial.lua', 'test_half.lua', 'test_Tester.lua',
               'test_writeObject.lua' } },

   { name = 'nn', kind = 'tester', folder = 'ravi-torch7-nn', needs = 'nn',
     args = '-e "require [[nn]] nn.test()"',
     -- about 1 seed in 300: the Jacobian check; with Ravi, nn.test({'VolumetricMaxPooling'}, 117) shows it
     flaky = { VolumetricMaxPooling = 'all' } },
   { name = 'optim', kind = 'files', folder = 'ravi-torch7-optim/test', needs = 'optim', pattern = '^test_.*%.lua$',
     known = { ['test_fista.lua'] = 'all' } },   -- needs the package unsup, which Suravi does not have
   { name = 'autograd', kind = 'tester', folder = 'ravi-torch7-autograd/test', needs = 'autograd', args = 'test.lua',
     known = {
        -- its data files hold Lua 5.3 bytecode
        Optimized_AutoModuleLoaded = 'all',
     },
     flaky = {
        -- Ravi allows about 120 nested calls between JIT compiled functions
        Optimized_Models_RecurrentLSTMNetwork = 'jit', Optimized_Models_RecurrentGRUNetwork = 'jit',
        Optimized_Models_RecurrentNetwork = 'jit',
     } },
   { name = 'autograd-repeat', kind = 'files', folder = 'ravi-torch7-autograd/test', needs = 'autograd',
     files = { 'test_repeatTensor.lua' } },
   { name = 'image', kind = 'tester', folder = 'ravi-torch7-image', needs = 'image',
     args = '-e "require [[image]] image.test()"' },
   { name = 'graph', kind = 'tester', folder = 'ravi-torch7-graph', needs = 'graph',
     args = '-e "require [[graph]] graph.test()"' },
   { name = 'nngraph', kind = 'tester', folder = 'ravi-torch7-nngraph', needs = 'nngraph',
     args = '-e "require [[nngraph]] nngraph.test()"' },
   { name = 'autodiff', kind = 'tester', folder = 'ravi-torch7-autodiff', needs = 'autodiff',
     args = '-e "require [[autodiff]] autodiff.test()"' },
   { name = 'torchx', kind = 'tester', folder = 'ravi-torchx', needs = 'torchx',
     args = '-e "require [[torchx]] torchx.test()"' },
   { name = 'rnn', kind = 'tester', folder = 'ravi-torch7-rnn', needs = 'rnn',
     args = '-e "require [[rnn]] rnn.test()"',
     -- "C stack overflow" while saving a model, now and then, seen on Windows with JIT auto
     flaky = { rnnlm = 'jit' } },
   { name = 'cephes', kind = 'files', folder = 'ravi-torch-cephes/cephes/luasrc/tests', needs = 'cephes',
     pattern = '^test.*%.lua$',
     known = {
        -- These use the LuaJIT ffi library, which Lua and Ravi do not have; test_all.lua
        -- runs the others. The three files that pass are the ones written without it.
        ['test_misc.lua'] = 'all', ['test_all.lua'] = 'all', ['test_bessel.lua'] = 'all', ['test_cmath.lua'] = 'all', ['test_cprob.lua'] = 'all',
        ['test_ellf.lua'] = 'all', ['test_limits.lua'] = 'all', ['test_polyn.lua'] = 'all',
     } },

   { name = 'lpeglabel', kind = 'files', folder = 'ravi-lpeglabel', needs = 'lpeglabel',
     files = { 'test.lua', 'testlabel.lua', 'testrelabelparser.lua' } },
   { name = 'penlight-tests', kind = 'files', folder = 'ravi-penlight', needs = 'pl', subfolder = 'tests',
     pattern = '%.lua$',
     flaky = { ['tests/test-app.lua'] = symlinks, ['tests/test-dir.lua'] = symlinks } },
   { name = 'penlight-examples', kind = 'files', folder = 'ravi-penlight', needs = 'pl', subfolder = 'examples',
     pattern = '%.lua$' },
   { name = 'filesystem', kind = 'files', folder = 'ravi-filesystem/tests', needs = 'lfs', files = { 'test.lua' } },
   { name = 'protobuf', kind = 'files', folder = 'ravi-protobuf', needs = 'pb', files = { 'test.lua', 'protoc_test.lua -x known_issue' } },   -- as its authors run it
   { name = 'simplex', kind = 'files', folder = 'ravi-simplex/lua', only = 'ravi', files = { 'simple-test.lua' } },
   { name = 'socket', kind = 'files', folder = 'ravi-luasocket/test', needs = 'socket',
     -- the tests that need no server; dicttest.lua is left out, as socket.dict is not installed
     files = { 'urltest.lua', 'ltn12test.lua', 'mimetest.lua', 'stufftest.lua', 'excepttest.lua',
               'test_bind.lua', 'test_getaddrinfo.lua', 'test_socket_error.lua' } },

   { name = 'luv', kind = 'command', folder = 'ravi-libuv-luv', needs = 'luv', optional = true, args = 'tests/run.lua' },
}

------------------------------------------------------------------------------

local function selected(suite)
   if #filters == 0 then return not suite.optional or with[suite.name] end
   for _, filter in ipairs(filters) do
      if suite.name:find(filter, 1, true) then return true end
   end
   return false
end

if listOnly then
   for _, suite in ipairs(suites) do
      print(string.format('%-18s %-8s %s%s', suite.name, suite.kind, suite.folder,
                          suite.optional and '   (only with --with=' .. suite.name .. ')' or ''))
   end
   os.exit(0)
end

if not lfs.attributes(logs, 'mode') then assert(lfs.mkdir(logs)) end
local top = lfs.currentdir():gsub('\\', '/')
if not (logs:find('^/') or logs:find('^%a:')) then logs = top .. '/' .. logs end

local haveTimeout = false
if not windows then
   haveTimeout = os.execute('timeout 1 true >/dev/null 2>&1') and true or false
end

-- Runs the interpreter with 'args' in 'folder'; returns ok, the exit code and the output.
local function run(folder, args)
   local init = mode and jitInit[mode]
   local set, limit = '', ''
   if init then set = windows and ('set LUA_INIT=' .. init .. '&& ') or ("LUA_INIT='" .. init .. "' ") end
   if haveTimeout then limit = 'timeout ' .. timeout .. ' ' end
   local command = (windows and 'cd /d "' or 'cd "') .. folder .. '" && ' .. set .. limit ..
      '"' .. interpreter .. '" ' .. args .. ' 2>&1'
   local pipe = assert(io.popen(command))
   local output = pipe:read('a'):gsub('\r\n', '\n'):gsub('\r', '\n')
   local ok, _, code = pipe:close()
   return ok and true or false, code, output
end

local function clean(text)
   return (text:gsub('\27%[[%d;]*m', ''))
end

-- Each of these returns the failed units (a set), the number of units, and a
-- note when the run as a whole is not to be trusted.

local runners = {}

function runners.tester(suite, log)
   local ok, code, output = run(suite.folder, suite.args)
   log(output)
   output = clean(output)
   local failed, tests, completed, expecting = {}, 0, 0, false
   local previous = ''
   for line in output:gmatch('[^\n]*') do
      local n, bad, errors = line:match('^Completed %d+ asserts? in (%d+) tests? with (%d+) failures? and (%d+) errors?')
      if n then
         completed = completed + 1
         tests = tests + tonumber(n)
         expecting = tonumber(bad) + tonumber(errors) > 0
      elseif expecting and previous:find('^%-%-%-%-%-%-%-%-%-%-+$') and line:find('^[%w_%.%-]+$') then
         failed[line] = true
      end
      previous = line
   end
   if completed == 0 then return failed, tests, 'no result (exit code ' .. tostring(code) .. ')' end
   if not ok and next(failed) == nil then return failed, tests, 'exit code ' .. tostring(code) .. ' without a failed test' end
   return failed, tests
end

function runners.cjson(suite, log)
   local ok, code, output = run(suite.folder, suite.args)
   log(output)
   local failed, tests = {}, 0
   for number, name, result in clean(output):gmatch('==> Test %[(%d+)%] ([^\n]-): (%u+)\n') do
      tests = tests + 1
      if result ~= 'PASS' then failed[number .. ' ' .. name] = true end
   end
   if tests == 0 then return failed, tests, 'no result (exit code ' .. tostring(code) .. ')' end
   if not clean(output):find('==> Summary:') then return failed, tests, 'stopped before the summary' end
   return failed, tests
end

function runners.command(suite, log)
   local ok, code, output = run(suite.folder, suite.args)
   log(output)
   local failed = {}
   if not ok then failed.run = true
   elseif suite.expect and not clean(output):find(suite.expect, 1, true) then failed.run = true end
   return failed, 1
end

function runners.files(suite, log)
   local files = suite.files
   if not files then
      files = {}
      local folder = suite.folder .. (suite.subfolder and '/' .. suite.subfolder or '')
      for name in lfs.dir(folder) do
         if name:find(suite.pattern) then files[#files + 1] = (suite.subfolder and suite.subfolder .. '/' or '') .. name end
      end
      table.sort(files)
   end
   local failed = {}
   for _, file in ipairs(files) do
      local args = file
      if suite.init then args = '-e "' .. suite.init .. '" ' .. file end
      local ok, code, output = run(suite.folder, args)
      log('===== ' .. file .. (ok and '' or '   FAILED, exit code ' .. tostring(code)) .. '\n' .. output .. '\n')
      if not ok then failed[file] = true end
   end
   if #files == 0 then return failed, 0, 'no test files found' end
   return failed, #files
end

local function installed(name)
   if package.searchpath(name, package.path) or package.searchpath(name, package.cpath) then return true end
   return false
end

local function sorted(set)
   local list = {}
   for key in pairs(set) do list[#list + 1] = key end
   table.sort(list)
   return list
end

local totals = { suites = 0, units = 0, known = 0, unexpected = 0, stale = 0, skipped = 0 }
local problems = {}

for _, suite in ipairs(suites) do
   if selected(suite) then
      local reason
      if suite.only and not holds(suite.only) then reason = 'only for ' .. suite.only
      elseif not lfs.attributes(suite.folder, 'mode') then reason = 'no folder ' .. suite.folder
      elseif suite.needs and not installed(suite.needs) then reason = 'needs the package ' .. suite.needs end
      if reason then
         totals.skipped = totals.skipped + 1
         print(string.format('%-6s %-18s %s', 'skip', suite.name, reason))
      else
         local file = assert(io.open(logs .. '/' .. suite.name .. '.log', 'wb'))
         local start = os.time()
         local failed, units, note = runners[suite.kind](suite, function(text) file:write(text) end)
         file:close()
         local seconds = os.time() - start

         local known, flaky = {}, {}
         for unit, condition in pairs(suite.known or {}) do if holds(condition) then known[unit] = true end end
         for unit, condition in pairs(suite.flaky or {}) do if holds(condition) then flaky[unit] = true end end
         local unexpected, stale, expected = {}, {}, 0
         for unit in pairs(failed) do
            if known[unit] or flaky[unit] then expected = expected + 1 else unexpected[unit] = true end
         end
         if not note then
            for unit in pairs(known) do if not failed[unit] then stale[unit] = true end end
         end

         local bad = note ~= nil or next(unexpected) ~= nil or next(stale) ~= nil
         totals.suites = totals.suites + 1
         totals.units = totals.units + units
         totals.known = totals.known + expected
         print(string.format('%-6s %-18s %5d %s %5ds%s', bad and 'FAIL' or 'ok', suite.name, units,
                             suite.kind == 'files' and 'files' or 'tests', seconds,
                             expected > 0 and '   ' .. expected .. ' known failure' .. (expected > 1 and 's' or '') or ''))
         if note then
            totals.unexpected = totals.unexpected + 1
            print('          ' .. note)
            problems[#problems + 1] = suite.name .. ': ' .. note
         end
         for _, unit in ipairs(sorted(unexpected)) do
            totals.unexpected = totals.unexpected + 1
            print('          failed: ' .. unit)
            problems[#problems + 1] = suite.name .. ': failed: ' .. unit
         end
         for _, unit in ipairs(sorted(stale)) do
            totals.stale = totals.stale + 1
            print('          listed as a known failure, but passed: ' .. unit)
            problems[#problems + 1] = suite.name .. ': listed as a known failure, but passed: ' .. unit
         end
         io.stdout:flush()
      end
   end
end

local what = isRavi and ('Ravi' .. (mode and ', JIT ' .. mode or '')) or _VERSION
print(string.format('%s on %s: %d suites, %d tests and files, %d known failures, %d unexpected, %d no longer failing, %d suites skipped',
                    what, system, totals.suites, totals.units, totals.known, totals.unexpected, totals.stale, totals.skipped))
if totals.suites == 0 then
   print('nothing was run')
   os.exit(1)
end
if #problems > 0 then
   print('Problems (the output is in ' .. logs .. '):')
   for _, line in ipairs(problems) do print('   ' .. line) end
   os.exit(1)
end
