---
name: sql-squirrel-parrot
description: Use when writing or changing SQL queries, database schema or generated database modules in a Gleam project that uses squirrel or parrot.
---

# SQL with squirrel and parrot

- SQL lives in `.sql` files, and a generator turns each query into a Gleam function. squirrel is for Postgres only; parrot covers SQLite, MySQL and Postgres. Use the one the project already has.
- Every value reaches a query as a parameter, in the placeholder style of the database (`$1`, `?`). A query's text is a constant.
- The generated modules change only through the generator. After any change to a query or to the schema, run it and commit the generated modules with the change.

## squirrel

Each query is its own file.

## parrot

parrot reads every `.sql` file in any `sql` folder under `src`. A file holds as many queries as you want, each under a line that names it and says what it returns:

```sql
-- name: AddBook :exec
insert into books (title, pages) values (?, ?);

-- name: BookByTitle :one
select id, title, pages from books where title = ?;
```

`:exec` returns nothing, `:one` a row and `:many` rows. All the queries compile into one module, `src/PROJECT/sql.gleam`.

### Generate

parrot looks for `sqlc` only at `build/.parrot/sqlc`, and downloads it when it isn't there, which the sandbox refuses. The `sql` kit has the release parrot expects, so link it first, and again after `gleam clean`:

```sh
mkdir -p build/.parrot && ln -sf /usr/local/bin/sqlc build/.parrot/sqlc
gleam run -m parrot -- --sqlite DATABASE_FILE
```

For SQLite, parrot reads the schema from a database file with `sqlite3`. A schema kept as a `.sql` file becomes one with `sqlite3 DATABASE_FILE <schema.sql`.

### Run a query on sqlight

A generated function returns the query's text and its parameters, and a decoder too unless it is `:exec`. sqlight takes its own values, so the project holds this one module, under a name of its own such as `src/PROJECT/parameter.gleam`:

```gleam
import gleam/list
import gleam/option.{None, Some}
import parrot/dev
import sqlight

/// The parameters of a parrot query as the values sqlight takes. The error is
/// the first parameter of a kind sqlight has no value for.
pub fn to_sqlight(
  parameters: List(dev.Param),
) -> Result(List(sqlight.Value), dev.Param) {
  list.try_map(parameters, value)
}

fn value(parameter: dev.Param) -> Result(sqlight.Value, dev.Param) {
  case parameter {
    dev.ParamInt(int) -> Ok(sqlight.int(int))
    dev.ParamFloat(float) -> Ok(sqlight.float(float))
    dev.ParamBool(bool) -> Ok(sqlight.bool(bool))
    dev.ParamString(text) -> Ok(sqlight.text(text))
    dev.ParamBitArray(blob) -> Ok(sqlight.blob(blob))
    dev.ParamNullable(None) -> Ok(sqlight.null())
    dev.ParamNullable(Some(inner)) -> value(inner)
    dev.ParamDate(_)
    | dev.ParamTimestamp(_)
    | dev.ParamList(_)
    | dev.ParamDynamic(_) -> Error(parameter)
  }
}
```

Each query then runs through it, where `connection` is sqlight's:

```
let #(statement, parameters, decoder) = sql.book_by_title(title: "Dune")
use values <- result.try(parameter.to_sqlight(parameters))
sqlight.query(statement, on: connection, with: values, expecting: decoder)
```

An `:exec` query has no decoder: give sqlight `decode.success(Nil)`. The two errors differ, a parameter and sqlight's, so map each to the project's own before `result.try`.
