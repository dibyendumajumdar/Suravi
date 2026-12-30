<a name="graph.dok"></a>
# Graph Package

This package provides graphical computation for [Torch](https://github.com/torch/torch7/blob/master/README.md).


In Suravi the package runs the `dot` program of Graphviz to draw a graph, where the original called the
Graphviz libraries through the LuaJIT `ffi`. `graph.graphvizInstalled()` says whether `dot` can be run.
`graph.dot(g, title, name)` writes `name.svg` and `name.dot`; a file name must be given, as there is no qt window.
`graph.graphvizFile(g, algorithm, fname)` writes any type `dot` knows, taken from the extension of `fname`.
Run the tests with `lua -e "require 'graph' graph.test()"`.

## Requirements

You need *not* `graphviz` to be able to use this library but, if you have it, you will be able to display the graphs that you have created. For installing the package run the appropriate command below:

```bash
# Mac users
brew install graphviz
# Debian/Ubuntu users
sudo apt-get install graphviz -y
```

On Windows, install Graphviz from its web site and add its `bin` folder to the `PATH`.

## Usage

```lua
require 'graph'

g = graph.Graph()
root = graph.Node(10)
n1 = graph.Node(1)
n2 = graph.Node(2)
nend = graph.Node(20)
g:add(graph.Edge(root, n1))
g:add(graph.Edge(root, n2))
g:add(graph.Edge(n1, nend))
g:add(graph.Edge(n2, nend))

-- visit the nodes breadth first and depth first, starting at a node
root:bfs(function(node) print(node:label()) end)
root:dfs(function(node) print(node:label()) end)

-- the nodes in an order where each comes after the nodes that point to it
sorted = g:topsort()

print(g:hasCycle())          -- false
print(#g:roots(), #g:leaves())   -- 1  1
print(g:todot())             -- the graph in the dot language

-- with Graphviz installed: write g.svg and g.dot
if graph.graphvizInstalled() then
   graph.dot(g, 'Graph', 'g')
   positions = graph.graphvizLayout(g, 'dot')   -- n x 2 tensor, coordinates between 0 and 1
end
```

 * `graph.Node(data)` is a node holding any value; `node:add(child)` adds a child, `node.children` lists them.
 * `graph.Edge(from, to)` is a directed edge between two nodes.
 * `graph.Graph()` holds nodes and edges: `add(edge)`, `clone()`, `reverse()`, `hasCycle()`, `topsort()`,
   `roots()`, `leaves()`, `todot(title)`.
