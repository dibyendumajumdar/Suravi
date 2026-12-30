# Build instructions

* Very simple build scripts are in https://github.com/dibyendumajumdar/Suravi/tree/master/build.
* Suravi can be built with Lua 5.5 or with Ravi, which need separate installation folders.

System | Lua 5.5 | Ravi
--- | --- | ---
Linux | `sh build/linux_build.sh <path>` | `sh build/linux_build.sh <path> ravi`
CentOS | `sh build/centos_build.sh <path>` | `sh build/centos_build.sh <path> ravi`
Mac OSX | `sh build/osx_build.sh <path>` | `sh build/osx_build.sh <path> ravi`
Windows | `build\buildmsvc_lua55.bat` | `build\buildmsvc_ravi_nojit_release.bat`

The Dockerfiles build Ravi.

`build\package_win64.ps1` makes the Windows zip files for a release from the installed folders. The comment at the top shows how to run it.

`build/gpu_test.sh` builds Suravi with the CUDA backend (`cutorch` and `cunn`, which are not part of Suravi yet) on a Linux machine with an NVIDIA GPU and runs the GPU tests. The comment at the top shows how to run it; see also phase 8 in `Documentation/torch7-modernisation.md`.

### External dependencies

* BLAS and LAPACK libraries
* OpenSSL library
* libuv library
* libjpeg and libpng (optional): used by `ravi-torch7-image` for JPEG and PNG files. For Windows they are included in `ravi-external-libs`
* CMake is used as the build system

#### Ubuntu

Have a look at the [Dockerfile](https://github.com/dibyendumajumdar/Suravi/blob/master/Dockerfile).

#### Windows 10

* Decide on the home folder for the distro. Edit the build script to reflect your choice.
* Clone the repository and update the submodules.

```
git clone --recurse-submodules https://github.com/dibyendumajumdar/Suravi.git
```

* Run the appropriate build script.

### Setup environment

Set environment variables appropriately for locating the distro by invoking the provided `*env` script in the installation bin directory.


