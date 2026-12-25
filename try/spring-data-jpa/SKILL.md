---
name: spring-data-jpa
description: 'JPA and Spring Data JPA in Spring Boot: entity scanning with `@Entity`/`@Embeddable`/`@MappedSuperclass`, Spring Data repository interfaces and derived queries, bootstrap modes, schema generation/validation properties, Envers repositories, and Open EntityManager in View. Use when creating or changing JPA entities, Spring Data JPA repositories, persistence configuration, or JPA schema behavior in a Spring Boot application.'
argument-hint: "[entity, repository, query, or JPA configuration]"
---

Use `spring-boot-starter-data-jpa` (Hibernate, Spring Data JPA, Spring ORM) for JPA persistence in Spring Boot. Source: https://docs.spring.io/spring-boot/4.2.1/reference/data/sql.html#data.sql.jpa-and-spring-data.

## Entities

- `spring-boot-starter-data-jpa` brings Hibernate, Spring Data JPA, and Spring ORM; no `persistence.xml` is needed
- Boot performs entity scanning from the auto-configuration package(s); classes annotated `@Entity`, `@Embeddable`, or `@MappedSuperclass` are picked up
- customize scanning with `@EntityScan` if entities live outside the application package
- entity shape per JPA: non-final class, protected no-arg constructor for the provider, field access, explicit `@Id`/`@GeneratedValue`, and `@Column` constraints where relevant; provide a real constructor/factory for valid state and keep invariants in entity behavior
- keep entity classes free of web/transport concerns; map them to domain operations, not raw request payloads

Example:

```java
import jakarta.persistence.*;
import java.io.Serializable;

@Entity
public class City implements Serializable {

    @Id
    @GeneratedValue
    private Long id;

    @Column(nullable = false)
    private String name;

    @Column(nullable = false)
    private String state;

    protected City() {
        // required by JPA
    }

    public City(String name, String state) {
        this.name = name;
        this.state = state;
    }

    public String getName() { return name; }
    public String getState() { return state; }
}
```

## Repositories

- Spring Data JPA repositories are interfaces extending `Repository<T, ID>` or `CrudRepository<T, ID>`; Boot searches auto-configuration packages for them
- derive queries from method names (e.g. `findAllByState(String state)`, `findByNameAndStateAllIgnoringCase(String name, String state)`); use `@Query` for more complex queries
- use pagination/sorting types (`Page`, `Pageable`) where result sets are large
- customize repository scanning with `@EnableJpaRepositories`
- keep repository interfaces focused on data access; transactional boundaries and business logic belong in services/boundaries

## Repository Bootstrapping

- bootstrap modes: default, deferred, lazy; set `spring.data.jpa.repositories.bootstrap-mode=deferred` or `lazy`
- deferred bootstrapping uses an `AsyncTaskExecutor` for `EntityManagerFactoryBuilder`; if several exist, the one named `applicationTaskExecutor` is selected
- with deferred or lazy bootstrapping, do not access JPA infrastructure during application-context bootstrap; use `SmartInitializingSingleton` for initialization requiring JPA infrastructure
- JPA components/converters created as beans should use `ObjectProvider` to delay dependency resolution when bootstrap is deferred/lazy

## Schema & JPA Properties

- Boot auto-creates JPA database schema only for embedded databases (H2, HSQL, deprecated Derby) by default; configure explicitly with `spring.jpa.hibernate.ddl-auto`
- supported DDL modes: `none`, `validate`, `update`, `create`, `create-drop`; production applications should normally own the schema through Flyway (`flyway-migration`) and use `validate` (or let Flyway manage schema)
- set Hibernate-native properties via `spring.jpa.properties.*` (prefix stripped before passing to the entity manager), e.g. `spring.jpa.properties.hibernate.globally_quoted_identifiers=true`
- DDL execution/validation is deferred until the `ApplicationContext` has started by default

## Open EntityManager in View

- Boot registers `OpenEntityManagerInViewInterceptor` by default for web applications, enabling lazy loading in views
- set `spring.jpa.open-in-view=false` when you do not want the open-session-in-view behavior (prefer explicit fetch/query boundaries for APIs)

## Envers & Alternatives

- if `spring-data-envers` is present, JPA repositories are auto-configured for Envers; extend `RevisionRepository<T, ID, REV>` in the repository interface
- Spring Data JDBC (`spring-boot-starter-data-jdbc`) is auto-configured when on the classpath; repositories extend `CrudRepository` and use `@Query` for advanced queries; customize with `@EnableJdbcRepositories`/`AbstractJdbcConfiguration`
- plain SQL access uses `JdbcTemplate`/`JdbcClient` (see the SQL Databases guide); pick one persistence approach per component

## Checklist

- entities are scanned (or `@EntityScan`/`@EnableJpaRepositories` configured)
- queries derive from method names or use `@Query`; no N+1 lazy loading leaks out of web views
- production schema is migration-owned (`ddl-auto=validate` or `none`), not `update`/`create-drop`
- bootstrap mode implications respected if deferred/lazy is enabled
- `spring.jpa.open-in-view` is deliberately chosen for web apps
