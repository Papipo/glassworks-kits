# gleam kit

The Gleam compiler from its official release, checked against a checksum kept in the kit. Projects on the Erlang target also need the `erlang` kit.

## What the agent gets

- `gleam` and `gleam-cover` in `/usr/local/bin`.
- `CODING_STANDARDS.md` as a rule that Claude loads when it works on Gleam files. It's also in `/opt/gleam/`.
- Two skills, loaded when the work calls for them: `gleam-otp` (processes) and `lustre`. The skill for SQL, `sql-squirrel-parrot`, is in the `sql` kit.
- Network: `gleam.run`, `repo.hex.pm` and `hexdocs.pm`, and `hex.pm` for reading only. sbx allows what any rule allows, so a machine's own policy or another kit that allows `hex.pm` lifts that limit.

## Which lines the tests ran

`gleam-cover FILE [ARGUMENT...]`, run in a package's folder, runs `gleam test` under Erlang's `cover` and writes one JSON document to `FILE`: the tests' exit status and, for each module of the package's own source, its file, its lines that carry code and its lines the tests ran. The arguments go to unitest, as in `gleam-cover cover.json --test project_test.positive_test --json-report report.json`. It needs the erlang kit, and a package that tests with unitest.

It exits as `gleam test` did. Don't rely on that alone:

- There is no document when the tests don't compile, or when the code under test ends the VM, which can exit with 0. Treat a missing or empty document as a failure.
- `gleam-cover` removes an old document, but not an old report of unitest's: give each run a new path for it.
- Both are written inside the run they tell of, so the code under test can write anything there: trust them as far as you trust that code.

## Args

`version` is the Gleam release, and `sha256Amd64` and `sha256Arm64` are the checksums of its two Linux archives: set the three together. A version with no release, or a checksum that doesn't match, fails the image's build.

## Hex's rate limit

Hex limits the requests it answers without a key. Gleam sends a read-only key from `HEXPM_READ_API_KEY`. Give it to every sandbox once per machine, and sbx puts the key in place of a placeholder in requests to `hex.pm`:

```sh
sbx secret set-custom --host hex.pm --env HEXPM_READ_API_KEY --value-stdin
```
