---
name: lustre-purity
description: Use when writing or changing Lustre code (client or server components) in a Gleam project, in particular its init, update and view functions.
---

# Lustre purity

`init`, `update` and `view`, in client and server components alike, never perform side effects directly. They take values in and return values out. This is rule 38 of the kit's standards (a pure core, its effects at the edge) as Lustre keeps it.

- Every side effect goes through `effect.from` or one of Lustre's own effects (for example `effect.none`, or the effects in `lustre/effect` and the `lustre_http`-style packages). `init` and `update` return the effect alongside the new model.
- `view` returns only elements. It does not start requests, read the clock, generate random values, write storage or log.
- Use FFI only for browser calls Gleam can't make, and call it from inside an effect, never from `init`, `update` or `view`.
- Keep time, randomness and IDs out of `update`. Get them in an effect and send the result back as a message.

When in doubt, ask: can I call this function twice with the same arguments and get the same result, with nothing else changing? If not, it belongs in an effect.

## Testing what a screen does

Because the three functions are pure, what a screen does is tested with no browser (rule 39 of the kit's standards): start the application in a simulation, act on it, and assert the model, the view or the history.

```gleam
import lustre/dev/query
import lustre/dev/simulate

let saved =
  simulate.start(application, Nil)
  |> simulate.input(on: query.element(query.test_id("name")), value: "Ada")
  |> simulate.click(on: query.element(query.test_id("save")))
  // No effect runs in a simulation: give the answer the effect would bring.
  |> simulate.message(ServerSaved(Ok(profile)))

assert simulate.model(saved) == Saved(profile)
let assert Ok(_) =
  query.find(in: simulate.view(saved), matching: query.element(query.text("Saved")))
```

- `application` is the one the program builds (`lustre.application(init, update, view)`), not a copy made for the test.
- An event reaches the first element its query matches, and does not bubble. A query that matches nothing leaves a `Problem` in `simulate.history` and the model as it was, so a test that only reads the model can pass for the wrong reason: assert what the event changed.
- The effect's own work (a request, storage, a browser call) is not shown by a simulation. It is reached by the use case that passes through it in the browser tests, and by the request builder's and the response parser's own tests.
