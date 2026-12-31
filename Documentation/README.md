# Ravi / Lua Distribution

<a name="penlight.dok"></a>
# Penlight #

 * [Introduction](pl01-introduction.md)
 * [Tables and arrays](pl02-arrays.md) 
 * [Higher-level operations on strings](pl03-strings.md) 
 * [Paths and Directories](pl04-paths.md) 
 * [Date and Time](pl05-dates.md) 
 * [Data](pl06-data.md)
 * [Functional Programming](pl07-functional.md) 
 * [Additional Libraries](pl08-additional.md) 
 * [Technical Choices](pl09-discussion.md) 

<a name="paths.dok"></a>
# Filename Manipulation Package #

This package provides portable functions and variables to manipulate the file system :
 
  * [Manipulating filenames](paths-filenames.md) : functions for manipulating filenames ;
  * [Directory functions](paths-dirfunctions.md) : functions for listing and manipulating directories ;
  * [Directory paths](paths-dirpaths.md) : paths to well known directories ;
  * [Miscellaneous](paths-misc.md) : uncategorized functions ;

<a name="lpeglabel.dok"></a>
# Parsing Expression Grammers #

 * [LPeg](lpeg.md) - Parsing Expression Grammars For Lua
 * [LPegLabel](lpeglabel.md) - Parsing Expression Grammars (with Labels) for Lua 

<a name="luv.dok"></a>
# LibUV #

* [luv](luv.md) - Low level interface to `libuv`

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
  * [Torch examples](t7index.md#torch.examples.dok): how to run them, and where to get the real [datasets](t7index.md#torch.datasets.dok).


<a name="nn.dok"></a>
# Neural Network Package #

This package provides an easy and modular way to build and train simple or complex neural networks using [Torch](https://github.com/torch/torch7/blob/master/README.md):
  
  * Modules are the bricks used to build neural networks. Each are themselves neural networks, but can be combined with other networks using containers to create complex neural networks:
    * [Module](t7nnmodule.md#nn.Module) : abstract class inherited by all modules;
    * [Containers](t7nncontainers.md#nn.Containers) : container classes like [Sequential](t7nncontainers.md#nn.Sequential), [Parallel](t7nncontainers.md#nn.Parallel) and [Concat](t7nncontainers.md#nn.Concat);
    * [Transfer functions](t7nntransfer.md#nn.transfer.dok) : non-linear functions like [Tanh](t7nntransfer.md#nn.Tanh) and [Sigmoid](t7nntransfer.md#nn.Sigmoid);
    * [Simple layers](t7nnsimple.md#nn.simplelayers.dok) : like [Linear](t7nnsimple.md#nn.Linear), [Mean](t7nnsimple.md#nn.Mean), [Max](t7nnsimple.md#nn.Max) and [Reshape](t7nnsimple.md#nn.Reshape); 
    * [Table layers](t7nntable.md#nn.TableLayers) : layers for manipulating tables like [SplitTable](t7nntable.md#nn.SplitTable), [ConcatTable](t7nntable.md#nn.ConcatTable) and [JoinTable](t7nntable.md#nn.JoinTable);
    * [Convolution layers](t7nnconvolution.md#nn.convlayers.dok) : [Temporal](t7nnconvolution.md#nn.TemporalModules),  [Spatial](t7nnconvolution.md#nn.SpatialModules) and [Volumetric](t7nnconvolution.md#nn.VolumetricModules) convolutions ; 
  * Criterions compute a gradient according to a given loss function given an input and a target:
    * [Criterions](t7nncriterion.md#nn.Criterions) : a list of all criterions, including [Criterion](t7nncriterion.md#nn.Criterion), the abstract class;
    * [MSECriterion](t7nncriterion.md#nn.MSECriterion) : the Mean Squared Error criterion used for regression; 
    * [ClassNLLCriterion](t7nncriterion.md#nn.ClassNLLCriterion) : the Negative Log Likelihood criterion used for classification;
  * Additional documentation :
    * [Overview](t7nnoverview.md#nn.overview.dok) of the package essentials including modules, containers and training;
    * [Training](t7nntraining.md#nn.traningneuralnet.dok) : how to train a neural network using [StochasticGradient](t7nntraining.md#nn.StochasticGradient);
    * [Testing](t7nntesting.md) : how to test your modules.

<a name='optim.dok'></a>
# Optimization package

This package contains several optimization routines and a logger for [Torch](https://github.com/dibyendumajumdar/ravi-torch7):

 * [Overview](t7optimintro.md);
 * [Optimization algorithms](t7optimalgos.md);
 * [Logger](t7optimlogger.md).

<a name="autograd.dok"></a>
# AutoGrad package #

The [Autograd](t7autograd.md) package provide automatic differentiation of [Torch](https://github.com/dibyendumajumdar/ravi-torch7) expressions.
It is **deprecated**: it is kept for existing code, and its known issues, listed at the top of its page, will not
be fixed.

For a PyTorch-like interface see the `autodiff` package below.

<a name="autodiff.dok"></a>
# Autodiff package

[autodiff](t7autodiff.md) is automatic differentiation with a PyTorch-like interface: tensors that
remember how they were computed and have `backward()`, modules (`Linear`, `Embedding`, `LayerNorm` ...),
functions (`softmax`, `crossEntropy` ...) and optimizers (`SGD`, `Adam`, `AdamW`). Element-wise
operations broadcast. It is written in Lua and needs only the `torch` package; layers of the `nn` package
can be used inside it. The page has a table for readers who know PyTorch. An example, a small GPT that
learns to write text character by character, is in `ravi-torch7-demos/char-gpt`. How the package is
built is described in the [design note](autodiff-design.md).

<a name="image.dok"></a>
# Image package

This package has functions for processing images, which are tensors of size `nChannel x height x width`:

 * [Saving and loading](t7imagesaveload.md) images as JPEG, PNG, PPM and PGM;
 * [Simple transformations](t7imagesimpletransform.md) like translation, scaling and rotation;
 * [Parameterized transformations](t7imageparamtransform.md) like convolutions and warping;
 * [Simple drawing routines](t7imagedrawing.md) like drawing text or a rectangle on an image;
 * [Graphical user interfaces](t7imagegui.md), which need the `qt` package. It is not part of Suravi, so `image.display` only prints a warning;
 * [Color space conversions](t7imagecolorspace.md) from and to RGB, YUV, Lab, and HSL;
 * [Tensor constructors](t7imagetensorconstruct.md) for test images and for Gaussian and Laplacian kernels.

JPEG and PNG files, and the test images from `image.lena()` and `image.fabio()`, need the libraries `libjpeg` and `libpng`
when Suravi is built. For Windows they are included in Suravi.

<a name="rnn.dok"></a>
# Recurrent neural network package

The `rnn` package extends `nn` with recurrent networks: RNNs, LSTMs, GRUs and their bidirectional forms.
Load it with `require 'rnn'`; its modules are added to the `nn` table.

 * [Recurrent modules](t7rnnrecurrent.md) consider successive calls to `forward` as different time-steps in a sequence;
 * [Sequencer modules](t7rnnsequencer.md) `forward` entire sequences through a decorated `AbstractRecurrent` instance;
 * [Sequencer criterions](t7rnncriterion.md) handle `input` and `target` sequences;
 * [Miscellaneous modules and criterions](t7rnnmiscellaneous.md) for things like noise contrastive estimation (NCE) and zero-masking;
 * [Reinforce modules and criterions](t7rnnreinforce.md) implement the REINFORCE learning rule.

These documents are the originals. What they say about CUDA (`cutorch`, `cunn`, `:cuda()`) and about the
`dataload` and `nnx` packages does not apply, as those are not part of Suravi. The
[examples](https://github.com/dibyendumajumdar/ravi-torch7-rnn/tree/ravi-distro/examples) listed there
as simple training scripts run as they are; the advanced ones need `dataload`.

<a name="torchx.dok"></a>
# Torch extensions package

[torchx](t7torchx.md) has a few extensions to `torch` and `paths`, such as `torch.concat`, `torch.find`,
`torch.group`, `torch.md5`, `torch.AliasMultinomial` and `paths.indexdir`. The `rnn` package needs it.
`paths.indexdir` is written in plain Lua here and also works on Windows; `torch.MultiCudaTensor` needs
CUDA and cannot be used.

<a name="graph.dok"></a>
# Graph package

[graph](t7graph.md) has directed graphs of nodes and edges, with breadth-first and depth-first visits,
topological sort and cycle detection. With Graphviz installed it also draws a graph and computes a layout.
The `nngraph` package needs it.

<a name="nngraph.dok"></a>
# Neural network graph package

[nngraph](t7nngraph.md) builds `nn` networks as graphs. Calling a module on other nodes, as in
`nn.Linear(10, 20)(x)`, gives a node; `nn.gModule(inputs, outputs)` turns the graph into one module that
is used like any other. This makes networks with several inputs and outputs, branches and skip
connections easy to write. It can annotate the nodes, draw the network and, in debug mode, mark the
node where an error happened.
