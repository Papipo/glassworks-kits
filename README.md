# glassworks-kits

[sbx](https://docs.docker.com/ai/sandboxes/) kits: what a coding agent's sandbox needs to work in a language. Each folder is one kit.

Use one by its address, pinned to a commit:

```sh
sbx create claude --kit "git+https://github.com/Papipo/glassworks-kits.git#ref=COMMIT&dir=KIT" .
```

## Tests

[`test/run.sh`](test/run.sh) runs inside a sandbox made from both kits. It tries the tools on a small project, and checks that the standards and skills are where Claude looks for them.

The sandbox can write the folder it is given, and git runs what a `.git` folder names. So give it a copy, and stay out of that copy yourself. In your clone:

```sh
copy="$(mktemp -d)"
git checkout-index --all --prefix="$copy/"
sbx create --name kits-test --kit "$copy/erlang" --kit "$copy/gleam" claude "$copy"
sbx exec kits-test "$copy/test/run.sh"
sbx rm --force kits-test
rm -rf "$copy"
```

In CI it is the check `test`. The agents' app can't push workflows: copy [`test/workflow.yml`](test/workflow.yml) to `.github/workflows/test.yml` yourself, and again when it changes. It needs a Docker access token that can only read public repositories as the secret `DOCKER_PAT`, and your Docker username as the variable `DOCKER_USERNAME`.

## Secrets

[gitleaks](https://github.com/gitleaks/gitleaks) looks for keys and tokens in every commit, in a git hook and in CI. Install it, then in your clone:

```sh
git config core.hooksPath .githooks
```
