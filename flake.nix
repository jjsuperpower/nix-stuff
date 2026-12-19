{
  description = "Enterprise nix config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.11";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    impermanence.url = "github:nix-community/impermanence";
    nixos-facter-modules.url = "github:numtide/nixos-facter-modules";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rusting-strata = {
      url = ./extra_flakes/rustingstrata;
      inputs.nixpkgs.follows = "nixpkgs";
    };

    agent-skills = {
      url = "github:addyosmani/agent-skills";
      flake = false;
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      nixpkgs-stable,
      disko,
      nixos-facter-modules,
      impermanence,
      sops-nix,
      home-manager,

      rusting-strata,
      ...
    }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.enterprise = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          disko.nixosModules.disko
          impermanence.nixosModules.impermanence
          ./configuration.nix
          nixos-facter-modules.nixosModules.facter
          sops-nix.nixosModules.sops
          { config.facter.reportPath = ./facter.json; }
          ({ pkgs, ... }: {
            environment.systemPackages = [
              rusting-strata.packages.${system}.serve
            ];
          })

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.jon = ./home.nix;
            home-manager.extraSpecialArgs = {
              inherit inputs;
            };
          }
        ];
        specialArgs = {
          inherit inputs;
        };
      };
    };
}
