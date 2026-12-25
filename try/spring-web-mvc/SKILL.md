---
name: spring-web-mvc
description: 'Build servlet-based Spring Boot web applications with Spring MVC: controllers and REST endpoints, functional WebMvc.fn routes, auto-configuration and WebMvcConfigurer, static content, content negotiation, error handling/Problem Details, CORS, API versioning, servlet registration, and embedded Tomcat/Jetty customization. Use when implementing or changing HTTP endpoints, MVC configuration, static resources, error responses, CORS, or servlet-container settings in a Spring Boot app.'
argument-hint: "[controller, web configuration, or servlet behavior]"
---

Build servlet web applications using Spring Boot's Spring MVC auto-configuration. Source: https://docs.spring.io/spring-boot/4.2.1/reference/web/servlet.html.

## Controllers & Routing

- use `@RestController` for JSON/API endpoints and `@Controller` for view-rendering endpoints; map requests with `@RequestMapping`/`@GetMapping`/`@PostMapping`/etc.
- inject collaborators through the constructor; keep business logic out of controllers
- for functional routing use `WebMvc.fn`: declare `RouterFunction<ServerResponse>` beans with `RouterFunctions.route()` and separate handler components; order multiple router beans with `@Order` when precedence matters
- use validation (`spring-validation`), persistence (`spring-data-jpa`), and security (`spring-security`) as composed skills rather than reimplementing their concerns in controllers

## Auto-configuration Rules

- Spring Boot's MVC auto-configuration replaces the need for `@EnableWebMvc`; do not combine `@EnableWebMvc` with Boot's MVC auto-configuration
- auto-configuration supplies view resolvers, static resource handling, WebJars, `Converter`/`Formatter` registration, `HttpMessageConverters`, `MessageCodesResolver`, static `index.html`, and `ConfigurableWebBindingInitializer`
- to add interceptors, formatters, view controllers, etc. while keeping Boot defaults: declare a `WebMvcConfigurer` bean **without** `@EnableWebMvc`
- to replace `RequestMappingHandlerMapping`, `RequestMappingHandlerAdapter`, or `ExceptionHandlerExceptionResolver` while keeping Boot customizations: expose a `WebMvcRegistrations` bean; prefer `WebMvcConfigurer` for participating/overriding subsequent processing
- to take complete control and drop Boot MVC auto-configuration: add `@EnableWebMvc` (or `DelegatingWebMvcConfiguration`) explicitly — do this only when intended

## Conversion & Message Converters

- Spring MVC uses its own `ConversionService` (not the configuration-properties one): `Period`, `Duration`, and `DataSize` converters are unavailable and `@DurationUnit`/`@DataSizeUnit` are ignored
- customize MVC conversion with `WebMvcConfigurer#addFormatters` or `ApplicationConversionService` static helpers
- customize date/time defaults with `spring.mvc.format.date`, `spring.mvc.format.time`, `spring.mvc.format.date-time`
- add/override HTTP converters via `HttpMessageConverter` beans or `ClientHttpMessageConvertersCustomizer` / `ServerHttpMessageConvertersCustomizer` beans; choose `addCustomConverter` for additions and `withJsonConverter` to override a default
- configure `MessageCodesResolver` format with `spring.mvc.message-codes-resolver-format` (`PREFIX_ERROR_CODE` / `POSTFIX_ERROR_CODE`)

## Static Content, Welcome Page, Templates

- default static locations: `/static`, `/public`, `/resources`, `/META-INF/resources` on the classpath, plus the servlet context root
- resources are mapped on `/**`; change with `spring.mvc.static-path-pattern`; replace default locations with `spring.web.resources.static-locations`
- WebJars are served under `/webjars/**` (customizable with `spring.mvc.webjars-path-pattern`); use `webjars-locator-lite` for version-agnostic URLs
- cache busting: enable `spring.web.resources.chain.strategy.content.enabled=true` and `paths=/**`; combine with fixed strategy if needed; template engines get `ResourceUrlEncodingFilter` auto-configured (declare manually for JSP)
- do not use `src/main/webapp` for jar-packaged apps; it is only honored for WAR packaging
- welcome page fallback: `index.html` in configured static locations, then `index` template; explicit routes take precedence over welcome page
- `favicon.ico` in static locations is picked up automatically
- auto-configured template engines: FreeMarker, Groovy, Thymeleaf, Mustache; templates live in `src/main/resources/templates`; avoid JSP with embedded containers where possible (JSPs need WAR for executable archives; `error.jsp` does not override default error view)

## Path Matching & Content Negotiation

- suffix pattern matching is disabled by default (e.g. `/projects/spring-boot.json` does not match `/projects/spring-boot`) — keep this best practice
- for clients with poor `Accept` headers use `spring.mvc.contentnegotiation.favor-parameter=true` (optionally `parameter-name=...`) or define media types with `spring.mvc.contentnegotiation.media-types.<name>`
- Boot uses `PathPatternParser`; respect its path-pattern restrictions and do not configure `spring.mvc.servlet.path` path prefix alongside it
- static `/**` mapping catches unmatched requests; set a narrower `spring.mvc.static-path-pattern` or `spring.web.resources.add-mappings=false` if you need `NoHandlerFoundException`
- if you create a `ConfigurableWebBindingInitializer` bean, Boot automatically wires it into MVC

## Error Handling

- Boot registers a global `/error` mapping (`BasicErrorController`): JSON for machine clients (status, details, message), HTML whitelabel view for browsers; customize with `spring.web.error.*` properties
- replace behavior completely with an `ErrorController` bean; or replace response contents with an `ErrorAttributes` bean; extend `BasicErrorController` for extra content types
- enable RFC 9457 Problem Details with `spring.mvc.problemdetails.enabled=true` (produces `application/problem+json`)
- use `@ControllerAdvice` + `@ExceptionHandler` (optionally extending `ResponseEntityExceptionHandler`) for controller/exception-specific JSON errors; handled controller exceptions may need to be recorded on the observation context for metrics/tracing
- custom HTML error pages: place `404.html`, `5xx.ftlh`, etc. under `static/public/error` or `templates/error` (exact status or series mask); for complex mapping add an `ErrorViewResolver` bean
- non-MVC apps can register `ErrorPage` instances via `ErrorPageRegistrar`; a filter handling error paths needs the `ERROR` dispatcher type registered explicitly
- WAR deployments use Boot's error page filter; it can only forward before response commit (disable container auto-commit behavior when relevant)

## CORS & API Versioning

- per-controller CORS: `@CrossOrigin` needs no extra config
- global CORS: `WebMvcConfigurer#addCorsMappings(CorsRegistry)` (e.g. `registry.addMapping("/api/**")`)
- API versioning: map the same path for multiple versions and configure how versions are resolved via `WebMvcConfigurer#configureApiVersioning` or properties such as `spring.mvc.apiversion.use.header=X-Version` and `spring.mvc.apiversion.default=1.0.0`
- define `ApiVersionResolver`, `ApiVersionParser`, `ApiVersionDeprecationHandler` beans when properties are not enough

## Servlets, Filters, Listeners & Container

- embedded Tomcat and Jetty are supported; default port 8080 (`server.port`)
- any `Servlet`, `Filter`, or servlet `*Listener` bean is registered with the embedded container; single servlet maps to `/`, multiple servlets use bean-name prefixes, filters map to `/*`
- use `ServletRegistrationBean`, `FilterRegistrationBean`, `ServletListenerRegistrationBean` for explicit mapping/order; annotations `@ServletRegistration`/`@FilterRegistration` are alternatives
- order filters with `@Order`/`Ordered` on the filter class (not `@Order` on the `@Bean` method) or via `FilterRegistrationBean#setOrder`; request-wrapping filters must be ordered ≤ `OrderedFilter.REQUEST_WRAPPER_FILTER_MAX_ORDER` and not at `HIGHEST_PRECEDENCE`
- use `DelegatingFilterProxyRegistrationBean` when a filter needs late-initialized Spring beans
- embedded containers do not run `ServletContainerInitializer`/`WebApplicationInitializer` directly; register a `ServletContextInitializer` bean for servlet-context setup
- servlet init params: `server.servlet.context-parameters.*`; scanning `@WebServlet`/`@WebFilter`/`@WebListener` requires `@ServletComponentScan` (only for embedded containers)
- `ServletContext` is set during server startup, not safely injectable into application beans; get it from `ApplicationStartedEvent` or inject `ApplicationContext` and resolve lazily
- container settings: `server.port`, `server.address`, session properties, SSL, HTTP compression, error path, `server.tomcat.*`, `server.servlet.session.cookie.same-site`; custom cookies via `CookieSameSiteSupplier`; encoding via `server.servlet.encoding.*`
- programmatic container customization: `WebServerFactoryCustomizer<ConfigurableServletWebServerFactory>` (or `TomcatServletWebServerFactory`/`JettyServletWebServerFactory`); expose a custom `ServletWebServerFactory` bean only for advanced use — auto-configured customizers still apply

## JAX-RS / Jersey

- prefer Spring MVC for REST; if using Jersey, add `spring-boot-starter-jersey`, register endpoints in a `ResourceConfig` `@Bean` (explicit `register(...)` rather than package scanning for executable archives), annotate endpoints with JAX-RS + `@Component`; customize via `ResourceConfigCustomizer`
- Jersey servlet registers on `/*` by default; change with `@ApplicationPath`; filter mode via `spring.jersey.type=filter` and `@Order`; default servlet may be needed for non-Jersey requests

## Checklist

- no `@EnableWebMvc` alongside Boot MVC auto-configuration
- static paths/templates are in the correct locations for jar packaging
- error responses are intentional: `/error`, `@RestControllerAdvice`, or Problem Details
- CORS is scoped to needed origins/methods, not globally permissive by accident
- filters are ordered correctly and servlet-context initialization uses `ServletContextInitializer`/`ApplicationStartedEvent`
