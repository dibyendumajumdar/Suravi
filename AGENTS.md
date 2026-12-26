# General Guidelines

* Do not commit code.
* In general, focus is on bug fixes and not enhancements.
* The process for bug fixes is as follows.
  * We first document the bug and example reproducer.
  * The Repo owner creates a github issue.
  * We then design and document the fix in the original repo which is a submodule in Suravi.
  * Then we implement the fix and add tests.
  * The code is reviewed and committed by Repo owner.
  * We then update the git module in this repo.
* Each bug or problem will be dealt with separately.
* If developing on Windows - also use WSL to run tests on Linux if possible.
* Our goal is to test the modules in interpreted and JIT modes - ultimately also with the new Ravi compiler.