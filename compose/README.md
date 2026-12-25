# compose kit

The way to Docker Hub, so that a sandbox can start the services of a project's own compose file. The kit installs nothing, and has no image of its own: Docker and Compose are the sandbox image's.

The network policy allows four hosts:

- `registry-1.docker.io`, Docker Hub's registry, which says what an image is made of.
- `auth.docker.io`, which gives the token that the registry asks for, even without an account.
- `production.cloudfront.docker.com` and `production.cloudflare.docker.com`, where the images are downloaded from.

Images and volumes count against the sandbox's own Docker disk.

## checks.yaml

The step before a project's checks: data that nothing reads yet, and that no sandbox gets. `up` starts the services and waits until they are ready.
