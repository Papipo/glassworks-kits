---
name: otp-workers
description: Use before writing or changing a process that holds state or handles messages on the Erlang runtime: choosing between gen_server, gen_statem and gen_event (an actor in Gleam), calls and casts and their time-outs, unexpected messages, links and monitors, trapping exits, registered names, crashing or handling an error, a hand-written receive loop.
---

# OTP: workers

Source: <https://www.erlang.org/doc/system/design_principles.html> and the chapters it leads to, read on 2026-11-19. The Erlang names are the source's; where `gleam_otp` has its own name it follows in brackets. Rules keep one numbering across the three OTP skills (`otp-supervision-tree` 1 to 12, `otp-workers` 13 to 21, `otp-applications-and-releases` 22 to 31), so a rule can be cited by its number.

Every rule here is a requirement. Where a process belongs and how it is supervised is in the skill `otp-supervision-tree`: read it first if this process is new.

## Workers

13. Use the behaviour that fits. A server that holds state and answers requests: `gen_server` (`actor`). A process whose answer to an event depends on which state it is in, with time-outs, postponed events or actions on entering a state: `gen_statem`. Many independent handlers of one stream of events (logging, alarms): `gen_event`. A hand-written receive loop only when none fits, and then started by `proc_lib` and answering system messages through `sys` (rule 21).
14. Clients use the functions the server's module exports, never its message shapes. A request that needs an answer is a call, and a call has a time-out (5 seconds by default in Erlang; given at every call in Gleam): decide what a time-out means for the caller. A request that needs none is a cast, and a cast to a process that is gone is silently lost.
15. A server handles every message that can reach it. Messages that are not its requests (exit signals it traps, monitor messages, timers, replies that came too late) have a clause too (`handle_info`; a selector in Gleam); an unexpected one is logged and dropped, never left to pile up in the mailbox.
16. A process's state belongs to it. Others reach it by messages; when it crashes, the state it is restarted with comes from its start function, so whatever must survive a crash lives in a process that does not crash with it, or outside the processes.
17. Let it crash. A process that finds its state wrong, or meets what it cannot handle, ends with a reason, and its supervisor restarts it in a known state. Do not catch what cannot be handled, and do not go on with a state that is not trusted. What is foreseen in the domain is an ordinary result, not a crash.
18. Links tie the lives of processes that cannot do without each other; monitors watch a process one merely uses. Trap exits only to clean up (rule 12) or to supervise, and then handle every exit message.
19. Names are for processes that are one of a kind and always there. Register them in the start function, once; never make a name for each request or each child (atoms are never freed). A supervised process that others must find after a restart is found by its name or asked of its supervisor, never by a pid kept from before.
20. In a state machine, put the timing in the machine: state time-outs for "too long in this state", event time-outs for "nothing happened", generic named time-outs for the rest; an event that cannot be handled in this state is postponed to the next, and entering a state runs its enter action. Keep the data small and keep secrets out of what is printed when it crashes (`format_status`).

## A process without a behaviour

21. A process written by hand, to live in a tree, is started with `proc_lib` (synchronously, acknowledging with `init_ack` when it is ready), keeps its parent's pid, ends with the parent's reason when the parent exits, and handles system messages by handing them to `sys:handle_system_msg` with the callbacks `system_continue`, `system_terminate` and `system_code_change`. Without these it cannot be suspended, traced, upgraded or cleanly stopped. This is rarely worth it: use a behaviour.
