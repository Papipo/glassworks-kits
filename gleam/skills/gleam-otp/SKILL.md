---
name: gleam-otp
description: Use before writing or changing Gleam code that starts, supervises, names or talks to a process - anything importing gleam/erlang/process, gleam/otp/actor, gleam/otp/static_supervisor, gleam/otp/factory_supervisor or gleam/otp/supervision, or that keeps state, runs work in the background, or does something once per request, connection, session or job.
---

# Processes in Gleam

Processes run on the Erlang target only, with the packages `gleam_erlang` (`gleam/erlang/process`) and `gleam_otp` (`gleam/otp/actor`, `static_supervisor`, `factory_supervisor`, `supervision`). If `erl` is not there, say so and stop.

The rules are rules 28 to 33 of the kit's `CODING_STANDARDS.md`, and a reviewer blocks on each.

## One tree, started once

Every process that outlives the function that started it is a child of a supervisor. The program's entry point makes the names, starts one tree, and everything long-lived hangs from it:

```gleam
import gleam/erlang/process
import gleam/otp/actor
import gleam/otp/static_supervisor as supervisor
import gleam/otp/supervision

pub fn start_tree(counter_name: process.Name(Message)) -> actor.StartResult(_) {
  supervisor.new(supervisor.OneForOne)
  |> supervisor.add(supervision.worker(fn() { start_counter(counter_name) }))
  |> supervisor.start
}

fn start_counter(name: process.Name(Message)) -> actor.StartResult(_) {
  actor.new(0)
  |> actor.named(name)
  |> actor.on_message(handle_message)
  |> actor.start
}
```

- `OneForOne` when the children are independent, `OneForAll` when none is of use without the others, `RestForOne` when the later ones depend on the earlier ones; add what is depended on first.
- A child is `Permanent` by default; `supervision.restart(child, supervision.Transient)` for work that may finish, `Temporary` for work nobody repeats.
- `supervisor.restart_tolerance(intensity:, period:)` says how many restarts in how many seconds before the supervisor gives up; set it on purpose, lower near the top.
- A supervisor inside a supervisor is added with `supervisor.supervised(builder)`, never started by hand.

## Children started while the program runs

One process per request, connection, session or job is a child of a `factory_supervisor`, never a spawn from the process that needed it:

```gleam
import gleam/otp/factory_supervisor as factory

let jobs =
  factory.worker_child(start_job)   // fn(argument) -> actor.StartResult(_)
  |> factory.named(jobs_name)
  |> factory.supervised
// ... added to the tree with supervisor.add(jobs)

// later, from any process that was given jobs_name:
let assert Ok(started) =
  factory.get_by_name(jobs_name) |> factory.start_child(job_identifier)
```

## Spawning

- Never `process.spawn_unlinked`.
- `process.spawn` (linked) is only for short work that the caller itself waits for, with a limit, before it returns. A function that returns while a process it spawned is still running is a defect, in `src` and in `test` alike: that process belongs under a supervisor.
- A test stops what it started, however it ends, and leaves nothing running.

## Messages and waits

- An actor's state is its own: other code sends messages to its `Subject` and never reaches the state another way.
- A request that needs an answer is `actor.call(subject, waiting: milliseconds, sending: Request)`; `process.receive(subject, within: milliseconds)` for a plain subject. Every wait has a limit. `actor.call` crashes the caller when the time runs out, so it is for a callee that always answers in time; where a late or missing answer is foreseen, send a reply subject and wait with `process.receive`, which gives a `Result` to handle as an error of the domain.
- `process.receive_forever` and `process.call_forever` only inside a process whose supervisor will stop it.
- An actor that cannot go on stops with `actor.stop_abnormal(reason)`, so that its supervisor restarts it in a known state; it does not carry on with a state it does not trust. What the domain foresees is a `Result`, not a crash.

## Names

`process.new_name` makes an atom, and atoms are never freed: make every name once, when the program starts, and pass it down. Never one for each call, each request or each child, and never inside a supervised process (it would make a new one at every restart). A process that others must find after a restart is found by its name (`process.named_subject(name)`), never by a `Subject` or `Pid` kept from before the restart.
