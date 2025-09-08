{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils = {
      url = "github:numtide/flake-utils";
      # inputs.nixpkgs.follows = "nixpkgs";
    };
    crane = {
      url = "github:ipetkov/crane";
      # inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    advisory-db = {
      url = "github:rustsec/advisory-db";
      flake = false;
    };
  };
  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      crane,
      rust-overlay,
      advisory-db,
      ...
    }:
    # TODO: Specify systems.
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ (import rust-overlay) ];
        };
        rustToolchain = pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml;
        craneLib = (crane.mkLib pkgs).overrideToolchain rustToolchain;
        # https://github.com/ipetkov/crane/blob/master/lib/cleanCargoSource.nix
        src = pkgs.lib.cleanSourceWith {
          src = pkgs.lib.cleanSource ./.;
          # TODO: Fix regex!
          filter =
            path: type: (builtins.match ".*src\/.*" path != null) || (craneLib.filterCargoSources path type);
          name = "source";
        };
        buildInputs = [ ];
        commonArgs = {
          inherit src buildInputs;
          strictDeps = true;
          # TODO: Set Cargo profile the default way.
          cargoBuildCommand = "cargo build --profile $profile";
          cargoCheckCommand = "cargo check --profile $profile";
          cargoTestCommand = "cargo test --profile $profile";
        };
        commonArgsDebug = commonArgs // {
          profile = "dev";
        };
        cargoArtifactsDebug = craneLib.buildDepsOnly commonArgsDebug;
        debug = craneLib.buildPackage (commonArgsDebug // { inherit cargoArtifactsDebug; });
        release = craneLib.buildPackage (commonArgs // { profile = "release"; });
      in
      {
        checks = {
          inherit debug;
          fmt = craneLib.cargoFmt {
            inherit src;
          };
          toml-fmt = craneLib.taploFmt {
            src = pkgs.lib.sources.sourceFilesBySuffices src [ ".toml" ];
          };
          clippy = craneLib.cargoClippy {
            inherit src;
            cargoArtifacts = cargoArtifactsDebug;
          };
          audit = craneLib.cargoAudit {
            inherit src advisory-db;
          };
        };
        packages = {
          inherit debug release;
          default = release;
        };
        devShells.default = craneLib.devShell {
          checks = self.checks.${system};
          packages = with pkgs; [
            bacon
            git
            lldb
            nixfmt-tree
            pre-commit
          ];
          shellHook = "pre-commit install";
          RUST_BACKTRACE = 1;
          NIX_ENFORCE_NO_NATIVE = 0;
        };
        formatter = pkgs.nixfmt-tree;
      }
    )
    // (
      let
        moduleName = "search-randomizer"; # TODO: Get this from Cargo.toml
      in
      {
        homeModules.${moduleName} =
          {
            config,
            pkgs,
            lib,
            ...
          }:
          let
            cfg = config.${moduleName};
          in
          {
            options.${moduleName} = {
              enable = lib.mkEnableOption "Whether to enable the ${moduleName} home module";
              ip = lib.mkOption {
                type = lib.types.str;
                default = "127.0.0.1";
                description = "IP address ${moduleName} will listen on";
              };
              port = lib.mkOption {
                type = lib.types.port;
                default = 8080;
                description = "TCP port ${moduleName} will listen on";
              };
              engines = lib.mkOption {
                type = lib.types.path;
                description = "Path to the JSON TODO";
              };
              service = {
                enable = lib.mkEnableOption "Whether to enable the ${moduleName} systemd service";
                name = lib.mkOption {
                  type = lib.types.str;
                  default = moduleName;
                  description = "Name of the systemd service unit for ${moduleName}";
                };
              };
              # TODO: Allow a list of browsers!
              browser = {
                enable = lib.mkEnableOption "Wether to enable browser integration for ${moduleName}";
                name = lib.mkOption {
                  type = lib.types.str;
                  example = "firefox";
                  description = "TODO";
                };
                # TODO: Allow a list of profiles!
                profile = lib.mkOption {
                  type = lib.types.str;
                  default = "default";
                  description = "TODO";
                };
                default = lib.mkEnableOption "TODO";
                privateDefault = lib.mkEnableOption "TODO";
                aliases = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ "@${moduleName}" ];
                  description = "TODO";
                };
              };
            };
            config = lib.mkIf cfg.enable {
              systemd.user.services.${cfg.service.name} = lib.mkIf cfg.service.enable {
                enable = true;
                Unit = {
                  Description = "Search engine randomizer"; # TODO: Get this from Cargo.toml
                };
                Install = {
                  WantedBy = [ "default.target" ]; # TODO: "graphical-session.target"?
                };
                Service = {
                  ExecStart = "${
                    lib.getExe self.packages.${pkgs.system}.release
                  } -i ${cfg.ip} -p ${cfg.port} -e ${cfg.engines}";
                };
              };
              programs.${cfg.browser.name}.profiles.${cfg.browser.profile}.search = lib.mkIf cfg.browser.enable {
                default = lib.mkIf cfg.browser.default moduleName;
                privateDefault = lib.mkIf cfg.browser.privateDefault moduleName;
                engines.${moduleName} = {
                  name = "Search engine randomizer";
                  urls = [
                    {
                      template = "${cfg.ip}:${cfg.port}/search";
                      params = [
                        {
                          name = "query";
                          value = "{searchTerms}";
                        }
                      ];
                    }
                  ];
                  # TODO: icon
                  definedAliases = cfg.aliases;
                };
              };
            };
          };
      }
    );
}
