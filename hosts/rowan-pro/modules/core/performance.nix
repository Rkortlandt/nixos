{ config, lib, pkgs, ... }: {
  imports = [
# Paths to other modules.
# Compose this module out of smaller ones.
  ];

  options = {
# Option declarations.
# Declare what settings a user of this module module can set.
# Usually this includes a global "enable" option which defaults to false.

  };
  config = {
    powerManagement.powertop.enable = true;
    services.power-profiles-daemon.enable = true;
    powerManagement.enable = true;
    services.upower.enable = true;
    services.logind.settings.Login = {
      lidSwitch = "suspend-then-hibernate";
      lidSwitchDocked = "hybrid-sleep";
      lidSwitchExternalPower = "hybrid-sleep";
      powerKey = "hibernate";
      powerKeyLongPress = "poweroff";
    };

    hardware.nvidia = {
      modesetting.enable = true;
      open = true;
      powerManagement.enable = true;
      powerManagement.finegrained = true;
      nvidiaPersistenced = false;

      prime = {
        offload = {
          enable = true;
          # Custom nvidia-offload wrapper below also restores NVIDIA EGL/Vulkan ICDs
          enableOffloadCmd = false;
        };
# sync.enable must NOT be true — mutually exclusive with finegrained
# reverseSync.enable must NOT be true either

        amdgpuBusId  = "PCI:101:0:0";  # your iGPU's bus ID
        nvidiaBusId = "PCI:100:0:0";  # your dGPU's bus ID
      };

      package = config.boot.kernelPackages.nvidiaPackages.stable;
    };

    # Colon-free udev symlinks for Aquamarine's AQ_DRM_DEVICES (which splits on ':')
    # and stable render node symlinks so apps always target the right GPU across reboots
    services.udev.extraRules = ''
      KERNEL=="card[0-9]*", SUBSYSTEM=="drm", ENV{ID_PATH}=="pci-0000:65:00.0", SYMLINK+="dri/amd-igpu"
      KERNEL=="card[0-9]*", SUBSYSTEM=="drm", ENV{ID_PATH}=="pci-0000:64:00.0", SYMLINK+="dri/nvidia-dgpu"
      KERNEL=="renderD[0-9]*", SUBSYSTEM=="drm", ENV{ID_PATH}=="pci-0000:65:00.0", SYMLINK+="dri/amd-igpu-render"
      KERNEL=="renderD[0-9]*", SUBSYSTEM=="drm", ENV{ID_PATH}=="pci-0000:64:00.0", SYMLINK+="dri/nvidia-dgpu-render"
    '';

    # Keep Hyprland, Xwayland, and desktop apps (Vivaldi, Discord, etc.) on the AMD iGPU
    # by default so NVIDIA fine-grained runtime D3 can power the dGPU off when idle.
    # Use `nvidia-offload <cmd>` (or `nvidia-offload %command%` in Steam) to run on the dGPU.
    # Note: Do NOT restrict __EGL_VENDOR_LIBRARY_FILENAMES to Mesa only here — HDMI-A-1 is
    # wired to the NVIDIA dGPU, so Aquamarine needs 10_nvidia.json available to initialize
    # its multi-GPU blitting renderer for external HDMI output.
    environment.sessionVariables = {
      AQ_DRM_DEVICES = lib.mkDefault "/dev/dri/amd-igpu:/dev/dri/nvidia-dgpu";
      __GLX_VENDOR_LIBRARY_NAME = lib.mkDefault "mesa";
      VK_DRIVER_FILES = lib.mkDefault "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json:/run/opengl-driver-32/share/vulkan/icd.d/radeon_icd.i686.json";
      VK_ICD_FILENAMES = lib.mkDefault "/run/opengl-driver/share/vulkan/icd.d/radeon_icd.x86_64.json:/run/opengl-driver-32/share/vulkan/icd.d/radeon_icd.i686.json";
    };

# Thermald is intel only
    services.thermald.enable = false;
# Not in use in favor of PPD
    services.tlp = {
      enable = false;
      settings = {
        CPU_SCALING_GOVERNOR_ON_AC = "performance";
        CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_performance";

        CPU_SCALING_MAX_FREQ_ON_BAT = 3000000;

        CPU_MIN_PERF_ON_AC = 0;
        CPU_MAX_PERF_ON_AC = 100;

        CPU_MIN_PERF_ON_BAT = 0;
        CPU_MAX_PERF_ON_BAT = 60;

# Prevent TLP from autosuspending I2C / touchpad drivers
        RUNTIME_PM_DRIVER_DENYLIST = "i2c_designware i2c_hid_acpi hid_multitouch";
      };
    };

    environment.systemPackages = with pkgs; [
      (writeShellScriptBin "nvidia-offload" ''
        export __NV_PRIME_RENDER_OFFLOAD=1
        export __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0
        export __GLX_VENDOR_LIBRARY_NAME=nvidia
        export __VK_LAYER_NV_optimus=NVIDIA_only
        export __EGL_VENDOR_LIBRARY_FILENAMES=/run/opengl-driver/share/glvnd/egl_vendor.d/10_nvidia.json:/run/opengl-driver-32/share/glvnd/egl_vendor.d/10_nvidia.json
        export VK_DRIVER_FILES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json:/run/opengl-driver-32/share/vulkan/icd.d/nvidia_icd.json
        export VK_ICD_FILENAMES=/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json:/run/opengl-driver-32/share/vulkan/icd.d/nvidia_icd.json
        exec "$@"
      '')
    ];
  };
}
