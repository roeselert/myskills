---
name: spring-boot-oci-image
description: 'Build OCI container images for Spring Boot applications with Cloud Native Buildpacks through the Spring Boot Maven Plugin: `build-image`, builders, run images, platforms, tags, registries, buildpack environment, caches, and reproducible images. Use when containerizing a Spring Boot app, configuring `spring-boot:build-image`, publishing images, or troubleshooting buildpack image builds.'
argument-hint: "[image build, tag, registry, or buildpack configuration]"
---

Create OCI images with Cloud Native Buildpacks via the Spring Boot Maven Plugin. Source: https://docs.spring.io/spring-boot/4.2.1/maven-plugin/build-image.html.

## Baseline

- quickest path: `./mvnw spring-boot:build-image`
- bind `build-image-no-fork` to `package` for automated builds; use `build-image` only for command-line invocation (it forks the lifecycle to ensure `package` runs)
- images build and run as non-root users for security; do not try to switch the container to root as a default workaround
- requires access to a Docker daemon; the plugin reads Docker CLI configuration to determine the current context and falls back to a local default connection
- Docker connection can be overridden by `DOCKER_HOST`, `DOCKER_CONTEXT`, `DOCKER_CONFIG`, `DOCKER_TLS_VERIFY`, `DOCKER_CERT_PATH`, or plugin `<docker>` parameters (`context`, `host`, `tlsVerify`, `certPath`, `bindHostToBuilder`)

## Image Coordinates & Tags

- default image name: `docker.io/library/${project.artifactId}:${project.version}` (from Maven coordinates)
- override with `image.name` / property `spring-boot.build-image.imageName`, or the `<image><name>` configuration
- `tags` takes full image references, not just suffixes; format `[domainHost:port/][path/]name[:tag][@digest]` with defaults `docker.io`, `library`, and `latest`
- examples: `my-image` → `docker.io/library/my-image:latest`; `example.com/my-repo/my-image:1.0.0` kept as-is
- prefer immutable version/digest tags for deployed images; avoid relying on `latest` in production

## Builder & Runtime Image

- `builder` default: `paketobuildpacks/ubuntu-resolute-builder:latest` (property `spring-boot.build-image.builder`)
- `runImage`: defaults to `paketobuildpacks/ubuntu-resolute-run-tiny:latest` when no builder is set; a configured builder supplies its own run image from metadata
- the default tiny run image has a reduced library set and no shell; if the app needs a shell or system libraries, override `runImage` (for example a non-tiny run image)
- `imagePlatform` (`OS[/architecture[/variant]]`, e.g. `linux/amd64`, `linux/arm64`) sets the platform for pulled builder/run images; default is host platform
- `pullPolicy`: `ALWAYS` (default), `NEVER`, or `IF_NOT_PRESENT`
- `trustBuilder`: only trusted builders are trusted by default; explicitly configure/verify a custom builder rather than blindly trusting arbitrary images
- Java compatibility is detected from compiler configuration/`maven.compiler.target`; with the default Paketo builder, the matching Java version is installed by buildpacks unless overridden

## Build Customization

- use `image` parameters rather than Dockerfile-style scripts:
  - `env` — environment variables passed to the builder
  - `buildpacks` — explicit buildpack references (builder, `file://`, or OCI image form); specifying them overrides the builder's defaults
  - `bindings` — bind mounts passed to the builder container
  - `network` — Docker network for the builder container
  - `cleanCache` — clean build cache before building
  - `verboseLogging` — verbose builder logs for troubleshooting
  - `publish` (`spring-boot.build-image.publish`) — publish generated image to a registry
  - `buildWorkspace`, `buildCache`, `launchCache` — named volumes or bind mounts for builder state
  - `createdDate` — fixed ISO-8601 instant or `now`; default fixed date enables reproducible builds
  - `applicationDirectory` — target directory in builder/image (default `/workspace`)
  - `securityOptions` — builder container security options
- devtools and docker-compose modules are excluded from images by default (`excludeDevtools`, `excludeDockerCompose`)
- optional dependencies are excluded by default; set `includeOptional=true` only when they are genuinely needed at runtime
- `repackage` settings/exclusions apply; the buildpack runs from the executable archive, which is created automatically if needed

## Registry Authentication

- for private builder/run images configure `docker.builderRegistry`; for publishing configure `docker.publishRegistry`
- credentials parameters: `username`/`password` (user auth), `url`, `email`, `token` (identity token)
- if no explicit credentials are given, the plugin uses the user's Docker config (`~/.docker/config.json`): credential helpers, credential store, or static credentials
- prefer Docker credential helpers / secret injection over committing credentials; never bake credentials into image build files
- only set `publish=true` when registry publish is intended

## Verification Checklist

- build succeeds with `./mvnw spring-boot:build-image` (or `package` when bound)
- image name/tag matches deployment expectations; digest recorded where immutability is required
- container runs as non-root and exposes the expected port
- run image includes required shell/libraries if the application depends on them
- health check works (compose with `spring-boot-actuator` and `spring-security` for endpoint policy)
- reproducible build inputs are pinned: builder/run image versions, buildpacks, fixed `createdDate`, deterministic dependencies
