# smallheap

A faster heap for sysl programs that make many small `&T` boxes. Every box, string and buffer the
program makes comes from it, and no code that uses them changes.

```hocon
dependencies {
  smallheap { git = "github.com/sysl-lang/smallheap", version = "0.1.1" }
}
```

The package's manifest names its two functions as the program's `allocator`, so the dependency is
what chooses the heap, and no file has to import anything. It needs sysl 0.27.0 or newer. A program
that does not depend on this package keeps libc's `malloc` and `free`.

A program has one heap, so this package cannot be used with another that names an allocator.

## What it does

- **A block of up to 256 bytes** comes from a free list of the calling thread's own, one list for each
  16 bytes of size. Taking one and giving it back is a few instructions, with no lock.
- **A larger block, or one on a boundary past 16 bytes,** is libc's.
- **A block may be freed on any thread.** It has no header and no owner: the thread that frees it keeps
  it for its own next allocation. A thread's list holds up to two batches of 8 KB; past that, a whole
  batch moves to a list all threads share, and a thread whose list is empty takes one from there. That
  move is the only place with a lock.
- **A thread that ends** leaves its lists and the uncut part of its chunk to the others. What it still
  allocates or frees after that, in another library's destructor, works.
- **After a `fork`** the child can allocate, whatever the parent's other threads were doing.
- **Out of memory** answers null, which stops a sysl program at the allocation, as it does with libc's
  heap.

`sh.sysl.smallheap.held()` answers how many bytes the pool has taken from libc.

## What it does not do

- **Memory is not returned to the system.** Small blocks are cut from 64 KB chunks, which are kept for
  reuse until the program ends.
- **Memory freed at one size does not serve another.** The pool holds at most the sum of each size's
  own peak, rounded up to 16 bytes, plus up to two batches of a size per thread and a chunk per thread.
  A program whose peaks are of different sizes at different times holds more than it would with libc:
  `phases` below.
- **It does not check anything.** A double free or a use after free in unsafe code corrupts a list
  rather than stopping the program. In a build for AddressSanitizer (`-fsanitize=address`) every block
  is libc's, so those are found there as usual. ThreadSanitizer builds keep the pool.
- **A shared library that uses it must not be unloaded** (`dlclose`) while a thread that has called it
  is still running, since that thread's end calls into it.

## Where it runs

macOS and 64-bit Linux, on aarch64 and x86-64; the manifest refuses other targets. It works in a
program, a `build-c` archive and a `--shared` library; `sh host/run.sh` links both kinds into a C
program with threads of its own.

The tests pass on macOS (Apple silicon) and on Linux (Ubuntu 24.04, aarch64, and x86-64 under
Rosetta). For x86-64 macOS, 0.1.0 has been compiled and not run. The numbers below are from macOS.

## Benchmarks

`sh bench/run.sh`, on an Apple M5 Pro (18 cores, 64 GB, macOS 27.0.1), sysl 0.26.1 `--release`.
Medians of five runs; the peak is the largest of the five. Other work was running on the machine, so
the instruction counts are the steadier column.

| benchmark | heap | user s | wall s | instructions (G) | peak MB |
|---|---|---|---|---|---|
| `tree`: trees of small boxes, one thread | libc | 0.46 | 0.60 | 11.51 | 1.5 |
| | smallheap | 0.28 | 0.29 | 5.08 | 1.4 |
| `threads`: the same on eight threads | libc | 4.08 | 0.64 | 91.98 | 2.3 |
| | smallheap | 2.22 | 0.30 | 40.58 | 1.7 |
| `text`: short strings and `Buf`s | libc | 0.19 | 0.19 | 4.81 | 1.7 |
| | smallheap | 0.15 | 0.15 | 3.77 | 1.4 |
| `pipe`: one thread makes, another frees | libc | 1.57 | 0.80 | 11.32 | 1.8 |
| | smallheap | 1.62 | 0.81 | 4.55 | 1.8 |
| `phases`: a peak of one size, then another | libc | 0.05 | 0.07 | 1.67 | 82.0 |
| | smallheap | 0.02 | 0.03 | 0.44 | 104.1 |
| `spawn`: 50,000 threads of one box each | libc | 0.17 | 1.01 | 5.15 | 1.7 |
| | smallheap | 0.19 | 1.09 | 5.25 | 1.5 |

**Where it does not help.** `pipe` takes as long either way: the time goes to moving the boxes between
two cores, not to the allocator. `phases` holds 27% more memory at its peak. `spawn` is slightly
slower, since each thread sets up a heap and gives it back. A program whose blocks are mostly larger
than 256 bytes uses libc's heap for them and gains nothing.

**A program with gigabytes of live boxes can get slower.** The sysl compiler compiling itself (about
5 GB live) ran 10% fewer instructions with this heap and still took 4% more time, in each of six
pairs. The same compiler was 7% faster on a 12,000-line program (0.4 GB). Measure a large program
both ways before keeping it.

## Tests

`sysl test .` runs 22: every size at every class edge, wide boundaries, live blocks checked byte by
byte under random orders and under eight threads freeing each other's blocks, a producer and a
consumer, threads that end, destructors that allocate after the heap is gone, `fork`, and no memory.

## License

ISC
