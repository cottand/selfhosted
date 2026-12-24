{ config, ... }:
let
  lib = (import ./lib) { };
in
{
  imports = [
    ./debug.nix
    ./modules
    #    ./whoami.nix
    #    ./web-portfolio.nix
    ./attic.nix
    ./traefik/job.nix
    ./roach.nix
    ./immich/immich.nix
    ./immich/backup-db.nix
    ./monitoring/grafana/job.nix
    ./monitoring/vector.nix
    ./monitoring/tempo.nix
    ./monitoring/loki.nix
    ./monitoring/mimir.nix
    ./seaweed/master.nix
    ./seaweed/filer.nix
    ./seaweed/volume.nix
    ./seaweed/backup.nix
    #    ./seaweed/admin.nix
    #    ./seaweed/worker.nix
    #    ./ente/ente.nix
    #    ./ente/backup-ente-db.nix
    ./digitemp.nix
    ./shelly-exporter.nix
    ./go2rtc.nix
    ./minecraft.nix
    ./mosquitto.nix
    ./papra.nix
    ./cloudreve.nix
    ./mealie.nix
    ./mqttui.nix
    ./affine.nix
    ./hermes.nix
    ./ave.nix
  ];
}
