---
name: flyway-migration
description: 'Database schema migrations with Flyway in Spring Boot: versioned SQL migrations in `classpath:db/migration`, startup auto-migration, database-specific Flyway modules, locations/vendor placeholders, Java migrations/callbacks, custom `FlywayMigrationStrategy`, dedicated DataSource, and test-only/profile migrations. Use when adding or modifying Flyway migrations, configuring `spring.flyway.*`, preparing test data migrations, or setting up schema initialization in a Spring Boot app.'
argument-hint: "[migration, schema change, or Flyway configuration]"
---

Use Flyway as the single owner of schema creation and evolution. Source: https://docs.spring.io/spring-boot/4.2.1/how-to/data-initialization.html#howto.data-initialization.migration-tool.flyway.

## Setup

- add the Flyway starter (`spring-boot-starter-flyway`) for in-memory/file-based databases; with a real database also add the database-specific module (e.g. `org.flywaydb:flyway-database-postgresql` for PostgreSQL, `flyway-mysql` for MySQL)
- Boot auto-configures Flyway and calls `Flyway.migrate()` on startup
- do not combine Flyway with `schema.sql`/`data.sql` or Hibernate schema generation (`spring.jpa.hibernate.ddl-auto=create/update`); Flyway should be the only schema mechanism — use `validate` or `none` for JPA
- use one schema-generation mechanism per application; mixing initialization mechanisms is not recommended and basic script support alongside Flyway is deprecated/planned for removal

## Migration Naming & Locations

- migration filenames: `V<VERSION>__<NAME>.sql` where `<VERSION>` is underscore-separated (e.g. `V1__create_city.sql`, `V2_1__add_index.sql`)
- default location: `classpath:db/migration` (`src/main/resources/db/migration` for packaged migrations)
- override with `spring.flyway.locations` — comma-separated `classpath:` and/or `filesystem:` locations, e.g. `classpath:db/migration,filesystem:/opt/migration`
- use the `{vendor}` placeholder for vendor-specific directories: `spring.flyway.locations=classpath:db/migration/{vendor}` resolves to `db/migration/mysql`, etc.
- Flyway auto-configures any beans implementing `JavaMigration` as Java migrations
- Flyway settings come from `FlywayProperties` (`spring.flyway.*`), including enabling/disabling migrations and location checking; disable migrations only deliberately
- for more control register a `FlywayConfigurationCustomizer` bean
- override migration behavior by providing a `FlywayMigrationStrategy` bean (otherwise Boot calls `Flyway.migrate()`)

## Callbacks

- SQL callbacks live in `classpath:db/migration`
- Java callbacks: declare beans implementing `Callback`; they are automatically registered with Flyway and ordered via `@Order`/`Ordered`

## DataSource

- by default Flyway uses the context's `@Primary` `DataSource`
- for a different DataSource define a bean annotated `@FlywayDataSource`; if keeping the primary auto-configured DataSource too, set `defaultCandidate=false` on the `@FlywayDataSource` bean
- alternatively give Flyway its own connection with `spring.flyway.url`, `spring.flyway.user`, `spring.flyway.password`; setting `url` or `user` makes Flyway use its own DataSource, with unset values falling back to the equivalent `spring.datasource.*` property
- keep credentials externalized (environment/secret config); never commit database passwords

## Test & Profile Migrations

- test-only migrations go in `src/test/resources/db/migration` (e.g. `V9999__test-data.sql`); they run after production migrations only during tests and are not packaged in the jar/container
- profile-specific migrations: add profile-specific locations via `spring.flyway.locations`, e.g. in `application-dev.properties`: `spring.flyway.locations=classpath:/db/migration,classpath:/dev/db/migration`
- keep production migrations immutable once applied; add a new versioned migration rather than editing an applied one
- tests should run against the same migration path/schema as production; use Testcontainers/database matching production when available

## Operations

- Flyway exposes applied migrations through the Actuator `flyway` endpoint (when exposed/accessible); remember exposure is `health` only by default
- ensure database initialization ordering is handled by Boot's initializer dependency detection; custom initializers can implement `DatabaseInitializer`/`DependsOnDatabaseInitialization` as appropriate
- verify migrations on a clean database and on an existing schema at the appropriate version before deploying

## Checklist

- database-specific Flyway module matches the production DBMS
- migrations follow `V<version>__<name>.sql` and live in configured locations
- JPA schema generation does not compete with Flyway
- applied migrations are never edited; new changes are new versions
- test-only data migrations are under `src/test/resources`, not main resources
- Flyway credentials/URL come from external configuration
