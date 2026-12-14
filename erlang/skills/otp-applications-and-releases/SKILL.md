---
name: otp-applications-and-releases
description: Use when structuring an Erlang-runtime program as an OTP application or shipping it: the application callback and resource file, start order and dependencies, configuration, folder structure, included and distributed applications, releases, upgrading a running system (appup, relup), inspecting a process with sys.
---

# OTP: applications and releases

Source: <https://www.erlang.org/doc/system/design_principles.html> and the chapters it leads to, read on 2026-11-19. The Erlang names are the source's; where `gleam_otp` has its own name it follows in brackets. Rules keep one numbering across the three OTP skills (`otp-supervision-tree` 1 to 12, `otp-workers` 13 to 21, `otp-applications-and-releases` 22 to 31), so a rule can be cited by its number.

Rules 22 to 25 are requirements; 26 to 31 are advice for the programs that need them.

## Applications

22. An application is what is started and stopped as one: its code, its resource file (`.app`: name, version, modules, registered names, the applications that must be started before it, and the callback module), and one tree. A library application has no tree and no callback module. List every application that this one calls in `applications`, so that they are started first and so that a release contains them.
23. Configuration is read from the application's environment (`application:get_env`), set in the resource file and overridden by the system's configuration file or the command line; it is not compiled in and not read from wherever a process finds convenient.
24. How an application's end is taken is said where it is started: `permanent` (the whole node ends with it), `transient` (the node ends only when it ended abnormally), `temporary` (only reported). What a node cannot run without is permanent.
25. Follow the folder structure: `src` for source, `ebin` for compiled code and the `.app` file, `priv` for what the application needs at run time (found with `code:priv_dir`, never by a path relative to where the node was started), `include` for headers others use, `test`, `doc`. A build tool's layout that produces this is the same thing.

## When useful

26. An application that another one starts as part of its own tree is an included application: the including one starts its top supervisor as a child, and start phases (`start_phases`, `start_phase/3`) bring the processes of both to readiness in step.
27. An application that must run on exactly one of several nodes is a distributed application (`kernel`'s `distributed` setting): it is started on the first node of its list that is up, started on another when that node goes down (failover), and taken back when a node earlier in the list returns (takeover), with the start type telling the start function which of these it is.
28. A release is a set of applications with their versions and the runtime's, named in a release resource file (`.rel`), from which the boot script and the package are made (`systools`, or the build tool's release command). Ship releases, not folders of code.
29. Upgrading a running system is a design of its own: an application upgrade file (`.appup`) says for each earlier version how to get to this one (load a module; suspend the processes that run a module, change their state with `code_change`, resume them; add or remove modules, processes, applications), and a release upgrade file (`relup`) is generated from them. It only works when every process is in the tree, was started through a behaviour or `proc_lib`, and its child specification names its modules: one more reason for rules 1 and 3. A program that is simply restarted on a new version needs none of it, and says so.
30. Read a server's state and what it does with `sys` (`sys:get_state`, `sys:trace`, `sys:statistics`) before adding printing to it: every process started as rule 3 asks supports them.
31. Code that many processes share and that differs only in a few functions is a behaviour of one's own: the generic part in one module, the specific part in a callback module whose functions the generic part declares (`-callback`).
