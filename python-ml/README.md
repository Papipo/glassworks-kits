# python-ml kit

PyTorch's CPU build, Gymnasium, Stable-Baselines3 with `sb3-contrib`, and ONNX with `onnxruntime` and `onnxscript`, ready to import in the image's own Python. They are in `/opt/python-ml/site-packages`, which one line in the interpreter's `site-packages`, `python-ml.pth`, makes it look in. `/opt/python-ml/versions.txt` lists every package with its version.

It adds SIZE MB to the image on amd64.

It opens no host: the libraries are in the image, and a project that lists none of them again downloads none. A project that wants another build of PyTorch opens PyTorch's hosts itself, `download.pytorch.org` and `download-r2.pytorch.org`.

A project's environment sees the libraries when it is made with `--system-site-packages`. The project's other packages come from PyPI, which the `python` kit opens.

## Args

- `imageDigest`: the `docker.io/sbx/claude` image the libraries are installed in and for. The build fails if they don't import in its interpreter. A sandbox whose Python is of another minor release doesn't find them.
- `torchVersion`, `gymnasiumVersion`, `sb3ContribVersion`, `onnxVersion`, `onnxruntimeVersion` and `onnxscriptVersion`: the libraries' releases. `sb3-contrib` brings the Stable-Baselines3 it needs. The packages they need in turn are the newest that fit when the image is built.

After changing them, `test/run.sh` says the size to write above.
