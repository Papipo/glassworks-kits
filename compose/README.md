# compose kit

The way to Docker Hub, for pulling only, so that a sandbox can start the services of a project's own compose file. The kit installs nothing, and has no image of its own: Docker and Compose are the sandbox image's.

The network policy allows four hosts:

- `registry-1.docker.io`, Docker Hub's registry, which says what an image is made of. A push uploads to it too, so it is open for reading only, under `/v2/`.
- `auth.docker.io`, which gives the token that the registry asks for, even without an account. For reading only.
- `production.cloudfront.docker.com` and `production.cloudflare.docker.com`, where the images are downloaded from.

sbx allows what any rule allows, so a machine's own policy or another kit that allows the first two lifts their limit.

Images and volumes count against the sandbox's own Docker disk.

## checks.yaml

The step before a project's checks, and the one that undoes it: data that nothing reads yet, and that no sandbox gets. `up` starts the services and waits until they are ready; `down` removes them, and deletes the project's volumes. A project with no compose file in its folder passes.
