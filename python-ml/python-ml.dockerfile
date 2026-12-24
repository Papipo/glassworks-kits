# syntax=docker/dockerfile:1
# PyTorch's CPU build, Gymnasium, Stable-Baselines3 and ONNX, installed and tried
# by the interpreter that imports them in a sandbox: the build stage is the
# sandbox's own image. python-ml.yaml has the args' values.
ARG IMAGE_DIGEST
FROM docker.io/sbx/claude@${IMAGE_DIGEST} AS build
USER root

ARG TORCH_VERSION
ARG GYMNASIUM_VERSION
ARG SB3_CONTRIB_VERSION
ARG ONNX_VERSION
ARG ONNXRUNTIME_VERSION
ARG ONNXSCRIPT_VERSION

# PyTorch's index has the CPU build, and copies of other packages too: explicit
# keeps it to torch, and everything else comes from PyPI.
COPY <<END /tmp/python-ml/pyproject.toml
[project]
name = "python-ml"
version = "0"
dependencies = [
  "torch==${TORCH_VERSION}+cpu",
  "gymnasium==${GYMNASIUM_VERSION}",
  "sb3-contrib==${SB3_CONTRIB_VERSION}",
  "onnx==${ONNX_VERSION}",
  "onnxruntime==${ONNXRUNTIME_VERSION}",
  "onnxscript==${ONNXSCRIPT_VERSION}",
]

[tool.uv.sources]
torch = { index = "pytorch" }

[[tool.uv.index]]
name = "pytorch"
url = "https://download.pytorch.org/whl/cpu"
explicit = true
END

RUN set -eu; \
    site=/opt/python-ml/site-packages; \
    mkdir -p "$site"; \
    uv pip install --python /usr/bin/python3 --target "$site" --compile-bytecode --no-cache \
      -r /tmp/python-ml/pyproject.toml; \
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
    du -sm /opt/python-ml | cut -f1 > /tmp/megabytes; \
    mv /tmp/megabytes /opt/python-ml/megabytes

FROM scratch
COPY --from=build /opt/python-ml/ /opt/python-ml/
COPY --from=build /out/ /
