# gleam kit

The Gleam compiler from its official release, checked against the release's checksum. Projects on the Erlang target also need the `erlang` kit.

## What the agent gets

- `gleam` and `gleam-cover` in `/usr/local/bin`.
- `CODING_STANDARDS.md` as a rule that Claude loads when it works on Gleam files. It's also in `/opt/gleam/`.
- Three skills, loaded when the work calls for them: `gleam-otp` (processes), `lustre-purity` and `sql-squirrel-parrot`.
- Network: `gleam.run`, `hex.pm`, `repo.hex.pm` and `hexdocs.pm`.

## Which lines the tests ran

`gleam-cover FILE`, run in a package's folder, runs `gleam test` under Erlang's `cover` and writes one JSON document to `FILE`: the tests' exit status and, for each module of the package's own source, its file, its lines that carry code and its lines the tests ran. It exits as `gleam test` did. There is no document when the tests don't compile. It needs the erlang kit, and a package that tests with unitest.

## Args

`version` is the Gleam release. A version with no release, or a checksum that doesn't match, fails the image's build.

## Hex's rate limit

Hex limits the requests it answers without a key. Gleam sends a read-only key from `HEXPM_READ_API_KEY`. Give it to every sandbox once per machine, and sbx puts the key in place of a placeholder in requests to `hex.pm`:

```sh
sbx secret set-custom --host hex.pm --env HEXPM_READ_API_KEY --value-stdin
```
