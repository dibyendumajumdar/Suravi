# set -x
. ~/Software/ravi/bin/ravi-env.sh

cd ravi-cjson/tests 
ravi test.lua 
cd -

cd ravi/tests/language
ravi ravi_tests1.ravi
cd -

cd ravi/tests/lua53
ravi -e"_port=1" all.lua
cd -

cd ravi-torch7/test
ravi -ltorch -e "t=torch.test(); if t.errors[1] then os.exit(1) end"
cd -

cd ravi-torch7/test
ravi -ltorch test_qr.lua
cd -

cd ravi-torch7/test
ravi -ltorch test_aliasMultinomial.lua
cd -

cd ravi-torch7/test
ravi -ltorch test_half.lua
cd -

cd ravi-torch7-nn
ravi -ltorch -lnn -e "nn.test()"
cd -

cd ravi-torch7-autograd/test
ravi test.lua
cd -

cd ravi-torch7-image
ravi -limage -e "image.test()"
cd -

cd ravi-lpeglabel
ravi test.lua
ravi testlabel.lua
cd -

cd ravi-penlight
for f in tests/*.lua examples/*.lua; do
  ravi $f || echo "FAILED $f"
done
cd -

cd ravi-libuv-luv
ravi tests/run.lua
cd -
