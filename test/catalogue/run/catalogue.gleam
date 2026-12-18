import catalogue/sql
import gleam/dynamic/decode
import gleam/int
import gleam/io
import gleam/list
import parrot/dev
import sqlight

pub fn main() -> Nil {
  use connection <- sqlight.with_connection("catalogue.db")

  let #(statement, parameters) = sql.add_book(title: "Dune", pages: 412)
  let assert Ok(_) =
    sqlight.query(
      statement,
      on: connection,
      with: list.map(parameters, parrot_to_sqlight),
      expecting: decode.success(Nil),
    )

  let #(statement, parameters, decoder) = sql.book_by_title(title: "Dune")
  let assert Ok([book]) =
    sqlight.query(
      statement,
      on: connection,
      with: list.map(parameters, parrot_to_sqlight),
      expecting: decoder,
    )
  io.println(book.title <> " has " <> int.to_string(book.pages) <> " pages")
}

/// The function a project copies in to run parrot's queries on sqlight: the
/// skill `sql-squirrel-parrot` has it.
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
