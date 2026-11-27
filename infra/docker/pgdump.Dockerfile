# Weekly pg_dump job image (Container Apps job job-pgdump-nala-prod). Built on GitHub:
#   GitHub Actions workflow "images" -> ghcr.io/the-nala-project/nala-pgdump:<git sha>
FROM postgres:16-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends curl jq ca-certificates && rm -rf /var/lib/apt/lists/*
COPY pgdump.sh /usr/local/bin/pgdump.sh
USER postgres
ENTRYPOINT ["/usr/local/bin/pgdump.sh"]
