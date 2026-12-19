_: {
  flake.nixosModules.sshd = {
    key = "sinnoh.nixosModules.sshd";

    services.openssh = {
      enable = true;
      openFirewall = true;
      settings = {
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
      };
    };
  };
}
