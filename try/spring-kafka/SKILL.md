---
name: spring-kafka
description: 'Spring for Apache Kafka support in Spring Boot: `spring.kafka.*` configuration, `KafkaTemplate` producers, `@KafkaListener` consumers, `NewTopic` beans, transactions, converters/error handlers, Kafka Streams with `@EnableKafkaStreams`/`StreamsBuilder`, arbitrary Kafka client properties, and embedded Kafka tests. Use when producing or consuming Kafka messages, configuring Kafka topics/listeners/serialization, or testing Kafka integration in a Spring Boot app.'
argument-hint: "[Kafka producer, listener, topic, stream, or configuration]"
---

Use Spring Boot's auto-configuration of Spring for Apache Kafka. Source: https://docs.spring.io/spring-boot/4.2.1/reference/messaging/kafka.html.

## Configuration

- configure Kafka through `spring.kafka.*` properties, e.g.:

```properties
spring.kafka.bootstrap-servers=localhost:9092
spring.kafka.consumer.group-id=myGroup
```

- create topics at startup by declaring a `NewTopic` bean; an existing topic is ignored (no overwrite)
- customize further with `KafkaProperties`; keep bootstrap servers and group IDs externalized per environment
- Spring Boot auto-configures required Kafka admin/producer/consumer infrastructure when `spring-kafka` is present (starter `spring-boot-starter-kafka`)

## Sending Messages

- autowire the auto-configured `KafkaTemplate<K, V>` and call `send(topic, payload)` (or keyed send)
- defining `spring.kafka.producer.transaction-id-prefix` auto-configures a `KafkaTransactionManager`
- a `RecordMessageConverter` bean is automatically associated with the auto-configured `KafkaTemplate`
- a `KafkaTemplateObservationConvention` bean is automatically registered for observations/metrics

## Receiving Messages

- annotate a bean method with `@KafkaListener(topics = "someTopic")` to create a listener endpoint; inject/use listener container factory defaults from `spring.kafka.listener.*` when no custom `KafkaListenerContainerFactory` exists
- if a `KafkaTransactionManager` bean exists it is automatically associated with the container factory
- auto-associated listener beans: `RecordFilterStrategy`, `CommonErrorHandler`, `AfterRollbackProcessor`, `ConsumerAwareRebalanceListener`
- converters: `RecordMessageConverter` for record listeners and `BatchMessageConverter` for batch listeners; if only a record converter exists for a batch listener, Boot wraps it in a `BatchMessageConverter`
- mark a custom `ChainedKafkaTransactionManager` `@Primary` because it usually references the auto-configured `KafkaTransactionManager`
- a `KafkaListenerObservationConvention` bean is auto-registered with the container factory
- design listeners to be idempotent and handle deserialization/processing failures through the configured error handler

## Kafka Streams

- add `kafka-streams` and annotate configuration with `@EnableKafkaStreams`; Boot auto-configures `KafkaStreamsConfiguration`
- set `spring.kafka.streams.application-id` (defaults to `spring.application.name`) and bootstrap servers; streams can override the global bootstrap servers
- configure arbitrary Kafka Streams properties under `spring.kafka.streams.properties.*`; dedicated properties exist for common settings
- inject `StreamsBuilder` into a `@Bean` to define streams/topology:

```java
import org.apache.kafka.streams.StreamsBuilder;
import org.apache.kafka.streams.kstream.KStream;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.kafka.annotation.EnableKafkaStreams;

@Configuration(proxyBeanMethods = false)
@EnableKafkaStreams
public class MyKafkaStreamsConfiguration {

    @Bean
    public KStream<Integer, String> kStream(StreamsBuilder streamsBuilder) {
        KStream<Integer, String> stream = streamsBuilder.stream("ks1In");
        // map/filter/transform and write via stream.to(...)
        return stream;
    }
}
```

- streams start automatically by default; control with `spring.kafka.streams.auto-startup`
- register any number of `StreamsBuilderFactoryBeanConfigurer` beans for advanced Streams customization

## Additional Kafka Properties

- properties without a client type (`producer`, `consumer`, `admin`, `streams`) are common and apply to all clients; client-specific properties override them
- pass arbitrary Kafka client properties via:
  - `spring.kafka.properties[...]` (common)
  - `spring.kafka.admin.properties[...]`
  - `spring.kafka.consumer.properties[...]`
  - `spring.kafka.producer.properties[...]`
  - `spring.kafka.streams.properties[...]`
- properties set this way override Boot's explicitly supported properties
- Jackson JSON serializer/deserializer configuration examples:
  - consumer: `spring.kafka.consumer.value-deserializer=org.springframework.kafka.support.serializer.JacksonJsonDeserializer`, plus `spring.kafka.consumer.properties[spring.json.value.default.type]=com.example.Invoice` and `spring.kafka.consumer.properties[spring.json.trusted.packages]=com.example.main,com.example.another`
  - producer: `spring.kafka.producer.value-serializer=org.springframework.kafka.support.serializer.JacksonJsonSerializer`; disable type headers with `spring.kafka.producer.properties[spring.json.add.type.headers]=false`
- never configure untrusted JSON deserialization packages broadly; lock `spring.json.trusted.packages` to application packages

## Testing with Embedded Kafka

- use `@EmbeddedKafka` from `spring-kafka-test` on a test class
- map the embedded broker list to Boot's config in one of these ways:
  - `@EmbeddedKafka(topics = "someTopic", bootstrapServersProperty = "spring.kafka.bootstrap-servers")`
  - placeholder in test properties: `spring.kafka.bootstrap-servers=${spring.embedded.kafka.brokers}`
  - system property mapping `EmbeddedKafkaBroker.BROKER_LIST_PROPERTY` → `spring.kafka.bootstrap-servers`
- avoid connecting tests to a shared external broker unless integration tests deliberately target a real one

## Checklist

- bootstrap servers and group IDs are externalized and environment-appropriate
- topics are explicitly declared/created; JSON trusted packages are restricted
- listeners have a deliberate error handler and idempotency strategy
- transactions/converters/observation beans are wired consistently with Boot defaults
- producer/consumer tests verify both successful delivery and failure handling
