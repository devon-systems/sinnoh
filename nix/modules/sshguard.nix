{self, ...}: {
  flake.nixosModules.sshguard = {
    imports = [self.nixosModules.sshd];

    services.sshguard = {
      enable = true;
      attack_threshold = 50;
      blocktime = 86400;
      detection_time = 600;
      # OpenSSH 10+ splits session and auth logging out of the listener process.
      services = ["sshd" "sshd-session" "sshd-auth"];
      whitelist = [
        "100.64.0.0/10"
        "10.254.0.0/24"
        "10.254.1.0/24"
      ];
    };
  };
}
