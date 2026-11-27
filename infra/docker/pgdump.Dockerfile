# Weekly pg_dump job image (Container Apps job job-pgdump-nala-prod). Built in Azure:
#   az acr build -r crnalaprodcsn8 -f infra/docker/pgdump.Dockerfile -t nala-pgdump:1 infra/docker
FROM postgres:16-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends curl jq ca-certificates && rm -rf /var/lib/apt/lists/*
COPY pgdump.sh /usr/local/bin/pgdump.sh
USER postgres
ENTRYPOINT ["/usr/local/bin/pgdump.sh"]
