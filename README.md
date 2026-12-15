# glassworks-kits

[sbx](https://docs.docker.com/ai/sandboxes/) kits: what a coding agent's sandbox needs to work in a language. Each folder is one kit.

Use one by its address, pinned to a commit:

```sh
sbx create claude --kit "git+https://github.com/Papipo/glassworks-kits.git#ref=COMMIT&dir=KIT" .
```

## Tests

[`test/run.sh`](test/run.sh) runs inside a sandbox made from both kits. It tries the tools on a small project, and checks that the standards and skills are where Claude looks for them. In your clone:

```sh
sbx create --name kits-test --kit ./erlang --kit ./gleam claude .
sbx exec kits-test "$PWD/test/run.sh"
sbx rm --force kits-test
```

## Secrets

[gitleaks](https://github.com/gitleaks/gitleaks) looks for keys and tokens in every commit, in a git hook and in CI. Install it, then in your clone:

```sh
git config core.hooksPath .githooks
```
