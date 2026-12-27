#!/usr/bin/env bash

pushd ~/nixos/ > /dev/null || exit

echo -e "\033[1;34m[STAGE 1/4]\033[0m Cleaning up old logs..."
mkdir -p logs
find logs/ -name "*.log" -type f -mtime +30 -delete

TEMP_LOG="logs/boot_progress.log"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

CURRENT_HOSTNAME=$(hostname)
if [ "$CURRENT_HOSTNAME" = "rowan-nixos" ]; then
    FLAKE_CONFIG="rowan-nixos"
elif [ "$CURRENT_HOSTNAME" = "rowan-server" ]; then
    FLAKE_CONFIG="rowan-server"
elif [ "$CURRENT_HOSTNAME" = "rowan-proart" ]; then
    FLAKE_CONFIG="rowan-proart"
else
    echo -e "\033[1;31m[ERROR]\033[0m Unknown hostname: $CURRENT_HOSTNAME"
    popd > /dev/null || exit
    exit 1
fi

echo -e "\033[1;34m[STAGE 2/4]\033[0m Starting Bootloader Update for #$FLAKE_CONFIG..."
systemd-inhibit --who="NixOS Boot" --why="Installing Bootloader" --mode=block \
  sudo nixos-rebuild boot --install-bootloader --flake .#"$FLAKE_CONFIG" 2>&1 | tee "$TEMP_LOG"

if [ ${PIPESTATUS[0]} -eq 0 ]; then
    FINAL_LOG="logs/boot_${TIMESTAMP}_SUCCESS.log"
    mv "$TEMP_LOG" "$FINAL_LOG"
    
    echo -e "\033[1;32m[STAGE 3/4]\033[0m Boot Success. Committing to Git..."
    git add .
    git commit -m "nixos-boot ($FLAKE_CONFIG): $TIMESTAMP"
    
    notify-send "NixOS Boot" "Bootloader Success (#$FLAKE_CONFIG)"
else
    FINAL_LOG="logs/boot_${TIMESTAMP}_FAILED.log"
    mv "$TEMP_LOG" "$FINAL_LOG"
    
    echo -e "\033[1;31m[ERROR]\033[0m Boot update failed. Check $FINAL_LOG"
    notify-send "NixOS Boot" "Bootloader FAILED (#$FLAKE_CONFIG)" -u critical
fi

popd > /dev/null
