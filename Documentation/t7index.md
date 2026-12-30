<a name="torch.reference.dok"></a>
# Torch Package Reference Manual #

__Torch__ is the main package in [Torch7](http://torch.ch) where data
structures for multi-dimensional tensors and mathematical operations
over these are defined. Additionally, it provides many utilities for
accessing files, serializing objects of arbitrary types and other
useful utilities.

<a name="torch.reference.dok"></a>
## Torch Packages ##

  * Tensor Library
    * [Tensor](t7tensor.md) defines the _all powerful_ tensor object that provides multi-dimensional numerical arrays with type templating.
    * [Mathematical operations](t7maths.md) that are defined for the tensor object types.
    * [Storage](t7storage.md) defines a simple storage interface that controls the underlying storage for any tensor object.
  * File I/O Interface Library
    * [File](t7file.md) is an abstract interface for common file operations.
    * [Disk File](t7diskfile.md) defines operations on files stored on disk.
    * [Memory File](t7memoryfile.md) defines operations on stored in RAM.
    * [Pipe File](t7pipefile.md) defines operations for using piped commands.
    * [High-Level File operations](t7serialization.md) defines higher-level serialization functions.
  * Useful Utilities
    * [Timer](t7timer.md) provides functionality for _measuring time_.
    * [Tester](t7tester.md) is a generic tester framework.
    * [CmdLine](t7cmdline.md) is a command line argument parsing utility.
    * [Random](t7random.md) defines a random number generator package with various distributions.
    * Finally useful [utility](t7utility.md) functions are provided for easy handling of torch tensor types and class inheritance.

<a name="torch.examples.dok"></a>
## Torch examples ##

The Suravi submodules `ravi-torch7-tutorials` and `ravi-torch7-demos` have example programs for the Torch libraries. They are not part of the build.
One of them, `char-gpt` in `ravi-torch7-demos`, is new: a small GPT written with the [autodiff](t7autodiff.md) package.
The script `run_torch_examples.lua`, in the top folder of Suravi, runs the ones that work with Suravi and checks their results, using small synthetic datasets:

```
lua run_torch_examples.lua [part of a name]
ravi run_torch_examples.lua [off|auto|full] [part of a name]
```

With Ravi, the first argument is the JIT mode. See the README files of the two submodules for how to run a single example.

<a name="torch.datasets.dok"></a>
### Using the real datasets ###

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

`run_torch_examples.lua` works in the subfolder `suravi-examples` of that folder, which can be deleted afterwards.
