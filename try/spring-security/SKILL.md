---
name: spring-security
description: 'Spring Security auto-configuration in Spring Boot: default web security, generated user, MVC/WebFlux `SecurityFilterChain` and `SecurityWebFilterChain`, `UserDetailsService`, access rules with `EndpointRequest`/`PathRequest`, method security with `@EnableMethodSecurity`, CSRF, and interactions with Actuator and OAuth2. Use when securing Spring Boot endpoints, customizing authentication/authorization, replacing default security, or troubleshooting 401/403 behavior.'
argument-hint: "[security rule, filter chain, or authentication change]"
---

Secure Spring Boot web applications with Spring Security; rely on Boot auto-configuration only for defaults, then declare explicit rules. Source: https://docs.spring.io/spring-boot/4.2.1/reference/web/spring-security.html.

## Default Security Behavior

- with Spring Security on the classpath, web applications are secured by default, including the `/error` endpoint
- Boot uses Spring Security content negotiation to choose `httpBasic` or `formLogin`
- default `UserDetailsService` has one user: username `user`, random password printed at WARN on startup (`Using generated security password: ...`); this is for development only — replace it before production
- configure default user with `spring.security.user.name` and `spring.security.user.password`; keep logging configuration for `org.springframework.boot.security.autoconfigure` at WARN or higher if relying on the generated password warning
- defaults include: in-memory `UserDetailsService` (or `ReactiveUserDetailsService` for WebFlux) with generated single user, form login/basic auth for the whole app including Actuator, and a `DefaultAuthenticationEventPublisher` (replace with your own bean if needed)
- add method-level security with `@EnableMethodSecurity` (and desired settings) when needed

## Replacing Defaults (MVC)

- default MVC security is implemented by `ServletWebSecurityAutoConfiguration` and `UserDetailsServiceAutoConfiguration`
- add a `SecurityFilterChain` bean to completely switch off default web security configuration (including Actuator security) or to combine multiple Spring Security components (e.g. OAuth2 Client + Resource Server); this does **not** disable `UserDetailsService` auto-configuration
- to also switch off `UserDetailsService` auto-configuration, provide a `UserDetailsService`, `AuthenticationProvider`, or `AuthenticationManager` bean
- `UserDetailsService` auto-configuration backs off when `spring-security-oauth2-client`, `spring-security-oauth2-resource-server`, or `spring-security-saml2-service-provider` is on the classpath; to keep an in-memory user alongside them, define your own `InMemoryUserDetailsManager`
- custom `SecurityFilterChain` overrides access rules; use Boot's `EndpointRequest` (actuator, based on `management.endpoints.web.base-path`) and `PathRequest` (common static resource locations) matchers
- scope rules explicitly: permit only what is public, require authentication for the rest, and give actuator endpoints least privilege

## Replacing Defaults (WebFlux)

- default WebFlux security: `ReactiveWebSecurityAutoConfiguration` and `ReactiveUserDetailsServiceAutoConfiguration`; also auto-configured when RSocket is in use
- add a `WebFilterChainProxy` bean to disable default web security (does not disable `ReactiveUserDetailsService`); add a `ReactiveUserDetailsService` or `ReactiveAuthenticationManager` bean to disable that auto-configuration
- resource server/client/SAML modules cause `ReactiveUserDetailsService` auto-configuration to back off; define `MapReactiveUserDetailsService` to keep an in-memory user alongside them
- configure a custom `SecurityWebFilterChain` for access rules and multiple security components; use `EndpointRequest` / `PathRequest` for actuator and static resources:

```java
import org.springframework.boot.security.autoconfigure.web.reactive.PathRequest;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.web.server.ServerHttpSecurity;
import org.springframework.security.web.server.SecurityWebFilterChain;
import static org.springframework.security.config.Customizer.withDefaults;

@Configuration(proxyBeanMethods = false)
public class MyWebFluxSecurityConfiguration {

    @Bean
    public SecurityWebFilterChain springSecurityFilterChain(ServerHttpSecurity http) {
        http.authorizeExchange((exchange) -> {
            exchange.matchers(PathRequest.toStaticResources().atCommonLocations()).permitAll();
            exchange.pathMatchers("/foo", "/bar").authenticated();
        });
        http.formLogin(withDefaults());
        return http.build();
    }
}
```

## Method Security

- add `@EnableMethodSecurity` for `@PreAuthorize`/`@PostAuthorize` etc.; configure `prePostEnabled`, `securedEnabled`, `jsr250Enabled` explicitly if defaults do not match policy
- keep method-security annotations on service/boundary methods where authorization semantics belong, not scattered in controllers and repositories
- prefer URL/filter-chain rules for coarse-grained access and method security for fine-grained domain rules

## CSRF & Session/Cookie Safety

- Spring Security CSRF protection is enabled by default; state-changing actuator endpoints (e.g. shutdown/loggers POST/PUT/DELETE) return 403 under default security
- disable CSRF only for APIs used by non-browser clients with no cookie/session auth, and document why; keep it enabled for browser-form/session applications
- verify SameSite cookie configuration for servlet sessions (`server.servlet.session.cookie.same-site`) when relevant

## Composition & Checklist

- for bearer-token APIs use `oauth2-resource-server` instead of form login/generated users; for browser login use OAuth2 Client or a real `UserDetailsService` backed by a password encoder
- expose only required Actuator endpoints (`spring-boot-actuator`) and protect them with `EndpointRequest`
- ensure no generated password or default permit-all rule remains in production configuration
- test unauthenticated (401/redirect), authenticated-but-forbidden (403), and permitted access paths
