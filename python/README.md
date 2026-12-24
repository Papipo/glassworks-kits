# python kit

The way to PyPI for the Python and `uv` that the sandbox's image already has in `/usr/bin`. The kit ships neither, and has no image of its own: its context tells the agent how to make a project's environment on them.

The environment is made with `--system-site-packages`, so it sees the libraries another kit put beside the interpreter, such as `python-ml`'s. The project's own packages go on top, from its `uv.lock`.

The network policy allows two hosts:

- `pypi.org`, the index of packages.
- `files.pythonhosted.org`, where the index's files are.

## checks.yaml

What a Python project's checks are: data that nothing reads yet, and that no sandbox gets. A project is a folder with a `uv.lock`. The action `install` makes its `.venv` from that, on the image's interpreter and with the libraries a kit put beside it. `test`, `lint` and `format` need it, and run the project's own `pytest` and `ruff` from there.
