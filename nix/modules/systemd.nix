_: {
  flake.nixosModules.systemd = {
    systemd = {
      coredump.enable = false;
      enableEmergencyMode = false;
    };
  };
}
