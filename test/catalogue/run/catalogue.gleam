import catalogue/parameter
import catalogue/sql
import gleam/dynamic/decode
import gleam/int
import gleam/io
import sqlight

pub fn main() -> Nil {
  use connection <- sqlight.with_connection("catalogue.db")

  let #(statement, parameters) =
    sql.add_book(title: "Dune", pages: 412, in_print: True)
  let assert Ok(values) = parameter.to_sqlight(parameters)
  let assert Ok(_) =
    sqlight.query(
      statement,
      on: connection,
      with: values,
      expecting: decode.success(Nil),
    )

  let #(statement, parameters, decoder) = sql.book_by_title(title: "Dune")
  let assert Ok(values) = parameter.to_sqlight(parameters)
  let assert Ok([book]) =
    sqlight.query(statement, on: connection, with: values, expecting: decoder)
  let availability = case book.in_print {
    True -> "in print"
    False -> "out of print"
  }
  io.println(
    book.title
    <> " has "
    <> int.to_string(book.pages)
    <> " pages and is "
    <> availability,
  )
}
