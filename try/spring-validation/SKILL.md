---
name: spring-validation
description: 'Bean Validation and Spring method validation in Spring Boot: `spring-boot-starter-validation` with Hibernate Validator, `jakarta.validation.constraints.*`, `@Validated` on bean methods, message interpolation via `MessageSource`, and `ValidationConfigurationCustomizer`. Use when adding or reviewing input validation, method argument/return constraints, custom validator configuration, or validation error messages in a Spring Boot application.'
argument-hint: "[validated bean, method, or constraint]"
---

Use Spring Boot's Bean Validation integration rather than hand-rolled validation for standard constraints. Source: https://docs.spring.io/spring-boot/4.2.1/reference/io/validation.html.

## Setup

- include `spring-boot-starter-validation` to get Hibernate Validator (a JSR-303/Bean Validation implementation)
- method validation is automatically enabled whenever a Bean Validation implementation is on the classpath
- use `jakarta.validation.constraints.*` (not deprecated `javax.validation.*`) on fields, parameters, and return values
- use `spring-boot-starter-validation-test` for test support in Boot 4 projects

## Method Validation

- annotate the target class with `@Validated` (Spring's type-level annotation) so Spring searches its methods for inline constraint annotations
- constraints can be declared on parameters and/or return values:

```java
import jakarta.validation.constraints.Size;
import org.springframework.stereotype.Service;
import org.springframework.validation.annotation.Validated;

@Service
@Validated
public class MyBean {

    public Archive findByCodeAndAuthor(@Size(min = 8, max = 10) String code, Author author) {
        // ...
    }
}
```

- without `@Validated` on the type, inline parameter/return constraints on the bean method are not discovered by Spring's method validation
- use `@Valid` on cascaded objects/collections where nested bean validation should apply; constraints on a type are validated when the object is validated through the framework

## Messages & MessageSource

- the application's `MessageSource` resolves `{parameters}` in constraint messages, so messages can come from `messages.properties`
- after parameter resolution, message interpolation completes with Bean Validation's default interpolator
- define a `MessageSource` and message keys for user-facing validation errors when the application needs localized/consistent messages
- return structured validation errors from the web layer (see `spring-web-mvc` for `@ControllerAdvice` and Problem Details); avoid leaking stack traces or raw exceptions

## Customizing the Validator

- customize the `Configuration` used to build `ValidatorFactory` by defining a `ValidationConfigurationCustomizer` bean
- multiple customizer beans are invoked in order based on `@Order` or `Ordered`
- keep customizations focused on cross-cutting validator configuration; put domain-specific rules in explicit constraint annotations or service checks

## Practical Rules

- validate at boundaries: request bodies, path/query parameters, and service method entry points; still enforce domain invariants in entities/services because validation annotations can be bypassed by direct construction
- keep constraint messages meaningful and include parameter values where helpful
- test both valid and invalid inputs, asserting the status code and error details rather than only that validation failed
- ask before adding validation dependencies if the build is being changed as an architecture decision
- compose with `spring-web-mvc` for request binding and error responses, and with `spring-data-jpa` for entity-level constraints/invariants
