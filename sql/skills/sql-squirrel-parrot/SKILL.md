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

A generated function returns the query's text and its parameters, and a decoder too unless it is `:exec`. sqlight takes its own values, so the project holds this one function, and maps the parameters with it:

```gleam
import gleam/list
import parrot/dev
import sqlight

fn parrot_to_sqlight(parameter: dev.Param) -> sqlight.Value {
  case parameter {
    dev.ParamInt(value) -> sqlight.int(value)
    dev.ParamFloat(value) -> sqlight.float(value)
    dev.ParamString(value) -> sqlight.text(value)
    dev.ParamBitArray(value) -> sqlight.blob(value)
    dev.ParamNullable(value) -> sqlight.nullable(parrot_to_sqlight, value)
    dev.ParamBool(_) -> panic as "SQLite has no booleans"
    dev.ParamDate(_) -> panic as "SQLite has no dates"
    dev.ParamTimestamp(_) -> panic as "SQLite has no timestamps"
    dev.ParamList(_) -> panic as "SQLite has no lists"
    dev.ParamDynamic(_) -> panic as "no SQLite value for a dynamic parameter"
  }
}

let #(statement, parameters, decoder) = sql.book_by_title(title: "Dune")
sqlight.query(
  statement,
  on: connection,
  with: list.map(parameters, parrot_to_sqlight),
  expecting: decoder,
)
```

An `:exec` query has no decoder: give sqlight `decode.success(Nil)`.
