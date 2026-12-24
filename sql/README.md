# sql kit

What a project needs to lint and format its SQL, and to turn it into code with a generator, whatever its language or database.

## What the agent gets

- `sqlc` in `/usr/local/bin`, from its official release, checked against a checksum kept in the kit.
- `sqruff` in `/usr/local/bin`, a linter and a formatter that knows SQLite, Postgres and others, from its official release, checked likewise. The project's `.sqruff` file names the dialect.
- The `sqlite3` shell, from Ubuntu's packages. `/opt/sql/packages` lists the packages it is made of. Their files are laid over the sandbox's: a library the sandbox already had, such as SQLite's or readline's, is replaced by the kit's, possibly an older one, and dpkg there knows nothing of it. The packages are as old as the pins: nothing refreshes them but setting `ubuntuDigest` and `snapshot` again.
- The skill `sql-squirrel-parrot`, loaded when the work calls for it: SQL in a Gleam project that uses squirrel or parrot.

The kit allows no host.

Postgres's tools wait for the first project that needs them: `pg_dump` can't be older than that project's server, and squawk lints only Postgres's migrations.

## checks.yaml

What a project's SQL checks are: data that nothing reads yet, and that no sandbox gets. `lint` and `format` take the project's own SQL files alone: those git tracks, and new ones it doesn't ignore, but no links. A dependency's, under an ignored `build/` or `node_modules/`, are left as they are. A project with SQL of its own and no `.sqruff` fails both, with a message that says to add the file, which names the dialect: sqruff can't guess it. A project with no SQL of its own passes. Where git can't list the files, as outside a repository, both fail. A pass is only as good as the project's sqruff configuration: what `.sqruffignore`, excluded rules and `-- noqa` leave out isn't reported. Nor is a file over 20,000 bytes, which sqruff skips, unless `.sqruff` sets `large_file_skip_fail = True`.

## parrot

[parrot](https://github.com/daniellionel01/parrot) generates Gleam from `.sql` files with `sqlc`. It looks for `sqlc` only at `build/.parrot/sqlc` in the project, downloads it from `downloads.sqlc.dev` when it isn't there, and refuses a copy whose sha256 isn't the one it holds for its release. The kit's `sqlc` is that release, 1.31.1, and the agent links it there, as the skill says:

```sh
mkdir -p build/.parrot && ln -sf /usr/local/bin/sqlc build/.parrot/sqlc
```

Nothing puts the link there for the agent: a kit brings tools, and a project's `build` folder is the project's.

For SQLite, parrot reads the schema from a database file with `sqlite3`.

## Args

`sqlcVersion` is the sqlc release, and `sqlcSha256Amd64` and `sqlcSha256Arm64` are the checksums of its `sqlc` program for the two Linux architectures: set the three together. They are the checksums of the program, not of the archive it is downloaded in, because those are the ones parrot's source holds, in `src/parrot/internal/sqlc.gleam`. A checksum that doesn't match fails the image's build.

`sqruffVersion`, `sqruffSha256Amd64` and `sqruffSha256Arm64` are set together too, but these checksums are of the archives, as GitHub gives them.

`ubuntuDigest` is the digest of the `ubuntu:26.04` image, the distribution the sandbox is made of, and `snapshot` is the time of the [snapshot](https://snapshot.ubuntu.com) of Ubuntu's archive that `sqlite3` comes from. They are set together: the image's build fails if installing from the snapshot changes the version of a package the image already had.
