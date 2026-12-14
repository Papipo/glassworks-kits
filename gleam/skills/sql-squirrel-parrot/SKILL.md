---
name: sql-squirrel-parrot
description: Use when writing or changing SQL queries, database schema or generated database modules in a Gleam project that uses squirrel or parrot.
---

# SQL with squirrel and parrot

- SQL lives in `.sql` files. Each query is its own file; the generator turns them into Gleam functions.
- Never edit the generated Gleam modules by hand. After any query or schema change, run the generator and commit the generated modules with the change.
- Queries are parameterised, never built from strings (`$1`, `$2`, … or the placeholder style of the tool). Never build SQL from strings or concatenate values into a query.
- squirrel is for Postgres only. parrot covers SQLite, MySQL and Postgres. Pick the one that matches the project's database; don't mix them.
