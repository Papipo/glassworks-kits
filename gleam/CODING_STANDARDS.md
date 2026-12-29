# Gleam coding standards

Source: <https://gleam.run/documentation/conventions-patterns-and-anti-patterns/>.

"Always" rules are requirements; "When useful" rules are advice. A rule keeps its number, so they aren't in order.

## Always

### Conventions

1. Use qualified syntax for functions and constants from other modules. Types and record constructors may be unqualified when that stays readable.
2. Annotate every module function's arguments and return type.
3. Fallible functions return `Result`, never `Option`, and do not panic. Panics are acceptable only at the top level of application code.
4. Module names are singular in every segment: `app/payment/invoice`.
5. Write acronyms as one word: `Json`, `build_json`.
6. Name conversions `x_to_y`. Drop the type name when the module matches it (`identifier.to_string`), name the format when there is one (`date_to_rfc3339`), and prefer a more descriptive verb when there is one (`round`).
7. Name fallible functions for the domain operation (`parse_json`). Use `try_` only for an early-returning variant of an existing function.
8. Do not reimplement what `gleam_stdlib`, `gleam_time`, `gleam_json`, `gleam_http`, `gleam_erlang`, `gleam_otp` or `gleam_javascript` provide.
9. Configure development tools in `gleam.toml` under `tools.<name>`, not in their own files.
10. `src` is for the package and cannot import `dev_dependencies`, `dev/` or `test/`. `test` is for tests. `dev` is for development code.
44. Never give a built-in name another meaning, by defining it or by importing it unqualified: the constructors `Ok`, `Error`, `True`, `False` and `Nil`, and the types `Int`, `Float`, `String`, `Bool`, `List`, `Result`, `Nil`, `BitArray` and `UtfCodepoint`. After `import other.{Ok}`, every `Ok` in the file is the other module's, and Gleam doesn't warn.

### Anti-patterns

11. Abbreviated names. Write names in full.
12. Fragmented modules. Do not split early, and do not treat a large module as a problem. Prefer one small, well-designed API.
13. `panic` or `let assert` in libraries, except OTP libraries with a suitably designed supervision tree.
14. Modules outside the package's own namespace: use `src/my_package/`.
15. Modules inside another package's namespace, such as `src/lustre/` in a package you do not own.
16. Module boundaries based on kinds or design patterns (`types`, `utilities`, `controllers`). Group by business domain.
17. Check-then-assert. Use pattern matching or `result.try` and `result.map`.
18. `Dynamic` as an FFI argument or return type. Define a type for exactly what is expected.
19. Catch-all final patterns in `case`, where they can be avoided. Match every variant, so adding one forces an update.
20. Category theory abstractions. Solve specific problems concretely.
49. `@target`. Code for one target goes in a package of that target, with its tests, or behind a function with an implementation for each target (`@external`, or a body in Gleam). If neither fits, stop and report it: giving up a target is the owner's decision.

### Processes (Erlang target)

The skill `gleam-otp` shows each with the packages' functions.

28. Every process that outlives the function that started it is a child of a supervisor. Write it as an actor (`gleam/otp/actor`) or give it a start function, wrap it with `supervision.worker`, and add it to a `static_supervisor`; the program's entry point starts one tree and everything long-lived hangs from it.
29. Processes started while the program runs (one per request, per connection, per session, per job) are children of a `factory_supervisor`, started with `factory_supervisor.start_child`. They are never spawned by whichever process happened to need them.
30. Never `process.spawn_unlinked`. `process.spawn` is only for short work that the caller itself waits for, with a limit, before it returns; anything else is rule 28 or 29. A helper that returns while a process it spawned is still running is a defect, in `src` and in `test` alike.
31. Every wait has a limit. Use `process.receive` and `actor.call` with a time-out; `actor.call` crashes the caller when it runs out, so where a late answer is foreseen wait with `process.receive` and handle its `Error` as an error of the domain; `process.receive_forever` and `process.call_forever` are only for a process whose supervisor will stop it.
32. Create names (`process.new_name`) once, when the program starts, and pass them down. Never create one per call, per request or inside a supervised process: each is an atom, and atoms are never freed.
33. An actor's state is its own. Other code reaches it by messages to its `Subject`, never through a shared table or a process dictionary, and an actor that cannot continue stops (`actor.stop_abnormal`) so that its supervisor restarts it, instead of carrying on with a state it does not trust.
35. A process's initialisation returns at once: its start answers as soon as it can take messages. Work that takes time (reading files, running a command, a call over the network) is never done in the initialiser; the process sends itself a message as its initialiser ends, and does that work on it, or hands it to a process of its own whose answer comes back as a message. A supervisor gives up on a child that is slow to start, and a process busy with slow work answers nothing else.

### Data from outside

34. Parse, don't validate. Data from outside the program (a JSON line on a channel, a hook event, a YAML file, a command line, a program's output) is decoded once, where it enters, into a type that can only hold what the program accepts (`gleam/dynamic/decode`, one decoder per shape, defined once and reused wherever that shape arrives), and everything after takes that type. No function inspects a `String` or a `Dynamic` for its shape and passes it on as it was; `string.contains`, `string.starts_with` or a split by hand never stand in for a decoder; and a test reads what a program wrote through the decoders the program itself uses, never by searching its text.
36. One definition a shape, for both directions. Data that leaves the program (a line of JSON, a file another program reads, an answer on a channel) is written by an encoder of its type, defined once beside the decoder that reads it back; no JSON object is put together where it is printed, and no JSON is made by joining strings. Where something else must follow the shape (a schema handed to a program, an editor's schema of a configuration file, a page of documentation), it comes from that same definition and is never written a second time by hand. A package that gives the decoder, the encoder and the schema from one definition (a codec) is used in place of three written apart.
40. No bare `String` is passed around, unless it is prose: text a person reads, such as a message, a description or a comment. Anything a program reads or acts on travels in a type, made once where it enters (rule 34) or where it is made. That covers a path, a process or group id, a name another program looks up (a branch, a sandbox, an environment variable), an identifier, a URL, a host and a hash. A closed set of values is a custom type (rule 23). A type whose values are constrained is opaque. It is turned back into a `String` only at the edge that hands it to another program or to a person.
    - A `String` in a named field of a custom type is fine when the text has no shape of its own to check, as the extension in `Snapshots(folder: Path, extension: String)`: the type and the field's name say what it is, and a type for it alone would add only a `.text` to read it back. It travels inside that type, never out of it on its own.
    - Wrapping strings in a record isn't enough when they do have a shape: a path held as `List(String)` that any module can build is still made of bare strings. Parse it once, into an opaque type.

### Lists, patterns and functions

41. Keep a collection as a list and match its shape. Don't turn it into a count, a flag or a type that only says none, one or several: `[]`, `[_]` and `[_, _, ..]` already say it, and the list still holds the values an error or a message needs.
43. Use a function capture, `list.any(_, is_valid)`, instead of an anonymous function that only passes its one argument on.
45. Return early on a condition with `bool.guard`. Its `return:` is worked out either way: where that has an effect or a cost, use `bool.lazy_guard`. When the branch needs a value bound first, write a `case` instead.
46. Match on the values themselves, not on a chain of `&&` or `||` over them: each pattern then says which case it is, and an error can say what is wrong. Rule 17 is a case of this.
47. Match characters as strings, such as `"a"`, not as the numbers of their codepoints, wherever a pattern or a comparison of strings can do it. Code that escapes or refuses characters is the exception: it goes through `string.to_utf_codepoints`, one codepoint at a time. Functions that work on graphemes, such as `string.to_graphemes`, `string.pop_grapheme`, `string.contains`, `string.replace` and `string.split`, can miss a `'` or a `\n` joined to the character beside it.
48. Values that travel together are a record or a custom type, not a tuple: a field has a name, and two values of one type can't change places unnoticed.

### Comments

22. Comment only a why that the name, the type and the code can't show, in a sentence or two. Unclear code is made clear, not commented.

### A pure core

38. A pure core, its effects at the edge (sans-io). Decisions are made by functions that take data and return data. What to do next is itself a value (a command to run, a file to write, a message to send), which the code at the edge carries out, feeding the result back in as data. The core reads no file, runs no command, reads no clock and sends nothing, and it is tested with values alone, without stand-in programs or folders. A request builder and a response parser for an API client are one case of it: do not take a send function as an argument. In a small project the pure functions may sit beside the ones that do the effects, each decision still a pure function tested alone: cutting the two apart whole may not be worth it there, though the code is more maintainable for it. In Lustre, `init`, `update` and `view` are that core, and its effects are the edge: the skill `lustre`.

### Tests

27. Run tests under [unitest](https://github.com/jtdowney/unitest), 2.0.0 or later from Hex: parallel workers and a random order. A named test runs through unitest's `--test`. A test that fails only in some order or only beside another is fixed, never pinned to an order, a seed or one worker.

39. A test is written at the lowest seam that shows its behaviour. A behaviour a lower seam shows is not tested through a browser, and a test found above its seam is moved down when its code is next changed.
    - **A decision** (a rule, a sum, what comes next): its pure function, with values (rule 38).
    - **A query**: the function that runs it, against the database (the `sql` kit's skill `sql-squirrel-parrot`).
    - **Data in or out**: its decoder and its encoder, with the JSON (rules 34 and 36).
    - **What a Lustre screen does** (what a message makes of the model, what the view shows for a model, which message a click, an input or a form sends): a simulation, `lustre/dev/simulate` with `lustre/dev/query`, which needs no browser. `simulate.start` takes the application the program itself builds (`lustre.simple`, `lustre.application`); `simulate.click`, `input`, `submit` and `event` act on the element a query finds (`query.element(query.test_id("…"))`), `simulate.message` sends a message, and `simulate.model`, `simulate.view` and `simulate.history` are what the test asserts on. A simulation runs no effect ("effects produced by a simulated application are never run"): the answer an effect would bring is given with `simulate.message`, and the effect's own work is not shown. An event reaches the first element the query matches, with no capture and no bubbling, and an element that is not there is a `Problem` in the history, never a crash: assert the model, the view or the history after it.
    - **The browser** (end-to-end tests, with Playwright): every screen reached once, and each use case from its first screen to its last, through the real server. Nothing else: a rule, an empty state, a wording, a validation or an error's text is one of the seams above.

    `lustre/dev/simulate` needs `lustre` 5.1.0 or later. Before 5.8.0, build the application with `simulate.simple` or `simulate.application`.

## When useful

21. Error types describe the domain, each variant carries details, and a lower-level error can be a field.
23. Make invalid states impossible with custom types.
24. Replace bools with descriptive custom types.
26. Builders for records with many optional fields: `button.new(text: "Continue") |> button.large`.
42. Where it reads better, don't `case` over several `Bool`s worked out beforehand: match the data they came from, or hold the choices as a list of values and search it:

    ```gleam
    // Not this
    case is_in(paths.build), is_in(paths.tests), is_in(paths.code) {
      True, _, _ -> Build
      False, True, _ -> Tests
      False, False, True -> Code
      False, False, False -> Other
    }

    // This: each location says what it holds
    case list.find(locations, holds(_, file)) {
      Ok(location) -> location.area
      Error(Nil) -> Other
    }
    ```
