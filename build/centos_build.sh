#!/bin/sh

# Usage: sh build/centos_build.sh <installation path> [lua|ravi]
# Builds Suravi with Lua 5.5 (the default) or with Ravi

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] ; then
	echo "Usage: $0 <installation path> [lua|ravi]"
	exit 1
fi

export RAVI_HOME=$1
case "${2:-lua}" in
	lua)
		first=lua
		only=
		version=5.5
		lib=lib
		;;
	ravi)
		first=ravi
		# written for Ravi
		only=ravi-simplex
		version=5.3
		lib=lib64
		;;
	*)
		echo "Unknown language $2: use lua or ravi"
		exit 1
		;;
esac

export PATH="$RAVI_HOME/bin:$PATH"
export LD_LIBRARY_PATH="$RAVI_HOME/$lib:$LD_LIBRARY_PATH"
export LUA_PATH="$RAVI_HOME/share/lua/$version/?.lua;$RAVI_HOME/share/lua/$version/?/init.lua;./?.lua;./?/init.lua"
export LUA_CPATH="$RAVI_HOME/$lib/?.so;$RAVI_HOME/$lib/lib?.so"

for dir in $first ravi-cjson ravi-filesystem ravi-lpeglabel ravi-luasocket ravi-moses ravi-penlight $only ravi-torch-paths ravi-torch7-sys ravi-torch7 ravi-torch7-xlua ravi-torch7-nn ravi-torch7-optim ravi-torch7-autograd ravi-torch7-image ravi-torch7-graph ravi-torch7-nngraph ravi-torch7-autodiff ravi-torchx ravi-torch7-rnn ravi-torch-cephes ravi-libuv-luv ravi-protobuf; do
	echo "Building $dir"
	(cd $dir && rm -rf build && mkdir build && cd build && cmake3 -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$RAVI_HOME" .. && make install) || { echo "Building $dir failed"; exit 1; }
done
