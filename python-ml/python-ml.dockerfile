# syntax=docker/dockerfile:1
# PyTorch's CPU build, Gymnasium, Stable-Baselines3 and ONNX, installed and tried
# by the interpreter that imports them in a sandbox: the build stage is the
# sandbox's own image. python-ml.yaml has its digest.
ARG IMAGE_DIGEST
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS build
USER root

COPY requirements.txt /tmp/requirements.txt

# torch's CPU build is on PyTorch's index only, and the rest on PyPI. uv may take
# any of them from either: a file whose hash isn't in requirements.txt is refused.
RUN set -eu; \
    site=/opt/python-ml/site-packages; \
    mkdir -p "$site"; \
    uv pip install --python /usr/bin/python3 --target "$site" --compile-bytecode --no-cache \
      --index https://pypi.org/simple --default-index https://download.pytorch.org/whl/cpu \
      --index-strategy unsafe-best-match \
      --require-hashes --no-deps --only-binary :all: -r /tmp/requirements.txt; \
    # Programs whose first line names this stage's interpreter, and uv's lock.
    rm -rf "$site/bin" "$site/.lock"; \
    uv pip freeze --python /usr/bin/python3 --target "$site" > /opt/python-ml/versions.txt; \
    if grep -i -E '^(nvidia|cuda|triton)' /opt/python-ml/versions.txt; then \
      echo "a GPU library came with the CPU build" >&2; exit 1; \
    fi

# A line in the interpreter's site-packages makes it look in the kit's folder.
# That path holds Python's minor release, so an interpreter of another one, which
# these libraries aren't built for, doesn't find them.
RUN set -eu; \
    purelib="$(/usr/bin/python3 -c 'import sysconfig; print(sysconfig.get_path("purelib"))')"; \
    echo /opt/python-ml/site-packages > "$purelib/python-ml.pth"; \
    mkdir -p "/out$purelib"; \
    cp "$purelib/python-ml.pth" "/out$purelib/"; \
    PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -c 'import torch, gymnasium, sb3_contrib, stable_baselines3, onnx, onnxruntime, onnxscript; assert torch.__version__.endswith("+cpu"), torch.__version__; assert not torch.cuda.is_available()'; \
    du -sm /opt/python-ml | cut -f1 > /opt/python-ml/megabytes; \
    chmod -R a+rX,go-w /opt/python-ml /out

FROM scratch
COPY --from=build /opt/python-ml/ /opt/python-ml/
COPY --from=build /out/ /
