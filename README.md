# Suravi is a distribution of Lua 5.5 and Ravi

Suravi is a work-in-progress distribution of [Lua 5.5](https://www.lua.org) and [Ravi](https://github.com/dibyendumajumdar/ravi).
The libraries also work with Lua 5.3.

## Goals

* This is *not* a comprehensive distribution / package manager for Lua such as [LuaRocks](https://luarocks.org/), [LuaDist](http://luadist.org/), or [LuaPlus](https://github.com/jjensen/luaplus51-all).
* The goal of this distribution is to create a *small* distro with carefully selected libraries, and ensure that the distro has been tested as a whole.
* There will be separate binary downloads for Lua and Ravi.
* Target platforms are Windows 10, Linux, and Mac OSX; 64-bit versions only.
* The build system is CMake; and the aim is to keep each module as independent of other modules as possible; however some modules such as those from Torch have interdependencies.
* Create unified documentation and user guides; the whole distro should feel like a single product.

## Libraries 

The following libraries have been shortlisted for inclusion:

Library | Description | Status
--- | --- | ---
[LPegLabel](https://github.com/dibyendumajumdar/Suravi/blob/master/Documentation/lpeglabel.md) | LPegLabel is a conservative extension of the LPeg library that provides an implementation of Parsing Expression Grammars (PEGs) with labeled failures. | Included  
[LPeg](https://github.com/dibyendumajumdar/Suravi/blob/master/Documentation/lpeg.md) | LPeg is a new pattern-matching library for Lua, based on Parsing Expression Grammars. | see LPegLabel
[lua-cjson](https://github.com/dibyendumajumdar/ravi-cjson) | Lua CJSON is a fast JSON encoding/parsing module for Lua | Included
[LuaFileSystem](https://github.com/dibyendumajumdar/ravi-filesystem) | LuaFileSystem is a Lua library developed to complement the set of functions related to file systems offered by the standard Lua distribution.  | Included
[lua-protobuf](https://github.com/dibyendumajumdar/ravi-protobuf) | Google protobuf support for Lua | Included
[LuaSocket](https://github.com/dibyendumajumdar/ravi-luasocket) | LuaSocket is a Lua extension library that is composed by two parts: a C core that provides support for the TCP and UDP transport layers, and a set of Lua modules that add support for functionality commonly needed by applications that deal with the Internet | Included 
[luv](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#libuv) | libuv bindings for Lua. [libuv](https://github.com/libuv/libuv) is a multi-platform C library that provides support for asynchronous I/O based on event loops. | Included
[Moses](https://github.com/dibyendumajumdar/ravi-moses) | A Lua utility-belt library for functional programming | Included
[Penlight](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#penlight) | A set of pure Lua libraries focusing on input data handling (such as reading configuration files), functional programming (such as map, reduce, placeholder expressions,etc), and OS path management. Much of the functionality is inspired by the Python standard libraries | Included
[luasimplex](https://github.com/dibyendumajumdar/ravi-simplex) | An implementation of the simplex method for solving linear programming problems. This version is written for Ravi, and does not run with Lua | Included
[Paths](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#filename-manipulation-package) | This package provides portable functions and variables to manipulate the file system | Included
[Torch7](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#torch-packages) | Torch is the main package in Torch7 where data structures for multi-dimensional tensors and mathematical operations over these are defined. Additionally, it provides many utilities for accessing files, serializing objects of arbitrary types and other useful utilities, including a Unit Testing framework | Included
[Torch7-Autograd](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#autograd-package) | Autograd automatically differentiates native Torch code | Included
[Torch-Cephes](https://github.com/deepmind/torch-cephes) | Provides and wraps the mathematical functions from the Cephes mathematical library, developed by Stephen L. Moshier | Broken 
[Torch7-NN](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#neural-network-package) | This package provides an easy and modular way to build and train simple or complex neural networks using Torch | Included
[Torch7-Optim](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#optimization-package) | This package contains a number of optimization routines for  Torch | Included
[Torch7-Image](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#image-package) | This package has functions to transform images, and to load and save them | Included


# Downloads

See the Releases page for available downloads. 

# Installation

## Lua Version and Build Info
The version of Lua in this distro is 5.5.1. The only change to stock Lua is:

- The 'defer' statement has been added.

Ravi is based on Lua 5.3, so its libraries are installed under `share/lua/5.3`; those for Lua are under `share/lua/5.5`.

Earlier versions of Suravi had Lua 5.3.6, with some extras that the Lua 5.5 version does not have: the LuaJIT `bit` library,
the `LUA_COMPAT_FLOATSTRING` flag, the Lua 5.1 and 5.2 compatibility flags, and a parser that ignores Ravi type annotations.
That version is in the `lua53` branch of the [Lua repository](https://github.com/dibyendumajumdar/lua).

## On Linux or Mac OSX

In the `build` folder there are some scripts to help build and install Suravi.

To install Lua and the libraries under `$HOME/Software/lua55`:

```
cd Suravi
sh build/linux_build.sh $HOME/Software/lua55
```

To install Ravi instead, add `ravi`:

```
sh build/linux_build.sh $HOME/Software/ravi ravi
```

Lua and Ravi need separate folders.

Once build is complete, we can setup the environment as follows. 

```
source $HOME/Software/lua55/bin/lua-env.sh
```

For Ravi, it is `$HOME/Software/ravi/bin/ravi-env.sh`.

Note that the installation paths are copied to following files in the distro:

* `bin/lua-env.sh` or `bin/ravi-env.sh`
* `share/lua/5.5/torch/paths.lua` (`5.3` for Ravi)

## On Windows

* _Note: The latest build includes VC++ 2019 runtime distributable_
* Build with `build\buildmsvc_lua55.bat` for Lua, or `build\buildmsvc_ravi_nojit_release.bat` for Ravi
* Install under `c:\Software\lua55` or `c:\Software\ravi`
* Set environment variables as follows:
```
c:\Software\lua55\bin\lua-env.bat
```
For Ravi, it is `c:\Software\ravi\bin\ravi-env.bat`.

Note that if you install at some other location then you need to change the paths in the following files in the distro:

* `bin\lua-env.bat` or `bin\ravi-env.bat`
* `share\lua\5.5\torch\paths.lua` (`5.3` for Ravi)

## Torch examples

The submodules `ravi-torch7-tutorials` and `ravi-torch7-demos` have example programs for the Torch libraries. They are not part of the build.
The script `run_torch_examples.lua` runs the ones that work with Suravi and checks their results, using small synthetic datasets:

```
lua run_torch_examples.lua [part of a name]
ravi run_torch_examples.lua [off|auto|full] [part of a name]
```

With Ravi, the first argument is the JIT mode. See the README files of the two submodules for how to run a single example.

### Using the real datasets

The examples that use MNIST, CIFAR-10 or the house numbers (SVHN) can also be run on small parts of the real datasets, which are not included:

```
lua run_torch_examples.lua --data=<folder> [part of a name]
```

The folder can have any of these; examples whose dataset is missing are skipped:

* `mnist.t7.tgz` and `cifar10.t7.tgz`. The original links no longer work, but the Web Archive has copies of
  `http://torch7.s3-website-us-east-1.amazonaws.com/data/mnist.t7.tgz` and `.../data/cifar10.t7.tgz`.
* `housenumbers/train_32x32.t7` and `housenumbers/test_32x32.t7`. To make them, download `train_32x32.mat` and `test_32x32.mat`
  from http://ufldl.stanford.edu/housenumbers/ into the folder, and run `lua convert_housenumbers.lua <folder>`.
  The tutorial `A_datasets/svhn.lua` also needs `extra_32x32.mat` (1.3 GB), which is converted with `lua convert_housenumbers.lua <folder> extra`.

Both scripts also work with Ravi.

The script works in the subfolder `suravi-examples`, which can be deleted afterwards.

## Docker support

Please checkout the Dockerfiles in the repo - they should be self explanatory. 
