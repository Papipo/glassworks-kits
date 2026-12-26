# gitleaks kit

[gitleaks](https://github.com/gitleaks/gitleaks) in `/usr/local/bin`, from the official release, whose archive is checked against a sha256 kept here. It is for a project whose own checks run gitleaks, which a sandbox can't download.

It opens no host.

## Args

`version`, `sha256Amd64` and `sha256Arm64` (of the release's `linux_x64` and `linux_arm64` archives) are set together. The release stays the one that CI's [`secrets.yml`](../.github/workflows/secrets.yml) installs, so that a sandbox and CI find the same.
