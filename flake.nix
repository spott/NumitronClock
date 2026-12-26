{
  description = "Numitron clock hardware and embedded Rust tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  inputs.rust-overlay.url = "github:oxalica/rust-overlay";
  inputs.rust-overlay.inputs.nixpkgs.follows = "nixpkgs";

  outputs = { self, nixpkgs, rust-overlay }:
    let
      # The existing Nixpkgs pin has dropped x86_64-darwin support.
      systems = [ "aarch64-darwin" "aarch64-linux" "x86_64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      packagesFor = system: import nixpkgs {
        inherit system;
        overlays = [ rust-overlay.overlays.default ];
      };
      hardware = forAllSystems (system: import ./nix/hardware.nix (packagesFor system));
    in {
      checks = forAllSystems (system: { hardware = hardware.${system}.check; });
      devShells = forAllSystems (system:
        let
          pkgs = packagesFor system;
          rustToolchain = pkgs.rust-bin.fromRustupToolchainFile ./firmware/rust-toolchain.toml;
        in {
          default = hardware.${system}.shell;
          firmware = pkgs.mkShell {
            packages = [ rustToolchain pkgs.flip-link pkgs.picotool pkgs.picocom pkgs.python3 pkgs.git ];
            FLIP_LINK_LD = "${rustToolchain}/lib/rustlib/${pkgs.stdenv.hostPlatform.rust.rustcTarget}/bin/rust-lld";
          };
        });
    };
}
