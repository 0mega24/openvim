{
  description = "openvim: vim-like editor for OpenComputers";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (s: f nixpkgs.legacyPackages.${s});
    in {
      devShells = forAll (pkgs: {
        # lua5_3: the Lua that OpenComputers runs. neovim: the oracle for the expected results.
        # stylua, luacheck: format and lint. python3, ffmpeg: tools/demo.py records the README
        # demos from a running Ocelot.
        default = pkgs.mkShell {
          packages = [ pkgs.lua5_3 pkgs.neovim pkgs.stylua pkgs.lua53Packages.luacheck pkgs.python3 pkgs.ffmpeg ];
        };
      });
    };
}
