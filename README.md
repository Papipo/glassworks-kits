# glassworks-kits

[sbx](https://docs.docker.com/ai/sandboxes/) kits: what a coding agent's sandbox needs, and glassworks' agents. `erlang/`, `gleam/`, `glassworks/`, `c/`, `sql/`, `node/`, `bun/`, `python/`, `python-ml/`, `image-tools/` and `playwright/` are one kit each.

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

Each kit is tested in a sandbox of its own: `test/KIT.sbxenv.yaml` declares it, with that kit and only the kits its checks can't run without, and `test/KIT.sh` runs inside it. The first is an [environment file](https://docs.docker.com/ai/sandboxes/configuration/environment-files/), which `sbx env` makes the sandbox from; the builder has 10 GB of disk for all the kits of one. The scripts try the tools on small projects, and check that the standards, skills and agents are where Claude looks for them. A script reads only the kits its environment file names, since CI chooses a sandbox by that file. It reaches their files as `$root/KIT/`, where `test/glassworks.sh` refuses another kit. Any other way to one, such as `arg KIT version`, is for review to refuse. Only `test/glassworks.sh` reads every kit, and its sandbox always runs. The checks of several kits' files together, and those of CI's workflow, are in [`test/glassworks.sh`](test/glassworks.sh), and what the scripts share is in [`test/lib.sh`](test/lib.sh).

One more sandbox, `playwright-image-tools`, has two kits that can break each other: both bring libraries, and `playwright` replaces the loader's list of them. Its script checks only that. It isn't `playwright`'s own sandbox with a kit more, because `image-tools` brings libraries that a browser needs, and would hide one missing from `playwright`.

Every folder at the root but `test` is a kit, hidden ones aside, and CI's first job, by [`check-files.sh`](.github/scripts/check-files.sh), fails for one without `KIT/KIT.yaml`, `test/KIT.sbxenv.yaml` or `test/KIT.sh`. It also fails, before a runner that is signed in to Docker reads the file, for an environment file that holds anything but its sandbox and its kits, such as `lifecycle` commands, that is named after a kit it doesn't name, or that is named after no kit and names fewer than two. And it fails for a `.gitattributes`, by which git could write that runner another file than the one checked, and for a symbolic link, since the checks can't see that a folder such as `test/` is one.

Beyond that pair, the kits are not all tried together: `test/glassworks.sh` refuses another kit that names glassworks' agents or has a skill of another's name, but any other file that a kit replaces shows only if a sandbox that holds both checks it.

A sandbox can write the folder it is given, and git runs what a `.git` folder names. So give each sandbox a copy of what is staged, of its own, and stay out of the copy yourself. Remove the sandbox by its name, as below, not with `sbx env rm`: that reads the environment file, which the sandbox could have replaced, and with `--force` runs its `lifecycle` commands on your machine. At the root of your clone, with the sandbox's name for `gleam`:

```sh
sandbox=gleam
copy="$(mktemp -d)"
git checkout-index --all --prefix="$copy/kits/"
sbx env create "$copy/kits/test/$sandbox.sbxenv.yaml"
sbx env exec "$copy/kits/test/$sandbox.sbxenv.yaml" -- "$copy/kits/test/$sandbox.sh"
sbx rm --force "kits-test-$sandbox"
rm -rf "$copy"
```

In CI, `.github/workflows/test.yml` runs one job a sandbox, side by side, for the sandboxes that a pull request touches: `glassworks` always, those whose environment file names a kit with a changed file, and those whose own script or environment file it changes. Any other changed file, such as `test/lib.sh` or one at the root, runs them all. A pull request into another branch than `main` fails in the first job: that branch could supply tests that pass whatever happens. The first job's log says which sandboxes run, and why.

The required check is `tests-into-main`, which waits for them and passes only if each did. The ruleset has to require that name and not `test`, which a commit older than this workflow can earn in another branch. The jobs need a Docker access token that can only read public repositories as the secret `DOCKER_PAT`, and your Docker username as the variable `DOCKER_USERNAME`.

## Secrets

[gitleaks](https://github.com/gitleaks/gitleaks) looks for keys and tokens in every commit, in a git hook and in CI. Install it, then in your clone:

```sh
git config core.hooksPath .githooks
```
