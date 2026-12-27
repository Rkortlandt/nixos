{
  description = "Standalone NixOS flake for rowan-server";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
    nixpkgs-unstable,
  } @ inputs: let
    inherit (self) outputs;
  in {
    overlays = {
      additions = _final: _prev: {};
      modifications = _final: _prev: {};
      unstable-packages = final: _prev: {
        unstable = import nixpkgs-unstable {
          system = final.system;
          config.allowUnfree = true;
        };
      };
    };

    nixosConfigurations = {
      rowan-server = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs outputs; };
        modules = [
          ./configuration.nix
        ];
      };
    };
  };
}
