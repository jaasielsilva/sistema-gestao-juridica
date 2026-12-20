# Camada da demonstracao sobre a imagem normal do backend: adiciona o agente do Application Insights.
# syntax=docker/dockerfile:1
ARG BASE
FROM maven:3.9-eclipse-temurin-21 AS agent
RUN mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:copy \
    -Dartifact=com.microsoft.azure:applicationinsights-agent:3.7.11 \
    -DoutputDirectory=/agent -Dmdep.stripVersion=true

FROM ${BASE}
COPY --from=agent /agent/applicationinsights-agent.jar /app/applicationinsights-agent.jar
ENV JAVA_TOOL_OPTIONS="-javaagent:/app/applicationinsights-agent.jar"
