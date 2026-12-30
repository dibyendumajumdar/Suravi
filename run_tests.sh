#!/bin/sh

# Usage: sh run_tests.sh [lua|ravi]
# Runs the library tests with Lua 5.5 (the default) or with Ravi

case "${1:-lua}" in
	lua)
		. ~/Software/lua55/bin/lua-env.sh
		lua=lua
		;;
	ravi)
		. ~/Software/ravi/bin/ravi-env.sh
		lua=ravi
		;;
	*)
		echo "Usage: $0 [lua|ravi]"
		exit 1
		;;
esac

cd ravi-cjson/tests 
$lua test.lua 
cd -

if [ $lua = ravi ]; then
cd ravi/tests/language
ravi ravi_tests1.ravi
cd -

cd ravi/tests/lua53
ravi -e"_port=1" all.lua
cd -
fi

cd ravi-torch7/test
$lua -ltorch -e "t=torch.test(); if t.errors[1] then os.exit(1) end"
cd -

cd ravi-torch7/test
$lua -ltorch test_qr.lua
cd -

cd ravi-torch7/test
$lua -ltorch test_aliasMultinomial.lua
cd -

cd ravi-torch7/test
$lua -ltorch test_half.lua
cd -

cd ravi-torch7-nn
$lua -ltorch -lnn -e "nn.test()"
cd -

cd ravi-torch7-optim/test
$lua test_lr_scheduler.lua
cd -

cd ravi-torch7-autograd/test
$lua test.lua
cd -

cd ravi-torch7-image
$lua -limage -e "image.test()"
cd -

cd ravi-torch7-graph
$lua -e "require 'graph' graph.test()"
cd -

cd ravi-torch7-nngraph
$lua -e "require 'nngraph' nngraph.test()"
cd -

cd ravi-torch7-autodiff
$lua -e "require 'autodiff' autodiff.test()"
cd -

cd ravi-torchx
$lua -e "require 'torchx' torchx.test()"
cd -

cd ravi-torch7-rnn
$lua -e "require 'rnn' rnn.test()"
cd -

cd ravi-lpeglabel
$lua test.lua
$lua testlabel.lua
cd -

cd ravi-penlight
for f in tests/*.lua examples/*.lua; do
  $lua $f || echo "FAILED $f"
done
cd -

cd ravi-libuv-luv
$lua tests/run.lua
cd -
