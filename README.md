# Bad Programming Language 🦀💀

> "Why catch errors at compile time when you can catch them 500ms into runtime with a stack trace?"

**Bad** is an interpreted programming language that combines the developer velocity of a slow interpreter with the cognitive load of Rust's compile-time checks—but checked at runtime.

## Features

- 🐌 **Slow by Design** - Verbose Ruby logic ensures maximum wait time
- 🔒 **Runtime Borrow Checker** - All the pain of ownership, none of the compile-time safety
- 😭 **Strict Types** - `Disappointment<T, E>` monads everywhere
- 🚫 **No Loops** - Only `map`, `filter`, and `fold`. Suffer functionally.
- ⏰ **Explicit Lifetimes** - Annotate everything with `'a`, `'b`, etc.

## Installation

```bash
bundle install
```

## Usage

```bash
ruby bin/bad your_file.bad
```

## Language Syntax

### Function Definitions

```rust
fn_evitable pure_function(x: int) -> int {
  x + 1
}

fn_messy impure_function() {
  io::print("Side effects!");
}
```

### Variables

```rust
let immutable = 42;
regret mutable = "I can change";
```

### Ownership & Borrowing

```rust
let owned = "mine";
some_function(owned);      // MOVED! owned is now invalid
// owned; // Bad::UseAfterMoveError!

let borrowed = "shared";
some_function(&borrowed);  // Immutable borrow
borrowed;                  // Still valid!

regret mutable_ref = "changeable";
mutate_it(&mut mutable_ref);  // Mutable borrow
```

### The Disappointment Monad

```rust
fn_evitable might_fail(x: int) -> Disappointment<int, str> {
  match x > 0 {
    true  => Disappointment::Fine(x),
    false => Disappointment::Awful("negative vibes"),
  }
}
```

## License

WTFPL - Do What The F\*\*\* You Want To Public License
