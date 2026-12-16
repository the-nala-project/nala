# Nala scheduled scraper image: the `collector` binary + the job script (Container Apps job job-scrape-nala-live).
# Built on GitHub like the others: workflow "images" -> ghcr.io/the-nala-project/nala-collector:<git sha>
# The build context is the repo root; the collector reads data/site_policy.csv and data/scope/sail_slugs.csv by relative path.

FROM rust:1-bookworm AS build
WORKDIR /src
COPY code/ code/
RUN cargo build --release --locked --manifest-path code/Cargo.toml -p collector

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl jq postgresql-client python3 zstd && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --create-home nala
WORKDIR /app
COPY --from=build /src/code/target/release/collector /usr/local/bin/collector
COPY data/site_policy.csv data/site_policy.csv
COPY data/broker_sites.csv data/broker_sites.csv
COPY data/scope/ data/scope/
COPY code/scrapers.txt scrapers.txt
COPY tools/ais_positions.py ais_positions.py
COPY infra/docker/scrape.sh /usr/local/bin/scrape.sh
RUN mkdir -p bronze_local && chown nala /app/bronze_local
USER nala
ENTRYPOINT ["/usr/local/bin/scrape.sh"]
