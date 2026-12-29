import project
import unitest

pub fn main() -> Nil {
  unitest.main()
}

pub fn positive_test() -> Nil {
  assert project.sign(1) == "positive"
}
