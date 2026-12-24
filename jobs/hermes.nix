{ util, time, defaults, ... }:
let
  version = "v1.0.8";
  image = "nousresearch/hermes-agent:${version}";
  # the image is ~1.5GB compressed, well past the default 5m pull timeout
  imagePullTimeout = "30m";
  domain = "hermes.dcotta.com";
  internalDomain = "hermes.i.dcotta.com";
  webappPort = 9120;
  otlpPort = 9001;
  # the image's runtime user, which owns HERMES_HOME
  uid = 10000;
  home = "/opt/data";
  # Hermes's managed scope: every profile reads it, and its values win over each profile's own
  # config.yaml and .env. The image already ships files in /etc/hermes, so it is mounted beside it
  managedDir = "/etc/hermes-managed";
  plugins = {
    sprites = {
      source = "NousResearch/hermes-plugin-sprites";
      ref = "3cdcff1a633fc28953c3911980e171f3af229137";
    };
    # pinned by the reviewed plugin catalog entry
    claude-subscription = {
      source = "claude-subscription-directsdk";
      ref = null;
    };
  };
  resources = {
    cpu = 2000;
    memory = 1536;
    memoryMax = 4096;
  };
  sidecarResources = util.mkResourcesWithFactor 0.15 resources;

  # pinned for every profile through the managed scope, so that the agent can never run commands
  # on this host: the terminal, file and code execution tools all go through the sprites backend,
  # and the toolsets that run on the Hermes host regardless of terminal.backend are disabled
  managedConfig = {
    terminal = {
      backend = "sprites";
      container_persistent = true;
    };
    plugins.entries.sprites.settings.scope = "instance";
    agent.disabled_toolsets = [ "browser" "computer_use" "connections" "catalog" ];
    skills.inline_shell = false;
    mcp_servers.notion = {
      url = "https://mcp.notion.com/mcp";
      auth = "oauth";
    };
  };
  # defaults for the default profile, re-applied on every start
  config = {
    "model.provider" = "claude-subscription-directsdk-experimental";
    "model.default" = "opus";
    "webapp.enabled" = "true";
    "webapp.host" = util.localhost;
    "webapp.port" = toString webappPort;
    "webapp.public_url" = "https://${internalDomain}";
  };
  matrix = {
    homeserver = "https://matrix.org";
    allowedUsers = [ "@nicodc:matrix.org" "@martinaoliver1:matrix.org" ];
    # each with its own bot account under secret/nomad/job/hermes/matrix/<profile>
    profiles = [ "bit" ];
  };
  setMatrix = profile: let p = "hermes -p ${profile} config set"; in ''
    ${p} MATRIX_HOMESERVER '${matrix.homeserver}'
    ${p} MATRIX_USER_ID "$SETUP_MATRIX_ID_${profile}"
    ${p} MATRIX_ACCESS_TOKEN "$SETUP_MATRIX_TOKEN_${profile}"
    ${p} MATRIX_DEVICE_ID "$SETUP_MATRIX_DEVICE_ID_${profile}"
    ${p} MATRIX_ALLOWED_USERS '${builtins.concatStringsSep "," matrix.allowedUsers}'
    ${p} MATRIX_ALLOWED_ROOMS ""
    ${p} MATRIX_E2EE_MODE optional
    ${p} MATRIX_RECOVERY_KEY "$SETUP_MATRIX_RECOVERY_KEY_${profile}"
    ${p} group_sessions_per_user false
  '';
  installPlugin = name: { source, ref }:
    let
      marker = "${home}/.nomad-plugin-${name}-${if ref == null then "catalog" else ref}";
      refFlag = if ref == null then "" else "--ref ${ref}";
    in
    ''
      if [ ! -e ${marker} ]; then
        hermes plugins install ${source} ${refFlag} --force --enable --yes-deps
        touch ${marker}
      fi
    '';
  hermesEnv = {
    HOME = home;
    HERMES_HOME = home;
  };
in
{
  job."hermes" = {
    group."hermes" = {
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
      volume."hermes" = {
        name = "hermes";
        type = "host";
        readOnly = false;
        source = "hermes";
      };

      service."hermes" = {
        port = toString webappPort;
        connect = {
          sidecarService.proxy = {
            upstreams = [
              { destinationName = "tempo-otlp-grpc-mesh"; localBindPort = otlpPort; }
            ];
            config = util.mkEnvoyProxyConfig {
              otlpService = "proxy-hermes";
              otlpUpstreamPort = otlpPort;
              protocol = "http";
            };
          };
          sidecarTask.resources = sidecarResources;
        };
        tags = [
          "traefik.enable=true"
          "traefik.consulcatalog.connect=true"
          "traefik.http.routers.hermes.entrypoints=web,websecure"
          "traefik.http.routers.hermes.tls=true"

          "traefik.http.routers.hermes-pub.entrypoints=cloudflared"
          "traefik.http.routers.hermes-pub.rule=Host(`${domain}`)"
          "traefik.http.routers.hermes-pub.tls=true"
        ];
      };

      task."setup" = {
        lifecycle.hook = "prestart";
        driver = "docker";
        vault = { };
        user = "${toString uid}:${toString uid}";
        config = {
          inherit image;
          image_pull_timeout = imagePullTimeout;
          entrypoint = [ "bash" "/local/setup.sh" ];
        };
        env = hermesEnv;
        volumeMounts = [{
          volume = "hermes";
          destination = home;
          readOnly = false;
        }];
        templates = [
          {
            destination = "secrets/setup.env";
            changeMode = "restart";
            env = true;
            data = builtins.concatStringsSep "\n" (map
              (profile: ''
                {{ with secret "secret/data/nomad/job/hermes/matrix/${profile}" }}
                SETUP_MATRIX_ID_${profile}={{ .Data.data.id }}
                SETUP_MATRIX_TOKEN_${profile}={{ .Data.data.token }}
                SETUP_MATRIX_DEVICE_ID_${profile}={{ .Data.data.deviceId }}
                SETUP_MATRIX_RECOVERY_KEY_${profile}={{ .Data.data.recoveryKey | toJSON }}
                {{ end }}
              '')
              matrix.profiles);
          }
          {
          destination = "local/setup.sh";
          changeMode = "restart";
          data = ''
            set -euo pipefail
            export PATH="$HOME/.local/bin:$PATH"
            if ! command -v claude >/dev/null; then
              curl -fsSL https://claude.ai/install.sh | bash
            fi
            ${builtins.concatStringsSep "\n" (builtins.attrValues (builtins.mapAttrs installPlugin plugins))}
            ${builtins.concatStringsSep "\n" (builtins.attrValues (builtins.mapAttrs (k: v: "hermes config set ${k} '${v}'") config))}
            ${builtins.concatStringsSep "\n" (map setMatrix matrix.profiles)}
          '';
        }
        ];
        resources = {
          cpu = 1800;
          memory = 512;
          memoryMax = 1024;
        };
      };

      task."hermes" = {
        driver = "docker";
        vault = { };
        killTimeout = 30 * time.second;
        config = {
          inherit image;
          image_pull_timeout = imagePullTimeout;
          args = [ "gateway" "run" ];
          mounts = [{
            type = "bind";
            source = "secrets/hermes-managed";
            target = managedDir;
            readonly = true;
          }];
        };
        env = hermesEnv // {
          HERMES_UID = toString uid;
          HERMES_GID = toString uid;
          HERMES_MANAGED_DIR = managedDir;
        };
        volumeMounts = [{
          volume = "hermes";
          destination = home;
          readOnly = false;
        }];
        templates = [
          {
            destination = "secrets/hermes-managed/config.yaml";
            changeMode = "restart";
            perms = "0644";
            data = builtins.toJSON managedConfig;
          }
          {
            destination = "secrets/hermes-managed/.env";
            changeMode = "restart";
            perms = "0644";
            data = ''
              {{ with secret "secret/data/nomad/job/hermes/sprites" }}
              SPRITES_TOKEN={{ .Data.data.token }}
              {{ end }}
            '';
          }
          {
            destination = "secrets/hermes.env";
            changeMode = "restart";
            env = true;
            data = ''
              {{ with secret "secret/data/nomad/job/hermes/claude" }}
              CLAUDE_CODE_OAUTH_TOKEN={{ .Data.data.oauthToken }}
              {{ end }}
              {{ with secret "secret/data/nomad/job/hermes/webapp" }}
              HERMES_DASHBOARD_BASIC_AUTH_USERNAME={{ .Data.data.username }}
              HERMES_DASHBOARD_BASIC_AUTH_PASSWORD={{ .Data.data.password }}
              HERMES_DASHBOARD_BASIC_AUTH_SECRET={{ .Data.data.secret }}
              {{ end }}
            '';
          }
        ];
        inherit resources;
      };
    };
  };
}
