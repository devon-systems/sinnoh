_: {
  flake.nixosModules.minimal = {
    # Set sub-options explicitly because modules like man-db check them directly.
    documentation = {
      enable = false;
      doc.enable = false;
      info.enable = false;
      man.enable = false;
      nixos.enable = false;
    };

    environment.defaultPackages = [];
    system.disableInstallerTools = true;

    xdg = {
      autostart.enable = false;
      icons.enable = false;
      mime.enable = false;
      sounds.enable = false;
    };
  };
}
