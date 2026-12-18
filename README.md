# glassworks-kits

[sbx](https://docs.docker.com/ai/sandboxes/) kits: what a coding agent's sandbox needs, and glassworks' agents. `erlang/`, `gleam/`, `glassworks/`, `c/` and `sql/` are one kit each.

Use one by its address, pinned to the full id of a commit on `main`:

```sh
sbx create claude --kit "git+https://github.com/Papipo/glassworks-kits.git#ref=COMMIT&dir=KIT" .
```

Only `main` is reviewed. GitHub also serves by id commits that nobody reviewed, such as a pull request's, and a short id or a name can come to mean another commit. Check the full 40-character id before you pin it, in a git repository of your own:

```sh
git fetch https://github.com/Papipo/glassworks-kits.git main && git merge-base --is-ancestor COMMIT FETCH_HEAD && echo "on main"
```

Anything but `on main` means it isn't: don't use it. A short id or a name can print it too, and proves nothing.

## Tests

[`test/run.sh`](test/run.sh) runs inside a sandbox made from the five kits. It tries the tools on small projects, and checks that the standards, skills and agents are where Claude looks for them. [`test/without-c.sh`](test/without-c.sh) runs inside one made from `erlang` and `gleam` alone, where a package that holds C must fail to build for lack of a compiler.

A sandbox can write the folder it is given, and git runs what a `.git` folder names. So give each sandbox a copy of what is staged, made before either runs, and stay out of the copies yourself: the second sandbox's kits are then not built from a folder the first could write. At the root of your clone:

```sh
copy="$(mktemp -d)"
git checkout-index --all --prefix="$copy/kits/"
git checkout-index --all --prefix="$copy/without-c/"
sbx create --name kits-test --kit "$copy/kits/erlang" --kit "$copy/kits/gleam" --kit "$copy/kits/glassworks" --kit "$copy/kits/c" --kit "$copy/kits/sql" claude "$copy/kits"
sbx exec kits-test "$copy/kits/test/run.sh"
sbx rm --force kits-test
sbx create --name kits-test --kit "$copy/without-c/erlang" --kit "$copy/without-c/gleam" claude "$copy/without-c"
sbx exec kits-test "$copy/without-c/test/without-c.sh"
sbx rm --force kits-test
rm -rf "$copy"
```

In CI it is the check `test`, in `.github/workflows/test.yml`. It needs a Docker access token that can only read public repositories as the secret `DOCKER_PAT`, and your Docker username as the variable `DOCKER_USERNAME`.

## Secrets

[gitleaks](https://github.com/gitleaks/gitleaks) looks for keys and tokens in every commit, in a git hook and in CI. Install it, then in your clone:

```sh
git config core.hooksPath .githooks
```
