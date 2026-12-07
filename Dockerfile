# syntax=docker/dockerfile:1
FROM ruby:3.4-slim AS patched-base
# Apply available Debian package fixes before building or running the application.
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

FROM patched-base AS dependencies
WORKDIR /app
ENV BUNDLE_PATH=/usr/local/bundle BUNDLE_WITHOUT=development:test BUNDLE_DEPLOYMENT=1
COPY Gemfile Gemfile.lock ./
RUN --mount=type=secret,id=proxy_ca \
    if [ -f /run/secrets/proxy_ca ]; then export SSL_CERT_FILE=/run/secrets/proxy_ca; fi; \
    bundle install && rm -rf /usr/local/bundle/cache

FROM patched-base AS runtime
ARG APP_VERSION=development
ARG APP_REVISION=unknown
ARG APP_BUILD_TIME=unknown
ARG APP_SOURCE=https://github.com/c8m6/api-compatibility-layer
LABEL org.opencontainers.image.version=$APP_VERSION \
      org.opencontainers.image.revision=$APP_REVISION \
      org.opencontainers.image.created=$APP_BUILD_TIME \
      org.opencontainers.image.source=$APP_SOURCE \
      org.opencontainers.image.licenses=Apache-2.0
ENV BUNDLE_PATH=/usr/local/bundle BUNDLE_WITHOUT=development:test BUNDLE_DEPLOYMENT=1 ACL_CONFIG=/config/config.yaml
WORKDIR /app
RUN groupadd --gid 10001 acl && useradd --uid 10001 --gid acl --no-create-home acl
RUN apt-get update && apt-get install -y --no-install-recommends libcap2-bin \
    && cp /usr/local/bin/ruby /usr/local/bin/acl-relay-ruby \
    && setcap cap_net_bind_service=ep /usr/local/bin/acl-relay-ruby \
    && apt-get purge -y libcap2-bin && rm -rf /var/lib/apt/lists/*
COPY --from=dependencies /usr/local/bundle /usr/local/bundle
COPY --chmod=644 Gemfile Gemfile.lock LICENSE NOTICE ./
COPY --chmod=755 lib ./lib
COPY --chmod=755 bin ./bin
COPY --chmod=755 support ./support
USER 10001:10001
EXPOSE 8080
STOPSIGNAL SIGTERM
CMD ["ruby", "bin/acl"]
