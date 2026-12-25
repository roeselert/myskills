---
name: spring-boot-maven-plugin
description: 'Configure and invoke the Spring Boot Maven Plugin to repackage executable jars/wars, run applications, start/stop applications for integration tests, generate build-info, process AOT, and build OCI images. Use when changing the `spring-boot-maven-plugin` configuration, adding plugin goals/executions, running the app with Maven, or packaging Spring Boot artifacts.'
argument-hint: "[plugin goal or build/packaging change]"
---

Use the Spring Boot Maven Plugin for Boot packaging, running, and build-time features. Source: https://docs.spring.io/spring-boot/4.2.1/maven-plugin.

## Requirements & Coordinates

- requires Maven 3.6.3 or later (prefer the project's Maven Wrapper)
- declare `org.springframework.boot:spring-boot-maven-plugin`; with `spring-boot-starter-parent`, its version is managed — do not add a conflicting literal version
- ask before adding/removing build plugins or changing `pom.xml` as an architecture decision when the project's conventions require it

## Goals

| Goal | Purpose |
| --- | --- |
| `spring-boot:repackage` | Repackage existing JAR/WAR so it runs with `java -jar`; `layout=NONE` packages nested dependencies without an executable main class |
| `spring-boot:run` | Run the application in place from Maven |
| `spring-boot:test-run` | Run in place using the test runtime classpath (for Testcontainers, test stubs, etc.) |
| `spring-boot:start` | Start the application without blocking |
| `spring-boot:stop` | Stop an application started by `start` |
| `spring-boot:build-image` | Build an OCI image with buildpacks; forks the lifecycle so `package` runs first |
| `spring-boot:build-image-no-fork` | Build an OCI image without forking; use this when binding to the `package` lifecycle |
| `spring-boot:build-info` | Generate `META-INF/build-info.properties` from the Maven project |
| `spring-boot:process-aot` / `spring-boot:process-test-aot` | Run AOT processing for main/test sources |
| `spring-boot:help` | Show plugin/goal help (`-Ddetail=true -Dgoal=<name>`) |

## Repackaging

- `package` normally invokes `repackage` via the parent's plugin management; verify the result with `./mvnw package` and `java -jar target/<artifact>.jar`
- `repackage` produces executable jars/wars; a plain non-executable jar needs `layout=NONE` intentionally
- use the same exclusion/inclusion settings for `repackage` and `run` when dependencies must be excluded consistently
- generated build info becomes available to Actuator's `info` endpoint when `build-info` runs and the `info` endpoint is exposed

## Running with Maven

- `./mvnw spring-boot:run` starts the app in a forked process
- command-line properties passed to the Maven process do not automatically reach the forked application; use goal parameters:
  - application arguments: `-Dspring-boot.run.arguments=--server.port=9090`
  - JVM arguments: `-Dspring-boot.run.jvmArguments="-Xmx512m"`
  - active profiles: `-Dspring-boot.run.profiles=dev`
  - environment variables and system properties: dedicated plugin parameters (`environmentVariables`, `systemPropertyVariables`)
- use `spring-boot:run` and `test-run` parameters from the plugin guide rather than relying on shell environment leakage
- `spring-boot:start` before an integration test suite and `spring-boot:stop` afterward is the typical non-blocking start/stop pairing; `start` does not block like `run`

## Build Info & AOT

- `build-info` writes `META-INF/build-info.properties`; use it for version/build metadata rather than hand-maintained constants
- `process-aot` / `process-test-aot` invoke the AOT engine for main/test code; use when targeting AOT/native-compatible processing

## OCI Images

- prefer `build-image-no-fork` when bound to the `package` phase; use `build-image` for command-line invocation
- `build-image` automatically repackages when necessary and applies `repackage` exclusions; devtools and docker-compose are excluded by default
- optional dependencies are not included by default; set `includeOptional=true` if required
- see the `spring-boot-oci-image` skill for builder, registry, tag, and platform parameters

## Devtools & Resources

- for automatic restart on reload, add `spring-boot-devtools` with `<optional>true</optional>`
- disable restart with `spring.devtools.restart.enabled=false` if only browser/static refresh is wanted
- `addResources=true` adds `src/main/resources` to the run classpath (legacy hot resource refresh; breaks resource filtering) — prefer devtools unless there is a specific reason
- enable debug filter-order logging with `logging.level.web=debug` when diagnosing servlet/web issues

## Checklist

- plugin version is inherited/managed, not duplicated inconsistently
- `./mvnw verify` packages an executable artifact that starts with `java -jar`
- lifecycle-bound image builds use `build-image-no-fork`
- run/test-run parameters are passed through the plugin, not assumed to reach the forked JVM
