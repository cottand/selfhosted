{ util, time, defaults, ... }:
let
  version = "0.27.4";
  domain = "notes.dcotta.com";
  internalDomain = "affine.i.dcotta.com";
  ports = {
    http = 3010;
    postgres = 5432;
    redis = 6379;
  };
  resources = {
    cpu = 400;
    memory = 1024;
    memoryMax = 2048;
  };
  sidecarResources = util.mkResourcesWithFactor 0.15 resources;
  otlpPort = 9001;
  bind = util.localhost;

  # postgres and redis are only reachable from within the alloc's network namespace
  env = {
    REDIS_SERVER_HOST = bind;
    REDIS_SERVER_PORT = toString ports.redis;
    DATABASE_URL = "postgresql://affine@${bind}:${toString ports.postgres}/affine";
    DEPLOYMENT_TYPE = "selfhosted";
    # canary namespace unlocks MCP write tools, but also returns stack traces in
    # GraphQL error responses and serves the mobile web app to mobile browsers
    AFFINE_ENV = "dev";
    AFFINE_SERVER_EXTERNAL_URL = "https://${domain}";
    AFFINE_SERVER_HTTPS = "true";
    AFFINE_SERVER_HOST = domain;
    # ~/.affine holds config and the search index, so keep it on the sticky ephemeral disk
    HOME = "/alloc/data/affine-home";
  };
  pgImage = "pgvector/pgvector:pg16";
  pgData = "/alloc/data/pgdata";
  walg = rec {
    # v3.0.10+ reserves backup names with a conditional PutObject, which B2 rejects
    # https://github.com/wal-g/wal-g/issues/2874
    version = "v3.0.9";
    bin = "/local/wal-g-pg-22.04-amd64";
    artifact = {
      source = "https://github.com/wal-g/wal-g/releases/download/${version}/wal-g-pg-22.04-amd64.tar.gz";
      destination = "local/";
      options.checksum = "sha256:4f03ee4679db7f660bfd1b2b8291ac5df247cd2ec48074b60c112f4897299f24";
    };
    env = {
      destination = "secrets/walg.env";
      changeMode = "restart";
      env = true;
      data = ''
        {{ with secret "secret/data/nomad/job/affine/b2" }}
        WALG_S3_PREFIX=s3://{{ .Data.data.bucket }}/wal-g
        AWS_ENDPOINT=https://{{ .Data.data.endpoint }}
        AWS_REGION={{ .Data.data.region }}
        AWS_ACCESS_KEY_ID={{ .Data.data.keyID }}
        AWS_SECRET_ACCESS_KEY={{ .Data.data.applicationKey }}
        {{ end }}
        AWS_S3_FORCE_PATH_STYLE=true
        WALG_COMPRESSION_METHOD=zstd
        PGHOST=${bind}
        PGPORT=${toString ports.postgres}
        PGUSER=affine
        PGDATABASE=affine
      '';
    };
  };
  s3Storage = {
    provider = "aws-s3";
    bucket = "{{ .Data.data.bucket }}";
    config = {
      endpoint = "https://{{ .Data.data.endpoint }}";
      region = "{{ .Data.data.region }}";
      forcePathStyle = true;
      credentials = {
        accessKeyId = "{{ .Data.data.keyID }}";
        secretAccessKey = "{{ .Data.data.applicationKey }}";
      };
    };
  };
in
{
  job."affine" = {
    constraints = [{
      attribute = "\${attr.cpu.arch}";
      operator = "=";
      value = "amd64";
    }];
    group."affine" = {
      count = 1;
      network = {
        inherit (defaults) dns;
        mode = "bridge";
        port."health".hostNetwork = "ts";
      };

      restart = {
        attempts = 3;
        interval = 10 * time.minute;
        delay = 15 * time.second;
        mode = "delay";
      };

      ephemeralDisk = {
        size = 4000;
        sticky = true;
        migrate = true;
      };

      service."affine" = {
        port = toString ports.http;
        connect = {
          sidecarService.proxy = {
            upstreams = [
              { destinationName = "tempo-otlp-grpc-mesh"; localBindPort = otlpPort; }
            ];
            config = util.mkEnvoyProxyConfig {
              otlpService = "proxy-affine";
              otlpUpstreamPort = otlpPort;
              protocol = "http";
            };
          };
          sidecarTask.resources = sidecarResources;
        };

        checks = [{
          expose = true;
          name = "affine-health";
          port = "health";
          type = "http";
          path = "/info";
          interval = 30 * time.second;
          timeout = 5 * time.second;
        }];

        tags = [
          "traefik.enable=true"
          "traefik.consulcatalog.connect=true"
          "traefik.http.routers.affine.entrypoints=web,websecure"
          "traefik.http.routers.affine.tls=true"

          "traefik.http.routers.affine-pub.entrypoints=cloudflared"
          "traefik.http.routers.affine-pub.rule=Host(`${domain}`)"
          "traefik.http.routers.affine-pub.tls=true"
        ];
      };

      task."redis" = {
        lifecycle = {
          hook = "prestart";
          sidecar = true;
        };
        driver = "docker";
        config = {
          image = "redis:7.4";
          args = [ "--bind" bind "--port" (toString ports.redis) "--save" "" "--appendonly" "no" ];
        };
        resources = {
          cpu = 50;
          memory = 64;
          memoryMax = 256;
        };
      };

      task."postgres" = {
        lifecycle = {
          hook = "prestart";
          sidecar = true;
        };
        driver = "docker";
        vault = { };
        killTimeout = time.minute;
        config = {
          image = pgImage;
          entrypoint = [ "bash" "/local/start.sh" ];
        };
        env = {
          POSTGRES_USER = "affine";
          POSTGRES_DB = "affine";
          POSTGRES_INITDB_ARGS = "--data-checksums";
          POSTGRES_HOST_AUTH_METHOD = "trust";
          PGDATA = pgData;
        };
        artifacts = [ walg.artifact ];
        templates = [
          walg.env
          {
            destination = "local/start.sh";
            changeMode = "restart";
            # an empty PGDATA is restored from the latest base backup, then postgres replays
            # archived WAL via restore_command before promoting
            data = ''
              set -euo pipefail
              if [ ! -s "$PGDATA/PG_VERSION" ]; then
                backups=$(${walg.bin} backup-list --json)
                if echo "$backups" | grep -q backup_name; then
                  ${walg.bin} backup-fetch "$PGDATA" LATEST
                  touch "$PGDATA/recovery.signal"
                fi
              fi

              docker-entrypoint.sh postgres \
                -c listen_addresses=${bind} \
                -p ${toString ports.postgres} \
                -c archive_mode=on \
                -c archive_timeout=60 \
                -c "archive_command=${walg.bin} wal-push %p" \
                -c "restore_command=${walg.bin} wal-fetch %f %p" &
              pid=$!

              # force the in-progress WAL segment out to B2 before shutting down
              trap 'psql -h ${bind} -U affine -d affine -c "select pg_switch_wal()" || true; kill -INT $pid' TERM INT
              set +e
              wait $pid
              wait $pid
            '';
          }
        ];
        resources = {
          cpu = 200;
          memory = 256;
          memoryMax = 1024;
        };
      };

      task."postgres-backup" = {
        lifecycle = {
          hook = "poststart";
          sidecar = true;
        };
        driver = "docker";
        vault = { };
        config = {
          image = pgImage;
          entrypoint = [ "bash" "-c" ];
          args = [
            ''
              set -euo pipefail
              until pg_isready -q; do sleep 2; done
              while true; do
                ${walg.bin} backup-push ${pgData}
                ${walg.bin} delete retain FULL 7 --confirm
                sleep ${toString (24 * 60 * 60)}
              done
            ''
          ];
        };
        artifacts = [ walg.artifact ];
        templates = [ walg.env ];
        resources = {
          cpu = 100;
          memory = 128;
          memoryMax = 512;
        };
      };

      task."affine" = {
        driver = "docker";
        config = {
          image = "ghcr.io/toeverything/affine:${version}";
          command = "sh";
          args = [ "/local/start.sh" ];
        };
        vault = { };
        inherit env resources;
        templates = [
          {
            destination = "secrets/private.key";
            changeMode = "restart";
            data = ''{{ with secret "secret/data/nomad/job/affine/auth" }}{{ .Data.data.privateKey }}{{ end }}'';
          }
          {
            destination = "secrets/config.json";
            changeMode = "restart";
            data = ''
              {{ with secret "secret/data/nomad/job/affine/b2" }}
              ${builtins.toJSON {
                server.hosts = [ internalDomain domain ];
                # the MCP endpoint and credentials are part of the copilot plugin
                copilot.enabled = true;
                storages = {
                  "blob.storage" = s3Storage;
                  "avatar.storage" = s3Storage;
                };
              }}
              {{ end }}
            '';
          }
          {
            destination = "local/start.sh";
            changeMode = "restart";
            data = ''
              set -e
              export AFFINE_PRIVATE_KEY="$(cat /secrets/private.key)"
              mkdir -p "$HOME/.affine/config"
              cp /secrets/config.json "$HOME/.affine/config/config.json"
              until node -e "require('net').connect(${toString ports.postgres}, '${bind}').on('connect', () => process.exit(0)).on('error', () => process.exit(1))"; do
                sleep 1
              done
              node ./scripts/self-host-predeploy.js
              exec node ./dist/main.js
            '';
          }
        ];
      };
    };
  };
}
