---
name: oauth2-resource-server
description: 'Configure a Spring Boot OAuth2 Resource Server: JWT validation via JWK Set URI, OIDC issuer URI, PEM public key, or `JwtDecoder`; audience validation; opaque-token introspection and inspectors; servlet/reactive configuration via `spring.security.oauth2.resourceserver.*`. Use when protecting REST APIs with bearer tokens, configuring JWT/opaque token validation, troubleshooting 401 responses, or combining Resource Server with custom Spring Security rules.'
argument-hint: "[resource server, JWT/opaque token, or authorization configuration]"
---

Protect APIs with Spring Boot's OAuth2 Resource Server auto-configuration. Source: https://docs.spring.io/spring-boot/4.2.1/reference/web/spring-security.html#web.security.oauth2.server (details under https://docs.spring.io/spring-boot/4.2.1/reference/security/oauth2.html).

## Setup

- include `spring-boot-starter-security-oauth2-resource-server` (servlet or reactive)
- with `spring-security-oauth2-resource-server` on the classpath, Boot can auto-configure an OAuth2 Resource Server
- `UserDetailsService` auto-configuration backs off when the resource server is present; do not expect the generated `user` account, and configure a `SecurityFilterChain` (servlet) / `SecurityWebFilterChain` (reactive) with `oauth2ResourceServer(...)` for request authorization (compose with `spring-security`)

## JWT Configuration

- specify either a JWK Set URI or an OIDC issuer URI, e.g.:

```properties
spring.security.oauth2.resourceserver.jwt.jwk-set-uri=https://example.com/oauth2/default/v1/keys
# or
spring.security.oauth2.resourceserver.jwt.issuer-uri=https://dev-123456.oktapreview.com/oauth2/default/
```

- if the authorization server does not expose a JWK Set URI, verify signatures with a PEM-encoded x509 public key:
  `spring.security.oauth2.resourceserver.jwt.public-key-location=file:/path/to/public-key.pem`
- validate audience claims with `spring.security.oauth2.resourceserver.jwt.audiences` (e.g. `spring.security.oauth2.resourceserver.jwt.audiences[0]=my-audience`)
- define a custom `JwtDecoder` bean (servlet) or `ReactiveJwtDecoder` (reactive) when Boot's auto-configuration is insufficient
- keep issuer/JWK URLs and any secrets in externalized environment/config per deployment; do not hard-code production endpoints

## Opaque Tokens (Introspection)

- configure introspection properties when tokens are opaque rather than JWTs:

```properties
spring.security.oauth2.resourceserver.opaquetoken.introspection-uri=https://example.com/check-token
spring.security.oauth2.resourceserver.opaquetoken.client-id=my-client-id
spring.security.oauth2.resourceserver.opaquetoken.client-secret=my-client-secret
```

- Boot auto-configures a `SpringOpaqueTokenIntrospector` (servlet) or `SpringReactiveOpaqueTokenIntrospector` (reactive)
- customize with `SpringOpaqueTokenIntrospectorBuilderCustomizer` or `SpringReactiveOpaqueTokenIntrospectorBuilderCustomizer` beans
- for complete control define your own `OpaqueTokenIntrospector` (servlet) or `ReactiveOpaqueTokenIntrospector` (reactive) bean
- never log or commit client secrets; use secret management/environment variables

## Servlet vs Reactive

- the same `spring.security.oauth2.resourceserver.*` properties apply to both servlet and reactive web applications
- servlet custom decoder: `JwtDecoder`; reactive custom decoder: `ReactiveJwtDecoder`
- servlet custom introspection: `OpaqueTokenIntrospector`; reactive: `ReactiveOpaqueTokenIntrospector`
- configure authorization rules in the Spring Security filter chain (`spring-security`): permit only public endpoints and require authenticated JWT/opaque tokens elsewhere

## Verification Checklist

- a valid token is accepted and an invalid/expired/missing token returns 401
- issuer/JWK or introspection endpoint is reachable and TLS-verified
- audience validation is enabled when tokens are shared across multiple APIs
- secrets are externalized and not present in source control
- token-based APIs do not fall back to browser form login/default generated user
