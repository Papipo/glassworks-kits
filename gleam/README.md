# gleam kit

The Gleam compiler from its official release, checked against a checksum kept in the kit. Projects on the Erlang target also need the `erlang` kit.

## What the agent gets

- `gleam`, `gleam-cover` and `tarnish`, a linter for Gleam, in `/usr/local/bin`.
- `CODING_STANDARDS.md` as a rule that Claude loads when it works on Gleam files. It's also in `/opt/gleam/`.
- Two skills, loaded when the work calls for them: `gleam-otp` (processes) and `lustre`. The skill for SQL, `sql-squirrel-parrot`, is in the `sql` kit.
- Network: `gleam.run`, `hex.pm`, `repo.hex.pm` and `hexdocs.pm`, for reading only.

## Which lines the tests ran

`gleam-cover FILE [ARGUMENT...]`, run in a package's folder, runs `gleam test` under Erlang's `cover` and writes one JSON document to `FILE`: the tests' exit status and, for each module of the package's own source, its file, its lines that carry code and its lines the tests ran. The arguments go to unitest, as in `gleam-cover cover.json --test project_test.positive_test --json-report report.json`. It needs the erlang kit, and a package that tests with unitest.

It exits as `gleam test` did. Don't rely on that alone:

- There is no document when the tests don't compile, or when the code under test ends the VM, which can exit with 0. Treat a missing or empty document as a failure.
- `gleam-cover` removes an old document, but not an old report of unitest's: give each run a new path for it.
- Both are written inside the run they tell of, so the code under test can write anything there: trust them as far as you trust that code.

## checks.yaml

What a Gleam project's checks are: data that nothing reads yet, and that no sandbox gets. They are `build`, which fails on a warning, `test`, `unitest` and `lint`, the action `format`, and the command that runs one named test. `{targets}` stands for each target of the project, and `{test}` for a test's name, such as `project_test.positive_test`.

A package with a `test` folder lists `unitest` in its `gleam.toml`: no other runner reads `--test`, which names the test to run. The `unitest` check looks for a line that sets `unitest`, anywhere in the file: it catches a dependency someone forgot, and proves nothing of a branch that means to pass.

The `lint` check downloads missing packages, then runs `tarnish` with the rules of the project's `gleam.toml`, and with `--github` in GitHub Actions, which shows the problems next to the code. It needs the network when a package is in neither `build/packages` nor Gleam's cache, or when a project with dependencies has no `manifest.toml` that matches the dependencies in its `gleam.toml`. The branch sets its own rules and writes `build/packages`, so a pass proves nothing of a branch that means to pass.

The folders under `worktree`, `build/packages` and `build/dev`, are written by the code under test: whoever carries or keeps them trusts them as far as that code. That code can also write Gleam's cache, which is outside the project and serves all the user's projects. Gleam doesn't check a package it unpacks from there against `manifest.toml`: run code you don't trust in a sandbox of its own.

## tarnish-rules.toml

The default lint rules: `all = true`, which turns on every rule of tarnish that needs no settings. It also turns on the rules of later releases, so moving to a newer kit can bring new problems. The file is in this repository only, not in the image, and tarnish doesn't read it: a project with no `[tools.tarnish.rules]` appends it to its own `gleam.toml`, and one that has the table adds `all = true` to it. There, the project sets to `false` each rule it doesn't want. What the table already sets to `false`, a rule or a group such as `misplaced-data`, stays off until that line is removed.

## Lint in GitHub Actions

A workflow of a project's repository lints the project with this job, pinned to the full id of a commit on `main`:

```yaml
jobs:
  lint:
    permissions:
      contents: read
    uses: Papipo/glassworks-kits/.github/workflows/gleam-lint.yml@FULL_COMMIT_ID
    with:
      folder: server   # only for a project in a subfolder
```

It runs the `lint` check of `checks.yaml`, with the `gleam` and `tarnish` that `gleam.yaml` pins at that commit. It deletes the project's `build` first, so packages committed there are downloaded again, and refuses a project whose `manifest.toml` is a link: Gleam would write where it leads. `folder` is the folder that holds `gleam.toml`, the repository's root by default. The repository's Actions settings must allow this workflow and `actions/checkout`.

## Args

`version` is the Gleam release, and `sha256Amd64` and `sha256Arm64` are the checksums of its two Linux archives: set the three together. A version with no release, or a checksum that doesn't match, fails the image's build. `tarnishVersion`, `tarnishSha256Amd64` and `tarnishSha256Arm64` are set together too, and the release must be one built with OTP 29.1.1, the name `download.sh` fixes.

## Hex's rate limit

Hex limits the requests it answers without a key. Gleam sends a read-only key from `HEXPM_READ_API_KEY`. Give it to every sandbox once per machine, and sbx puts the key in place of a placeholder in requests to `hex.pm`:

```sh
sbx secret set-custom --host hex.pm --env HEXPM_READ_API_KEY --value-stdin
```
