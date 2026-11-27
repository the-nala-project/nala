# Nala public web image: the `console` binary in public mode (NALA_PUBLIC=1).
# Built on GitHub, no Docker needed on the Mac:
#   GitHub Actions workflow "images" (.github/workflows/images.yml) -> ghcr.io/the-nala-project/nala-web:<git sha>
# The build context is the repo root; .dockerignore lets in only code/ and the approved images.

FROM rust:1-bookworm AS build
WORKDIR /src
COPY code/ code/
RUN cargo build --release --locked --manifest-path code/Cargo.toml -p console

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 nala
# The app reads these by path relative to the working directory, so keep the repo layout.
WORKDIR /app
COPY --from=build /src/code/target/release/console /usr/local/bin/console
COPY code/console/static/stock/ code/console/static/stock/
COPY bronze_local/images/ bronze_local/images/
USER nala
ENV NALA_PUBLIC=1 PORT=8080
EXPOSE 8080
CMD ["console", "--public"]
