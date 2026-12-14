{
  description = "Quickshell Configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    
    quickshell = {
      url = "git+https://git.outfoxxed.me/outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, quickshell }: let
    targetSystem = "x86_64-linux";
    systemPackages = nixpkgs.legacyPackages.${targetSystem};
    qsPackage = quickshell.packages.${targetSystem}.default;
    fastCava = systemPackages.cava.overrideAttrs (old: {
      pname = "cava-fast";
      postPatch = (old.postPatch or "") + ''
        sed -i 's/FFTW_MEASURE/FFTW_ESTIMATE/g' cavacore.c
      '';
    });
    quickbarHelper = systemPackages.buildGoModule {
      pname = "quickbar-helper";
      version = "1.0.0";
      src = ./helper;
      vendorHash = null;
      env.CGO_ENABLED = "0";
      ldflags = [ "-s" "-w" ];
    };
  in {
    devShells.${targetSystem}.default = systemPackages.mkShell {
      packages = [
        qsPackage
        systemPackages.brightnessctl
        systemPackages.wireplumber
        systemPackages.networkmanager
        fastCava
        quickbarHelper
        systemPackages.go
      ];

      nativeBuildInputs = [
        systemPackages.qt6.qtdeclarative
        systemPackages.qt6.qtsvg
        systemPackages.qt6.qtimageformats
        systemPackages.qt6.qtmultimedia
        systemPackages.qt6.qt5compat
        systemPackages.qt6.qtlottie
      ];
    };

    packages.${targetSystem} = {
      fast-cava = fastCava;
      quickbar-helper = quickbarHelper;

      default = systemPackages.stdenv.mkDerivation {
        name = "my-quickshell-bar";
        src = ./.;

        nativeBuildInputs = [
          systemPackages.qt6.wrapQtAppsHook
        ];

        buildInputs = [
          qsPackage
          fastCava
          quickbarHelper
          systemPackages.qt6.qtsvg
          systemPackages.qt6.qtimageformats
          systemPackages.qt6.qtmultimedia
          systemPackages.qt6.qt5compat
          systemPackages.qt6.qtlottie
        ];

        installPhase = ''
          mkdir -p $out/bin
          mkdir -p $out/share/quickshell-bar
          cp -r * $out/share/quickshell-bar
          ln -sfn ${quickbarHelper}/bin/quickbar-helper $out/share/quickshell-bar/core/.quickbar-helper
          ln -sfn ${fastCava} $out/share/quickshell-bar/core/.cava-fast

          cat > $out/bin/my-quickshell-bar <<EOF
          #!/bin/sh
          export PATH="${fastCava}/bin:${quickbarHelper}/bin:\$PATH"
          exec ${qsPackage}/bin/quickshell $out/share/quickshell-bar/shell.qml
          EOF

          chmod +x $out/bin/my-quickshell-bar
        '';
      };
    };
  };
}
