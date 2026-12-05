FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app

COPY pom.xml .
RUN mvn dependency:go-offline

COPY src ./src
RUN mvn clean package -DskipTests

FROM eclipse-temurin:21-jre-alpine
WORKDIR /app

COPY --from=build /app/target/*.jar app.jar
# Application Insights agent, used only when a connection string is set
ADD --chmod=644 https://github.com/microsoft/ApplicationInsights-Java/releases/download/3.7.9/applicationinsights-agent-3.7.9.jar agent.jar
RUN addgroup -S app && adduser -S app -G app
USER app

EXPOSE 8081
ENTRYPOINT ["sh", "-c", "if [ -n \"$APPLICATIONINSIGHTS_CONNECTION_STRING\" ]; then exec java -javaagent:agent.jar -jar app.jar; else exec java -jar app.jar; fi"]