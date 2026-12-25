---
name: spring-boot-actuator
description: 'Spring Boot production-ready features with Actuator: adding the starter, built-in endpoints and exposure/access configuration, securing endpoints with Spring Security `EndpointRequest`, health details, metrics/Prometheus, sensitive value sanitization, CORS, JSON mapper, and implementing custom `@Endpoint` operations. Use when exposing or securing Actuator endpoints, configuring health/metrics/loggers, or adding custom management endpoints.'
argument-hint: "[Actuator endpoint, exposure, security, or observability change]"
---

Use Spring Boot Actuator for production monitoring and management. Source: https://docs.spring.io/spring-boot/4.2.1/reference/actuator/index.html (endpoint details: https://docs.spring.io/spring-boot/4.2.1/reference/actuator/endpoints.html).

## Enablement & Overview

- add `spring-boot-starter-actuator` to enable production-ready features: auditing, health, metrics, and HTTP/JMX endpoints
- Actuator can expose endpoints over HTTP and/or JMX; most applications expose over HTTP under `/actuator/<id>` (e.g. `/actuator/health`)
- built-in technology-agnostic endpoints include `auditevents`, `beans`, `caches`, `conditions`, `configprops`, `env`, `flyway`, `health`, `httpexchanges`, `info`, `integrationgraph`, `loggers`, `liquibase`, `metrics`, `mappings`, `quartz`, `scheduledtasks`, `sessions`, `shutdown`, `startup`, `threaddump`; web apps also get `heapdump`, `logfile`, `prometheus` (with Micrometer Prometheus dependency)
- `shutdown` is disabled by default and only works with jar packaging; `flyway`/`liquibase` need a Flyway/Liquibase bean; `prometheus` needs `micrometer-registry-prometheus`
- an endpoint being available requires both permitted access and exposure; unavailable built-in endpoints are not auto-configured

## Exposing Endpoints

- by default only `health` is exposed over HTTP and JMX
- configure exposure with `management.endpoints.web.exposure.include/exclude` and JMX equivalents:
  - `management.endpoints.web.exposure.include=health,info`
  - `management.endpoints.web.exposure.include=*` and `management.endpoints.web.exposure.exclude=env,beans`
- `exclude` takes precedence over `include`; quote `*` in YAML
- exposing all endpoints (`*`) is sensitive — only do it behind a firewall/security boundary and keep authentication/authorization configured
- register an `EndpointFilter` bean if exposure must be computed dynamically

## Access Control (Spring Boot 4)

- configure endpoint access with `management.endpoint.<id>.access` (e.g. `management.endpoint.shutdown.access=unrestricted`)
- opt in to all endpoints with `management.endpoints.access.default=none`, then allow specific ones (e.g. `management.endpoint.loggers.access=read-only`)
- limit access application-wide with `management.endpoints.access.max-permitted` (`none` or `read-only`); it overrides default and per-endpoint access
- inaccessible endpoints are removed from the application context; use exposure `include`/`exclude` when only the transport technology should differ

## Security

- with Spring Security on the classpath and no custom `SecurityFilterChain`, Boot secures all actuator endpoints except `/health`
- defining any custom `SecurityFilterChain` makes Boot back off actuator security entirely — you must configure rules for actuator and the rest of the application
- use `EndpointRequest.toAnyEndpoint()`, `EndpointRequest.to("endpoint")`, etc. to match actuator paths; `to("endpoint")` matches the endpoint root and all subpaths (`/actuator/endpoint/**`)
- typical restrictive rule:

```java
import org.springframework.boot.security.autoconfigure.actuate.web.servlet.EndpointRequest;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.web.SecurityFilterChain;
import static org.springframework.security.config.Customizer.withDefaults;

@Configuration(proxyBeanMethods = false)
public class MySecurityConfiguration {

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http) {
        http.securityMatcher(EndpointRequest.toAnyEndpoint());
        http.authorizeHttpRequests((requests) -> requests.anyRequest().hasRole("ENDPOINT_ADMIN"));
        http.httpBasic(withDefaults());
        return http.build();
    }
}
```

- the example only covers actuator endpoints; because Boot's security config backs off when any `SecurityFilterChain` exists, add a second chain for application endpoints
- CSRF protection is on by default; actuator operations using POST/PUT/DELETE (e.g. `shutdown`, `loggers`) return 403 under default security unless CSRF is handled; disable CSRF only for non-browser services where appropriate

## Health & Details

- `/actuator/health` details controlled by `management.endpoint.health.show-details` and `show-components`: `never` (default), `when-authorized`, `always`
- authorized roles for health details: `management.endpoint.health.roles` (if none configured, any authenticated user is authorized)
- if using `always` with security, allow health endpoint access for both authenticated and unauthenticated users as intended
- health is built from `HealthContributor` beans: `HealthIndicator` (status + details) and `CompositeHealthContributor` (tree); `HealthContributorRegistry` supports runtime registration/unregistration
- overall status is computed by `StatusAggregator` from ordered statuses; unknown statuses yield `UNKNOWN`
- enable/disable auto-configured indicators with `management.health.<key>.enabled`; define custom `HealthIndicator` beans for application dependencies

## Endpoint Configuration & Sanitization

- read operations without parameters cache responses; tune with `management.endpoint.<id>.cache.time-to-live` (e.g. `10s`)
- `/env`, `/configprops`, `/quartz` values are sanitized to `******` by default
- `show-values` modes: `never` (default), `always`, `when-authorized`; authorized users are authenticated with endpoint roles (`management.endpoint.<id>.roles`); custom `SanitizingFunction` beans always override showing values
- prefer `when-authorized` with roles over `always` for sensitive properties
- custom endpoint discovery page at `/actuator` can be disabled with `management.endpoints.web.discovery.enabled=false`
- Actuator CORS is disabled by default; enable only with explicit origins/methods via `management.endpoints.web.cors.allowed-origins` and `allowed-methods`
- Actuator uses an isolated `JsonMapper` by default (not affected by `spring.jackson.*`); disable isolation with `management.endpoints.jackson.isolated-json-mapper=false` or supply an `EndpointJsonMapper` bean

## Custom Endpoints

- annotate a `@Bean`/component with `@Endpoint(id = "...")` and operation methods `@ReadOperation`, `@WriteOperation`, `@DeleteOperation` to expose over JMX and HTTP (Spring MVC/WebFlux/Jersey)
- technology-specific: `@JmxEndpoint`, `@WebEndpoint`; augment existing endpoints with `@EndpointWebExtension` / `@EndpointJmxExtension` (max one of each per endpoint)
- path: base `/actuator` + endpoint ID; use `@Selector` on parameters for path variables (`@Selector(Match=ALL_REMAINING)` for catch-all)
- HTTP method mapping: read → GET, write → POST, delete → DELETE
- endpoint operation inputs support simple types only; compile with `-parameters` for parameter name discovery (automatic with `spring-boot-starter-parent`)
- response statuses: read with result → 200, read without result → 404; write/delete with result → 200, without result → 204; invalid/missing required parameters → 400
- web endpoint operations can take `Principal` or `SecurityContext` parameters for per-user behavior/authorization
- custom endpoint methods should not expose sensitive data unredacted; guard them with the same access/security rules as built-in endpoints

## Checklist

- only required endpoints are exposed; exposure and access settings are intentional
- Spring Security covers actuator endpoints explicitly when a custom filter chain exists
- health details and sensitive values are limited to authorized roles
- CSRF/CORS decisions are documented and scoped
- custom endpoint operations validate input and avoid leaking secrets
