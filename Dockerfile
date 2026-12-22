FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /build

COPY pom.xml ./
COPY src ./src
RUN mvn --batch-mode package -DskipTests


FROM eclipse-temurin:21-jre AS runtime
WORKDIR /app

COPY --from=build /build/target/finance-manager-1.0.0.jar app.jar

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
