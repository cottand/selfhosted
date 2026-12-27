{ util, time, defaults, ... }:
let
  version = "c97f410";
  image = "ghcr.io/cottand/ave:${version}";
  domain = "ave.dcotta.com";
  port = 5955;
  otlpPort = 9001;
  # the volume hides the image's /data/home, so the Claude CLI keeps its state in /data itself
  home = "/data";
  resources = {
    cpu = 1000;
    memory = 512;
    memoryMax = 2048;
  };
  sidecarResources = util.mkResourcesWithFactor 0.15 resources;
in
{
  job."ave" = {
    group."ave" = {
      count = 1;
      network = {
        inherit (defaults) dns;
        mode = "bridge";
      };

      restart = {
        attempts = 3;
        interval = 10 * time.minute;
        delay = 15 * time.second;
        mode = "delay";
      };

      # only present on hez3
      volume."ave" = {
        name = "ave";
        type = "host";
        readOnly = false;
        source = "ave";
      };

      service."ave" = {
        port = toString port;
        connect = {
          sidecarService.proxy = {
            upstreams = [
              { destinationName = "tempo-otlp-grpc-mesh"; localBindPort = otlpPort; }
            ];
            config = util.mkEnvoyProxyConfig {
              otlpService = "proxy-ave";
              otlpUpstreamPort = otlpPort;
              # /api/chats/:id/events (SSE) and the browser stream (WebSocket)
              # stay open for as long as a page is; Envoy's default 15s
              # request timeout would cut them
              extra.local_request_timeout_ms = 0;
              extra.local_idle_timeout_ms = 0;
              extra.protocol = "http";
            };
          };
          sidecarTask.resources = sidecarResources;
        };
        tags = [
          "traefik.enable=true"
          "traefik.consulcatalog.connect=true"
          "traefik.http.routers.ave.entrypoints=web,websecure"
          "traefik.http.routers.ave.tls=true"

          "traefik.http.routers.ave-pub.entrypoints=cloudflared"
          "traefik.http.routers.ave-pub.rule=Host(`${domain}`)"
          "traefik.http.routers.ave-pub.tls=true"
        ];
      };

      task."ave" = {
        driver = "docker";
        vault = { };
        killTimeout = 30 * time.second;
        config = {
          inherit image;
        };
        env = {
          HOME = home;
          AVE_LISTEN_HOST = util.localhost;
          AVE_LISTEN_PORT = toString port;
          AVE_DATABASE_PATH = "${home}/ave.db";
          AVE_AGENT_DEFAULT_KIND = "claude-cli";
          AVE_SANDBOX_KIND = "sprites";
        };
        volumeMounts = [{
          volume = "ave";
          destination = home;
          readOnly = false;
        }];
        templates = [
          {
            destination = "secrets/ave.env";
            changeMode = "restart";
            env = true;
            data = ''
              {{ with secret "secret/data/nomad/job/ave/claude" }}
              AVE_AGENT_CLAUDE_CLI_OAUTH_TOKEN={{ .Data.data.oauthToken }}
              {{ end }}
              {{ with secret "secret/data/nomad/job/ave/sprites" }}
              SPRITES_TOKEN={{ .Data.data.token }}
              {{ end }}
            '';
          }
        ];
        inherit resources;
      };
    };
  };
}
