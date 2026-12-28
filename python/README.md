# python kit

The way to PyPI for the Python and `uv` that the sandbox's image already has in `/usr/bin`. The kit ships neither, and has no image of its own: its context tells the agent how to make a project's environment on them.

The environment is made with `--system-site-packages`, so it sees the libraries another kit put beside the interpreter, such as `python-ml`'s. The project's own packages go on top, from its `uv.lock`.

The network policy allows two hosts, for reading only:

- `pypi.org`, the index of packages.
- `files.pythonhosted.org`, where the index's files are.

## checks.yaml

What a Python project's checks are: data that nothing reads yet, and that no sandbox gets. A project brings a `uv.lock` that lists `pytest` and `ruff`. A folder with a `pyproject.toml` and no `uv.lock` is no project to these checks, and isn't checked.

`install` deletes the `.venv` that is already there, even one that git tracks, and makes it again from `uv.lock`: nothing that was in it is what the checks run. The branch still chooses the programs, through its `uv.lock` and `pyproject.toml`.
