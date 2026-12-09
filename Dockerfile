# Builds the release in one stage and runs it in a slim one. Both stages use
# the same Debian release, so the release's runtime finds the libraries it was
# built against.
#
#   - Builder: https://hub.docker.com/r/hexpm/elixir/tags
#   - Runner: https://hub.docker.com/_/debian/tags

ARG ELIXIR_VERSION=1.19.5
ARG OTP_VERSION=28.5.0.5
ARG DEBIAN_VERSION=trixie-20260824-slim

ARG BUILDER_IMAGE="docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="docker.io/debian:${DEBIAN_VERSION}"

FROM ${BUILDER_IMAGE} AS builder

# Node.js (Debian trixie ships 20) and npm, for MapLibre, an npm package.
# Hologram downloads its own esbuild from the npm registry when it compiles.
RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git nodejs npm \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN mix local.hex --force \
  && mix local.rebar --force

ENV MIX_ENV="prod"

# Dependencies first, so they are cached until mix.lock or the compile-time
# config changes.
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

# esbuild, and MapLibre from npm. Hologram resolves holo_map's MapLibre import
# while it compiles the page bundle, so the package has to be installed first.
COPY assets/package.json assets/package-lock.json assets/
RUN mix assets.setup

COPY priv priv
COPY lib lib
COPY app app

# Compiles the app and Hologram's runtime and page bundles.
RUN mix compile

# The app's own script and stylesheet, MapLibre's worker and stylesheet,
# all digested and compressed.
COPY assets assets
RUN mix assets.deploy

# Changes to config/runtime.exs don't require recompiling the code
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

FROM ${RUNNER_IMAGE} AS final

RUN apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
  && rm -rf /var/lib/apt/lists/*

# Set the locale
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
  && locale-gen

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR "/app"
RUN chown nobody /app

# Hologram reads its environment from HOLOGRAM_ENV (or MIX_ENV) at runtime.
ENV MIX_ENV="prod" \
  HOLOGRAM_ENV="prod" \
  PORT="3000"

# Only copy the final release from the build stage
COPY --from=builder --chown=nobody:root /app/_build/${MIX_ENV}/rel/typhoon_saturday ./

USER nobody

EXPOSE 3000

CMD ["/app/bin/server"]
