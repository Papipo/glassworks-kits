# node kit

Node.js with `npm`, `npx` and `corepack` in `/usr/local/bin`, copied from the official `node:<version>-trixie-slim` image, pinned by digest.

The network policy allows `registry.npmjs.org`, for reading only: the packages of a project come from there. `npm audit`, `npm publish` and `npm login` don't work in the sandbox, since they send the registry a POST or a PUT. A package that fetches from another host, such as one that downloads a binary when first used, needs that host allowed too.

## Args

`version` and `digest` (the digest of `node:<version>-trixie-slim`) are set together, and with them the `playwright` kit's `nodeVersion` and `nodeDigest`. The image fails to build when the digest's Node.js release is not `version`.

## checks.yaml

What a node project's checks are: data that nothing reads yet, and that isn't in the image.
