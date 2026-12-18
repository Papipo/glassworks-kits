import gleam/dynamic/decode
import gleam/int
import gleam/io
import sqlight

pub fn main() -> Nil {
  use connection <- sqlight.with_connection(":memory:")
  let assert Ok([sum]) =
    sqlight.query(
      "select 40 + 2",
      on: connection,
      with: [],
      expecting: decode.at([0], decode.int),
    )
  io.println("sqlite says " <> int.to_string(sum))
}
