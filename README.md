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
[Torch7-Autograd](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#autograd-package) | Autograd automatically differentiates native Torch code. Deprecated: use Torch7-Autodiff for new code | Included
[Torch-Cephes](https://github.com/deepmind/torch-cephes) | Provides and wraps the mathematical functions from the Cephes mathematical library, developed by Stephen L. Moshier | Broken 
[Torch7-NN](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#neural-network-package) | This package provides an easy and modular way to build and train simple or complex neural networks using Torch | Included
[Torch7-Optim](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#optimization-package) | This package contains a number of optimization routines for  Torch | Included
[Torch7-Image](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#image-package) | This package has functions to transform images, and to load and save them | Included
[Torch7-RNN](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#recurrent-neural-network-package) | Recurrent neural networks for the nn package: RNN, LSTM, GRU and bidirectional forms | Included
[Torchx](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#torch-extensions-package) | A few extensions to torch and paths; needed by the RNN package | Included
[Torch7-Graph](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#graph-package) | Graphs of nodes and edges, with topological sort and drawing through Graphviz; needed by nngraph | Included
[Torch7-NNGraph](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#neural-network-graph-package) | Builds nn networks as graphs: several inputs and outputs, branches and skip connections | Included
[Torch7-Autodiff](https://github.com/dibyendumajumdar/Suravi/tree/master/Documentation#autodiff-package) | Automatic differentiation with a PyTorch-like interface: tensors with backward(), modules, optimizers | Included


# Downloads

See the Releases page for available downloads. For Windows there are separate zip files for Lua 5.5 and Ravi. They need separate folders, and both can be installed.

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

* The zip files on the Releases page can be unzipped into `c:\Software`. They include the Visual C++ runtime
* Or build with `build\buildmsvc_lua55.bat` for Lua, or `build\buildmsvc_ravi_nojit_release.bat` for Ravi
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

See [Torch examples](Documentation/t7index.md#torch.examples.dok) in the Torch documentation.

## Docker support

Please checkout the Dockerfiles in the repo - they should be self explanatory. 
