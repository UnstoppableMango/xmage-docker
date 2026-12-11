# syntax=docker/dockerfile:1
FROM --platform=${BUILDPLATFORM} maven:3.10.0-eclipse-temurin-17-noble AS base

# renovate: datasource=github-releases depName=magefree/mage versioning=regex:^(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)V(?<build>\d+)$ extractVersion=^xmage_(?<version>.+)$
ARG XMAGE_VERSION=1.4.63V2
# Git ref to build. The nightly workflow overrides this with "master".
ARG UPSTREAM_VERSION=xmage_${XMAGE_VERSION}
ADD https://github.com/magefree/mage.git#${UPSTREAM_VERSION} /opt/xmage

FROM base AS test

WORKDIR /opt/xmage
# Raging Goblin's printings differ in rarity, and the test picks one at random.
# TODO: drop once XMAGE_VERSION includes https://togithub.com/magefree/mage/commit/0df7275a
RUN sed -i 's|"Raging Goblin", 3); // {R}|"Goblin Piker", 3); // {1}{R}|' \
    Mage.Tests/src/test/java/org/mage/test/serverside/deck/BotDeckBuildTest.java
# https://github.com/magefree/mage/blob/master/.travis.yml#L11
RUN --mount=type=cache,target=/root/.m2 mvn test -B \
    -Dxmage.dataCollectors.printGameLogs=false \
    -Dlog4j.configuration=file:/opt/xmage/.travis/log4j.properties

FROM base AS build

WORKDIR /opt/xmage
RUN --mount=type=cache,target=/root/.m2 mvn clean install -DskipTests

WORKDIR /opt/xmage/Mage.Server
RUN --mount=type=cache,target=/root/.m2 mvn package assembly:single

FROM --platform=${BUILDPLATFORM} eclipse-temurin:8u462-b08-jre-noble AS jre

FROM jre AS extract
RUN DEBIAN_FRONTEND=noninteractive \
    apt-get -y update \
    && apt-get install -y --no-install-recommends unzip \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp
COPY --from=build /opt/xmage/Mage.Server/target/mage-server.zip .
RUN unzip mage-server.zip -d /opt/xmage

FROM jre AS final

WORKDIR /opt/xmage
COPY --from=extract /opt/xmage .
COPY entrypoint.sh .

EXPOSE 17171 17179
VOLUME /opt/xmage/db
VOLUME /opt/xmage/saved

ENTRYPOINT ["/opt/xmage/entrypoint.sh"]
