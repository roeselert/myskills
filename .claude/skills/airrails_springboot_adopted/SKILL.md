---
name: spring-boot-server
description: Architecture and coding rules for long-running Java Spring Boot server applications — BCE layering, business components (BC), Spring WebMVC controllers, Spring IoC, Jackson, testing (unit/integration/system), and Maven project structure. Use when creating, generating, scaffolding, writing, or reviewing code, controllers, entities, boundaries, or business components in Spring Boot server projects. Not for serverless deployments.
---

## Composition
- compose with `bce` for the architecture — business components, boundary/control/entity layering, package structure, naming; this skill adds only the server-specific layer rules below and never restates the pattern
- compose with `java-conventions` for all language-level Java rules (syntax, style, naming, visibility, interfaces/classes, methods/lambdas, streams/collections, exceptions, comments/JavaDoc)
- compose with `system-tests` for the system-test contract (black box, running system, coordinates as configuration, isolation, total reporting); this skill adds only the `-st` module mechanics
- compose with `readme` for README conventions
- this skill specializes only the Spring Boot server context

## Platform
- Java 25, as `java-conventions` defines it
- Spring Boot 3.4 or later: Jakarta EE APIs (Servlet, Persistence, Validation) live in the `jakarta.*` namespace, never `javax.*` — older examples and tutorials still use the `javax.*` names and do not compile against current Spring Boot APIs; `javax.*` packages of the JDK itself (`javax.sql`, `javax.crypto`) are unaffected
- the exact Spring Boot and dependency versions come from the project's parent POM or BOM in `pom.xml` — read it before using a version-specific API; never assume a version and never change one (see Project Management)

## Dependencies
- prefer dependencies in this order: Java SE, Spring Framework / Spring Boot Starters, Jakarta APIs — an API the platform already ships adds nothing to the build, the image, or the upgrade path; a third-party library is the last resort

## Concurrency
- write blocking, synchronous code and run it on virtual threads (`spring.threads.virtual.enabled=true` in `application.properties`); never introduce reactive APIs (Project Reactor `Mono`/`Flux`, reactive streams, `CompletableFuture` chains) unless the user explicitly asks — a blocked virtual thread is cheap, so reactive code buys no scalability and costs straight-line control flow, readable stack traces, and plain debugging
- blocking calls (JDBC, `RestClient`, file I/O) in boundaries and controls are the expected shape, not a smell

## Dependency Injection (Spring IoC)
- do not use constructor injection — prefer `@Autowired` field injection into package-private fields: one line per dependency, and a same-package unit test assigns the field directly (`java-conventions`); constructor injection adds boilerplate constructors and assignments

## Exceptions (Spring Web)
- in Spring WebMVC projects, throw `ResponseStatusException` (or subclasses) for HTTP error responses — the exception carries its own `HttpStatus`, so no `@ControllerAdvice` or `@ExceptionHandler` is needed for standard error handling
- use explicit status codes like `throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "...")` or `HttpStatus.NOT_FOUND` rather than manually building error `ResponseEntity` objects inline — Spring Boot's default error handling maps them directly to the HTTP response

## BCE Specializations
- package structure: `[ORGANIZATION_NAME].[PROJECT_NAME].[COMPONENT_NAME].[boundary|control|entity]`, as `bce` defines it; suggest renaming the top-level `[PROJECT_NAME]` package when it does not reflect the project's name or responsibility
- `@RestController` classes and Spring Boot Actuator `HealthIndicator` beans are boundary classes
- the BC package doc that `bce` requires is `package-info.java` in the BC's package, written as Markdown JavaDoc (`///`); it states the responsibility and design decisions
- outbound integrations are controls, as `bce` defines it: a Spring `RestClient` wrapper, `@HttpExchange` client interface, or messaging producer (`KafkaTemplate`, `JmsTemplate`) lives in the `control` package of the BC that uses it and is injected into a control, never into a `@RestController`; the control converts the remote representation into the BC's entities
- `@Transactional` (`org.springframework.transaction.annotation.Transactional`) is only allowed in the boundary, declared on the class (or via the project's `@Boundary` meta-annotation), never on individual methods — a boundary call is the unit of work: one call from outside, one transaction; the class-level declaration leaves no method outside it
- if there is no `@Boundary` stereotype, use `@Component` (or `@RestController` for HTTP endpoints) instead
- boundaries and controls are Spring beans and therefore classes, even when stateless — this is the deliberate exception to the `java-conventions` rule that stateless types are interfaces with `static` methods; it does not apply to CLI projects without a container
- if a relation exists in the database (e.g. JPA foreign key), the entities must carry a corresponding reference (id field or association); the DB schema is the source of truth
- do not copy entities into structurally identical objects (DTOs, VOs, mirror records) across layers or BCs; pass the entity itself — a mirror type duplicates every field change and adds a mapping without adding information
- introduce a separate type only when its shape or semantics differ (e.g. projection, aggregation, versioned external contract)
- no mapper classes or mapping frameworks (e.g. MapStruct, ModelMapper) for 1:1 field copies

## JavaDoc (Spring / Jakarta EE)
- follow links in JavaDoc to external specifications and Spring documentation and use them for code generation
- use popular, also funny, technical terms from the Java SE, Spring, and Jakarta EE ecosystems as examples in unit tests and JavaDoc

## Integration Tests
- integration tests end with `IT` suffix and are executed by the Maven Failsafe plugin (no extra configuration necessary when `spring-boot-starter-parent` is used)

## System Tests (ST)
- the contract comes from `system-tests`; the rules below are its Maven / Spring `RestClient` realization
- system tests are created in a dedicated Maven module ending with `-st` — a separate module cannot see the service's classes, which enforces the black box
- use Spring's `RestClient` (or declarative `@HttpExchange` interfaces backed by `RestClient`) for testing controllers — the typed client exercises the API the way a consumer would
- REST client classes/interfaces: `src/main/java` of the `-st` module
- test classes: `src/test/java` of the `-st` module
- name client classes/interfaces after the controller with `Client` suffix (e.g., `GreetingsController` -> `GreetingsControllerClient`)
- externalize the target system coordinate as a single property in the `-st` module's `application.properties` (or `System.getenv` / `System.getProperty`): `service.uri=http://localhost:8080`; a different environment overrides it via environment variable (`SERVICE_URI`), never by editing the file
- STs end with `IT` suffix — Maven Failsafe executes them, as it does integration tests
- do not use `RestAssured` — it is a second HTTP client and DSL next to `RestClient` that Spring Framework already ships (see Dependencies). Write e2e tests in the `-st` module using `RestClient`
- execute system tests after every major change to the service module
- in PoC mode (user-activated), system test execution is skipped

## Spring WebMVC (Controllers)
- controllers should be named in plural (e.g., `SpeakersController` not `SpeakerController`) — a controller addresses a collection (`/speakers`, `/speakers/{id}`)
- annotate boundary HTTP classes with `@RestController` and class-level `@RequestMapping(path = "/...", produces = MediaType.APPLICATION_JSON_VALUE, consumes = MediaType.APPLICATION_JSON_VALUE)` — one declaration covers every method; a method overrides `consumes` or `produces` only when its media type differs
- do not implement business logic in `@RestController` classes; delegate instead — a controller is a boundary: it adapts HTTP, the control decides
- prefer returning `ResponseEntity<...>` over raw objects in controllers — status code and headers stay explicit
- do not scatter hardcoded base URLs or duplicate `RestClient` instances for the same downstream service — configure and reuse a single `RestClient` bean per external system coordinate

## JSON Serialization (Jackson Tree Model)
- prefer explicit Jackson tree mapping (`ObjectNode` / `JsonNode` via `JsonMapper`) over reflection-based databinding annotations on entities — the explicit mapping keeps the wire format visible, testable, and independent of field names; no reflection and no `@JsonProperty` annotations on entities
- record entities should ship with a `toJSON()` method returning a Jackson `ObjectNode`
- always map `ObjectNode` / `JsonNode` in the boundary to entities — control and entity never see the wire format
- create record entities from Jackson `JsonNode` in a static method: `fromJSON(JsonNode json)`

## Project Management
- always ask before changing `pom.xml` — a dependency is an architecture decision (see Dependencies)
- on opening existing projects, load `AGENTS.md` (if present) before making changes
- do not create or change any files on opening existing projects
- do not generate code initially in an empty project
- prefer explicit validation in code over `spring-boot-starter-validation` (`@Valid` / Bean Validation annotations) — as with explicit JSON mapping, explicit checks give full control over the response and its message; a `MethodArgumentNotValidException` produces the framework's generic error report
