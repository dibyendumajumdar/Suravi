#!/bin/bash

# Builds Suravi with the CUDA backend (cutorch and cunn) and runs the GPU tests.
# For a Linux machine with an NVIDIA GPU, for example a rented Azure Standard_NC4as_T4_v3
# with Ubuntu 24.04 or Debian 13. Run it from the top of a Suravi checkout:
#
#   git clone --recursive https://github.com/dibyendumajumdar/Suravi.git
#   cd Suravi
#   bash build/gpu_test.sh setup     # installs packages with sudo; reboot afterwards if it says so
#   bash build/gpu_test.sh build     # builds Suravi, cutorch and cunn
#   bash build/gpu_test.sh test      # runs the tests and packs the logs
#
# "bash build/gpu_test.sh all" is build followed by test.
#
# Settings, as environment variables:
#   WORK     where everything goes (default $HOME/gpu-test): installs, sources of cutorch and cunn, logs
#   LANGS    "lua ravi" (default), or one of them
#   SUITES   "cutorch cunn" (default), or one of them
#   TESTS    only these tests, for example TESTS="SparseLinear_forward SparseLinear_backward"
#   ISOLATE  1 = run every test in its own process from the start (slower; done anyway after a crash)
#   BRANCH   branch of ravi-torch7-cutorch and ravi-torch7-cunn (default ravi-distro)
#   CMAKE_EXTRA  extra arguments for the cmake of cutorch and cunn,
#                for example -DCMAKE_CUDA_HOST_COMPILER=g++-12
#
# The result to send back is $WORK/gpu-test-logs.tar.gz.

WORK=${WORK:-$HOME/gpu-test}
LANGS=${LANGS:-lua ravi}
SUITES=${SUITES:-cutorch cunn}
BRANCH=${BRANCH:-ravi-distro}
LOGS=$WORK/logs
JOBS=$(nproc 2>/dev/null || echo 4)
GITHUB=https://github.com/dibyendumajumdar

if [ ! -f build/linux_build.sh ] || [ ! -d ravi-torch7 ]; then
	echo "Run this from the top of a Suravi checkout: bash build/gpu_test.sh setup|build|test|all"
	exit 1
fi
SURAVI=$(pwd)
mkdir -p "$LOGS" || exit 1

say() { echo "== $*"; }

# sets the environment for one language: lang_env lua|ravi
lang_env() {
	export RAVI_HOME=$WORK/install_$1
	if [ "$1" = ravi ]; then exe=ravi; version=5.3; else exe=lua; version=5.5; fi
	export PATH="$RAVI_HOME/bin:$BASEPATH"
	export LD_LIBRARY_PATH="$RAVI_HOME/lib:$BASELIB"
	export LUA_PATH="$RAVI_HOME/share/lua/$version/?.lua;$RAVI_HOME/share/lua/$version/?/init.lua;./?.lua;./?/init.lua"
	export LUA_CPATH="$RAVI_HOME/lib/?.so;$RAVI_HOME/lib/lib?.so"
}
BASEPATH=$PATH
BASELIB=$LD_LIBRARY_PATH

do_setup() {
	. /etc/os-release
	say "Distribution: $PRETTY_NAME"
	case "$ID" in
		ubuntu|debian) ;;
		*) echo "Only Ubuntu and Debian are handled here. Install by hand: a C and C++ compiler, cmake, git,"
		   echo "OpenBLAS, readline, libuv, OpenSSL, libjpeg, libpng, zlib, the NVIDIA driver and the CUDA toolkit."
		   exit 1 ;;
	esac
	if [ "$ID" = debian ]; then
		# the NVIDIA packages are in contrib and non-free
		for f in /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list.d/0000debian.sources; do
			if [ -f $f ] && ! grep -q non-free $f; then
				say "Adding contrib and non-free to $f"
				sudo sed -i 's/^Components: main$/Components: main contrib non-free non-free-firmware/' $f
			fi
		done
	fi
	sudo apt-get update || exit 1
	say "Build tools and libraries"
	sudo apt-get install -y git cmake g++ make libopenblas-dev libreadline-dev libuv1-dev libssl-dev \
		libgomp1 libjpeg-dev libpng-dev zlib1g-dev || exit 1
	reboot=
	if nvidia-smi > /dev/null 2>&1; then
		say "The NVIDIA driver is already working"
	else
		say "NVIDIA driver"
		if [ "$ID" = ubuntu ]; then
			sudo apt-get install -y ubuntu-drivers-common || exit 1
			sudo ubuntu-drivers install --gpgpu || sudo ubuntu-drivers install || exit 1
			# nvidia-smi is in a package of its own for the server drivers
			drv=$(dpkg -l | awk '/^ii  nvidia-driver-[0-9]|^ii  linux-modules-nvidia-[0-9]/ {print $2}' | grep -o '[0-9][0-9][0-9]\(-server\)\?' | head -1)
			if [ -n "$drv" ]; then sudo apt-get install -y nvidia-utils-$drv; fi
		else
			sudo apt-get install -y linux-headers-$(uname -r) || exit 1
			sudo apt-get install -y nvidia-driver || exit 1
		fi
		reboot=1
	fi
	say "CUDA toolkit"
	sudo apt-get install -y nvidia-cuda-toolkit || exit 1
	nvcc --version | tail -2
	if [ -n "$reboot" ]; then
		echo
		echo "The driver was installed: reboot now (sudo reboot), log in again, and check that"
		echo "nvidia-smi shows the card. Then run: bash build/gpu_test.sh build"
	elif ! nvidia-smi > /dev/null 2>&1; then
		echo
		echo "nvidia-smi does not work after installing the toolkit: its libraries may not match the driver"
		echo "that was there before. Reboot and try nvidia-smi again."
	else
		echo
		echo "Ready. Next: bash build/gpu_test.sh build"
	fi
}

# writes versions of everything that matters into the logs
do_info() {
	{
		date
		uname -a
		cat /etc/os-release 2>/dev/null | grep PRETTY_NAME
		echo "--- nvidia-smi"; nvidia-smi 2>&1
		echo "--- nvcc"; nvcc --version 2>&1
		echo "--- compilers"; gcc --version 2>&1 | head -1; g++ --version 2>&1 | head -1; cmake --version 2>&1 | head -1
		echo "--- Suravi"; git -C "$SURAVI" log --oneline -1 2>&1; git -C "$SURAVI" submodule status 2>&1
		for r in ravi-torch7-cutorch ravi-torch7-cunn; do
			echo "--- $r"; git -C "$WORK/$r" log --oneline -1 2>&1
		done
	} > "$LOGS/info.txt" 2>&1
}

do_build() {
	if ! command -v nvcc > /dev/null; then echo "nvcc not found: run the setup step first"; exit 1; fi
	export MAKEFLAGS=-j$JOBS
	for r in ravi-torch7-cutorch ravi-torch7-cunn; do
		if [ -d "$WORK/$r/.git" ]; then
			say "Updating $r"
			git -C "$WORK/$r" pull --ff-only || echo "(could not update $r: using it as it is)"
		elif [ -d "$WORK/$r" ]; then
			say "Using $WORK/$r as it is"
		else
			say "Cloning $r, branch $BRANCH"
			git clone -b "$BRANCH" $GITHUB/$r.git "$WORK/$r" || exit 1
		fi
	done
	do_info
	for lang in $LANGS; do
		lang_env $lang
		say "Building Suravi for $lang into $RAVI_HOME (log: $LOGS/build_suravi_$lang.log)"
		(cd "$SURAVI" && sh build/linux_build.sh "$RAVI_HOME" $lang) > "$LOGS/build_suravi_$lang.log" 2>&1 ||
			{ tail -20 "$LOGS/build_suravi_$lang.log"; echo "Suravi build failed for $lang"; exit 1; }
		for r in ravi-torch7-cutorch ravi-torch7-cunn; do
			log=$LOGS/build_${r}_$lang.log
			say "Building $r for $lang (log: $log)"
			bld=$WORK/build_$lang/$r
			mkdir -p "$bld"
			(cd "$bld" && cmake -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$RAVI_HOME" $CMAKE_EXTRA "$WORK/$r" &&
				make install) > "$log" 2>&1 ||
				{ grep -a ' error[: ]\|Error ' "$log" | head -30; tail -5 "$log"; echo "Building $r failed for $lang"; pack; exit 1; }
		done
	done
	say "Build done"
}

# names of the tests of a suite, read from the installed test file
test_names() {
	if [ "$1" = cutorch ]; then
		# some cutorch tests are made in a loop, so ask Lua; the file is read only if that gives nothing
		(cd "$WORK" && $exe -e "require 'cutorch'; local n = {}; for k in pairs(require 'cutorch.test') do n[#n + 1] = k end; table.sort(n); print('NAMES ' .. table.concat(n, ' '))" 2>/dev/null) |
			sed -n 's/^NAMES //p' | tr ' ' '\n' > "$LOGS/names.txt"
		if [ ! -s "$LOGS/names.txt" ]; then
			sed -n 's/^function test\.\([A-Za-z0-9_]*\).*/\1/p' "$RAVI_HOME/share/lua/$version/cutorch/test.lua" > "$LOGS/names.txt"
		fi
		cat "$LOGS/names.txt"; rm -f "$LOGS/names.txt"
	else
		sed -n 's/^function cunntest\.\([A-Za-z0-9_]*\).*/\1/p' "$RAVI_HOME/share/lua/$version/cunn/test.lua"
	fi
}

# the Lua code that runs a suite: suite_code cutorch|cunn [test...]
suite_code() {
	suite=$1; shift
	list=
	for t in "$@"; do list="$list'$t',"; done
	if [ -n "$list" ]; then arg="{$list}"; else arg=nil; fi
	if [ $suite = cutorch ]; then
		echo "require 'cutorch'; cutorch.test($arg)"
	else
		echo "require 'cunn'; nn.testcuda($arg)"
	fi
}

# run_suite lang suite: one process for the whole suite; if that dies, every test in its own process
run_suite() {
	lang=$1; suite=$2
	log=$LOGS/test_${suite}_$lang.log
	isolate=$ISOLATE
	if [ -z "$isolate" ]; then
		say "$suite with $lang (log: $log)"
		(cd "$WORK" && timeout 7200 $exe -e "$(suite_code $suite $TESTS)") > "$log" 2>&1
		rc=$?
		if grep -a -q '^Completed .* asserts in .* tests' "$log"; then
			echo "   $(grep -a '^Completed .* asserts in .* tests' "$log" | tail -1)"
		else
			echo "   The run stopped before the end (exit code $rc). Last lines:"
			tail -8 "$log" | sed 's/^/   | /'
			echo "   Running every test in its own process to find which ones fail"
			isolate=1
		fi
	fi
	if [ -n "$isolate" ]; then
		log=$LOGS/test_${suite}_${lang}_isolated.log
		res=$LOGS/test_${suite}_${lang}_isolated.txt
		: > "$log"; : > "$res"
		names=${TESTS:-$(test_names $suite)}
		for t in $names; do
			one=$LOGS/one.log
			(cd "$WORK" && timeout 900 $exe -e "$(suite_code $suite $t)") > "$one" 2>&1
			rc=$?
			echo "##### $t (exit code $rc)" >> "$log"; cat "$one" >> "$log"
			if grep -a -q '^Completed .* with 0 failures and 0 errors' "$one"; then
				echo "pass  $t" >> "$res"
			elif grep -a -q '^Completed ' "$one"; then
				echo "FAIL  $t" >> "$res"
			else
				echo "CRASH $t (exit code $rc)" >> "$res"
			fi
		done
		rm -f "$LOGS/one.log"
		echo "   one process per test: $(grep -c '^pass' "$res") pass, $(grep -c '^FAIL' "$res") fail, $(grep -c '^CRASH' "$res") crash (list: $res)"
		grep -v '^pass' "$res" | head -40 | sed 's/^/   /'
	fi
}

do_test() {
	if ! nvidia-smi > /dev/null 2>&1; then echo "nvidia-smi does not work: no driver or no NVIDIA GPU"; exit 1; fi
	do_info
	for lang in $LANGS; do
		lang_env $lang
		if [ ! -f "$RAVI_HOME/lib/libcunn.so" ]; then echo "Not built for $lang: run the build step first"; continue; fi
		say "Device, with $lang"
		(cd "$WORK" && $exe -e "require 'cutorch'; print(cutorch.getDeviceCount(), cutorch.getDeviceProperties(1).name, 'half:', cutorch.hasHalf)") 2>&1 | tee "$LOGS/device_$lang.txt"
		for suite in $SUITES; do run_suite $lang $suite; done
	done
	pack
}

pack() {
	(cd "$WORK" && tar czf gpu-test-logs.tar.gz logs)
	say "Logs packed: $WORK/gpu-test-logs.tar.gz"
}

case "$1" in
	setup) do_setup ;;
	build) do_build; pack ;;
	test)  do_test ;;
	all)   do_build; do_test ;;
	*) echo "Usage: bash build/gpu_test.sh setup|build|test|all   (see the comment at the top for settings)"; exit 1 ;;
esac
