{ pkgs, inputs, ... }:

{
  home.packages = with pkgs; [
    # Desktop & Wayland
    adw-gtk3
    adwaita-icon-theme
    swaybg
    grim
    slurp
    hyprpicker
    tofi
    fuzzel
    clipse
    cliphist

    # Core Utilities
    btop
    unzip
    rclone
    snapshot
    qalculate-gtk
    libqalculate
    kitty
    localsend
    vlc

    # Development
    # llama-cpp
    tmux
    eza
    (jdk21.override {
    enableJavaFX = true; # for JavaFX
    })
    python3
    go
    gopls
    nodejs
    cargo
    rustc
    gradle
    air
    lua-language-server
    svelte-language-server
    vscode-json-languageserver
    clang
    clang-tools
    nil
    nixd
    matlab-language-server
    kdePackages.qtdeclarative # provides qmlls, qmlformat, qmllint
    qt6.qtlottie
    delve
    jetbrains.idea
    llm-ls
    webkitgtk_6_0
    rPackages.rvg

    # Creative & Design
    gimp
    inkscape
    blender
    freecad
    spotify
    mpg123
    cava
    obs-studio
    blockbench

    # Productivity & Communication
    discord
    slack
    obsidian
    taskwarrior3
    libreoffice-qt
    octaveFull
    mathematica
    thunderbird
    audacity
    kdePackages.kdenlive

    # Gaming & Emulation
    dolphin-emu
    # unityhub
    wine
  ] ++ (with pkgs.unstable; [
    # Desktop & Utilities
    # cosmic-term
    bluetui

    # Development & Game Engines
    zig
    zls
    typescript-language-server
    jdt-language-server
    arduino
    android-studio
    zed-editor
    godot_4
    gitkraken
    antigravity-cli

    # Browsers 
    chromium
    (vivaldi.override {
      proprietaryCodecs = true;
      enableWidevine = true;
      commandLineArgs = "--ignore-gpu-blocklist --enable-gpu-rasterization --enable-zero-copy --enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiVideoDecoder --render-node-override=/dev/dri/amd-igpu-render";
    })

    # etc
    musescore
    orca-slicer
    prismlauncher
  ]) ++ (with inputs; [
    zen-browser.packages."${system}".default
 #   grab.packages."${system}".default
    quickshell.packages."${system}".default
    nix-matlab.packages.${pkgs.system}.matlab
    nix-matlab.packages.${pkgs.system}.matlab-mlint
    #grab.packages."${system}".default
  ]);
}
