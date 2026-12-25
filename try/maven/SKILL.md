---
name: maven
description: 'Apache Maven build fundamentals for Java projects: POM structure, standard directory layout, build lifecycle, dependency management, repositories, plugins, profiles, multi-module builds, and reproducible builds. Use when reading, creating, or changing `pom.xml`, running Maven goals, wiring plugins or profiles, managing dependencies, or troubleshooting Maven builds.'
argument-hint: "[Maven goal, plugin, or build change]"
---

Use Maven's documented project model and lifecycle rather than ad-hoc build scripts. Source: https://maven.apache.org/guides/index.html.

## Project Model (POM)

- every project has one `pom.xml` with coordinates `groupId`, `artifactId`, `version`, and `packaging` (`jar` default, `pom` for aggregators/parents, `war` for web archives)
- use `<properties>` for reusable versions and compiler settings; reference them as `${property.name}`
- inherit shared configuration from a parent POM; Spring Boot projects inherit `org.springframework.boot:spring-boot-starter-parent` and override `<java.version>`
- import managed dependency versions with `<dependencyManagement>` + a BOM (`<scope>import</scope>`, `<type>pom</type>`) instead of repeating versions on every dependency
- define each dependency once with the narrowest sufficient `<scope>` (`compile` default, `runtime`, `provided`, `test`, `system` only as a last resort); exclude transitive dependencies explicitly when they conflict
- declare modules in an aggregator POM (`<packaging>pom</packaging>` + `<modules>`); put shared dependency/plugin versions in the parent, not duplicated in each child

## Standard Layout

- `src/main/java` — production sources
- `src/main/resources` — production classpath resources (including `application.properties`/`application.yml`)
- `src/test/java` — tests
- `src/test/resources` — test-only resources (including test migrations)
- `target/` — build output; never edit or commit it

## Build Lifecycle

- default lifecycle phases in order: `validate` → `compile` → `test` → `package` → `verify` → `install` → `deploy`
- plugin goals bind to phases; run phases or goals with `mvn <phase|plugin:goal>`
- common commands:
  - `./mvnw test` — compile and run unit tests
  - `./mvnw verify` — run all checks, integration tests, and produce the package
  - `./mvnw clean package` — clean output and build the artifact
  - `./mvnw help:effective-pom` — inspect inherited/merged POM settings
  - `./mvnw dependency:tree` — inspect resolved dependency versions and conflicts
- prefer the Maven Wrapper (`./mvnw` / `mvnw.cmd`) when the project ships one so every environment uses the same Maven version
- for multi-module builds, use `-pl <module>` to build selected modules and `-am` to also build required upstream modules; add `-DskipTests` only when tests are deliberately deferred

## Dependencies & Repositories

- Central Repository is the default; configure additional repositories in `pom.xml` or `settings.xml`
- put environment-specific repository, mirror, proxy, and server credentials in `~/.m2/settings.xml`, never in the project POM
- never commit plaintext passwords or tokens; use Maven's encrypted password/settings-security support or external secret injection
- prefer HTTPS endpoints and authenticated access for remote repositories
- use the dependency mechanism (transitive resolution) rather than manually downloading jars; use `<optional>true</optional>` only for dependencies consumers must opt into

## Plugins

- bind and configure plugins under `<build><plugins>`; rely on the parent/BOM for managed plugin versions where available
- override plugin configuration in a project/plugin `<configuration>` block rather than passing long command-line flags repeatedly
- use `-Dskip...` or plugin skip properties only for deliberately skipped work; do not leave checks permanently disabled
- see `spring-boot-maven-plugin` for Boot-specific packaging, running, build-info, and image goals

## Profiles

- define environment-specific behavior in `<profiles>` with clear IDs and activation conditions (property, file, operating system, or explicit `-P<profile>`)
- keep profile differences to configuration that genuinely varies by environment; keep shared builds in the main POM
- activate explicitly with `mvn -P<profile> ...` or inspect active profiles with `mvn help:active-profiles`

## Reproducible Builds

- fix timestamp-sensitive output where reproducibility matters (for example `maven.build.timestamp`, `project.build.outputTimestamp`)
- pin plugin and dependency versions; avoid SNAPSHOT or dynamic version ranges in released builds
- keep build ordering deterministic: identical source + identical toolchain + same profile should produce the same artifact

## Multi-module Rules

- parent POM owns dependency/plugin management and shared properties; modules remain independently buildable
- avoid cyclic module dependencies
- keep module dependencies explicit in each module's `pom.xml`; do not rely on sibling classpath leakage
- use `-pl`/`-am` for local iteration and run the full reactor (`mvn verify`) before integration/release

## Checklist

- `pom.xml` declares only the intended dependencies with correct scopes
- versions are managed by the parent/BOM rather than scattered literals
- build works through the Maven Wrapper using the documented lifecycle
- no credentials in the POM; profiles do not hard-code machine-specific paths unless documented
