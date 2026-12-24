#!/bin/sh
# Tests the python-ml kit. Run it inside the sandbox that python-ml.sbxenv.yaml
# declares: see README.md.
. "$(dirname "$0")/lib.sh"

imports_the_libraries() {
  without_network python3 -c '
import gymnasium, onnx, onnxruntime, onnxscript, sb3_contrib, stable_baselines3, torch
for library in gymnasium, onnx, onnxruntime, onnxscript, sb3_contrib, stable_baselines3, torch:
    assert library.__file__.startswith("/opt/python-ml/site-packages/"), library.__file__
assert not torch.cuda.is_available()
'
}

# Every package of the python-ml kit, not only those its pyproject.toml names.
libraries_are_the_versions_required() {
  awk '/^[a-z0-9]/ { print $1 }' "$root/python-ml/requirements.txt" | LC_ALL=C sort >"$tmp/required" &&
    [ -s "$tmp/required" ] &&
    LC_ALL=C sort /opt/python-ml/versions.txt | diff "$tmp/required" -
}

agent_cannot_write_the_libraries() {
  line="$(python3 -c 'import sysconfig; print(sysconfig.get_path("purelib"))')/python-ml.pth"
  [ -f "$line" ] && [ -d /opt/python-ml/site-packages ] || return 1
  ! find /opt/python-ml "$line" -writable | grep .
}

# The project's own environment, made as the python kit's context says, takes
# torch from the kit.
project_sees_the_libraries() {
  uv venv --system-site-packages --python /usr/bin/python3 &&
    [ "$(without_network uv run --frozen --no-dev python -c 'import sys, torch; print(sys.prefix, torch.__file__)')" = "$PWD/.venv /opt/python-ml/site-packages/torch/__init__.py" ]
}

# The environment is on the image's interpreter, holds what uv.lock lists, and
# sees the libraries that the python-ml kit put beside the interpreter. The
# second install finds it there, as every one after the first does.
python_installs() {
  [ ! -e .venv ] &&
    python_runs install &&
    python_runs install &&
    [ "$(.venv/bin/python -c 'import sys; print(sys.prefix, sys.base_prefix)')" = "$PWD/.venv /usr" ] &&
    [ -x .venv/bin/pytest ] && [ -x .venv/bin/ruff ] &&
    .venv/bin/python -c 'import importlib.util; assert importlib.util.find_spec("torch")'
}

# The python-ml kit's image takes no file but those its requirements.txt has the
# hash of: every requirement there is one version with a hash, and every install
# of the dockerfile asks for them and builds nothing from source, whose build
# dependencies have no hash there.
libraries_are_held_to_hashes() {
  awk '
    function end() { if (requirement != "" && !hashed) { print "no hash: " requirement; bad = 1 } }
    /^ *#/ { next }
    /^ +--hash=sha256:[0-9a-f]+( \\)?$/ { hashed = 1; next }
    { end(); requirement = $0; hashed = 0; if (!/^[a-z0-9-]+==[^ ]+ ;/) { print "not one version: " $0; bad = 1 } }
    END { end(); exit bad || requirement == "" }
  ' "$root/python-ml/requirements.txt" || return 1
  # One command a line, without the comments.
  installs=$(awk '/^ *#/ { next } sub(/\\$/, "") { printf "%s", $0; next } { print }' "$root/python-ml/python-ml.dockerfile" |
    tr ';&|' '\n\n\n' | grep 'pip.* install') || return 1
  ! printf '%s\n' "$installs" | grep -v -e ' --require-hashes' || return 1
  ! printf '%s\n' "$installs" | grep -v -e ' --only-binary :all:'
}

# The python-ml kit's requirements.txt is what its uv.lock exports, but for the
# comments in the two lines at its top, which name the command. It is plain text
# first: uv ends a comment at a carriage return, where sed sees one line.
# --locked refuses a uv.lock that pyproject.toml has moved on from, but takes the
# lock's word for each package's dependencies and hashes: a package added to
# uv.lock and requirements.txt alike passes. So a change to uv.lock is read, or
# made again, in review.
requirements_are_the_locks() {
  plain_text "$root/python-ml/requirements.txt" || return 1
  (cd "$root/python-ml" && without_network uv export --locked --no-emit-project --format requirements.txt --no-header) >"$tmp/exported" &&
    sed '1,2{/^#/d;}' "$root/python-ml/requirements.txt" | diff "$tmp/exported" -
}

check "the machine learning libraries import in the image's interpreter, with no network" imports_the_libraries
check "the python-ml kit's libraries are the versions its requirements.txt names" libraries_are_the_versions_required
check "the agent can write none of the python-ml kit's files" agent_cannot_write_the_libraries

fresh_project greeting
check "a Python project's environment imports torch, with no download" project_sees_the_libraries

fresh_project greeting
check "the python kit's install makes a project's environment on the image's interpreter" python_installs

check "the python-ml kit's README gives the size it adds" readme_gives_the_size python-ml
check "the python-ml kit's libraries are held to hashes, and none is built from source" libraries_are_held_to_hashes
check "the python-ml kit's requirements.txt is what its uv.lock exports" requirements_are_the_locks
check "a requirements.txt with another version than uv.lock's is refused" refused requirements_are_the_locks \
  "sed -i 's/^numpy==[^ ]*/numpy==0/' python-ml/requirements.txt"
check "a requirement and its hash in place of the two comments of requirements.txt is refused" refused requirements_are_the_locks \
  "sed -i -e '1s/.*/numpy==0 \\\\/' -e '2s/.*/    --hash=sha256:0/' python-ml/requirements.txt"
check "a requirement after a carriage return in a comment of requirements.txt is refused" refused requirements_are_the_locks \
  "sed -i '1s/$/\\rnumpy==0 --hash=sha256:0/' python-ml/requirements.txt"
check "a pyproject.toml that asks for another version than uv.lock's is refused" refused requirements_are_the_locks \
  "sed -i 's/gymnasium==[^\"]*/gymnasium==0/' python-ml/pyproject.toml"
check "a library without a hash is refused" refused libraries_are_held_to_hashes \
  "sed -i '/^numpy==/,/^ *# via/{/--hash=/d}' python-ml/requirements.txt"
check "a library without a version is refused" refused libraries_are_held_to_hashes \
  "sed -i 's/^numpy==[^ ]*/numpy/' python-ml/requirements.txt"
check "an install that asks for no hashes is refused" refused libraries_are_held_to_hashes \
  "sed -i '/^ *#/!s/ --require-hashes//' python-ml/python-ml.dockerfile"
check "an install that may build from source is refused" refused libraries_are_held_to_hashes \
  "sed -i '/^ *#/!s/ --only-binary :all://' python-ml/python-ml.dockerfile"

exit "$failed"
