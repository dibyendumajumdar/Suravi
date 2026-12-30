set RAVI_HOME=c:\Software\lua55
set PATH=%RAVI_HOME%\bin;%PATH%
set LUA_PATH=%RAVI_HOME%\share\lua\5.5\?.lua;%RAVI_HOME%\share\lua\5.5\?\init.lua;.\?.lua;.\?\init.lua
set LUA_CPATH=%RAVI_HOME%\bin\?.dll

cd ravi-cjson\tests
lua test.lua
cd ..\..

cd ravi-torch7\test
lua -ltorch -e "t=torch.test(); if t.errors[1] then os.exit(1) end" 
cd ..\..

cd ravi-torch7\test
lua -ltorch test_qr.lua 
cd ..\..

cd ravi-torch7\test
lua -ltorch test_aliasMultinomial.lua
cd ..\..

cd ravi-torch7\test
lua -ltorch test_half.lua
cd ..\..

cd ravi-torch7-nn
lua -ltorch -lnn -e "nn.test()"
cd ..

cd ravi-torch7-optim\test
lua test_lr_scheduler.lua
cd ..\..

cd ravi-torch7-autograd\test
lua test.lua
cd ..\..

cd ravi-torch7-image
lua -limage -e "image.test()"
cd ..

cd ravi-torch7-graph
lua -e "require 'graph' graph.test()"
cd ..

cd ravi-torch7-nngraph
lua -e "require 'nngraph' nngraph.test()"
cd ..

cd ravi-torch7-autodiff
lua -e "require 'autodiff' autodiff.test()"
cd ..

cd ravi-torchx
lua -e "require 'torchx' torchx.test()"
cd ..

cd ravi-torch7-rnn
lua -e "require 'rnn' rnn.test()"
cd ..

cd ravi-lpeglabel
lua test.lua
lua testlabel.lua
cd ..

cd ravi-penlight
REM test-app.lua and test-dir.lua need permission to create symbolic links
for %%f in (tests\*.lua examples\*.lua) do lua %%f || echo FAILED %%f
cd ..

cd ravi-libuv-luv
lua tests\run.lua
cd ..