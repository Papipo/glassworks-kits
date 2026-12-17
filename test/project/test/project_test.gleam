import project
import unitest

pub fn main() {
  unitest.main()
}

pub fn positive_test() {
  assert project.sign(1) == "positive"
}
