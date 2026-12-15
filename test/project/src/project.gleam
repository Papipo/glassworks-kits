pub fn sign(n: Int) -> String {
  case n < 0 {
    True -> "negative"
    False -> "positive"
  }
}
