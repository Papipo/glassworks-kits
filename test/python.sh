#!/bin/sh
# Tests the python kit. Run it inside the sandbox that python.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

python_is_the_images() {
  come_from /usr/bin python python3 uv uvx &&
    [ "$(python3 -c 'import sys; print(sys.prefix)')" = /usr ]
}

# As the python kit's context says, on the image's interpreter and no other.
tests_a_python_project() {
  uv venv --system-site-packages --python /usr/bin/python3 &&
    uv run --frozen pytest &&
    [ "$(uv run --frozen python -c 'import sys; print(sys.base_prefix)')" = /usr ]
}

# The environment is on the image's interpreter and holds what uv.lock lists.
python_installs() {
  run_listed_command python install &&
    [ "$(.venv/bin/python -c 'import sys; print(sys.prefix, sys.base_prefix)')" = "$PWD/.venv /usr" ] &&
    [ -x .venv/bin/pytest ] && [ -x .venv/bin/ruff ]
}

# The program stands for one in a .venv that a branch committed. It passes too, so
# what the tests print tells which of the two ran.
install_replaces_a_program() {
  mkdir -p .venv/bin &&
    printf '%s\n' '#!/bin/sh' 'echo "not the locked pytest"' >.venv/bin/pytest &&
    chmod +x .venv/bin/pytest &&
    run_listed_command python install &&
    printed=$(run_listed_command python test) &&
    echo "$printed" &&
    echo "$printed" | grep -q '^1 passed'
}

install_replaces_a_link() {
  mkdir "$tmp/elsewhere" &&
    echo kept >"$tmp/elsewhere/file" &&
    rm -rf .venv &&
    ln -s "$tmp/elsewhere" .venv &&
    python_installs &&
    [ ! -L .venv ] &&
    [ "$(ls -A "$tmp/elsewhere")" = file ] &&
    [ "$(cat "$tmp/elsewhere/file")" = kept ]
}

install_replaces_a_file() {
  rm -rf .venv &&
    echo "no environment" >.venv &&
    python_installs
}

install_replaces_a_folder() {
  rm -rf .venv &&
    mkdir .venv &&
    echo "no environment" >.venv/file &&
    python_installs &&
    [ ! -e .venv/file ]
}

# 3.9 is a Python that the sandbox lacks.
install_keeps_to_the_images_interpreter() {
  echo 3.9 >.python-version && python_installs
}

# ruff_formats COMMAND...: the command formats a file of the current folder.
ruff_formats() {
  echo "x = { 'a':1 }" >badly.py &&
    "$@" &&
    [ "$(cat badly.py)" = 'x = {"a": 1}' ]
}

interpreter_takes_nothing() {
  .venv/bin/python -c 'import pytest' &&
    ! python3 -c 'import pytest' &&
    ! uv pip install --python /usr/bin/python3 pytest==9.0.3 2>"$tmp/refusal" &&
    grep -E 'Permission denied|externally managed' "$tmp/refusal"
}

# Which versions there are is for the index to say; uv run --frozen never asks
# it, for uv.lock has the addresses of the files.
uv_asks_the_index() {
  echo 'pytest==9.0.3' | uv pip compile --no-cache --no-deps - | grep -xF 'pytest==9.0.3'
}

check "python and uv are the image's" python_is_the_images

fresh_project greeting
check "a Python project's environment is made from its uv.lock, and its tests pass" tests_a_python_project
check "ruff checks a Python project" uv run --frozen ruff check
check "ruff formats a Python project" ruff_formats uv run --frozen ruff format
check "the image's interpreter takes no package" interpreter_takes_nothing
check "uv finds a package in PyPI's index" uv_asks_the_index
check "pypi.org is only read" is_only_read https://pypi.org/
check "files.pythonhosted.org is only read" is_only_read https://files.pythonhosted.org/

fresh_project greeting
check "the python kit's install makes a project's environment on the image's interpreter" python_installs
check "the python kit's install passes where an environment it made is already there" python_installs
check "the python kit's test runs the locked pytest, not a program that was in .venv before install" install_replaces_a_program
check "the python kit's install replaces a .venv that is a link, and leaves alone the folder it points at" install_replaces_a_link
check "the python kit's install replaces a .venv that is a file" install_replaces_a_file
check "the python kit's install replaces a .venv that is a folder and no environment" install_replaces_a_folder
check "the python kit's test passes" run_listed_command python test
check "the python kit's lint passes" run_listed_command python lint
check "the python kit's format formats a file" ruff_formats run_listed_command python format
check "the python kit's install keeps to the image's interpreter for a project that asks for another" install_keeps_to_the_images_interpreter

exit "$failed"
