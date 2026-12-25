# compose kit

The way to Docker Hub, for pulling only, so that a sandbox can start the services of a project's own compose file. The kit installs nothing, and has no image of its own: Docker and Compose are the sandbox image's.

The network policy allows three hosts, each for `GET` and `HEAD` only:

- `registry-1.docker.io`, Docker Hub's registry, which says what an image is made of. A push uploads to it too, so only `/v2/` is open.
- `auth.docker.io`, which gives the token that the registry asks for, even without an account.
- `production.cloudfront.docker.com`, where the layers are downloaded from. With no limit, it could be a way to any other site of the same CDN.

sbx allows what any rule allows, so a machine's own policy or another kit that allows one of them lifts its limit.

Images and volumes count against the sandbox's own Docker disk.

## checks.yaml

The step before a project's checks, and the one that undoes it: data that nothing reads yet, and that no sandbox gets. `up` starts the services and waits until they are ready; `down` removes them, and deletes the project's volumes. A project with no compose file in its folder passes.
