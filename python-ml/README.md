# python-ml kit

PyTorch's CPU build, Gymnasium, Stable-Baselines3 with `sb3-contrib`, and ONNX with `onnxruntime` and `onnxscript`, ready to import in the image's own Python. They are in `/opt/python-ml/site-packages`, which one line in the interpreter's `site-packages`, `python-ml.pth`, makes it look in: every program that runs on `/usr/bin/python3` sees them, `setuptools` and `jinja2` included, not only a project's. `/opt/python-ml/versions.txt` lists every package with its version.

It adds 1130 MB to the image on amd64.

It opens no host: the libraries are in the image, and a project that lists none of them again downloads none. A project that wants another build of PyTorch opens PyTorch's hosts itself, `download.pytorch.org` and `download-r2.pytorch.org`.

A project's environment sees the libraries when it is made with `--system-site-packages`. The project's other packages come from PyPI, which the `python` kit opens.

## Args

- `imageDigest`: the digest of `docker.io/sbx/claude:2.1.358`, the image a sandbox is made of, which the libraries are installed in and for. It is set again when sbx moves to another, together with the `image-tools`, `playwright`, `sql` and `c` kits'. The build fails if they don't import in its interpreter. A sandbox whose Python is of another minor release doesn't find them.

After changing it or a library's version, `test/python-ml.sh` says the size to write above.

## Changing a version

`requirements.txt` holds every package with its version and its hashes, and the image takes no other file. It is made from `uv.lock`, and that from `pyproject.toml`. Edit `pyproject.toml`, then in this folder, with the library's name for `NAME`:

```sh
uv lock --upgrade-package NAME
uv export --frozen --no-emit-project --format requirements.txt -o requirements.txt
```

The first changes that library, and leaves every other package at its version, unless the new one needs another. Commit the three files. Whoever reviews a change to `uv.lock` makes it again from `pyproject.toml`, or reads it, because no check compares it with the index.
