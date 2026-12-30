set RAVI_HOME=c:\Software\ravi
set PATH=%RAVI_HOME%\bin;%PATH%
set LUA_PATH=%RAVI_HOME%\share\lua\5.3\?.lua;%RAVI_HOME%\share\lua\5.3\?\init.lua;.\?.lua;.\?\init.lua
set LUA_CPATH=%RAVI_HOME%\bin\?.dll

cd ravi-cjson\tests
ravi test.lua
cd ..\..

cd ravi\tests\language
ravi ravi_tests1.ravi
ravi defer_tests.ravi
cd ..\..\..

cd ravi\tests\lua53
ravi -e"_port=1" all.lua
cd ..\..\..

cd ravi-torch7\test
ravi -ltorch -e "t=torch.test(); if t.errors[1] then os.exit(1) end" 
cd ..\..

cd ravi-torch7\test
ravi -ltorch test_qr.lua 
cd ..\..

cd ravi-torch7\test
ravi -ltorch test_aliasMultinomial.lua
cd ..\..

cd ravi-torch7\test
ravi -ltorch test_half.lua
cd ..\..

cd ravi-torch7-nn
ravi -ltorch -lnn -e "nn.test()"
cd ..

cd ravi-torch7-optim\test
ravi test_lr_scheduler.lua
cd ..\..

cd ravi-torch7-autograd\test
ravi test.lua
cd ..\..

cd ravi-torch7-image
ravi -limage -e "image.test()"
cd ..

cd ravi-torch7-graph
ravi -e "require 'graph' graph.test()"
cd ..

cd ravi-torch7-nngraph
ravi -e "require 'nngraph' nngraph.test()"
cd ..

cd ravi-torch7-autodiff
ravi -e "require 'autodiff' autodiff.test()"
cd ..

cd ravi-torchx
ravi -e "require 'torchx' torchx.test()"
cd ..

cd ravi-torch7-rnn
ravi -e "require 'rnn' rnn.test()"
cd ..

cd ravi-lpeglabel
ravi test.lua
ravi testlabel.lua
cd ..

cd ravi-penlight
REM test-app.lua and test-dir.lua need permission to create symbolic links
for %%f in (tests\*.lua examples\*.lua) do ravi %%f || echo FAILED %%f
cd ..

cd ravi-libuv-luv
ravi tests\run.lua
cd ..
